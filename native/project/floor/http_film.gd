extends Node
## Explicit, fixed-fixture HTTP MJPEG client for the in-game monitor.
## API v1 connects only to this project's loopback fixture server.
const API_VERSION := 1
const WIDTH := 640
const HEIGHT := 360
const MAX_FRAME_BYTES := 2 * 1024 * 1024
const MAX_BUFFER_BYTES := 2 * 1024 * 1024 + 8192
const BOUNDARY := "--wc-mjpeg-v1"
const FIXTURE_SCRIPT := "bench/stream/server.cjs"
signal first_frame(texture: Texture2D)
signal frame_ready(texture: Texture2D, metadata: Dictionary)
signal failed(message: String)
signal recovered
signal reconnecting(reason: String, retry_in_ms: int)
signal metrics_changed(metrics: Dictionary)

var pixels: ImageTexture
var frame_meta: Dictionary = {}
var problem := ""
var warning := ""
var received := 0
var dropped := 0
var bytes_received := 0
var reconnects := 0
var decode_usec := 0
var upload_usec := 0
var last_frame_at_ms := 0
var source_epoch_ms := 0.0
var source_sequence := 0
var server_pid := -1
var server_port := 0
var server_ready := false
var active := false
var suspended := false
var _node_path := ""
var _stdout: FileAccess
var _stderr: FileAccess
var _ready_buffer := PackedByteArray()
var _server_started_at := 0
var _http := HTTPClient.new()
var _connection_started_ms := 0
var _request_sent := false
var _headers_checked := false
var _retry_at := 0
var _retry_delay_ms := 100
var _body := PackedByteArray()
var _latest_jpeg := PackedByteArray()
var _latest_meta: Dictionary = {}
var _multipart_drops := 0
var _was_connected := false

func _ready() -> void:
	set_process(false)

## Starts the project's bundled synthetic source on an OS-assigned loopback port.
## This is called only by an explicit in-game selection or QA harness.
func start() -> bool:
	if active: return problem.is_empty()
	active = true
	suspended = false
	problem = ""
	warning = ""
	pixels = null
	frame_meta.clear()
	received = 0
	dropped = 0
	_multipart_drops = 0
	bytes_received = 0
	reconnects = 0
	decode_usec = 0
	upload_usec = 0
	last_frame_at_ms = 0
	_source_reset()
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var native_root := project.get_base_dir()
	var script := native_root.path_join(FIXTURE_SCRIPT)
	if not FileAccess.file_exists(script):
		_fault("The bundled synthetic HTTP film server is missing.")
		return false
	var bundled := native_root.path_join("bench/stream/fixtures/motion.mp4")
	if not FileAccess.file_exists(bundled):
		_fault("The bundled synthetic HTTP film is missing.")
		return false
	var node := OS.get_environment("WC_NODE")
	if node.is_empty(): node = "node"
	var child := OS.execute_with_pipe(node, [script, "0"], false)
	if child.is_empty() or not child.has("stdio"):
		_fault("Could not start the local synthetic HTTP film source.")
		return false
	server_pid = child.pid
	_stdout = child.stdio
	_stderr = child.stderr
	_node_path = node
	_server_started_at = Time.get_ticks_msec()
	set_process(true)
	return true

func suspend_stream() -> void:
	if not active or suspended: return
	suspended = true
	_http.close()
	_request_sent = false
	_headers_checked = false
	_body.clear()
	_latest_jpeg.clear()

func resume_stream() -> void:
	if not active or not suspended: return
	suspended = false
	_retry_at = 0
	_connect_http()

func _process(_delta: float) -> void:
	_drain_stderr()
	if not server_ready:
		if server_pid > 0 and not OS.is_process_running(server_pid):
			_fault("The local synthetic HTTP film source exited during startup.")
			return
		_read_server_ready()
		if not server_ready and Time.get_ticks_msec() - _server_started_at > 10000:
			_fault("The local synthetic HTTP film source did not become ready.")
			return
		if not server_ready: return
	if server_pid > 0 and not OS.is_process_running(server_pid):
		_fault("The local synthetic HTTP film source stopped.")
		return
	if suspended: return
	if _retry_at > 0:
		if Time.get_ticks_msec() < _retry_at: return
		_retry_at = 0
		_connect_http()
	_poll_http()
	_decode_latest()
	# Waiting on a deliberately held frame is not a network stall. Give each
	# connection a fresh first-frame deadline, including retries after a pause.
	if _connection_started_ms>0 and Time.get_ticks_msec()-maxi(last_frame_at_ms,_connection_started_ms)>1500 and _retry_at == 0:
		_schedule_reconnect("MJPEG frames stopped arriving.")

