extends SceneTree

const ROUTER_SCRIPT := "res://floor/voice_router.gd"
const CUES_SCRIPT := "res://floor/cue_desk.gd"
var checks: Array = []
var failures: Array = []


class StubRoom extends RefCounted:
	var pending_confirm := ""
	var panel := "palette"
	var permissioned_voice := false
	var binding := {"mic": KEY_V}
	var focus_seat := 0
	var s := {"cast": ["lion", "eagle"]}
	var notices: Array = []
	func notice(message: String, _seconds: float = 2.8) -> void:
		notices.append(message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var router_script: Script = load(ROUTER_SCRIPT)
	var router: RefCounted = router_script.new()
	router.set_focus(0, "screen-a", false, 1000)
	router.set_seat_scored(0, false)
	router.set_seat_scored(1, true)
	router.bind_seat_station(0, "screen-a")
	router.bind_seat_station(1, "screen-b")
	router.bind_named_target("lion", 1, "screen-b")
	router.bind_named_target("eagle", 0, "screen-a")
	router.bind_named_target("left screen", 0, "screen-a")
	router.bind_named_target("right screen", 1, "screen-b")
	router.bind_named_target("feed a", 0, "screen-a")
	router.bind_named_target("feed b", 1, "screen-b")
	router.set_mode("named")
	var cues: RefCounted = load(CUES_SCRIPT).new()
	cues.router = router
	var room := StubRoom.new()

	var action_result: Dictionary = router.resolve_intent("gesture", "wave", "recognizer", 1100)
	_check(action_result.status == "need-station" and action_result.targets.has("lion"), "named_command_requests_station_after_action_target")
	_check(cues.call("_resolve", room, action_result, 1100), "cue_desk_opens_guided_station_choice")
	_check(cues.awaiting_station and room.panel == "voice-target" and cues.targets.has("right-screen"), "named_station_prompt_has_bound_choices")
	var menu_result: Array = cues.menu(room)
	_check(str(menu_result[0]).contains("gesture wave") and menu_result[1].has(["cue-pick-lion", "Lion"]), "guided_prompt_and_button_match_route")
	var named_result: Dictionary = router.resolve_intent("target", "lion", "recognizer", 1200)
	_check(named_result.status == "dispatch" and named_result.action == "gesture" and named_result.target == "wave" and named_result.seat == 1 and named_result.station == "screen-b", "spoken_named_target_completes_named_gesture")

	var scored: Dictionary = router.resolve_intent("apply", "amber", "palette", 1300)
	_check(scored.status == "need-station", "scored_named_action_requests_station")
	var scored_route: Dictionary = router.resolve_intent("target", "lion", "recognizer", 1400)
	_check(scored_route.status == "confirm" and scored_route.seat == 1, "named_scored_action_prompts_correct_seat")
	var final_dispatch: Dictionary = router.confirm(scored_route.ticket, true, 1500)
	_check(final_dispatch.status == "dispatch" and final_dispatch.confirmed and final_dispatch.seat == 1, "named_scored_confirmation_dispatches_bound_target")

	var stale: Dictionary = router.resolve_intent("discard", "draft", "recognizer", 1600)
	router.set_focus(1, "screen-b", true, 1700)
	_check(stale.status == "need-station" and not router.resolve_intent("target", "lion", "recognizer", 1800).ok, "focus_change_invalidates_named_station_stage")
	router.set_mode("named")
	var timed: Dictionary = router.resolve_intent("transport", "pause", "recognizer", 1900)
	_check(timed.status == "need-station" and not router.resolve_intent("target", "lion", "recognizer", 8000).ok, "station_stage_expires")

	_check(not router.resolve_intent("apply", "blue", "recognizer", 8100).ok, "invalid_scored_color_pair_rejected")
	_check(not router.resolve_phrase("apply amber then discard draft", "typed", 8200).ok, "mixed_destructive_phrase_rejected")
	_check(not router.resolve_phrase("wave for lion and pause", "typed", 8300).ok, "multi_action_named_phrase_rejected")

	var action_only: Dictionary = router.resolve_intent("gesture", "wave", "recognizer", 8400)
	var old_ticket := ""
	router.set_seat_scored(1, false)
	action_only = router.resolve_intent("gesture", "wave", "recognizer", 8400)
	if action_only.status == "need-station":
		var target_result: Dictionary = router.resolve_intent("target", "lion", "recognizer", 8500)
		if target_result.status == "confirm": old_ticket = target_result.ticket
	_check(old_ticket == "", "unscored_named_gesture_needs_no_confirmation")

	var cues2: RefCounted = load(CUES_SCRIPT).new()
	_check(cues2.call("_action", room, "show", "left-screen") == "shot-1", "left_screen_maps_to_left_camera")
	_check(cues2.call("_action", room, "show", "right-screen") == "shot-2", "right_screen_maps_to_right_camera")
	_check(cues2.call("_action", room, "show", "lion") == "shot-3", "named_animal_maps_to_closeup")

	var report := {"schema":"world-circuit-voice-targets/1", "checks":checks, "failures":failures,
		"microphone_used":false, "audio_driver":"Dummy"}
	var output_dir := ProjectSettings.globalize_path("res://../../out/voice").simplify_path()
	DirAccess.make_dir_recursive_absolute(output_dir)
	var output := FileAccess.open(output_dir.path_join("voice-targets.json"), FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(report, "  ") + "\n")
		output.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, name: String) -> void:
	checks.append({"name":name, "ok":ok})
	if not ok:
		failures.append(name)
		push_error("voice target check failed: " + name)
