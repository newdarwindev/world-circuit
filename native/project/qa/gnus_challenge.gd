extends SceneTree
## Synthetic-only acceptance. Never log a message ID, subject, sender or body.
const Mail = preload("res://floor/mail_panel.gd")
const Fleet = preload("res://floor/fleet_exercise.gd")
const Session = preload("res://floor/session.gd")
var passed:=0
var failures:=0

func verify(condition:bool)->void:
	if condition:passed+=1
	else:
		failures+=1
		print("GNUS_CHALLENGE failed condition ",passed+failures)

const FIXTURE_PATH := "res://../out/gnus/challenge-reviewed-fixture.json"
const THREAD_ID := "challenge-thread-1"
const MESSAGE_IDS := ["challenge-message-1", "challenge-message-2", "challenge-message-3"]
const PRIVATE_MARKER := "SYNTHETIC-BODY-MARKER-DO-NOT-EXPOSE"

func _initialize() -> void:
	call_deferred("_run")

func _wait_for(predicate:Callable, timeout_ms:int=30_000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	verify(predicate.call())

func _run() -> void:
	var fixture_path := ProjectSettings.globalize_path(FIXTURE_PATH).trim_suffix(".json")+"-%d.json"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(fixture_path.get_base_dir())
	var fixture := {
		"schema": "wc-reviewed-excerpts/1",
		"threads": [
			_single("evidence"),
			{
				"id": THREAD_ID,
				"subject": "Synthetic challenge thread",
				"messages": [
					{"id": MESSAGE_IDS[0], "from": "Eagle", "body": "Synthetic first message. " + PRIVATE_MARKER, "read": false},
					{"id": MESSAGE_IDS[1], "from": "Lion", "body": "Synthetic second message. " + PRIVATE_MARKER, "read": false},
					{"id": MESSAGE_IDS[2], "from": "Eagle", "body": "Synthetic third message. " + PRIVATE_MARKER, "read": false},
				]
			},
			_single("display"),
		]
	}
	var writer := FileAccess.open(fixture_path, FileAccess.WRITE)
	if writer==null:
		quit(2)
		return
	writer.store_string(JSON.stringify(fixture))
	writer.close()
	OS.set_environment("WC_GNUS_EXCERPTS", fixture_path)
	if OS.get_environment("WC_GNUS_EXCERPTS") != fixture_path:
		DirAccess.remove_absolute(fixture_path)
		quit(2)
		return

	await _standalone()
	if not failures:
		for slot in Fleet.EPISODES.size():
			await _episode(slot)
			await _close(mail)
			fleet.reset()
			private_mail = false
			if failures: break
	if not failures:
		# A late service response must not repopulate a closed tablet.
		var opening := Mail.new()
		root.add_child(opening)
		opening.start()
		verify(opening.pending)
		await _close(opening)
	verify(DirAccess.remove_absolute(fixture_path) == OK)
	print("GNUS_CHALLENGE ",passed," checks passed, ",failures," failed")
	quit(1 if failures else 0)

func _single(key:String) -> Dictionary:
	return {
		"id":"synthetic-" + key, "subject":"Synthetic exercise",
		"messages":[{
			"id":"sample-" + key, "from":"Eagle", "read":false,
			"body":"Synthetic page. ".repeat(120) + "x".repeat(200) + PRIVATE_MARKER,
		}],
	}

func _standalone() -> void:
	var panel := Mail.new()
	root.add_child(panel)
	panel.start()
	verify(panel.activate_challenge(THREAD_ID))
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "receive_device")
	var started: Dictionary = panel.challenge_progress()
	verify(started.get("message_count", 0) == MESSAGE_IDS.size())
	verify(not started.has("thread_id"))
	verify(not String(started.get("report", "")).contains(PRIVATE_MARKER))
	verify(panel._advance_challenge())
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "read_messages")
	verify(panel.challenge_progress().get("message_count", 0) == MESSAGE_IDS.size())

	for expected in range(1, MESSAGE_IDS.size() + 1):
		verify(panel._advance_challenge())
		await _wait_for(func() -> bool: return panel.challenge_progress().get("read_count", 0) == expected)
		var progress: Dictionary = panel.challenge_progress()
		verify(not String(progress.get("report", "")).contains(PRIVATE_MARKER))
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "local_reply")
	verify(panel._advance_challenge())
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "handoff")
	var receipt_state: Dictionary = panel.challenge_progress()
	verify(receipt_state.get("step_index", -1) == 4)
	verify(receipt_state.get("report", "").contains("Receipt verified"))
	verify(not String(receipt_state.get("report", "")).contains(PRIVATE_MARKER))
	# Exercise a rollback with a real earlier receipt still in this session.
	var previous:Dictionary = panel.desk.io.latest.duplicate(true)
	verify(panel.select("unread"))
	await _wait_for(func(): return not panel.pending)
	verify(panel.challenge_progress().messages_left == 1 and not panel.challenge_progress().receipt_verified)
	verify(panel.request_step())
	await _wait_for(func(): return not panel.pending)
	verify(panel.challenge_step == "local_reply" and panel._submitted_receipt(previous).is_empty())
	verify(panel.request_step())
	await _wait_for(func(): return not panel.pending)
	verify(panel.challenge_step == "handoff" and not panel._receipt_matches(previous))
	verify(panel._receipt_matches(panel.desk.io.latest))
	verify(panel._advance_challenge())
	var complete: Dictionary = panel.challenge_progress()
	verify(complete.get("complete", false))
	verify(complete.get("recognition", "") == "Local Gnus handoff complete")
	verify(not String(complete.get("report", "")).contains(PRIVATE_MARKER))

	await _close(panel)

