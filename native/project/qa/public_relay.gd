extends SceneTree
## Headless checks for the bounded public rehearsal packet and shadow replay.

const Relay := preload("res://floor/public_relay.gd")
const Session := preload("res://floor/session.gd")
var failures: Array[String] = []
var checks: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, ok: bool) -> void:
	checks.append(label)
	if not ok: failures.append(label)

func _run() -> void:
	var source = Session.new()
	source.setup("director-cut", 88421)
	var host_score := int(source.score)
	check("first_public_choice_accepted", source.handle("agree", "local-rehearsal"))
	for _i in 66: source.advance(1.0 / 60.0)
	check("second_public_choice_accepted", source.scene == "amber" and source.handle("request", "local-rehearsal"))
	for _i in 84: source.advance(1.0 / 60.0)
	var relay := Relay.new()
	relay.setup(true)
	var packet: Dictionary = relay.packet_from_session(source, 1)
	check("packet_is_bounded_public_schema", packet.get("schema", "") == "wc-public-relay/1" and packet.get("count", 0) == 2)
	check("no_source_text_path_action_or_score_fields", packet.keys().all(func(key): return String(key) in ["schema", "version", "serial", "mode", "seed", "end_tick", "count", "events"]) and not str(packet).contains("local-rehearsal") and not str(packet).contains("score"))
	var first_event: Dictionary = packet.events[0] if not packet.is_empty() else {}
	check("event_contains_only_typed_replay_cue", first_event.keys().all(func(key): return String(key) in ["seq", "tick", "scene", "cue", "after"]) and first_event.get("cue", "") == "agree")

	var initial_score := int(source.score)
	var received := relay.receive(packet)
	check("normal_session_shadow_replays_same_scene_and_clock", received.get("accepted", false) and received.get("state", {}).get("scene", "") == source.scene and int(received.get("state", {}).get("instant_frame", -1)) == int(packet.end_tick))
	check("receive_does_not_modify_room_session_score", int(source.score) == initial_score and host_score == 0)
	check("duplicate_packet_rejected", relay.receive(packet).get("reason", "") == "duplicate-packet")

	var serial3: Dictionary = relay.packet_from_session(source, 3)
	check("missing_packet_serial_rejected", relay.receive(serial3).get("reason", "") == "missing-packet")
	var wrong_scene: Dictionary = relay.packet_from_session(source, 2)
	wrong_scene["mode"] = "zoo-shift"
	check("wrong_scene_packet_rejected", relay.receive(wrong_scene).get("reason", "") == "wrong-scene")
	check("third_public_choice_accepted", source.scene == "close-turn" and source.handle("switch-board", "local-rehearsal"))
	var serial2: Dictionary = relay.packet_from_session(source, 2)
	check("next_serial_requires_append_only_event_history", serial2.events.size() == packet.events.size() + 1 and relay.receive(serial2).get("accepted", false))
	check("late_packet_rejected", relay.receive(packet).get("reason", "") == "late-packet")
	var rewritten: Dictionary = relay.packet_from_session(source, 3)
	rewritten.events[0].cue = "ask"
	check("rewritten_history_rejected", relay.receive(rewritten).get("reason", "") == "late-packet")

	var gap := packet.duplicate(true)
	gap.events[1].seq = 3
	check("missing_event_rejected", relay.validate_packet(gap).get("reason", "") == "missing-event")
	var duplicate_event := packet.duplicate(true)
	duplicate_event.events[1].seq = 1
	check("duplicate_event_rejected", relay.validate_packet(duplicate_event).get("reason", "") == "duplicate-event")
	var late_event := packet.duplicate(true)
	late_event.events[0].tick = 90
	late_event.events[1].tick = 20
	late_event.end_tick = 100
	check("late_event_rejected", relay.validate_packet(late_event).get("reason", "") == "late-event")
	var scene_event := packet.duplicate(true)
	scene_event.events[0].scene = "zoo-shift"
	check("wrong_scene_event_rejected", relay.replay_packet(scene_event).get("reason", "") == "wrong-scene")
	var injected := packet.duplicate(true)
	injected["file_path"] = "/tmp/private.json"
	check("external_path_field_rejected", relay.validate_packet(injected).get("reason", "") == "unexpected-fields")

	var wrote := relay.write_slot("outbox", packet)
	var readback := relay.read_slot("outbox") if wrote else {"accepted": false, "reason": relay.last_error}
	check("fixed_slot_write_and_read", wrote and readback.get("accepted", false))
	var rewrote := relay.write_slot("outbox", serial2)
	var newest := relay.read_slot("outbox") if rewrote else {"accepted": false}
	check("slot_replace_is_complete_and_bounded", rewrote and newest.get("accepted", false) and int(newest.get("packet", {}).get("serial", -1)) == 2)
	check("invalid_slot_rejected", not relay.write_slot("../../outside", packet))
	var slot_path := ProjectSettings.globalize_path(relay.slot_dir)
	DirAccess.remove_absolute(slot_path.path_join("outbox.json"))
	DirAccess.remove_absolute(slot_path.path_join("outbox.json.previous"))
	DirAccess.remove_absolute(slot_path)
	print(JSON.stringify({"schema":"wc-public-relay-qa/1","status":"PASS" if failures.is_empty() else "FAIL",
		"headless":DisplayServer.get_name()=="headless","checks":checks,"failures":failures,
		"packet_fields":packet.keys(),"event_fields":first_event.keys(),"source_score":source.score,
		"slot_error":relay.last_error,"slot_readback":readback.get("reason", "accepted"),
		"persistent_score_written":false,"mail_touched":false}))
	quit(0 if failures.is_empty() else 1)
