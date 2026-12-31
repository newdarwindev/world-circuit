extends "res://qa/fleet_stage.gd"
## Rendered fixture only. Exercise the built-in relay, the original PB-01
## player and the bundled public take through the normal room controls.
const MARKS := [0, 115, 150, 285, 315, 440]
const EDITS := ["preview", "accept", "reject", "discard", "restore"]
const REVISIONS := ["R17", "R17", "R18", "R18", "R18", "R17"]
var views: Array[int] = []
var frames: Array[int] = []
var player_pid := -1
var signed_view := -1
var film_tick := -1

func _run() -> void:
	if not _options() or not rendered or out.is_empty():
		printerr("AIR_CHECK requires rendered --qa --out ABS")
		quit(2)
		return
	# A fallback to the ordinary mailbox must fail without opening any profile.
	var disabled := ProjectSettings.globalize_path(SAMPLE) + ".disabled"
	OS.set_environment("WC_GNUS_EXCERPTS", disabled)
	if FileAccess.file_exists(disabled) or OS.get_environment("WC_GNUS_EXCERPTS") != disabled or not _sample_intact():
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	room = Stage.instantiate()
	root.add_child(room)
	room.set_process_input(false)
	await process_frame
	slot = 1
	var ok := await _story()
	if room.private_active(): await _close_exercise()
	room.queue_free()
	await process_frame
	await process_frame
	_check(ok and completed == 1 and opened == 3 and receipts == 1 and handovers == 2, "relay to public take")
	print("AIR_CHECK ", JSON.stringify({
		"schema":"wc-air-check/1", "status":"PASS" if failure.is_empty() else "FAIL",
		"checks":checks, "failure":failure, "captures":captures, "opened":opened,
		"local_receipts":receipts, "handovers":handovers, "confirmed":MARKS.slice(0, views.size()),
		"views":views, "frame_sequences":frames, "signed_view":signed_view, "film_tick":film_tick,
	}))
	quit(0 if failure.is_empty() else 1)

func _public() -> bool:
	return room.verification and not room.demo and not room.private_active() and not room.synthetic_mail \
		and not room.fleet.active() and room.mail == null and room.mailbox == null and room.mail_face == null \
		and not room.gallery and not room.tape.active and not room.voice._enabled and not room.speech.enabled \
		and room.speech.output_muted and AudioServer.is_bus_mute(0)

func _settled_seat() -> bool:
	# The first seat tick sends stage_mode and lock_seek. Both must be
	# acknowledged before the preview captures its expected revision.
	return not room.seat._need_init and room.browser.ack >= room.browser.input_seq \
		and room.seat.request < 0 and room.seat._pending.is_empty() and room.seat.queue.is_empty() \
		and room.seat.awaiting.is_empty() and not room.s.blocked() and not room.s.paused

func _bay() -> bool:
	return _public() and room.air.on_set(room) and room.browser.pid == player_pid and room.panel.is_empty() \
		and room.browser.received > 0 and room.browser.pixels != null and room.route() == "stean" \
		and room.device_texture() == room.browser.pixels \
		and room.paper.get("fixture") == "PB-01" and room.paper.get("source") == "synthetic / offline"