func _close(panel:Mail) -> void:
	var session_path := String(panel.desk.io._session)
	panel.close()
	var deadline := Time.get_ticks_msec() + 30_000
	while DirAccess.dir_exists_absolute(session_path) and Time.get_ticks_msec() < deadline:
		await process_frame
	verify(not DirAccess.dir_exists_absolute(session_path))
	verify(panel.challenge_step.is_empty() and panel._receipt_id.is_empty() and panel._before_reply.is_empty())
	verify(panel.desk.article_text.is_empty() and panel.desk.selected_id.is_empty())
	verify(panel.desk.pack.is_empty() and not panel.open and not panel.pending)
	verify(not panel.challenge_progress().receipt_verified)
	panel.queue_free()
	await process_frame

## Minimal room interface for the real staged exercises. There are no
## workstations, private libraries, audio devices or persistence in this test.
var fleet := Fleet.new()
var s := Session.new()
var mail:Mail
var private_mail := false
var demo := false
var panel := ""
var coop := 1
var focus_seat := 0
var wrong_seat := false
var receipt_pending := false

func private_active() -> bool:
	return private_mail

func notice(_message:String) -> void:
	wrong_seat = true

func open_mail() -> bool:
	s.setup("stage")
	s.prop = "tablet"
	mail = Mail.new()
	mail.size = Vector2(1024, 576)
	root.add_child(mail)
	mail.challenge_progressed.connect(_observe)
	mail.start()
	private_mail = true
	return true

func _observe(state:Dictionary) -> void:
	var data := JSON.stringify(state)
	verify(not data.contains(PRIVATE_MARKER) and not data.contains("Synthetic") and not data.contains("challenge-"))
	verify(state.step_index >= 0 and state.step_index < state.step_count)
	verify(state.messages_left == state.message_count - state.read_count)
	if state.step == "receipt":
		receipt_pending = true
		verify(not state.receipt_verified and not state.handoff_ready and not state.complete)
		verify(mail._evidence_prompt(state)[0] == "Checking local receipt…")

func _tap_action() -> bool:
	return mail.touch(mail._guide_layout().action.get_center() / mail.size)

