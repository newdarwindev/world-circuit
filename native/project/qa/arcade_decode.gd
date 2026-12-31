extends SceneTree
## Muted headless coverage of the default decoder and real offline arcade.
## All children use the trial save directory, including the reconnect case.
const Surface = preload("res://app/game_surface.gd")
const Worker = preload("res://app/picture_queue.gd")
var game := Surface.new()
var errors := []
var checks := 0
var first_frames := 0
var decode_us: Array[int] = []
var publish_us: Array[int] = []

func _initialize() -> void:
	run.call_deferred()

func expect(label: String, ok: bool) -> void:
	checks += 1
	if not ok: errors.append(label)

func record(kind: int, data: PackedByteArray) -> PackedByteArray:
	var header := PackedByteArray([0, 0, 0, 0, kind])
	header.encode_u32(0, data.size() + 1)
	return header + data

func test_framing() -> void:
	var queue := Worker.new()
	expect("framing worker started", queue.start(Surface.LIMIT, Surface.RESOLUTION))
	var chart := Image.create(1200, 720, false, Image.FORMAT_RGB8)
	chart.fill(Color.RED)
	var jpg := record(74, chart.save_jpg_to_buffer())
	var expected := PackedByteArray()
	var stream := PackedByteArray()
	for i in 48:
		var status := record(83, JSON.stringify({"frame":i, "offline":true}).to_utf8_buffer())
		var board := record(86, JSON.stringify({"tick":i, "readout":"1 · 2"}).to_utf8_buffer())
		expected.append_array(status + board)
		stream.append_array(status + jpg + board)
	var actual := PackedByteArray()
	var at := 0
	while at < stream.size():
		for width in [1, 2, 5, 61, 4093, 65536]:
			if at >= stream.size(): break
			actual.append_array(queue.split(stream.slice(at, at + width)))
			at += width
	expect("ordered byte-exact status and board records across burst", actual == expected)
	var prefix := record(83, '{"offline":true}'.to_utf8_buffer())
	var invalid := PackedByteArray([1, 0, 0, 0, 74])
	expect("valid prefix returned once", queue.split(prefix + invalid) == prefix)
	expect("no replay or new status after terminal error", queue.split(prefix).is_empty())
	var failure := queue.take()
	expect("terminal error wins over pending JPEG", failure.has("error") and not failure.has("image"))
	queue.stop()

func on_first(texture: Texture2D) -> void:
	first_frames += 1
	expect("first frame matches arcade resolution", texture.get_size() == Vector2(Surface.RESOLUTION))

func await_game(mode: String, cycle: int) -> bool:
	var deadline := Time.get_ticks_msec() + 16000
	var received := 0
	var valid := true
	var ready := false
	while game.problem.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
		if game.received != received:
			var receipt := game.receipt
			valid = valid and receipt.get("worker", false) and receipt.get("bytes", 0) > 0 \
				and receipt.get("decode_us", -1) >= 0 and receipt.get("publish_us", -1) >= 0 \
				and receipt.get("arrival_to_texture_us", -1) >= receipt.get("decode_us", 0) + receipt.get("publish_us", 0)
			if valid:
				decode_us.append(receipt.decode_us)
				publish_us.append(receipt.publish_us)
			received = game.received
		var shot := game.scene_frame()
		if received >= 12 and game.last.get("mode") == mode and shot.get("mode") == mode \
				and shot.get("version", 0) == 1:
			# Camera Tag and Director’s Cut have setup pages without a board.
			if mode == "windowball" and shot.get("board", {}).get("v", 0) != 1: continue
			ready = true
			break
	expect(mode + " live image, status and scene " + game.problem, ready and game.last.get("offline", false))
	expect(mode + " one fresh texture", first_frames == cycle)
	expect(mode + " threaded receipt for each publication", valid and received > 0)
	print("ARCADE_CYCLE ", mode, " frames=", received, " dropped=", game.dropped)
	return ready

