extends Node
## The only process boundary in the game. No arbitrary address or script input.
## One local release surface, with strictly framed, bounded records.
const Catalog = preload("res://app/catalog.gd")
const RESOLUTION := Vector2i(1200,720)
const LIMIT := 1500000
const PRODUCT := "7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e"
const STAGE_PRODUCT := "fd204ac691c561b689e0fd34dd46347370a2d9ea329042db414b3de8c3116d98"
signal first_frame(texture: Texture2D)
signal failed(message: String)
signal status_changed(value: Dictionary)
var pixels: ImageTexture
var last: Dictionary = {}
var pid := -1
var pending := PackedByteArray()
var output: FileAccess
var errors: FileAccess
const Transport=preload("res://app/transport.gd")
const Pictures=preload("res://app/picture_queue.gd")
var stream: Transport
var pictures: Pictures
var receipt := {}
var transport_report: Dictionary={}
var problem := ""
var received := 0
var shot := {}
var samples := 0
var sensed_at := 0
var sample_updates := 0
var started_at := 0
var last_frame_at := 0
var waiting := ""
var down := {}
var dragging := false
var target := Vector2(-1,-1)
var previous_target := Vector2(-1,-1)
var last_move_at := 0
var dropped := 0
var writes := 0
var refused := 0

func _ready() -> void:
	set_process(false)

func connect_game(mode: String, testing := false) -> void:
	if mode not in Catalog.MODES and mode != "hub": return
	# A child can exit between a paused viewport and the next game selection.
	# Join both workers before replacing their handles or loading a new image.
	var live_child:=pid>0 and OS.is_process_running(pid)
	if not live_child and (pid > 0 or output or stream or pictures):
		close()
	waiting = mode
	shot.clear()
	sensed_at = 0
	if live_child:
		if last.get("ready",false): _select()
		return
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var bridge := project.get_base_dir().path_join("bridge")
	var exe := OS.get_environment("WC_NODE")
	if exe.is_empty(): exe = "node"
	if FileAccess.get_sha256(bridge.path_join("World-Circuit.html")) != PRODUCT:
		_fault("The game file does not match the verified release.")
		return
	if FileAccess.get_sha256(bridge.path_join("Studio.html")) != STAGE_PRODUCT:
		_fault("The native display extension does not match this release.")
		return
	var save := OS.get_user_data_dir()
	if testing: save = save.path_join("checks/trial-%d" % OS.get_process_id())
	var old := OS.get_environment("WC_SAVE_DIR")
	OS.set_environment("WC_SAVE_DIR",save)
	var old_scene := OS.get_environment("WC_NATIVE_SCENE")
	OS.set_environment("WC_NATIVE_SCENE","1")
	var child := OS.execute_with_pipe(exe,[bridge.path_join("bridge.cjs"),"--studio"],false)
	if old_scene.is_empty(): OS.unset_environment("WC_NATIVE_SCENE")
	else: OS.set_environment("WC_NATIVE_SCENE",old_scene)
	if old.is_empty(): OS.unset_environment("WC_SAVE_DIR")
	else: OS.set_environment("WC_SAVE_DIR",old)
	if child.is_empty() or not child.has("stdio"):
		_fault("Open Studio with its launcher to enable the arcade.")
		return
	pid = child.pid
	output = child.stdio
	errors = child.stderr
	if not "--sync-bridge" in OS.get_cmdline_user_args():
		if not "--sync-images" in OS.get_cmdline_user_args():
			pictures=Pictures.new()
			if not pictures.start(LIMIT,RESOLUTION):pictures=null
		stream=Transport.new()
		if not stream.start(output,errors,pictures):
			stream=null
			if pictures:pictures.stop()
			pictures=null
	pending.clear()
	last.clear()
	problem = ""
	started_at = Time.get_ticks_msec()
	last_frame_at = 0
	received = 0
	dropped = 0
	receipt.clear()
	set_process(true)

func _select() -> void:
	if waiting == "": return
	if waiting == "hub": send({"op":"hub"})
	else: send({"op":"open","mode":waiting})
	waiting = ""

func _fault(reason: String) -> void:
	if not problem.is_empty(): return
	problem = reason
	failed.emit(reason)
	set_process(false)

func send(item: Dictionary) -> bool:
	if not output or pid <= 0: return false
	var bytes := (JSON.stringify(item)+"\n").to_utf8_buffer()
	if bytes.size() > 512: return false
	var ok:=stream.send(bytes) if stream else output.store_buffer(bytes)
	if ok: writes += 1
	else: refused += 1
	return ok

func _process(_delta: float) -> void:
	pump()
	if pid <= 0: return
	var now := Time.get_ticks_msec()
	if now - last_move_at >= 34 and target.x >= 0 and target != previous_target:
		if pointer("move",target):
			previous_target = target
			last_move_at = now
	if now - (last_frame_at if last_frame_at else started_at) > 16500:
		_fault("No new frames from the arcade. Reopen it to retry.")
	elif not OS.is_process_running(pid):
		_fault("Arcade closed. Check the local Node and Chrome launchers.")

