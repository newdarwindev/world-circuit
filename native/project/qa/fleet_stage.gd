extends SceneTree
## --qa, Dummy audio, optional --out ABS for rendered game pixels only.
## The public sample entry is the sole source. No service payloads in logs.
const Stage = preload("res://floor/room.tscn")
const Adapter = preload("res://partners/mail_io.gd")
const SAMPLE := "res://partners/gnus-rehearsal.json"
const THREADS := ["sample-evidence", "sample-relay", "sample-display"]
const ARTICLES := [
	["sample-evidence-1"],
	["sample-relay-1", "sample-relay-2", "sample-relay-3"],
	["sample-display-1"],
]
const TIMEOUT_MS := 55_000

var room
var slot := -1
var out := ""
var rendered := DisplayServer.get_name() != "headless"
var failure := ""
var checks := 0
var completed := 0
var opened := 0
var receipts := 0
var handovers := 0
var captures: Array[String] = []
var operations: Array[String] = []
var submitted := ""

func _initialize() -> void:
	call_deferred("_run")

func _options() -> bool:
	var args := OS.get_cmdline_user_args()
	if not args.has("--qa"): return false
	var i := 0
	while i < args.size():
		match args[i]:
			"--qa", "--low", "--lite": pass
			"--out":
				i += 1
				if i >= args.size() or not out.is_empty(): return false
				out = args[i]
				if not out.is_absolute_path() or "://" in out or out.begins_with("//"): return false
			_: return false
		i += 1
	return true

func _check(ok:bool, label:String) -> bool:
	checks += 1
	if not ok and failure.is_empty():
		failure = "exercise %d / %s" % [slot + 1, label]
	return ok and failure.is_empty()

func _run() -> void:
	if not _options():
		printerr("FLEET_STAGE requires --qa with optional --low and --out ABS")
		quit(2)
		return
	# Even an adapter regression must fail closed instead of using a profile.
	var disabled := ProjectSettings.globalize_path(SAMPLE) + ".disabled"
	OS.set_environment("WC_GNUS_EXCERPTS", disabled)
	if OS.get_environment("WC_GNUS_EXCERPTS") != disabled or FileAccess.file_exists(disabled):
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	room = Stage.instantiate()
	root.add_child(room)
	room.set_process_input(false)
	await process_frame
	if _check(room.verification and not room.demo and not room.synthetic_mail and _sample_intact(), "sample API"):
		for index in THREADS.size():
			slot = index
			var ok := await _exercise()
			await _close_exercise()
			if not ok or not failure.is_empty(): break
	room.queue_free()
	await process_frame
	await process_frame
	_check(completed == 3 and opened == 5 and receipts == 3 and handovers == 6, "three complete exercises")
	_check(captures.size() == (14 if rendered and not out.is_empty() else 0), "capture count")
	print("FLEET_STAGE ", JSON.stringify({
		"schema":"wc-fleet-stage/1", "status":"PASS" if failure.is_empty() else "FAIL",
		"rendered":rendered, "checks":checks, "completed":completed, "opened":opened,
		"local_receipts":receipts, "handovers":handovers, "captures":captures, "failure":failure,
	}))
	quit(0 if failure.is_empty() else 1)

func _sample_intact() -> bool:
	return Adapter.REHEARSAL == SAMPLE and FileAccess.get_sha256(SAMPLE) == Adapter.REHEARSAL_HASH

## Check both independent flags after sample-N and before advancing.
func _bound() -> bool:
	if not room.synthetic_mail or not room.private_mail or not room.private_active() or room.private_take: return false
	if not room.mail or not room.mail.on_stage or not room.mail.desk.io: return false
	var io = room.mail.desk.io
	if not io.synthetic or io._excerpts != ProjectSettings.globalize_path(SAMPLE).simplify_path(): return false
	if room.fleet.slot != slot or room.fleet.fault or room.gallery or room.browser.pid >= 0: return false
	if room.ledger.enabled or room.ledger.playback or room.permit_tape() or room.tape.active: return false
	if not room.ledger.history.is_empty() or not room.ledger.last_tape.is_empty(): return false
	return room.verification and not room.permissioned_voice and not room.voice._enabled \
		and not room.speech.enabled and room.speech.output_muted and AudioServer.is_bus_mute(0)

