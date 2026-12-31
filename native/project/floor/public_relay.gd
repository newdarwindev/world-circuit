extends RefCounted
## Bounded, file-based exchange of public fictional rehearsal choices.
## Received cues are replayed in a fresh Session shadow and never touch the room.

const Session := preload("res://floor/session.gd")
const SCHEMA := "wc-public-relay/1"
const VERSION := 1
const STEP := 1.0 / 60.0
const MAX_EVENTS := 256
const MAX_TICK := 216000
const MAX_FILE_BYTES := 65536
const SLOTS := ["inbox", "outbox"]
const MODES := ["director-cut", "zoo-shift"]
var slot_dir := "user://public-relay"

var last_packet_serial := 0
var last_digest := ""
var last_packet: Dictionary = {}
var receiver_mode := ""
var receiver_seed := -1
var last_error := ""
var last_shadow = null


func setup(test: bool = false) -> void:
	slot_dir = "user://public-relay"
	if test:
		slot_dir += "-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	reset_receiver()


func reset_receiver() -> void:
	last_packet_serial = 0
	last_digest = ""
	last_packet.clear()
	receiver_mode = ""
	receiver_seed = -1
	last_error = ""
	last_shadow = null


func packet_from_session(source, serial: int) -> Dictionary:
	if not is_instance_valid(source) or String(source.mode) not in MODES:
		return _reject("unsupported-scene")
	if serial < 1 or serial > 0xffffffff:
		return _reject("invalid-serial")
	var history: Variant = source.get("history")
	if not history is Array or history.is_empty():
		return _reject("missing-events")
	var events: Array[Dictionary] = []
	for row in history:
		if not row is Dictionary or row.get("ok", false) != true:
			continue
		var tick := roundi(float(row.get("ms", -1)) * 60.0 / 1000.0)
		if tick < 0 or tick > MAX_TICK:
			return _reject("invalid-tick")
		events.append({
			"seq": events.size() + 1,
			"tick": tick,
			"scene": String(row.get("scene", "")),
			"cue": String(row.get("id", "")),
			"after": String(row.get("after", "")),
		})
		if events.size() > MAX_EVENTS:
			return _reject("event-limit")
	var packet := {
		"schema": SCHEMA,
		"version": VERSION,
		"serial": serial,
		"mode": String(source.mode),
		"seed": int(source.seed_value),
		"end_tick": clampi(roundi(float(source.instant) * 60.0), 0, MAX_TICK),
		"count": events.size(),
		"events": events,
	}
	var replay := _play(packet)
	if not bool(replay.get("accepted", false)):
		return _reject("source-history-not-replayable:" + String(replay.get("reason", "invalid")))
	var shadow=replay.shadow
	for field in ["scene","act","owner","handover_count","score","errors","prop","live_a","live_b"]:
		if shadow.get(field)!=source.get(field):return _reject("source-evidence-needed")
	if shadow.shift.turn!=source.shift.turn or shadow.shift.step!=source.shift.step:return _reject("source-turn-mismatch")
	last_error = ""
	return packet


func validate_packet(packet: Dictionary) -> Dictionary:
	var required := ["schema", "version", "serial", "mode", "seed", "end_tick", "count", "events"]
	if packet.size() != required.size():
		return _reject("unexpected-fields")
	for key in required:
		if not packet.has(key):
			return _reject("missing-field:" + key)
	if packet.schema != SCHEMA or packet.version != VERSION:
		return _reject("unsupported-schema")
	if not _integer_number(packet.serial) or int(packet.serial) < 1 or int(packet.serial) > 0xffffffff:
		return _reject("invalid-serial")
	if typeof(packet.mode)!=TYPE_STRING or String(packet.mode) not in MODES:
		return _reject("unsupported-scene")
	if not _integer_number(packet.seed) or int(packet.seed) < 0 or int(packet.seed) > 0xffffffff:
		return _reject("invalid-seed")
	if not _integer_number(packet.end_tick) or int(packet.end_tick) < 0 or int(packet.end_tick) > MAX_TICK:
		return _reject("invalid-end-tick")
	if not _integer_number(packet.count) or int(packet.count) < 1 or int(packet.count) > MAX_EVENTS:
		return _reject("missing-events")
	if not packet.events is Array or packet.events.size() != int(packet.count):
		return _reject("missing-events")
	var previous_tick := -1
	for i in packet.events.size():
		var event: Variant = packet.events[i]
		if not event is Dictionary or event.size() != 5:
			return _reject("invalid-event-shape")
		for key in ["seq", "tick", "scene", "cue", "after"]:
			if not event.has(key):
				return _reject("missing-event-field:" + key)
		if not _integer_number(event.seq) or int(event.seq) != i + 1:
			return _reject("duplicate-event" if _integer_number(event.seq) and int(event.seq) <= i else "missing-event")
		if not _integer_number(event.tick) or int(event.tick) < 0 or int(event.tick) > MAX_TICK:
			return _reject("invalid-tick")
		if int(event.tick) < previous_tick:
			return _reject("late-event")
		previous_tick = int(event.tick)
		if typeof(event.scene)!=TYPE_STRING or typeof(event.after)!=TYPE_STRING or typeof(event.cue)!=TYPE_STRING:return _reject("invalid-event-type")
		if not _safe_id(String(event.scene)) or not _safe_id(String(event.after)) or not _safe_id(String(event.cue)):
			return _reject("invalid-event-value")
	if int(packet.end_tick) < previous_tick:
		return _reject("late-end-tick")
	return {"accepted": true, "packet": packet.duplicate(true)}


func replay_packet(packet: Dictionary) -> Dictionary:
	return _play(packet)


