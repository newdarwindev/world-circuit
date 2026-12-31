extends Node
## Bounded WCS1 receiver. Events stay ordered, frames favor freshness.
const Pipe = preload("res://app/transport.gd")
const MAX_METADATA := 65536
const MAX_IMAGE := 2097152
const MAGIC := 0x31534357
signal event(name:String,detail:Dictionary)
signal failed(message:String)
signal appeared
var pixels:ImageTexture
var received := 0
var ack := 0
var dropped := 0
var problem := ""
var warning := ""
var last := {}
var frame_meta := {}
var online := false
var pid := -1
var startup := 0
var stream:Pipe
var buffer := PackedByteArray()
var sequence := 0
var input_seq := 0
var report := {}
var _decoder := Thread.new()
var _slot := Mutex.new()
var _signal := Semaphore.new()
var _next_bytes := PackedByteArray()
var _next_meta := {}
var _picture:Image
var _picture_meta := {}
var _done := false
var _skip := 0
var _outbox: Array[Dictionary]=[]
var _credit := 0
var _credit_at := 0
var _bad := false
var _size := Vector2i(1024,576)

func _ready() -> void:
	set_process(false)

func _root() -> String:
	return ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()

func start() -> bool:
	if not FileAccess.file_exists(_root().path_join("partners/seat/seat.html")):
		_fail("The local Stean seat is missing. Other studio activities are available.")
		return false
	_size = Vector2i(1024,576)
	return _open("bridge/workspace.cjs",[])

func start_benchmark(channel:int) -> bool:
	if channel < 0 or channel > 2: return false
	_size = Vector2i(1280,720)
	return _open("bench/surfaces/source.cjs",["--id",str(channel)])

func _open(script:String,args:Array) -> bool:
	if pid > 0: return problem.is_empty()
	problem = ""
	var exe := OS.get_environment("WC_NODE")
	if exe.is_empty(): exe = "node"
	var proc := OS.execute_with_pipe(exe,[_root().path_join(script)] + args,false)
	if not proc.has("stdio"):
		_fail("Start Studio with the supplied launcher to run the workstation.")
		return false
	pid = proc.pid
	stream = Pipe.new()
	_done = false
	_bad = false
	_skip = 0
	_decoder = Thread.new()
	_signal = Semaphore.new()
	if not stream.start(proc.stdio,proc.stderr) or _decoder.start(_decode) != OK:
		_fail("The screen workers could not be started.")
		return false
	received = 0
	dropped = 0
	ack = 0
	sequence = 0
	input_seq = 0
	startup = Time.get_ticks_msec()
	online = false
	warning = ""
	buffer.clear()
	_outbox.clear()
	_credit=0
	last = {}
	frame_meta = {}
	pixels = null
	set_process(true)
	return true

func _fail(message:String) -> void:
	if problem: return
	# Release the failed session before listeners can retry. Keep send()
	# available for the graceful stop command until the pipe is closed.
	stop()
	problem = message
	failed.emit(message)

func send(data:Dictionary) -> bool:
	if not stream or pid <= 0 or problem: return false
	input_seq += 1
	var envelope := data.duplicate()
	envelope.seq = input_seq
	var line := (JSON.stringify(envelope) + "\n").to_utf8_buffer()
	return line.size() <= 8192 and stream.send(line)

func pointer(op:String,uv:Vector2) -> bool:
	if op not in ["move","down","up","click"] or not uv.is_finite(): return false
	if minf(uv.x,uv.y) < 0 or maxf(uv.x,uv.y) > 1: return false
	return send({"op":op,"u":minf(uv.x,0.99999),"v":minf(uv.y,0.99999)})

func action(name:String,args:Dictionary={}) -> bool:
	return send({"op":"action","action":name,"args":args})

func receipt(data:Dictionary) -> bool:
	return send({"op":"result","data":data})

func _child_running() -> bool:
	return OS.is_process_running(pid)

func _process(_dt:float) -> void:
	if not stream or pid <= 0: return
	var current := stream
	pump()
	if stream != current: return
	if not stream.healthy():
		_fail("The workstation input queue closed.")
	elif not _child_running():
		pid = -1 # No reader remains for a stop command.
		_fail("The workstation closed. Check local Chromium and the seat files.")
	elif received == 0 and Time.get_ticks_msec()-startup > 20000:
		_fail("No browser frame arrived. Retry the workstation.")

func pump() -> void:
	if not stream: return
	var current := stream
	feed(current.take())
	if stream != current: return
	_upload()
	if stream == current: _write_credit()