func _wait_stage(label:String, ready:Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 30_000
	while _public() and failure.is_empty() and Time.get_ticks_msec() < deadline:
		if ready.call(): return _check(true, label)
		if room.browser.problem: break
		await process_frame
	return _check(false, label)

func _mark(index:int) -> bool:
	var seconds:int = MARKS[index]
	var before:int = room.browser.frame_meta.get("seq", -1)
	var prior:int = room.paper.get("view_revision", -1)
	if index > 0:
		if not _check(_bay() and _settled_seat() and room.command("seat-" + EDITS[index - 1]), "dispatch edit %d" % seconds): return false
		if not _check(room.seat.request == seconds and not room.seat._pending.is_empty(), "edit pending %d" % seconds): return false
	var ready := func():
		return _bay() and _settled_seat() and room.seat.last_confirmed == seconds \
			and (index == 0 or (room.paper.view_revision > prior and room.browser.frame_meta.get("seq", -1) > before))
	if not await _wait_stage("new PB-01 view %d" % seconds, ready): return false
	var matches:bool = room.seat.last_revision == REVISIONS[index] and room.paper.time_seconds == seconds \
		and room.seat.revision_ledger == MARKS.slice(0, index + 1) and room.paper.view_revision > 0 \
		and (index == 0 or room.paper.mode == "Paused")
	if not _check(matches, "ordered revision %d" % seconds): return false
	views.append(int(room.paper.view_revision))
	frames.append(int(room.browser.frame_meta.seq))
	return true

func _offered(command:String) -> bool:
	for choice in room.choices():
		if choice[0] == command: return true
	return false

func _story() -> bool:
	if not _check(room.verification and not room.private_active() and not room.air.active, "clean start"): return false
	if not await _exercise(): return false
	if not _check(_verified() and room.air.returned(room) and _offered("air-bay"), "verified relay return"): return false
	var session:String = room.mail.desk.io._session
	if not _check(not session.is_empty() and room.command("air-bay"), "continue to Paper Bay"): return false
	submitted = ""
	if not _check(_public() and room.air.active and room.panel.is_empty() and room.browser.pid > 0, "Gnus closed"): return false
	player_pid = room.browser.pid
	if not await _mark(0): return false
	if not _check(not DirAccess.dir_exists_absolute(session), "Gnus session removed"): return false
	# An out-of-order edit must not unlock a caption. Recover through the
	# visible restart action, without resubmitting the Gnus exercise.
	if not _check(room.command("seat-accept"), "skip preview in free workspace"): return false
	if not await _wait_stage("out of order applied", func(): return room.seat.last_confirmed==150 and _settled_seat()):return false
	if not _check(not room.command("air-1810") and _offered("air-recheck") and room.command("air-recheck"),"restart after skipped edit"):return false
	if not _check(room.browser.pid>0 and room.browser.pid!=player_pid and not room.mail,"fresh player, Gnus stays closed"):return false
	player_pid=room.browser.pid
	views.clear()
	frames.clear()
	if not await _mark(0):return false
	if not _check(not room.command("air-1810") and not room.air.complete and not room.command("air-replay"), "no early answer or replay"): return false
	for i in range(1, MARKS.size()):
		if not _check(_offered("seat-" + EDITS[i - 1]), "offered edit %d" % i): return false
		if not await _mark(i): return false
		if i == 2 and not await _picture("air-01-accepted-r18"): return false
	if not _check(room.seat.passed and room.air.restored(room) and not room.air.accepted(room), "R17 restored"): return false
	if not await _picture("air-02-restored-r17"): return false
	for choice in ["air-1840", "air-1740"]:
		if not _check(_offered(choice) and not room.command(choice) and not room.air.complete and room.air.revision < 0, "reject " + choice): return false
	if not _check(_offered("air-1810") and room.command("air-1810"), "new departure"): return false
	signed_view = room.air.revision
	if not _check(room.air.complete and room.air.accepted(room) and signed_view == views.back() and room.s.act == "show-screen", "signed current view"): return false
	if not await _wait_stage("show screen", func(): return room.s.act == "show-screen" and room.s.amount() >= 0.42): return false
	if not await _picture("air-03-signed-r17"): return false
	if not await _wait_stage("presentation finished", _settled_seat): return false
	# Test idempotence after the gesture, when input is no longer blocked.
	if not _check(not room.command("air-1810") and room.air.accepted(room) and not room.s.blocked(), "answer counted once"): return false
	if not _check(_offered("air-replay") and room.command("air-replay"), "play Signal Jam"): return false
	if not await _wait_stage("public projection", _projecting): return false
	film_tick = room.screens.screening.player.tick
	if not _check(not room.command("air-1810") and not room.command("air-replay") and not room.command("air-bay"), "no stale continuation"): return false
	if not await _picture("air-04-signal-jam", true): return false
	return _check(room.screens.screening.player.tick > film_tick, "public film advances")

func _projecting() -> bool:
	var screen = room.screens
	if not _public() or room.air.active or room.air.complete or room.air.revision != -1: return false
	if room.browser.online or room.browser.pid > 0 or room.browser.pixels != null or room.route() == "stean": return false
	if not screen.opened or screen.kind != "take" or screen.headline != "Signal Jam": return false
	var player = screen.screening.player
	return player != null and player.tick > 6 and player.sheet.end_tick == 639 and not player.held \
		and room.device_texture() == screen.screening.picture() and not room.s.replaying and not room.ledger.playback

func _picture(label:String, film:bool = false) -> bool:
	for i in 3:
		await RenderingServer.frame_post_draw
		if not _check(_projecting() if film else _bay(), "public image source"): return false
	if not film:
		if not _check(room.paper.view_revision == views.back() and room.browser.frame_meta.seq >= frames.back(), "visible live revision"): return false
		if signed_view >= 0 and not _check(room.air.accepted(room) and room.air.revision == signed_view and room.s.act == "show-screen", "signed gesture visible"): return false
	var image := root.get_texture().get_image()
	if not _check(_public() and _visible_frame(image), "visible game pixels"): return false
	var name := label + ".png"
	if not _check(image.save_png(out.path_join(name)) == OK, "write public frame"): return false
	captures.append(name)
	return true