func _episode(slot:int) -> void:
	wrong_seat = false
	receipt_pending = false
	focus_seat = 0
	verify(fleet.start(self, slot))
	await _wait_for(func(): return not mail.pending and mail.verified)
	fleet.advance(self)
	var started := mail.challenge_progress()
	verify(started.episode_number == slot + 1 and started.episode_count == 3)
	verify(mail._evidence_prompt(started)[0].ends_with(String(s.cast[1]).capitalize()))
	verify(started.messages_left == [1, 3, 1][slot] and started.step == "receive_device")
	verify(not mail.request_step() and not fleet.step(self, 1) and wrong_seat)
	verify(_tap_action() and s.act == "hand-over" and not fleet.step(self, 0))
	s.complete_take()
	fleet.advance(self)
	await _wait_for(func(): return mail.challenge_step == "read_messages")
	verify(panel == "mail" and s.owner == 1 and s.handover_count == 1)
	verify(not mail.select("submit") and not mail.select("read") and not mail.select("receipts"))
	verify(not mail.observe_transfer(0) and not mail.challenge_progress().receipt_verified)
	var empty_article := {"thread_id":mail.challenge_thread_id, "id":mail.challenge_message_ids[0], "text":"  "}
	mail._challenge_observe({"action":"read", "selected":empty_article.id, "sections":[{"kind":"article", "item":empty_article}]})
	verify(mail.challenge_read_ids.is_empty() and mail._guide_layout().pages == 0)
	focus_seat = 1
	for i in started.message_count:
		verify(_tap_action() and not _tap_action())
		await _wait_for(func(): return not mail.pending)
		verify(mail.challenge_read_ids.size() == i + 1)
		verify(mail.desk.article_message_id == mail.challenge_message_ids[i])
		_check_reader(slot != 1)
	verify(mail.challenge_step == "local_reply" and mail.challenge_progress().messages_left == 0)
	verify(not fleet.step(self, 0) and _tap_action() and not _tap_action())
	await _wait_for(func(): return not mail.pending)
	var result := mail.challenge_progress()
	verify(receipt_pending and result.receipt_verified and result.handoff_ready and not result.complete)
	verify(result.step == "handoff" and panel.is_empty() and not mail.request_step())
	var prompt := mail._evidence_prompt(result)
	verify(prompt[0] == "Local receipt verified" and prompt[1] == Fleet.EPISODES[slot].target + ".")
	verify(mail._guide_layout().pages == 0 and not mail.select("next-page"))
	if not result.handoff_ready: return
	_check_receipt()
	verify(_tap_action() and s.act == "hand-over" and not fleet.done)
	s.complete_take()
	fleet.advance(self)
	verify(s.handover_count == 2 and s.owner == 0 and fleet.done and not _tap_action())
	var finished := mail.challenge_progress()
	verify(finished.complete and finished.receipt_verified and not finished.handoff_ready)
	verify(finished.recognition == "Local Gnus handoff complete")
	verify(mail._evidence_prompt(finished)[1].ends_with("No mail was sent."))

func _check_reader(long_article:bool) -> void:
	for extent in [Vector2(320, 480), Vector2(540, 960), Vector2(1024, 576)]:
		mail.size = extent
		var guide := mail._guide_layout()
		var screen := Rect2(Vector2.ZERO, extent)
		verify(screen.encloses(guide.card) and guide.card.encloses(guide.body))
		verify(screen.encloses(guide.previous) and screen.encloses(guide.next) and screen.encloses(guide.action))
		verify(not guide.previous.intersects(guide.next) and not guide.next.intersects(guide.action))
		verify(guide.page == 0 and guide.pages > 0 and guide.capacity * guide.line_height <= guide.body.size.y)
		var fits := true
		for i in guide.paragraph.get_line_count():
			fits = fits and guide.paragraph.get_line_size(i).x <= guide.body.size.x + 1
		verify(fits)
		if long_article:
			verify(guide.pages > 1)
			verify(mail.touch(guide.next.get_center() / extent) and mail.desk.article_page == 1)
			verify(mail.touch(guide.previous.get_center() / extent) and mail.desk.article_page == 0)
		verify(mail.select("previous-page") and mail.desk.article_page == 0)
		verify(not mail.pending)

func _check_receipt() -> void:
	var response:Dictionary = mail.desk.io.latest
	verify(response.action == "receipts" and response.offline and not response.sending and not response.network)
	verify(mail._receipt_matches(response))
	var copy:Dictionary = response.duplicate(true)
	for section in copy.sections:
		if section.kind != "receipts": continue
		verify(section.items.size() == 1)
		var item:Dictionary = section.items[0]
		var matched:String = item.id
		item.id = "receipt-old"
		verify(not mail._receipt_matches(copy))
		item.id = matched
		item.text = ""
		verify(not mail._receipt_matches(copy))
		item.text = PRIVATE_MARKER
		item.thread_id = "unrelated"
		verify(not mail._receipt_matches(copy))
