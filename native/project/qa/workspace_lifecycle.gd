extends SceneTree
## Synthetic WCS1 failures only. No child process or live workstation.
const MOCK_PID := 0x7fffffff

class MockWorkspace extends "res://floor/workspace.gd":
	var running := true

	func _child_running() -> bool:
		return running

class MockPipe extends "res://app/transport.gd":
	var commands: Array = []
	var stops := 0

	func send(bytes: PackedByteArray) -> bool:
		commands.append(JSON.parse_string(bytes.get_string_from_utf8()))
		return true

	func stop() -> Dictionary:
		stops += 1
		return super.stop()

var errors: Array[String] = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or "--qa" not in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok: errors.append(message)

func _seed(receiver: MockWorkspace, pipe: MockPipe) -> void:
	receiver.stream = pipe
	receiver.pid = MOCK_PID
	receiver.online = true
	receiver.pixels = ImageTexture.create_from_image(Image.create(8,8,false,Image.FORMAT_RGB8))
	receiver.last = {"test":1}
	receiver.frame_meta = {"seq":1}
	receiver._outbox.append({"op":"image"})
	receiver._credit = 7
	receiver._credit_at = 50
	receiver.set_process(true)
	_check(receiver._decoder.start(receiver._decode) == OK, "decoder startup")

func _case(reason: String) -> void:
	var receiver := MockWorkspace.new()
	root.add_child(receiver)
	var pipe := MockPipe.new()
	_seed(receiver,pipe)
	var signals := []
	receiver.failed.connect(func(message: String) -> void:
		signals.append(message)
		_check(not receiver.online and not receiver.is_processing(), "still online")
		_check(receiver.stream == null and receiver.pid == -1 and pipe.stops == 1, "pipe still attached")
		_check(not receiver._decoder.is_started(), "decoder still running")
		_check(not receiver.pixels and not receiver.last and not receiver.frame_meta, "old frame retained")
		_check(not receiver._outbox and not receiver._credit and not receiver._credit_at, "old image retained")
		_check(not receiver.buffer, "old input retained")
	)
	match reason:
		"header":
			pipe.incoming.resize(12)
			receiver.pump()
		"decoder":
			receiver._slot.lock()
			receiver._bad = true
			receiver._slot.unlock()
			receiver.pump()
		"transport":
			pipe.broken = true
			receiver._process(0.0)
		"disconnected":
			receiver.running = false
			receiver._process(0.0)
		"timeout":
			receiver.startup = Time.get_ticks_msec() - 20001
			receiver._process(0.0)
			_check(receiver.problem.begins_with("No browser frame"), "timeout diagnostic")
	receiver.stop()
	_check(signals.size() == 1 and signals[0] == receiver.problem and receiver.problem != "", reason + " diagnostic")
	_check(pipe.stops == 1, reason + " duplicate shutdown")
	if pipe.broken or not receiver.running:
		_check(pipe.commands.is_empty(), "write on broken pipe")
	else:
		_check(pipe.commands.size() == 1 and pipe.commands[0].op == "stop", reason + " missing stop")
	receiver.free()

func _retry() -> void:
	var receiver := MockWorkspace.new()
	root.add_child(receiver)
	var first := MockPipe.new()
	var next := MockPipe.new()
	_seed(receiver,first)
	first.incoming.resize(12)
	receiver.failed.connect(func(_message: String) -> void:
		receiver.problem = ""
		receiver.stream = next
		receiver.running = false # An old _process() must not poll the new pipe.
		receiver.pid = MOCK_PID
		receiver._outbox.append({"op":"image"})
	)
	receiver._process(0.0)
	_check(first.stops == 1 and next.stops == 0 and receiver.stream == next, "retry was closed")
	_check(next.commands.is_empty() and receiver._outbox.size() == 1, "old pump wrote into retry")
	receiver.free()

func _event_switch() -> void:
	var receiver := MockWorkspace.new()
	root.add_child(receiver)
	var first := MockPipe.new()
	var next := MockPipe.new()
	_seed(receiver,first)
	var meta := JSON.stringify({"tag":"event","event":"switch","seq":1}).to_utf8_buffer()
	first.incoming.resize(12)
	first.incoming.encode_u32(0,receiver.MAGIC)
	first.incoming.encode_u32(4,meta.size())
	first.incoming.append_array(meta)
	var marker := PackedByteArray([87,67,83,49])
	receiver.event.connect(func(_name: String, _details: Dictionary) -> void:
		receiver.stop()
		receiver.stream = next
		receiver.pid = MOCK_PID
		receiver.buffer = marker.duplicate()
	)
	receiver.pump()
	_check(first.stops == 1 and receiver.stream == next and receiver.buffer == marker, "old feed consumed retry bytes")
	receiver.free()

func _run() -> void:
	for reason in ["header","decoder","transport","disconnected","timeout"]: _case(reason)
	_retry()
	_event_switch()
	for message in errors: push_error(message)
	if not errors: print("Workspace synthetic lifecycle checks passed")
	quit(0 if not errors else 1)