func receive(packet: Dictionary) -> Dictionary:
	var checked := validate_packet(packet)
	if not bool(checked.get("accepted", false)):
		return checked
	var serial := int(packet.serial)
	if serial == last_packet_serial:
		return _reject("duplicate-packet")
	if serial < last_packet_serial:
		return _reject("late-packet")
	if serial != last_packet_serial + 1:
		return _reject("missing-packet")
	if not receiver_mode.is_empty() and String(packet.mode) != receiver_mode:
		return _reject("wrong-scene")
	if not last_packet.is_empty():
		if int(packet.seed) != receiver_seed:
			return _reject("wrong-scene")
		if packet.events.size() < last_packet.events.size():
			return _reject("late-packet")
		for i in last_packet.events.size():
			if packet.events[i] != last_packet.events[i]:
				return _reject("late-packet")
		if packet.events.size()>last_packet.events.size() and int(packet.events[last_packet.events.size()].tick)<int(last_packet.end_tick):return _reject("late-event")
		if int(packet.end_tick) < int(last_packet.end_tick):
			return _reject("late-packet")
		if packet.events.size() == last_packet.events.size() and int(packet.end_tick) == int(last_packet.end_tick):
			return _reject("duplicate-packet")
	var digest := JSON.stringify(packet).sha256_text()
	if not last_digest.is_empty() and digest == last_digest:
		return _reject("duplicate-packet")
	var result := _play(packet)
	if not bool(result.get("accepted", false)):
		return result
	last_packet_serial = serial
	last_digest = digest
	last_packet = packet.duplicate(true)
	receiver_mode = String(packet.mode)
	receiver_seed = int(packet.seed)
	last_shadow = result.shadow
	last_error = ""
	return {"accepted": true, "serial": serial, "mode": receiver_mode,
		"event_count": int(packet.count), "state": _public_state(last_shadow), "shadow": last_shadow}


func write_slot(slot: String, packet: Dictionary) -> bool:
	if slot not in SLOTS:
		return _fail("invalid-slot")
	var checked := validate_packet(packet)
	if not bool(checked.get("accepted", false)):
		return false
	var dir := ProjectSettings.globalize_path(slot_dir)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return _fail("slot-unavailable")
	var final_path := dir.path_join(slot + ".json")
	var temp_path := final_path + ".part"
	var bytes := JSON.stringify(packet, "", true, true).to_utf8_buffer()
	if bytes.size() > MAX_FILE_BYTES:
		return _fail("file-limit")
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return _fail("slot-write-failed")
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(temp_path)
		return _fail("slot-write-failed")
	var backup_path := final_path + ".previous"
	if FileAccess.file_exists(final_path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		if DirAccess.rename_absolute(final_path, backup_path) != OK:
			DirAccess.remove_absolute(temp_path)
			return _fail("slot-backup-failed")
	if DirAccess.rename_absolute(temp_path, final_path) != OK:
		DirAccess.remove_absolute(temp_path)
		if FileAccess.file_exists(backup_path):
			DirAccess.rename_absolute(backup_path, final_path)
		return _fail("slot-commit-failed")
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	last_error = ""
	return true


func read_slot(slot: String) -> Dictionary:
	if slot not in SLOTS:
		return _reject("invalid-slot")
	var path := ProjectSettings.globalize_path(slot_dir.path_join(slot + ".json"))
	if not FileAccess.file_exists(path):
		return _reject("missing-file")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return _reject("file-limit")
	var raw := file.get_as_text()
	file.close()
	var decoder:=JSON.new()
	if decoder.parse(raw)!=OK:return _reject("invalid-json")
	var parsed: Variant = decoder.data
	if not parsed is Dictionary:
		return _reject("invalid-json")
	return validate_packet(parsed)


func _play(packet: Dictionary) -> Dictionary:
	var checked := validate_packet(packet)
	if not bool(checked.get("accepted", false)):
		return checked
	var shadow = Session.new()
	shadow.setup(String(packet.mode), int(packet.seed))
	var elapsed := 0
	for event in packet.events:
		var target_tick := int(event.tick)
		if target_tick < elapsed:
			return _reject("late-event")
		while elapsed < target_tick:
			shadow.advance(STEP)
			elapsed += 1
		if String(shadow.mode) != String(packet.mode) or String(shadow.scene) != String(event.scene):
			return _reject("wrong-scene")
		if not _choice_is_offered(shadow, String(event.cue)):
			return _reject("unsupported-event")
		if not shadow.handle(String(event.cue), "public-relay"):
			return _reject("event-rejected")
		if String(shadow.scene) != String(event.after):
			return _reject("wrong-scene")
	while elapsed < int(packet.end_tick):
		shadow.advance(STEP)
		elapsed += 1
	return {"accepted": true, "shadow": shadow, "state": _public_state(shadow)}


func _choice_is_offered(session, cue: String) -> bool:
	for choice in session.choices():
		if choice is Array and not choice.is_empty() and String(choice[0]) == cue:
			return true
	return false


func _public_state(session) -> Dictionary:
	return {"mode": String(session.mode), "scene": String(session.scene),
		"instant_frame": clampi(roundi(float(session.instant) * 60.0), 0, MAX_TICK),
		"rehearsal": true, "persistent_score_written": false}


func _safe_id(value: String) -> bool:
	return _safe_slug(value)


func _safe_slug(value: String) -> bool:
	if value.is_empty() or value.length() > 40:
		return false
	for index in value.length():
		var c := value.unicode_at(index)
		if not (c >= 48 and c <= 57 or c >= 97 and c <= 122 or c == 45):
			return false
	return true


func _integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		return is_finite(value) and floor(value) == value
	return false


func _reject(reason: String) -> Dictionary:
	last_error = reason
	return {"accepted": false, "reason": reason}


func _fail(reason: String) -> bool:
	last_error = reason
	return false