func pump() -> void:
	if not output: return
	if stream:
		if not stream.healthy():
			_fault("Arcade input closed. Reopen it to retry.")
			return
		pending.append_array(stream.take())
	else:
		if errors: errors.get_buffer(8192)
		for i in 24:
			var chunk:=output.get_buffer(65536)
			if chunk.is_empty(): break
			pending.append_array(chunk)
	if pending.size()>LIMIT*2:
		_fault("Frame queue exceeded its bound.")
		return
	var cursor := 0
	var image_start := -1
	var image_end := -1
	while pending.size() - cursor >= 5:
		var length := pending.decode_u32(cursor)
		if length < 2 or length > LIMIT:
			_fault("Invalid frame size.")
			return
		var end := cursor+4+length
		if end > pending.size(): break
		match pending[cursor+4]:
			74:
				if image_start >= 0: dropped += 1
				image_start = cursor+5
				image_end = end
			86:
				var value: Variant = JSON.parse_string(pending.slice(cursor+5,end).get_string_from_utf8())
				if value is Dictionary and value.get("version",0)==1 and value.get("mode","") in Catalog.MODES and waiting.is_empty():
					if int(value.tick)!=int(shot.get("tick",-1)): sample_updates+=1
					shot = value
					sensed_at = Time.get_ticks_msec()
					samples+=1
			83:
				var data: Variant = JSON.parse_string(pending.slice(cursor+5,end).get_string_from_utf8())
				if data is Dictionary and data.get("offline",false):
					last = data
					if last.get("mode", "hub") != shot.get("mode", ""): shot.clear()
					if last.get("ready",false) and waiting: _select()
					status_changed.emit(last)
			_:
				_fault("Unrecognized frame tag.")
				return
		cursor = end
	if image_start >= 0:
		var jpg := pending.slice(image_start,image_end)
		if cursor > 0: pending = pending.slice(cursor)
		_decode(jpg)
	elif cursor > 0: pending = pending.slice(cursor)
	if pictures:
		var ready:=pictures.take()
		if ready.has("error"):
			_fault(ready.error)
		elif ready.has("image"):
			dropped+=int(ready.skipped)
			_publish(ready.image,ready.bytes,ready.arrival_us,ready.decode_us)

func scene_frame() -> Dictionary:
	if not shot.is_empty() and shot.mode==last.get("mode","") and Time.get_ticks_msec()-sensed_at<700:
		return shot
	return {}

func _decode(jpg: PackedByteArray) -> void:
	var started:=Time.get_ticks_usec()
	var img := Image.new()
	if img.load_jpg_from_buffer(jpg) != OK or img.get_size() != RESOLUTION:
		_fault("Unsupported arcade picture.")
		return
	_publish(img,jpg.size(),started,Time.get_ticks_usec()-started)

func _publish(img:Image, size_in:int, arrival:int, decode:int) -> void:
	var start_upload:=Time.get_ticks_usec()
	last_frame_at = Time.get_ticks_msec()
	received += 1
	if pixels == null:
		pixels = ImageTexture.create_from_image(img)
		first_frame.emit(pixels)
	else:
		pixels.update(img)
	var finish:=Time.get_ticks_usec()
	receipt={"decode_us":decode,"publish_us":finish-start_upload,"bytes":size_in,
		"arrival_to_texture_us":finish-arrival,"worker":pictures!=null}

func pointer(op: String, p: Vector2) -> bool:
	if op not in ["down","up","move","click"]: return false
	if op in ["down","up"]: dragging = op == "down"
	var uv := p.clamp(Vector2.ZERO,Vector2.ONE)
	if op != "move":
		target = uv
		previous_target = uv
	return send({"op":op,"x":uv.x,"y":uv.y})

func key_name(code: int) -> String:
	if code >= KEY_A and code <= KEY_Z: return "Key"+String.chr(code)
	if code >= KEY_0 and code <= KEY_9: return "Digit"+String.chr(code)
	return {KEY_LEFT:"ArrowLeft",KEY_RIGHT:"ArrowRight",KEY_UP:"ArrowUp",KEY_DOWN:"ArrowDown",
		KEY_ENTER:"Enter",KEY_KP_ENTER:"Enter",KEY_ESCAPE:"Escape",KEY_SHIFT:"ShiftLeft",
		KEY_CTRL:"ControlLeft",KEY_SPACE:"Space",KEY_TAB:"Tab",KEY_BACKSPACE:"Backspace",
		KEY_COMMA:"Comma",KEY_PERIOD:"Period"}.get(code,"")

func key(code: int, pressed: bool) -> void:
	var symbol := key_name(code)
	if symbol.is_empty(): return
	if pressed == down.has(symbol): return
	if send({"op":"key","key":symbol,"down":pressed}):
		if pressed: down[symbol] = true
		else: down.erase(symbol)

# Preserve already-held keyboard inputs and never generate a repeated edge.
func press_cue(code:int) -> bool:
	if code<KEY_1 or code>KEY_6 or down.has(key_name(code)):return false
	var before:=writes
	key(code,true)
	key(code,false)
	return writes==before+2 and not down.has(key_name(code))

func release_inputs() -> void:
	for symbol in down.keys(): send({"op":"key","key":symbol,"down":false})
	down.clear()
	if dragging: pointer("up",previous_target)
	target = Vector2(-1,-1)

func close() -> void:
	set_process(false)
	if pid > 0 and OS.is_process_running(pid):
		release_inputs()
		send({"op":"close"})
		var until := Time.get_ticks_msec()+2600
		while OS.is_process_running(pid) and Time.get_ticks_msec() < until:
			if stream: stream.take()
			else:
				for i in 8:
					if output.get_buffer(65536).is_empty(): break
				if errors: errors.get_buffer(8192)
			OS.delay_msec(14)
		if OS.is_process_running(pid): OS.kill(pid)
	if stream:
		transport_report=stream.stop()
		stream=null
	if pictures:
		pictures.stop()
		pictures=null
	if output: output.close()
	if errors: errors.close()
	errors = null
	output = null
	down.clear()
	dragging = false
	target = Vector2(-1,-1)
	previous_target = Vector2(-1,-1)
	waiting = ""
	pixels = null
	pid = -1
	pending.clear()
	last.clear()
	shot.clear()

func _exit_tree() -> void:
	close()