func _read_server_ready() -> void:
	if not _stdout: return
	var chunk := _stdout.get_buffer(4096)
	if chunk.is_empty(): return
	_ready_buffer.append_array(chunk)
	if _ready_buffer.size() > 8192:
		_fault("Invalid local HTTP source startup record.")
		return
	var newline := _ready_buffer.find(10)
	if newline < 0: return
	var value: Variant = JSON.parse_string(_ready_buffer.slice(0, newline).get_string_from_utf8())
	if not value is Dictionary or value.get("version") != API_VERSION or value.get("ready") != true or value.get("host") != "127.0.0.1" or value.get("path") != "/v1/film.mjpg":
		_fault("The local film endpoint did not match interface v1.")
		return
	server_port = int(value.get("port", 0))
	if server_port < 1024 or server_port > 65535:
		_fault("The local film endpoint returned an invalid port.")
		return
	server_ready = true
	_connect_http()

func _connect_http() -> void:
	if not active or suspended or server_port <= 0: return
	_http.close()
	_request_sent = false
	_headers_checked = false
	_body.clear()
	_connection_started_ms=Time.get_ticks_msec()
	var err := _http.connect_to_host("127.0.0.1", server_port)
	if err != OK:
		_schedule_reconnect("Could not connect to the local HTTP film endpoint.")

func _poll_http() -> void:
	var err := _http.poll()
	if err != OK and _http.get_status() != HTTPClient.STATUS_BODY:
		_schedule_reconnect("The local HTTP film connection was interrupted.")
		return
	var status := _http.get_status()
	if status == HTTPClient.STATUS_CONNECTED and not _request_sent:
		var request_err := _http.request(HTTPClient.METHOD_GET, "/v1/film.mjpg", ["Accept: multipart/x-mixed-replace", "Cache-Control: no-cache"])
		if request_err != OK: _schedule_reconnect("Could not request the local MJPEG film.")
		else: _request_sent = true
		return
	if status == HTTPClient.STATUS_BODY:
		if not _headers_checked:
			_headers_checked = true
			if _http.get_response_code() != 200:
				_schedule_reconnect("The local MJPEG endpoint returned HTTP %d." % _http.get_response_code())
				return
			var headers := _http.get_response_headers_as_dictionary()
			var content_type := str(headers.get("Content-Type", headers.get("content-type", ""))).to_lower()
			var interface_version := str(headers.get("X-WC-Film-Version", headers.get("x-wc-film-version", "")))
			if not content_type.contains("multipart/x-mixed-replace") or not content_type.contains("wc-mjpeg-v1") or interface_version != str(API_VERSION):
				_fault("The local MJPEG response used an unsupported interface.")
				return
			if _was_connected:
				reconnects += 1
				recovered.emit()
			_was_connected = true
		for i in 8:
			var bytes := _http.read_response_body_chunk()
			if bytes.is_empty(): break
			bytes_received += bytes.size()
			_feed_multipart(bytes)
	elif status == HTTPClient.STATUS_CANT_CONNECT or status == HTTPClient.STATUS_CANT_RESOLVE:
		_schedule_reconnect("The local HTTP MJPEG source is unavailable.")

func _feed_multipart(bytes: PackedByteArray) -> void:
	if _body.size() + bytes.size() > MAX_BUFFER_BYTES:
		var anchor := _find_bytes(bytes, BOUNDARY.to_ascii_buffer(), 0)
		_body = bytes.slice(anchor, bytes.size()) if anchor >= 0 else PackedByteArray()
		dropped += 1
		_multipart_drops += 1
	else:
		_body.append_array(bytes)
	var boundary := BOUNDARY.to_ascii_buffer()
	for frame_index in 8:
		var start := _find_bytes(_body, boundary, 0)
		if start < 0:
			if _body.size() > boundary.size(): _body = _body.slice(maxi(0, _body.size() - boundary.size()), _body.size())
			return
		if start > 0: _body = _body.slice(start, _body.size())
		var header_start := boundary.size()
		if _body.size() < header_start + 2: return
		if _body[header_start] != 13 or _body[header_start + 1] != 10:
			_body = _body.slice(1, _body.size())
			dropped += 1
			continue
		var separator := _find_bytes(_body, PackedByteArray([13,10,13,10]), header_start + 2)
		if separator < 0:
			if _body.size() > 2048: _fault("MJPEG part headers exceeded their bound.")
			return
		var header_text := _body.slice(header_start + 2, separator).get_string_from_ascii()
		var part := _parse_part_headers(header_text)
		if not bool(part.get("ok", false)):
			_fault("The local MJPEG part header was invalid.")
			return
		var length := int(part.length)
		if length < 4 or length > MAX_FRAME_BYTES:
			_fault("The local MJPEG frame size was outside its bound.")
			return
		var image_start := separator + 4
		var image_end := image_start + length
		if _body.size() < image_end + 2: return
		if _body[image_end] != 13 or _body[image_end + 1] != 10:
			_fault("The local MJPEG frame terminator was invalid.")
			return
		if not _latest_jpeg.is_empty(): dropped += 1
		_latest_jpeg = _body.slice(image_start, image_end)
		_latest_meta = {"version":API_VERSION,"sequence":int(part.sequence),"source_epoch_ms":float(part.source_ms),"bytes":length}
		_body = _body.slice(image_end + 2, _body.size())