func test_reconnect() -> void:
	game.connect_game("windowball", true)
	if not await await_game("windowball", 1): return
	var old_reader := game.stream
	var old_decoder := game.pictures
	if not old_reader or not old_decoder:
		errors.append("default workers missing")
		return
	# Let the bridge finish normally between two polls, with local input held.
	game.set_process(false)
	game.key(KEY_A, true)
	expect("held key before child exit", game.down.has("KeyA"))
	expect("held pointer before child exit", game.pointer("down", Vector2(0.03, 0.8)) and game.dragging)
	expect("child close accepted", game.send({"op":"close"}))
	var started := Time.get_ticks_msec()
	var deadline := started + 8000
	var retry := false
	while OS.is_process_running(game.pid) and Time.get_ticks_msec() < deadline:
		game.stream.take()
		# The local bridge occasionally acknowledges close but lingers. Keep
		# the reconnect fixture independent of the surface's kill timeout.
		if not retry and Time.get_ticks_msec() - started > 2600:
			retry = true
			print("ARCADE_CHILD_EXIT retrying close")
			game.send({"op":"close"})
		await process_frame
	if OS.is_process_running(game.pid):
		errors.append("child failed to exit between polls")
		print("ARCADE_EXIT_TIMEOUT healthy=", game.stream.healthy(), " writes=", game.writes, " refused=", game.refused)
		return
	print("ARCADE_CHILD_EXIT ms=", Time.get_ticks_msec() - started)
	game.connect_game("camera-tag", true)
	expect("reconnect joined old pipe reader", not old_reader.worker.is_started())
	expect("reconnect joined old decoder", not old_decoder._thread.is_started())
	# Ensure even a regressed build doesn't leak workers through test teardown.
	if old_reader != game.stream and old_reader.worker.is_started(): old_reader.stop()
	if old_decoder != game.pictures and old_decoder._thread.is_started(): old_decoder.stop()
	expect("reconnect cleared input and image", game.down.is_empty() and not game.dragging
		and game.target.x < 0 and game.previous_target.x < 0 and game.pixels == null)
	expect("reconnect cleared state", game.scene_frame().is_empty() and game.last.is_empty())
	await await_game("camera-tag", 2)

func test_close() -> void:
	var reader := game.stream
	var decoder := game.pictures
	var started := Time.get_ticks_msec()
	game.close()
	print("ARCADE_CLOSE ms=", Time.get_ticks_msec() - started)
	game.close()
	expect("child handles and both workers released", game.stream == null and game.pictures == null
		and game.pid < 0 and game.output == null and game.errors == null
		and reader != null and not reader.worker.is_started() and decoder != null and not decoder._thread.is_started())
	expect("no queued writes lost on close", game.transport_report.get("unsent", -1) == 0
		and not game.transport_report.get("write_error", true))
	expect("no stale data after close", game.pixels == null and game.last.is_empty()
		and game.scene_frame().is_empty() and game.pending.is_empty())

func run() -> void:
	if DisplayServer.get_name() != "headless" or "--qa" not in OS.get_cmdline_user_args():
		game.free()
		quit(2)
		return
	test_framing()
	root.add_child(game)
	game.first_frame.connect(on_first)
	await test_reconnect()
	test_close()
	var prior := first_frames
	game.connect_game("director-cut", true)
	await await_game("director-cut", prior + 1)
	test_close()
	if not decode_us.is_empty():
		decode_us.sort()
		publish_us.sort()
		var index := ceili(0.95 * decode_us.size()) - 1
		print("ARCADE_HEADLESS frames=", decode_us.size(), " p95_decode_us=", decode_us[index],
			" p95_publish_us=", publish_us[index])
	print("ARCADE_DECODE_QA ", checks, " checks / ", errors.size(), " failures ", errors)
	quit(0 if errors.is_empty() else 1)
