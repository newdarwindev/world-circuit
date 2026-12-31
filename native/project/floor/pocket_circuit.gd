extends Node3D
## Meeting Studio adapter for the verified local arcade and its native 3D view.

signal original_pause(value: bool)

const Catalog := preload("res://app/catalog.gd")
const GameSurface := preload("res://app/game_surface.gd")
const ArenaView := preload("res://arena/view.gd")

var game: Node
var tabletop: SubViewport
var mode := ""
var trouble := ""
var active := false
var wanted_board := false
var held := false
var arrived := false
var at_hub := false
var _awaiting_hold := false
var _sent_at := 0
var testing := false
var _configured := false
var _cue_touch := false
var _last_pointer := Vector2(-1.0, -1.0)


func setup(low: bool, qa_testing: bool) -> void:
	if _configured:
		stop()
		if game and is_instance_valid(game):
			remove_child(game)
			game.free()
		if tabletop and is_instance_valid(tabletop):
			remove_child(tabletop)
			tabletop.free()
	_configured = true
	testing = qa_testing
	# Sample the child, publish the matching 3D overlay, then draw the room.
	# Reversing those steps lags the visible instruction by one game sample.
	process_priority=-1
	game = GameSurface.new()
	game.process_priority=-2
	game.name = "PocketCircuitGameSurface"
	add_child(game)
	game.failed.connect(_on_game_failed)
	game.status_changed.connect(_observed)
	tabletop = ArenaView.new()
	tabletop.name = "PocketCircuit3DBoard"
	add_child(tabletop)
	tabletop.setup(low)
	tabletop.title.in_room=true
	tabletop.render_target_update_mode = SubViewport.UPDATE_DISABLED
	active = false
	mode = ""
	trouble = ""
	wanted_board = false
	held = false


func start(next_mode: String) -> bool:
	if not _configured or next_mode not in Catalog.MODES:
		trouble = "Choose a supported arcade mode."
		return false
	if active and mode == next_mode and game.pid > 0:
		return true
	if active:
		stop()
	mode = next_mode
	trouble = ""
	held = false
	wanted_board = false
	arrived = false
	at_hub = false
	_awaiting_hold = false
	active = true
	tabletop.off()
	game.connect_game(mode, testing)
	if not game.problem.is_empty():
		_on_game_failed(game.problem)
		return false
	return true


func stop() -> void:
	release_inputs()
	active = false
	arrived = false
	at_hub = false
	_awaiting_hold = false
	held = false
	wanted_board = false
	if tabletop and is_instance_valid(tabletop):
		tabletop.off()
	if game and is_instance_valid(game):
		game.close()
	mode = ""


func picture() -> Texture2D:
	if not active or trouble != "":
		return null
	if wanted_board and tabletop and is_instance_valid(tabletop) and tabletop.active:
		return tabletop.get_texture()
	return game.pixels if game else null


func ready_for_input() -> bool:
	if not active or not arrived or at_hub or held or _awaiting_hold or not trouble.is_empty() or not game or not is_instance_valid(game):
		return false
	return game.pid > 0 and bool(game.last.get("ready", false)) \
		and String(game.last.get("mode", "")) == mode \
		and not bool(game.last.get("paused", false)) \
		and game.last.get("round", {}).get("status", "") != "complete"


func set_hold(value: bool) -> void:
	if not active or not game or not is_instance_valid(game) or held == value or complete():
		return
	if value:
		release_inputs()
	held = value
	if arrived and not at_hub:
		_request_hold()


func _request_hold() -> void:
	_awaiting_hold = true
	_sent_at = Time.get_ticks_msec()
	if not game.send({"op": "pause", "value": held}):
		_on_game_failed("The arcade did not accept the pause state.")


func _observed(state: Dictionary) -> void:
	if not active or not state.get("ready", false):
		return
	# The child first opens its lobby. Only a return from our selected
	# title is a request to leave, and teardown stays outside the pipe pump.
	if state.get("mode", "") != mode:
		if arrived and state.get("mode", "") == "hub":
			at_hub = true
		return
	var first := not arrived
	arrived = true
	var paused := bool(state.get("paused", false))
	if first and held and not paused:
		_request_hold()
		return
	if _awaiting_hold:
		if paused == held:
			_awaiting_hold = false
		elif Time.get_ticks_msec() - _sent_at > 1600:
			_request_hold()
		return
	if paused != held and not complete():
		held = paused
		if held:release_inputs()
		original_pause.emit(paused)