func _offline(d:Dictionary) -> bool:
	return d.get("schema") == "wc.gnus.service/1" and d.get("ready_for_use") == true \
		and d.get("offline") == true and d.get("network") == false and d.get("sending") == false \
		and String(d.get("runtime", "")).contains("Gnus -Q")

func _settled(action:String, verified:bool) -> void:
	if not _bound() or not verified or not _offline(room.mail.desk.io.latest):
		_check(false, "isolated Gnus operation")
		return
	operations.append(action)
	if action == "submit":
		# Observe the append before the panel starts its receipts query.
		var d:Dictionary = room.mail.desk.io.latest
		var rows:Array = d.get("threads", [])
		if rows.size() != THREADS.size() or d.get("selected") != THREADS[slot]: return
		var ids:Array = rows[slot].get("message_ids", [])
		if ids.size() == ARTICLES[slot].size() + 1 and ids.slice(0, -1) == ARTICLES[slot]:
			submitted = String(ids.back())

func _verified() -> bool:
	if not _bound() or not failure.is_empty() or not _sample_intact(): return false
	var m = room.mail
	if not m.verified or m.pending or m.desk.io._busy or not m.desk.io.ready_for_use: return false
	var d:Dictionary = m.desk.io.latest
	if not _offline(d) or m.challenge_thread_id != THREADS[slot] or m.challenge_message_ids != ARTICLES[slot]: return false
	var rows:Array = d.get("threads", [])
	if rows.size() != THREADS.size(): return false
	for index in THREADS.size():
		var expected:Array = ARTICLES[index].duplicate()
		if index == slot and not submitted.is_empty():
			if not submitted.begins_with("receipt-"): return false
			expected.append(submitted)
		if rows[index].get("id") != THREADS[index] or rows[index].get("message_ids") != expected: return false
	match d.get("action"):
		"begin": return m.challenge_step == "receive_device"
		"select": return d.get("selected") == THREADS[slot] and m.challenge_step == "read_messages"
		"read":
			if m.desk.article_message_id not in ARTICLES[slot] or m.desk.article_text.is_empty(): return false
			for section in d.get("sections", []):
				if section.get("kind") != "article": continue
				var item:Dictionary = section.get("item", {})
				return item.get("thread_id") == THREADS[slot] and item.get("id") == d.get("selected") \
					and item.get("id") == m.desk.article_message_id and item.get("text") == m.desk.article_text
		"receipts":
			if submitted.is_empty() or not m.challenge_progress().receipt_verified: return false
			var records := []
			for section in d.get("sections", []):
				if section.get("kind") == "receipts": records.append_array(section.get("items", []))
			return records.size() == 1 and records[0].get("thread_id") == THREADS[slot] \
				and records[0].get("id") == submitted and not String(records[0].get("text", "")).strip_edges().is_empty()
	return false

func _until(label:String, ready:Callable) -> bool:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while _bound() and failure.is_empty() and Time.get_ticks_msec() < deadline:
		if not room.mail.verified and not room.mail.desk.io._busy: break
		if ready.call(): return _check(_verified(), label)
		await process_frame
	return _check(false, label)

func _step(seat:int, expected:bool = true) -> bool:
	var safe := _verified() if expected else _bound()
	return _check(safe and room.command("dispatch-step", seat) == expected, "holder turn")