func feed(chunk:PackedByteArray) -> void:
	if chunk.is_empty() or problem: return
	if buffer.size()+chunk.size() > 2*(MAX_METADATA+MAX_IMAGE+12):
		_fail("Screen backlog too large.")
		return
	var current := stream
	buffer.append_array(chunk)
	var pos := 0
	while buffer.size()-pos >= 12:
		var count := buffer.decode_u32(pos+4)
		var length := buffer.decode_u32(pos+8)
		if buffer.decode_u32(pos) != MAGIC or count < 2 or count > MAX_METADATA or length > MAX_IMAGE:
			_fail("Invalid WCS1 header.")
			return
		var body := pos + 12 + count
		var end := body + length
		if end > buffer.size(): break
		var meta:Variant = JSON.parse_string(buffer.slice(pos+12,body).get_string_from_utf8())
		if not meta is Dictionary or not _number(meta.get("seq")) or int(meta.seq) <= sequence:
			_fail("Screen record out of order.")
			return
		sequence = int(meta.seq)
		if _number(meta.get("ack")):
			ack = maxi(ack,int(meta.ack))
		if meta.get("state") is Dictionary: last = meta.state
		var tag:String = str(meta.get("tag",""))
		if tag == "frame":
			if length < 8 or meta.get("width") != _size.x or meta.get("height") != _size.y or meta.get("format") not in ["jpeg","png"]:
				_fail("Invalid browser frame.")
				return
			_queue_image(buffer.slice(body,end),meta)
		elif length != 0:
			_fail("Unexpected binary content.")
			return
		elif tag == "ready":
			online = true
		elif tag == "error":
			warning = "The workstation declined a command." if online else "The local seat could not start."
			if not online:
				_fail(warning)
				return
			event.emit("rejected",{"ack":ack})
		elif tag == "event":
			event.emit(str(meta.get("event","")),meta.detail if meta.get("detail") is Dictionary else {})
		elif tag != "state":
			_fail("Unrecognized browser record.")
			return
		if stream != current: return
		pos = end
		if pos >= buffer.size(): break
	if pos: buffer = buffer.slice(pos)

func _number(value:Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0 and floor(value) == value

func _queue_image(bytes:PackedByteArray,meta:Dictionary) -> void:
	_slot.lock()
	var post := _next_bytes.is_empty()
	if not post: _skip += 1
	_next_bytes = bytes
	_next_meta = meta
	_slot.unlock()
	if post: _signal.post()

func _decode() -> void:
	while true:
		_signal.wait()
		_slot.lock()
		if _done:
			_slot.unlock()
			break
		var bytes := _next_bytes
		var meta := _next_meta
		_next_bytes = PackedByteArray()
		_next_meta = {}
		_slot.unlock()
		var start_time := Time.get_ticks_usec()
		var img := Image.new()
		var err := img.load_jpg_from_buffer(bytes) if meta.format == "jpeg" else img.load_png_from_buffer(bytes)
		if err == OK and img.get_format() != Image.FORMAT_RGB8: img.convert(Image.FORMAT_RGB8)
		meta.decode_usec = Time.get_ticks_usec()-start_time
		_slot.lock()
		if err != OK or img.get_size() != _size:
			_bad = true
		else:
			if _picture: _skip += 1
			_picture = img
			_picture_meta = meta
		_slot.unlock()

func _upload() -> void:
	_slot.lock()
	var img := _picture
	var meta := _picture_meta
	var bad := _bad
	_picture = null
	_picture_meta = {}
	dropped = _skip
	_slot.unlock()
	if bad:
		_fail("The browser returned an unreadable frame.")
		return
	if not img: return
	var start_time := Time.get_ticks_usec()
	if pixels == null: pixels = ImageTexture.create_from_image(img)
	else: pixels.update(img)
	frame_meta = meta
	frame_meta.upload_usec = Time.get_ticks_usec()-start_time
	frame_meta.received_at_ms = Time.get_ticks_usec()/1000.0
	frame_meta.received_epoch_ms = Time.get_unix_time_from_system()*1000.0
	received += 1
	if received == 1: appeared.emit()

func stop() -> void:
	set_process(false)
	if stream:
		if stream.healthy() and pid > 0:
			send({"op":"stop"})
			OS.delay_msec(4)
		report = stream.stop()
		stream = null
	_slot.lock()
	_done = true
	_slot.unlock()
	_signal.post()
	if _decoder.is_started(): _decoder.wait_to_finish()
	_picture = null
	_picture_meta = {}
	_next_bytes = PackedByteArray()
	_next_meta = {}
	online = false
	pid = -1
	buffer.clear()
	pixels = null
	last = {}
	frame_meta = {}
	_bad = false
	_outbox.clear()
	_credit = 0
	_credit_at = 0

func _exit_tree() -> void:
	stop()

## Only the fictional program texture is eligible. The caller never supplies
## desktop images, voice, player captions or frames from a private take.
func return_picture(shot:Image,frame:int,depth:int) -> bool:
	if _outbox or _credit>ack or not online or not shot or shot.is_empty() or depth not in [1,2] or frame<=0: return false
	if shot.get_width()>448:
		shot.resize(448,maxi(1,roundi(448.*shot.get_height()/shot.get_width())),Image.INTERPOLATE_BILINEAR)
	if shot.get_format() != Image.FORMAT_RGB8: shot.convert(Image.FORMAT_RGB8)
	var bytes := shot.save_jpg_to_buffer(.72)
	if bytes.size()>163840 or bytes.size()<4: return false
	var jpeg := Marshalls.raw_to_base64(bytes)
	var parts := ceili(jpeg.length()/2800.)
	for i in parts:
		var chunk := {"op":"image","frame":frame,"depth":depth,"part":i,"parts":parts,"jpeg":jpeg.substr(i*2800,2800)}
		_outbox.append(chunk)
	_write_credit()
	return true

func _write_credit() -> void:
	if _credit>ack:
		if Time.get_ticks_msec()-_credit_at>1500:
			_outbox.clear()
			_credit=0
		return
	# One chunk per acknowledgement prevents pipe saturation. Navigation and
	# state messages retain priority, even during a high-detail return shot.
	if _outbox:
		if send(_outbox.front()):
			_outbox.pop_front()
			_credit=input_seq
			_credit_at=Time.get_ticks_msec()