func pause_menu(uv: Vector2) -> bool:
	if not active or not held or _awaiting_hold or not game.last.get("paused", false):
		return false
	return game.send({"op":"pause-menu","x":uv.x,"y":uv.y})


func pointer(op: String, uv: Vector2) -> bool:
	if not ready_for_input() or op not in ["move", "down", "up", "click"] or not uv.is_finite():
		return false
	if _cue_touch and op in ["up","move"]:
		if op=="up":_cue_touch=false
		return true
	var target := uv.clamp(Vector2.ZERO, Vector2.ONE)
	if wanted_board and tabletop and tabletop.active:
		var code:int=tabletop.title.quick_key(target)
		if code and op in ["down","click"]:
			var tapped:bool=game.press_cue(code)
			_cue_touch=tapped and op=="down"
			return tapped
		var picked: Vector2 = tabletop.pick(target)
		if picked.x < 0.0:
			if op == "up" and _last_pointer.x >= 0.0:
				var released: bool = game.pointer("up", _last_pointer)
				_last_pointer = Vector2(-1.0, -1.0)
				return released
			return false
		target = picked
	var sent: bool = game.pointer(op, target)
	if sent and op == "down":
		_last_pointer = target
	elif op == "up":
		_last_pointer = Vector2(-1.0, -1.0)
	return sent


func key(code: int, pressed: bool) -> bool:
	if not ready_for_input():
		return false
	var symbol: String = game.key_name(code)
	if symbol.is_empty():
		return false
	if bool(game.down.has(symbol)) == pressed:
		return true
	var prior_writes: int = game.writes
	game.key(code, pressed)
	return game.writes > prior_writes and bool(game.down.has(symbol)) == pressed


func release_inputs() -> void:
	_cue_touch=false
	if game and is_instance_valid(game):
		game.release_inputs()
	_last_pointer = Vector2(-1.0, -1.0)


func scroll(amount: int) -> bool:
	if not ready_for_input() or abs(amount) > 1200:
		return false
	return game.send({"op": "wheel", "dy": amount})


func change_angle() -> void:
	if wanted_board and tabletop and is_instance_valid(tabletop):
		tabletop.change_angle()


func request_board(value: bool) -> void:
	if wanted_board == value:
		return
	if not value:
		release_inputs()
	wanted_board = value
	if not value and tabletop and is_instance_valid(tabletop):
		tabletop.off()


func complete() -> bool:
	return active and game.last.get("round",{}).get("status","")=="complete" and game.last.get("round",{}).get("mode","")==mode


func outcome() -> String:
	if not complete():return ""
	var result:Dictionary=game.last.round
	var scores=result.get("score",[])
	var label:=str(result.get("outcome","Finished")).capitalize()
	if scores is Array and scores.size()==2:
		return "%s   ·   %d : %d" % [label,scores[0],scores[1]]
	return label


func status() -> String:
	if complete():return outcome()
	if not trouble.is_empty():
		return "Problem: " + trouble
	if not active:
		return "Stopped"
	if held or bool(game.last.get("paused", false)):
		return "Paused"
	if not ready_for_input():
		return "Starting " + Catalog.label_for(mode)
	if wanted_board and tabletop.active:
		return Catalog.label_for(mode) + " · 3D board"
	return Catalog.label_for(mode)


func _process(delta: float) -> void:
	if not active:
		return
	if not game.problem.is_empty():
		_on_game_failed(game.problem)
		return
	if bool(game.last.get("paused", false)) or game.last.get("round", {}).get("status", "") == "complete":
		release_inputs()
	if wanted_board and game.pixels != null and not complete() and not game.last.get("paused",false):
		var shot: Dictionary = game.scene_frame()
		if not shot.is_empty() and shot.get("board",{}).get("phase","") in ["ready","watch","play","paused"]:
			# Intermissions, votes and setup remain the original actionable UI.
			tabletop.source(game.pixels,game.received)
			tabletop.update(shot, true, delta, true)
		elif tabletop.active:
			tabletop.off()
	elif tabletop.active:
		tabletop.off()


func _on_game_failed(message: String) -> void:
	if not trouble.is_empty():
		return
	trouble = message
	release_inputs()
	active = false
	arrived = false
	at_hub = false
	_awaiting_hold = false
	held = false
	wanted_board = false
	if tabletop and is_instance_valid(tabletop):
		tabletop.off()
	if game and is_instance_valid(game) and game.pid > 0:
		game.close()
