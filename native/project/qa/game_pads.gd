extends SceneTree

const SCRIPT_PATH := "res://floor/game_pads.gd"
var checks: Array = []
var failures: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: Script = load(SCRIPT_PATH)
	var pad: RefCounted = script.new()
	var events := _motion(JOY_AXIS_LEFT_X, -0.7)
	_check(_has(pad.route(events, "camera-tag", 0), KEY_A, true), "camera_tag_axis_maps_left")
	_check(pad.route(_motion(JOY_AXIS_LEFT_X, -0.8), "camera-tag", 0).is_empty(), "repeated_axis_value_has_no_duplicate_edge")
	_check(pad.route(_button(JOY_BUTTON_DPAD_LEFT, true), "camera-tag", 0).is_empty(), "axis_and_dpad_deduplicate_held_key")
	_check(pad.route(_motion(JOY_AXIS_LEFT_X, 0.0), "camera-tag", 0).is_empty(), "axis_release_keeps_dpad_key_held")
	_check(_has(pad.route(_button(JOY_BUTTON_DPAD_LEFT, false), "camera-tag", 0), KEY_A, false), "combined_direction_releases_after_both_sources")
	_check(pad.route(_motion(JOY_AXIS_LEFT_X, -0.45), "camera-tag", 0).is_empty(), "axis_threshold_is_strict")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "camera-tag", 0), KEY_SPACE, true), "primary_button_maps_to_space")
	_check(pad.route(_button(JOY_BUTTON_START, true), "camera-tag", 0).is_empty(), "start_reserved_for_pause")
	_check(pad.route(_button(JOY_BUTTON_BACK, true), "camera-tag", 0).is_empty(), "back_reserved_for_focus_exit")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "camera-tag", 1), KEY_K, true), "camera_tag_player_two_primary")
	_check(_has(pad.route(_button(JOY_BUTTON_B, true), "camera-tag", 1), KEY_F, true), "camera_tag_player_two_secondary")
	_check(_has(pad.route(_button(JOY_BUTTON_RIGHT_SHOULDER, true), "camera-tag", 0), KEY_F, true) == false, "player_one_camera_tag_has_no_right_shoulder_action")

	pad.clear()
	_check(_has(pad.route(_motion(JOY_AXIS_LEFT_Y, -0.9), "perspective-break", 0), KEY_W, true), "perspective_axis_maps_up")
	_check(pad.route(_button(JOY_BUTTON_A, true), "perspective-break", 0).is_empty(), "perspective_duplicate_up_key_is_deduplicated")
	_check(pad.route(_motion(JOY_AXIS_LEFT_Y, 0.0), "perspective-break", 0).is_empty(), "perspective_up_stays_held_by_primary")
	_check(_has(pad.route(_button(JOY_BUTTON_A, false), "perspective-break", 0), KEY_W, false), "perspective_duplicate_key_releases_once")
	_check(_has(pad.route(_button(JOY_BUTTON_B, true), "camera-tag", 1), KEY_F, true), "camera_tag_player_two_b_maps_f")
	_check(_has(pad.route(_button(JOY_BUTTON_RIGHT_SHOULDER, true), "world-anarchy", 0), KEY_2, true), "world_anarchy_shoulder_maps_digit_two")
	_check(_has(pad.route(_button(JOY_BUTTON_B, true), "portal-arcade", 0), KEY_X, true), "portal_arcade_b_button_maps_x")
	_check(_has(pad.route(_button(JOY_BUTTON_X, true), "game-mutation", 0), KEY_B, true), "game_mutation_x_button_maps_b")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "windowball", 1), KEY_LEFT, true), "windowball_player_two_primary_maps_left")
	_check(_has(pad.route(_button(JOY_BUTTON_X, true), "zoo-shift", 0), KEY_1, true), "zoo_shift_x_button_maps_digit_one")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "zoo-shift/answer", 1), KEY_SPACE, true), "zoo_signal_partner_primary_maps_space")
	_check(_has(pad.route(_button(JOY_BUTTON_DPAD_UP, true), "zoo-shift/raid", 1), KEY_U, true), "zoo_raid_partner_up_maps_u")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "zoo-shift/duel", 1), KEY_L, true), "zoo_duel_partner_primary_maps_l")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "director-cut", 0), KEY_1, true), "director_cut_primary_maps_digit_one")
	var no_director_player_one: Array = pad.route(_button(JOY_BUTTON_A, true), "director-partner", 0)
	_check(not _has_any_pressed(no_director_player_one), "director_partner_first_seat_is_unmapped")
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "director-partner", 1), KEY_1, true), "director_partner_second_seat_maps_digit_one")

	pad.clear()
	_check(_has(pad.route(_button(JOY_BUTTON_A, true), "camera-tag", 0), KEY_SPACE, true), "context_test_key_pressed")
	var changed: Array = pad.route(_button(JOY_BUTTON_A, true), "windowball", 0)
	_check(_has(changed, KEY_SPACE, false) and _has(changed, KEY_D, true), "mode_change_releases_previous_and_routes_new_key")
	pad.clear()
	_check(pad.route(_button(JOY_BUTTON_A, false), "windowball", 0).is_empty(), "clear_drops_internal_state")
	_check(pad.route(_button(JOY_BUTTON_A, true), "windowball", 2).is_empty(), "invalid_player_ignored")

	var report := {"schema":"world-circuit-game-pads/1", "checks":checks, "failures":failures,
		"microphone_used":false, "audio_driver":"Dummy"}
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)


func _button(button: int, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	return event


func _motion(axis: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _has(rows: Array, code: int, pressed: bool) -> bool:
	for row in rows:
		if int(row.get("code", -1)) == code and bool(row.get("pressed", false)) == pressed:
			return true
	return false


func _has_any_pressed(rows: Array) -> bool:
	for row in rows:
		if bool(row.get("pressed", false)):
			return true
	return false


func _check(ok: bool, name: String) -> void:
	checks.append({"name":name, "ok":ok})
	if not ok:
		failures.append(name)
		push_error("game pad check failed: " + name)
