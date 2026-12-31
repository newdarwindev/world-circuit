extends RefCounted
## Per-player edge adapter for the public WCPads game mappings.
## Device and session controls (Start and Back) belong to the room host.

const THRESHOLD := 0.45
const FOCUS_EXIT_BUTTON := JOY_BUTTON_BACK
const PAUSE_BUTTON := JOY_BUTTON_START
const MAP := {
	"camera-tag": [[KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE], [KEY_J, KEY_L, 0, 0, KEY_K, KEY_F]],
	"perspective-break": [[KEY_A, KEY_D, KEY_W, KEY_S, KEY_W, KEY_S], [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_UP, KEY_DOWN]],
	"windowball": [[KEY_Q, KEY_E, KEY_W, KEY_S, KEY_D], [KEY_COMMA, KEY_PERIOD, KEY_UP, KEY_DOWN, KEY_LEFT]],
	"world-anarchy": [[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SPACE, KEY_X, KEY_E, KEY_1, KEY_2]],
	"portal-arcade": [[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SPACE, KEY_X, KEY_Z, KEY_U]],
	"game-mutation": [[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SPACE, KEY_A, KEY_B]],
	"director-cut": [[KEY_5, KEY_6, 0, 0, KEY_1, KEY_2, KEY_3, KEY_4]],
	"director-partner": [[], [KEY_5, KEY_6, 0, 0, KEY_1, KEY_2, KEY_3, KEY_4]],
	"zoo-shift": [[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SPACE, KEY_SHIFT, KEY_1, KEY_2, KEY_3]],
	"zoo-raid": [[KEY_A, KEY_S, KEY_Q, KEY_W, KEY_F], [KEY_J, KEY_K, KEY_U, KEY_I, KEY_L]],
	"zoo-signal": [[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SPACE], [0, 0, 0, 0, KEY_SPACE]],
	"zoo-duel": [[KEY_3, KEY_4, KEY_1, KEY_2, KEY_SPACE, KEY_SHIFT], [KEY_A, KEY_S, KEY_Q, KEY_W, KEY_L, KEY_O]],
}
const MODE_ALIASES := {
	"zoo-shift/raid":"zoo-raid", "zoo-shift/answer":"zoo-signal",
	"zoo-shift/signal":"zoo-signal", "zoo-shift/duel":"zoo-duel",
	"director-cut/partner":"director-partner",
}

var _mode := ""
var _player := -1
var _buttons: Dictionary = {}
var _axis_x := 0.0
var _axis_y := 0.0
var _held: Dictionary = {}


func route(event: InputEvent, mode: String, player: int) -> Array:
	var out: Array = []
	var resolved_mode: String = str(MODE_ALIASES.get(mode, mode))
	if resolved_mode != _mode or player != _player:
		out.append_array(_release_all())
		_mode = resolved_mode
		_player = player
		_buttons.clear()
		_axis_x = 0.0
		_axis_y = 0.0
	if player < 0 or player > 1 or not MAP.has(resolved_mode):
		return out
	if event is InputEventJoypadButton:
		# Start pauses and Back leaves game focus in the room host.
		if event.button_index not in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_B,
			JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER]:
			return out
		_buttons[event.button_index] = event.pressed
	elif event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_X:
			_axis_x = event.axis_value
		elif event.axis == JOY_AXIS_LEFT_Y:
			_axis_y = event.axis_value
		else:
			return out
	else:
		return out
	var next := _mapped_pressed(resolved_mode, player)
	var releases: Array[int] = []
	var presses: Array[int] = []
	for code in _held:
		if not next.has(code): releases.append(int(code))
	for code in next:
		if not _held.has(code): presses.append(int(code))
	releases.sort()
	presses.sort()
	for code in releases: out.append({"code":code, "pressed":false})
	for code in presses: out.append({"code":code, "pressed":true})
	_held = next
	return out


func clear() -> void:
	_mode = ""
	_player = -1
	_buttons.clear()
	_axis_x = 0.0
	_axis_y = 0.0
	_held.clear()


func _mapped_pressed(mode: String, player: int) -> Dictionary:
	var players: Array = MAP[mode]
	if player >= players.size(): return {}
	var keys: Array = players[player]
	var active := [
		_pressed(JOY_BUTTON_DPAD_LEFT) or _axis_x < -THRESHOLD,
		_pressed(JOY_BUTTON_DPAD_RIGHT) or _axis_x > THRESHOLD,
		_pressed(JOY_BUTTON_DPAD_UP) or _axis_y < -THRESHOLD,
		_pressed(JOY_BUTTON_DPAD_DOWN) or _axis_y > THRESHOLD,
		_pressed(JOY_BUTTON_A), _pressed(JOY_BUTTON_B), _pressed(JOY_BUTTON_X),
		_pressed(JOY_BUTTON_Y), _pressed(JOY_BUTTON_RIGHT_SHOULDER),
	]
	var next: Dictionary = {}
	for index in mini(keys.size(), active.size()):
		var code: int = keys[index]
		if code != 0 and active[index]: next[code] = true
	return next


func _pressed(button: int) -> bool:
	return bool(_buttons.get(button, false))


func _release_all() -> Array:
	var out: Array = []
	var codes: Array[int] = []
	for code in _held: codes.append(int(code))
	codes.sort()
	for code in codes: out.append({"code":code, "pressed":false})
	_held.clear()
	return out