func _parse_part_headers(text: String) -> Dictionary:
	var length := -1
	var sequence := -1
	var source_ms := -1.0
	for line in text.split("\r\n", false):
		var colon := line.find(":")
		if colon <= 0: continue
		var key := line.substr(0, colon).strip_edges().to_lower()
		var value := line.substr(colon + 1).strip_edges()
		if key == "content-type" and value.to_lower() != "image/jpeg": return {"ok":false}
		if key == "content-length": length = int(value)
		elif key == "x-frame-sequence": sequence = int(value)
		elif key == "x-source-time-ms": source_ms = float(value)
	return {"ok":length > 0 and sequence > 0 and source_ms > 0.0,"length":length,"sequence":sequence,"source_ms":source_ms}

func _find_bytes(data: PackedByteArray, needle: PackedByteArray, from: int) -> int:
	if needle.is_empty() or data.size() < needle.size(): return -1
	var limit := data.size() - needle.size()
	for i in range(maxi(0, from), limit + 1):
		var same := true
		for j in needle.size():
			if data[i + j] != needle[j]: same = false; break
		if same: return i
	return -1

func _decode_latest() -> void:
	if _latest_jpeg.is_empty(): return
	var image_bytes := _latest_jpeg
	var metadata := _latest_meta
	_latest_jpeg = PackedByteArray()
	_latest_meta = {}
	var decode_start := Time.get_ticks_usec()
	var image := Image.new()
	var err := image.load_jpg_from_buffer(image_bytes)
	decode_usec = Time.get_ticks_usec() - decode_start
	if err != OK or image.get_size() != Vector2i(WIDTH, HEIGHT):
		_fault("A local MJPEG frame could not be decoded at 640×360.")
		return
	var upload_start := Time.get_ticks_usec()
	if pixels == null:
		pixels = ImageTexture.create_from_image(image)
		first_frame.emit(pixels)
	else:
		pixels.update(image)
	upload_usec = Time.get_ticks_usec() - upload_start
	metadata["decode_usec"] = decode_usec
	metadata["upload_usec"] = upload_usec
	metadata["received_at_ms"] = Time.get_ticks_msec()
	metadata["received_epoch_ms"] = Time.get_unix_time_from_system() * 1000.0
	frame_meta = metadata
	source_epoch_ms = float(metadata.source_epoch_ms)
	source_sequence = int(metadata.sequence)
	last_frame_at_ms = Time.get_ticks_msec()
	warning = ""
	received += 1
	if received > 1 and _retry_delay_ms != 100:
		_retry_delay_ms = 100
	metrics_changed.emit(metrics())
	frame_ready.emit(pixels, frame_meta)

func _schedule_reconnect(reason: String) -> void:
	if not problem.is_empty() or not active or suspended: return
	warning = reason
	reconnecting.emit(reason, _retry_delay_ms)
	_http.close()
	_request_sent = false
	_headers_checked = false
	_body.clear()
	_latest_jpeg.clear()
	_latest_meta.clear()
	_retry_at = Time.get_ticks_msec() + _retry_delay_ms
	_retry_delay_ms = mini(_retry_delay_ms * 2, 2000)

func _source_reset() -> void:
	_http.close()
	_request_sent = false
	_headers_checked = false
	_body.clear()
	_latest_jpeg.clear()
	_latest_meta.clear()
	_ready_buffer.clear()
	_connection_started_ms=0
	server_ready = false
	server_port = 0
	_was_connected = false
	_retry_at = 0
	_retry_delay_ms = 100

func _drain_stderr() -> void:
	if _stderr: _stderr.get_buffer(8192)

func _fault(reason: String) -> void:
	if not problem.is_empty(): return
	problem = reason
	active = false
	set_process(false)
	failed.emit(reason)
	_http.close()
	_stop_source_process()

func metrics() -> Dictionary:
	return {"version":API_VERSION,"active":active,"server_ready":server_ready,"received":received,
		"dropped":dropped,"multipart_drops":_multipart_drops,"bytes_received":bytes_received,
		"reconnects":reconnects,"warning":warning,"decode_usec":decode_usec,"upload_usec":upload_usec,
		"last_frame_at_ms":last_frame_at_ms,"source_sequence":source_sequence,"problem":problem}

func stop() -> void:
	active = false
	suspended = false
	set_process(false)
	_http.close()
	_stop_source_process()
	_body.clear()
	_latest_jpeg.clear()
	pixels = null

func _stop_source_process() -> void:
	if server_pid > 0 and OS.is_process_running(server_pid):
		if _stdout:
			_stdout.store_buffer((JSON.stringify({"version":API_VERSION,"op":"stop"}) + "\n").to_utf8_buffer())
		var deadline := Time.get_ticks_msec() + 250
		while OS.is_process_running(server_pid) and Time.get_ticks_msec() < deadline:
			OS.delay_msec(10)
		if OS.is_process_running(server_pid): OS.kill(server_pid)
	server_pid = -1
	server_ready = false
	server_port = 0
	if _stdout: _stdout.close()
	if _stderr: _stderr.close()
	_stdout = null
	_stderr = null

func _exit_tree() -> void:
	stop()
