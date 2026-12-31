extends SceneTree

const ROUTER_SCRIPT := "res://floor/voice_router.gd"
var checks: Array = []
var failures: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var router_script: Script = load(ROUTER_SCRIPT)
	var router: RefCounted = router_script.new()
	_check(router.set_focus(0, "deck", false, 1000).ok, "focus_context_set")
	_check(router.bind_named_target("feed-a", 0, "screen-a").ok, "feed_a_binding_set")
	_check(router.bind_named_target("feed-b", 1, "screen-b").ok, "feed_b_binding_set")
	var direct: Dictionary = router.resolve_phrase("Open Deck", "typed", 1200)
	_check(_is_route(direct, "show", "deck", 0, "deck"), "typed_alias_routes_focused_station")
	var recognizer: Dictionary = router.resolve_intent("close", "feed-a", "recognizer", 1300)
	_check(_is_route(recognizer, "close", "feed-a", 0, "screen-a"), "focused_close_uses_bound_station")
	var wrong_feed: Dictionary = router.resolve_intent("close", "feed-b", "recognizer", 1305)
	_check(not wrong_feed.ok and wrong_feed.reason == "target-belongs-to-other-seat", "focused_close_rejects_other_seat_feed")
	var supported := [
		["meeting", ""], ["show", "deck"], ["show", "mail"], ["close", "feed-a"], ["close", "feed-b"],
		["switch", "board"], ["hand-over", "deck"], ["gesture", "wave"], ["gesture", "bow"],
		["apply", "amber"], ["discard", "draft"], ["restore", "blue"], ["cue", "next"],
		["transport", "pause"], ["transport", "resume"], ["transport", "stop"], ["show", "paper"],
		["write", "note"], ["show", "screen"], ["count", "beads"],
	]
	var all_intents_ok := true
	router.bind_named_target("deck", 0, "deck")
	router.set_mode("named")
	for i in supported.size():
		var row: Array = supported[i]
		var result: Dictionary = router.resolve_intent(row[0], row[1], "recognizer", 1400 + i * 10)
		if not result.ok:
			all_intents_ok = false
	_check(all_intents_ok, "all_twenty_supported_intent_pairs_route")
	_check(not router.resolve_phrase("show deck and pause", "typed", 1600).ok, "multi_command_text_rejected")
	_check(not router.resolve_intent("shell", "anything", "recognizer", 1610).ok, "unsafe_action_pair_rejected")
	_check(not router.resolve_phrase("a".repeat(121), "typed", 1620).ok, "oversized_text_rejected")

	router.set_mode("focused")
	router.set_focus(0, "deck", false, 1690)
	var category: Dictionary = router.switch_category("show", 1700)
	_check(category.status == "need-target" and category.targets.has("deck") and not category.targets.has("lion") and not category.targets.has("left-screen"), "focused_category_lists_only_valid_targets")
	_check(not router.resolve_intent("target", "lion", "recognizer", 1710).ok, "named_target_requires_named_mode")
	router.switch_category("close", 1800)
	var changed_category: Dictionary = router.resolve_phrase("feed a", "typed", 1810)
	_check(_is_route(changed_category, "close", "feed-a", 0, "screen-a"), "explicit_category_switch_disambiguates_target")

	_check(router.bind_named_target("lion", 1, "screen").ok, "animal_station_bound")
	_check(router.bind_named_target("left screen", 0, "screen").ok, "screen_station_bound")
	_check(router.bind_seat_station(0, "deck").ok, "first_seat_station_bound")
	_check(router.set_mode("named").ok, "named_mode_enabled")
	var named_category: Dictionary = router.switch_category("show", 1850)
	_check(named_category.targets.has("lion") and named_category.targets.has("left-screen"), "named_category_lists_bound_targets")
	router.switch_category("show", 1900)
	var named: Dictionary = router.resolve_phrase("target lion", "palette", 2000)
	_check(_is_route(named, "show", "lion", 1, "screen"), "named_animal_resolves_seat_and_station")
	router.switch_category("close", 2100)
	var named_screen: Dictionary = router.resolve_phrase("target left screen", "typed", 2200)
	_check(_is_route(named_screen, "close", "left-screen", 0, "screen"), "named_screen_resolves_station")

	_check(router.bind_seat_station(1, "screen").ok, "seat_station_bound")
	_check(router.set_mode("seat", 1).ok, "seat_mode_enabled")
	_check(not router.set_mode("seat", 2).ok, "invalid_seat_mode_rejected")
	_check(router.set_mode("seat", 1).ok, "seat_mode_restored")
	_check(router.set_focus(1, "screen", true, 3000).ok, "scored_focus_context_set")
	var scored: Dictionary = router.resolve_phrase("apply amber", "recognizer", 3200)
	_check(scored.status == "confirm" and scored.seat == 1 and scored.station == "screen", "scored_action_requires_confirmation")
	var confirmed: Dictionary = router.confirm(scored.ticket, true, 3500)
	_check(_is_route(confirmed, "apply", "amber", 1, "screen") and confirmed.confirmed, "timely_confirmation_dispatches")
	var denied_ticket: Dictionary = router.resolve_intent("discard", "draft", "palette", 3600)
	var denied: Dictionary = router.confirm(denied_ticket.ticket, false, 3700)
	_check(denied.ok and denied.status == "cancelled", "declined_confirmation_cancels")
	var expired_ticket: Dictionary = router.resolve_intent("restore", "blue", "recognizer", 3800)
	_check(not router.confirm(expired_ticket.ticket, true, 10000).ok, "delayed_confirmation_expires")
	router.set_focus(1, "screen", true, 10100)
	var replaced_ticket: Dictionary = router.resolve_intent("apply", "amber", "recognizer", 10100)
	router.resolve_phrase("unknown sentence", "typed", 10200)
	_check(not router.confirm(replaced_ticket.ticket, true, 10300).ok, "new_input_invalidates_old_confirmation")

	router.set_focus(1, "screen", true, 10400)
	var changed_focus_ticket: Dictionary = router.resolve_intent("apply", "amber", "recognizer", 10400)
	_check(changed_focus_ticket.status == "confirm", "second_scored_ticket_created")
	router.set_focus(0, "deck", true, 10500)
	_check(not router.confirm(changed_focus_ticket.ticket, true, 10600).ok, "confirmation_rejects_changed_focus")
	_check(not router.resolve_phrase("pause", "typed", 15000).ok, "stale_focus_rejected")

	router.set_focus(0, "deck", false, 16000)
	_check(router.set_mode("seat", 0).ok, "seat_mode_for_ownership_test")
	router.set_seat_scored(0, true)
	var seat_scored: Dictionary = router.resolve_intent("apply", "amber", "recognizer", 16100)
	_check(seat_scored.status == "confirm" and seat_scored.seat == 0, "seat_bound_scored_context_requires_confirmation")
	_check(router.confirm(seat_scored.ticket, true, 16200).ok, "seat_bound_confirmation_dispatches")
	router.set_seat_scored(0, false)
	router.switch_category("show", 16100)
	var wrong_owner: Dictionary = router.resolve_phrase("target lion", "typed", 16300)
	_check(not wrong_owner.ok and wrong_owner.reason == "target-belongs-to-other-seat", "seat_bound_mode_rejects_other_animal")
	router.switch_category("show", 16400)
	var unbound_animal: Dictionary = router.resolve_phrase("target tiger", "typed", 16500)
	_check(not unbound_animal.ok and unbound_animal.reason == "unbound-named-target", "seat_bound_mode_rejects_unbound_animal")

	var report := {"schema":"world-circuit-voice-router/1", "checks":checks, "failures":failures,
		"microphone_used":false, "audio_driver":"Dummy"}
	var output_dir := ProjectSettings.globalize_path("res://../../out/voice")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var output := FileAccess.open(output_dir.path_join("voice-router.json"), FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(report, "  ") + "\n")
		output.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)


func _is_route(result: Dictionary, action: String, target: String, seat: int, station: String) -> bool:
	return bool(result.get("ok", false)) and result.get("status") == "dispatch" and result.get("action") == action and result.get("target") == target and int(result.get("seat", -1)) == seat and result.get("station") == station


func _check(ok: bool, name: String) -> void:
	checks.append({"name": name, "ok": ok})
	if not ok:
		failures.append(name)
		push_error("voice router check failed: " + name)