func _exercise() -> bool:
	operations.clear()
	submitted = ""
	if not _check(not room.private_active() and room.command("sample-library", 0) and room.panel == "sample-library", "sample menu"): return false
	if not _check(room.command("sample-%d" % slot, 0), "open sample"): return false
	if not _check(_bound(), "sample flags and source"): return false
	var m = room.mail
	m.settled.connect(_settled)
	if not await _until("Gnus ready", func(): return m.challenge_step == "receive_device"): return false
	if not _check(room.command("duet", 0) and room.coop == 1 and room.s.cast == room.fleet.EPISODES[slot].cast, "paired cast"): return false
	if not _check(room.s.owner == 0 and room.s.handover_count == 0 and room.s.prop == "tablet", "first holder"): return false
	if not _step(0) or not _step(0, false): return false
	if not await _until("pass in progress", func(): return room.s.act == "hand-over" and room.s.amount() >= 0.35): return false
	if not await _capture("pass"): return false
	if not await _until("tablet arrived", func(): return m.challenge_step == "read_messages"): return false
	if not _check(room.s.owner == 1 and room.s.handover_count == 1 and room.panel == "mail", "article panel"): return false
	if not _step(0, false): return false
	var expected := ["begin", "select"]
	for i in ARTICLES[slot].size():
		if not _step(1) or not _step(1, false): return false
		if not await _until("open ordered article", func(): return not m.pending and not room.s.blocked() and m.challenge_read_ids.size() == i + 1): return false
		if not _check(m.desk.article_message_id == ARTICLES[slot][i] and m.challenge_progress().messages_left == ARTICLES[slot].size() - i - 1, "ordered evidence"): return false
		if not _check(room.command("mail-next-page", 1) and room.command("mail-previous-page", 1) and m.desk.article_page == 0, "page turns"): return false
		if not await _capture("article-%d" % (i + 1)): return false
		expected.append("read")
		opened += 1
	if not _check(m.challenge_step == "local_reply" and not m.challenge_progress().receipt_verified, "no early receipt"): return false
	if not _step(1) or not _step(1, false): return false
	if not await _until("local receipt", func(): return m.challenge_step == "handoff"): return false
	expected.append_array(["submit", "receipts"])
	if not _check(operations == expected and not m.challenge_complete and room.s.owner == 1 and m.challenge_progress().handoff_ready, "one confirmed receipt"): return false
	receipts += 1
	if not await _capture("receipt", true): return false
	if not _step(1) or not _step(1, false): return false
	if not _check(room.s.act == "hand-over" and not m.challenge_complete, "return in progress"): return false
	if not await _until("return complete", func(): return room.fleet.done): return false
	if not _check(m.challenge_complete and room.s.owner == 0 and room.s.handover_count == 2 and not m.challenge_recognition.is_empty(), "return recognized"): return false
	handovers += room.s.handover_count
	if not _step(0, false) or not await _capture("returned"): return false
	if not _check(room.command("solo", 0), "release seat"): return false
	completed += 1
	return true

func _capture(tag:String, tablet:bool = false) -> bool:
	if not rendered or out.is_empty(): return true
	if not _check(_verified(), "before render"): return false
	if tag.begins_with("article") and room.message_time > 0:
		if not await _until("transient notice cleared", func(): return room.message_time <= 0): return false
	for frame in 2:
		await RenderingServer.frame_post_draw
		if not _check(_verified(), "render source"): return false
	if not _check(room.panel == ("mail" if tag.begins_with("article") else ""), "visible exercise"): return false
	if tag.begins_with("article") and not _check(room.hud.article.has_area(), "reader visible"): return false
	if tag == "pass" and not _check(room.s.act == "hand-over", "pass visible"): return false
	var surface:Viewport = room.mailbox if tablet else root
	var image := surface.get_texture().get_image()
	if not _check(_visible_frame(image) and _verified(), "sample pixels"): return false
	if not _check(DirAccess.make_dir_recursive_absolute(out) == OK, "output directory"): return false
	var name := "fleet-%d-%s.png" % [slot + 1, tag]
	if not _check(image.save_png(out.path_join(name)) == OK, "sample PNG"): return false
	captures.append(name)
	return true

func _visible_frame(image:Image) -> bool:
	if image == null or image.is_empty() or image.is_compressed(): return false
	var darkest := 1.0
	var brightest := 0.0
	for y in range(0, image.get_height(), maxi(1, image.get_height() / 24)):
		for x in range(0, image.get_width(), maxi(1, image.get_width() / 40)):
			var light := image.get_pixel(x, y).get_luminance()
			darkest = minf(darkest, light)
			brightest = maxf(brightest, light)
	return brightest - darkest > 0.08

func _close_exercise() -> void:
	var session := ""
	if room.synthetic_mail and room.mail and room.mail.desk.io and room.mail.desk.io.synthetic:
		session = room.mail.desk.io._session
	if room.private_active(): room.command("home", 0)
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while not session.is_empty() and DirAccess.dir_exists_absolute(session) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(session.is_empty() or not DirAccess.dir_exists_absolute(session), "session cleaned")
	_check(not room.private_active() and not room.synthetic_mail and not room.fleet.active() and room.mail == null, "desk closed")
	await process_frame
