extends "res://floor/ink.gd"
const Native = preload("res://partners/dispatch.gd")
const Fleet = preload("res://floor/fleet_exercise.gd")
var desk := Native.new()
var open := false
var tall := false
var pending := false
var verified := false
var marked := 0
signal settled(op:String,ok:bool)
signal challenge_progressed(state:Dictionary)
signal challenge_tapped()
var on_stage:=false
var _before_reply: Array = []
var _receipt_id := ""
var _episode := -1

const CHALLENGE_STEPS := ["receive_device", "read_messages", "local_reply", "receipt", "handoff", "complete"]
const STEP_LABELS := ["Pass", "Open", "Confirm", "Receipt", "Return"]
var challenge_active := false
var challenge_requested := false
var challenge_requested_id := ""
var challenge_thread_id := ""
var challenge_message_ids: Array[String] = []
var challenge_read_ids: Dictionary = {}
var challenge_step := ""
var challenge_complete := false
var challenge_recognition := ""
var challenge_report := ""
var challenge_button_rect := Rect2()

func start(rehearsal := false) -> void:
	if not open:
		open = true
		desk.setup(self,rehearsal)
		if desk.io:
			desk.io.updated.connect(_changed)
			_changed() # begin() already emitted its busy state during setup.
	queue_redraw()

func _changed() -> void:
	if not open: return
	var d:Dictionary = desk.io.latest
	verified = desk.io.ready_for_use and d.get("schema")=="wc.gnus.service/1" and d.get("offline")==true and d.get("network")==false and d.get("sending")==false
	pending = desk.io._busy
	if not pending and d.has("action"):
		marked += 1
		settled.emit(str(d.action),verified)
		_challenge_observe(d)
	if challenge_requested and verified and not pending:
		_begin_challenge(challenge_requested_id)
	queue_redraw()

func activate_challenge(challenge_id:String="") -> bool:
	if not open or desk.io == null or challenge_complete:
		return false
	if challenge_active:
		return true
	challenge_requested = true
	challenge_requested_id = challenge_id
	if verified and not pending:
		_begin_challenge(challenge_requested_id)
	else:
		challenge_report = "Preparing the local Gnus exercise."
		_emit_challenge()
	return true

func challenge_progress() -> Dictionary:
	var count := CHALLENGE_STEPS.size() - 1
	var index := clampi(CHALLENGE_STEPS.find(challenge_step), 0, count - 1)
	var receipt_verified := not _receipt_id.is_empty() and challenge_step in ["handoff", "complete"]
	return {
		"active": challenge_active,
		"step": challenge_step,
		"step_index": index,
		"step_count": count,
		"episode_number": _episode + 1,
		"episode_count": Fleet.EPISODES.size() if _episode >= 0 else 0,
		"messages_left": maxi(0, challenge_message_ids.size() - challenge_read_ids.size()),
		"receipt_verified": receipt_verified,
		"handoff_ready": receipt_verified and challenge_step == "handoff",
		"complete": challenge_complete,
		"recognition": challenge_recognition,
		"report": challenge_report,
		"read_count": challenge_read_ids.size(),
		"message_count": challenge_message_ids.size(),
	}

func _emit_challenge() -> void:
	challenge_progressed.emit(challenge_progress())
	queue_redraw()

func _begin_challenge(challenge_id:String="") -> void:
	challenge_requested = false
	challenge_requested_id = ""
	var rows: Array = desk.pack.get("threads", [])
	var chosen: Dictionary = {}
	if not challenge_id.is_empty():
		chosen = desk._thread(challenge_id)
	else:
		chosen = desk._thread(desk.selected_id)
		if chosen.is_empty() or chosen.get("message_ids", []).is_empty():
			for candidate in rows:
				if not candidate.get("message_ids", []).is_empty():
					chosen = candidate
					break
	if chosen.is_empty() or chosen.get("message_ids", []).is_empty():
		challenge_report = "No local thread is available for this exercise."
		_emit_challenge()
		return
	_before_reply.clear()
	_receipt_id = ""
	_episode = rows.find(chosen) if on_stage and rows.size() == Fleet.EPISODES.size() else -1
	challenge_active = true
	challenge_thread_id = String(chosen.get("id", ""))
	challenge_message_ids.clear()
	for message_id in chosen.get("message_ids", []):
		challenge_message_ids.append(String(message_id))
	challenge_read_ids.clear()
	challenge_step = "receive_device"
	challenge_complete = false
	challenge_recognition = ""
	challenge_report = "A local practice device is ready."
	_emit_challenge()

## Gnus appends a local article to this thread on submit. A later receipts
## query can also contain older submissions and records from other threads.
func _submitted_receipt(d:Dictionary) -> String:
	if _before_reply.is_empty(): return ""
	for thread in d.get("threads", []):
		if thread.get("id") != challenge_thread_id: continue
		var ids:Array = thread.get("message_ids", [])
		if ids.size() != _before_reply.size() + 1 or ids.slice(0, -1) != _before_reply:
			return ""
		var candidate := String(ids.back())
		if candidate.begins_with("receipt-") and candidate not in _before_reply:
			return candidate
	return ""

func _has_article(item:Dictionary) -> bool:
	return item.get("text") is String and not item.text.strip_edges().is_empty()

func _receipt_matches(d:Dictionary) -> bool:
	if _receipt_id.is_empty() or d.get("action") != "receipts": return false
	for section in d.get("sections", []):
		if section.get("kind") != "receipts": continue
		for item in section.get("items", []):
			if item.get("thread_id") == challenge_thread_id and item.get("id") == _receipt_id:
				return _has_article(item)
	return false

func _challenge_observe(d:Dictionary) -> void:
	if not challenge_active or not verified:
		return
	var action := String(d.get("action", ""))
	if action == "select" and String(d.get("selected", "")) == challenge_thread_id and challenge_step == "receive_device":
		challenge_step = "read_messages"
		challenge_report = "Tablet received. Open each message in this thread."
	elif action == "read" and challenge_step == "read_messages":
		for section in d.get("sections", []):
			if section.get("kind", "") != "article":
				continue
			var item: Dictionary = section.get("item", {})
			var message_id := String(item.get("id", ""))
			if item.get("thread_id") != challenge_thread_id or d.get("selected") != message_id:
				continue
			if message_id in challenge_message_ids and _has_article(item):
				challenge_read_ids[message_id] = true
				break
		if challenge_read_ids.size() >= challenge_message_ids.size():
			# Reopening an unread article can follow a previous local confirmation.
			_before_reply = desk._thread(challenge_thread_id).get("message_ids", []).duplicate()
			challenge_step = "local_reply"
			challenge_report = "All messages opened. Confirm a simulated local reply."
		elif not challenge_message_ids.is_empty():
			challenge_report = "Opened %d of %d messages." % [challenge_read_ids.size(), challenge_message_ids.size()]
	elif action == "unread":
		var unread_id := String(d.get("selected", ""))
		if unread_id in challenge_message_ids and challenge_read_ids.has(unread_id):
			challenge_read_ids.erase(unread_id)
			_before_reply.clear()
			_receipt_id = ""
			challenge_step = "read_messages"
			challenge_report = "A message is marked unread. Review it again before confirming."
	elif action == "submit" and challenge_step == "local_reply" and d.get("selected","")==challenge_thread_id and d.get("sending", true) == false and d.get("network", true) == false:
		_receipt_id = _submitted_receipt(d)
		_before_reply.clear()
		challenge_step = "receipt"
		if _receipt_id.is_empty():
			challenge_report = "No new local record. Reopen the exercise."
			_emit_challenge()
			return
		challenge_report = "Local confirmation recorded. Verifying its Gnus receipt."
		desk.io.send_cmd("receipts")
		pending=desk.io._busy
	elif action == "receipts" and challenge_step == "receipt" and not _receipt_id.is_empty():
		challenge_report = "Receipt missing. Check again before returning the tablet."
		if _receipt_matches(d):
			challenge_step = "handoff"
			challenge_report = "Receipt verified. Hand the practice device back to dispatch."
	if action in ["select", "read", "unread", "submit", "receipts"]:
		_emit_challenge()

func request_step()->bool:
	return _advance_challenge()

func observe_transfer(holder:int)->bool:
	if not on_stage or (holder==0 and challenge_step!="handoff") or (holder==1 and challenge_step!="receive_device") or holder not in [0,1]:return false
	return _advance_challenge(true)

func _advance_challenge(transferred:bool=false) -> bool:
	if on_stage and challenge_step in ["receive_device","handoff"] and not transferred:return false
	if not challenge_active or pending or not verified or not open:
		return false
	match challenge_step:
		"receive_device":
			desk.io.send_cmd("select", challenge_thread_id)
			pending = desk.io._busy
			return true
		"read_messages":
			for message_id in challenge_message_ids:
				if not challenge_read_ids.has(message_id):
					desk.io.send_cmd("read", message_id)
					pending = desk.io._busy
					return true
			return false
		"local_reply":
			desk.io.send_cmd("submit", challenge_thread_id)
			pending = desk.io._busy
			return true
		"receipt":
			if _receipt_id.is_empty(): return false
			desk.io.send_cmd("receipts")
			pending = desk.io._busy
			return true
		"handoff":
			if _receipt_id.is_empty(): return false
			challenge_step = "complete"
			challenge_complete = true
			challenge_active = false
			challenge_recognition = "Local Gnus handoff complete"
			challenge_report = "%d of %d opened. Local receipt verified and tablet returned. No message was sent." % [challenge_read_ids.size(), challenge_message_ids.size()]
			_emit_challenge()
			return true
	return false

func select(kind:String) -> bool:
	if not verified or pending or not open: return false
	if on_stage:
		if kind not in ["next-page","previous-page"]: return false
		var guide := _guide_layout()
		if guide.pages == 0: return false
		var delta := 1 if kind == "next-page" else -1
		desk.article_page = clampi(guide.page + delta, 0, guide.pages - 1)
		queue_redraw()
		return true
	if kind == "submit" and challenge_active and challenge_step != "local_reply": return false
	if kind=="previous-message":
		desk._step_message(-1)
		pending=desk.io._busy
		return true
	if kind=="next-message":
		desk._step_message(1)
		pending=desk.io._busy
		return true
	if kind=="previous-page":
		desk.step_page(-1)
		return true
	if kind=="next-page":
		desk.step_page(1)
		return true
	var row := desk._thread(desk.selected_id)
	var token := desk.selected_id
	if kind in ["read","unread"]: token=desk._message_id(row)
	if kind in ["summary","receipts","triage"]:
		desk.state_id=kind
		token=""
	if kind.begins_with("task-"):
		var index := int(kind.trim_prefix("task-"))
		if index<0 or index>=desk.pack.threads.size(): return false
		token=desk.pack.threads[index].id
		kind="select"
	if kind not in ["select","focus","read","unread","submit","summary","triage","receipts","return"]: return false
	pending=true
	desk.io.send_cmd(kind,token)
	return true

func touch(uv:Vector2) -> bool:
	if not verified or pending or not open: return false
	if on_stage:
		var guide := _guide_layout()
		if challenge_active and guide.action.has_point(uv * size):
			if challenge_step == "receipt" and _receipt_id.is_empty(): return false
			challenge_tapped.emit()
			return true
		if guide.page > 0 and guide.previous.has_point(uv * size): return select("previous-page")
		if guide.page + 1 < guide.pages and guide.next.has_point(uv * size): return select("next-page")
		return false
	if challenge_active and challenge_button_rect.has_point(uv * size):
		return _advance_challenge()
	for i in range(desk._action_rects.size()):
		if desk._action_rects[i].has_point(uv * size):
			var parts := desk._action_ids[i].split("|", false, 1)
			if parts.size() > 0 and parts[0] == "submit" and challenge_active and challenge_step != "local_reply":
				return false
	desk.act(uv*size,tall)
	if desk.io: pending=desk.io._busy
	queue_redraw()
	return true

func close() -> void:
	if not open: return
	open=false
	if desk.io:
		desk.io.updated.disconnect(_changed)
		desk.io.updated.disconnect(desk._on_mail_updated)
		desk.io.finish()
		desk.io.latest={}
	desk.pack.clear()
	desk.article_text=""
	desk.article_message_id=""
	desk.article_page=0
	desk.selected_id=""
	desk._action_ids.clear()
	challenge_thread_id=""
	challenge_read_ids.clear()
	challenge_message_ids.clear()
	_before_reply.clear()
	_receipt_id=""
	_episode=-1
	challenge_step=""
	challenge_complete=false
	challenge_recognition=""
	challenge_report=""
	challenge_button_rect=Rect2()
	on_stage=false
	pending=false
	verified=false
	challenge_requested=false
	challenge_requested_id=""
	challenge_active=false
	queue_redraw()

func _draw() -> void:
	box(Rect2(Vector2.ZERO,size),INK)
	if not open: return
	challenge_button_rect = Rect2()
	if on_stage:
		_draw_guide()
		return
	tall=size.y>size.x
	txt("FLEET",25,49,28,BRASS,true)
	txt("Workbench",135,49,28,FOAM,true)
	txt("Local exercise    /    Delivery off",27,86,18,ASH)
	desk.paint(tall)
	if challenge_active or challenge_requested or challenge_complete:
		var label := "START EXERCISE"
		var detail := challenge_report
		if challenge_active:
			var index := maxi(0, CHALLENGE_STEPS.find(challenge_step))
			label = ["RECEIVE", "READ NEXT", "CONFIRM LOCAL", "VERIFY RECEIPT", "HANDOFF", "DONE"][index]
			detail = "%d / %d · %s" % [mini(index + 1, CHALLENGE_STEPS.size() - 1), CHALLENGE_STEPS.size() - 1, challenge_report]
		elif challenge_complete:
			label = "COMPLETE"
		var btn_w := mini(166.0, size.x * 0.34)
		challenge_button_rect = Rect2(size.x - btn_w - 22, 66, btn_w, 34)
		draw_rect(challenge_button_rect, Color("#2b756f") if challenge_active else Color("#20343e"), true)
		draw_string(ThemeDB.fallback_font, challenge_button_rect.position + Vector2(8, 22), label, HORIZONTAL_ALIGNMENT_CENTER, btn_w - 16, 11, Color("#f1f4f5"))
		draw_string(ThemeDB.fallback_font, Vector2(27, 106), detail.left(100), HORIZONTAL_ALIGNMENT_LEFT, maxf(220, size.x - btn_w - 60), 10, Color("#a8b8c0"))

## On stage, only page turns and the holder's next action are available.
## Measure the native article against the tablet, including long unbroken IDs.
## Keep its shaped text local to this draw or tap, never in progress signals.
func _guide_layout() -> Dictionary:
	var compact := size.x < 640
	var pad := 12.0 if compact else 24.0
	var width := size.x - pad * 2.0
	var footer := Rect2(pad, size.y - pad - 52, width, 52)
	var card := Rect2(pad, 124, width, footer.position.y - 136)
	var body := Rect2(pad * 2, card.position.y + 52, width - pad * 2, card.size.y - 64)
	var button_w := minf(176, floorf(width * 0.24))
	var gap := 6.0 if compact else 12.0
	var previous := Rect2(footer.position, Vector2(button_w, footer.size.y))
	var next := Rect2(footer.position + Vector2(button_w + gap, 0), previous.size)
	var action := Rect2(next.end.x + gap, footer.position.y, footer.end.x - next.end.x - gap, footer.size.y)
	var paragraph := TextParagraph.new()
	var font_size := 17 if compact else 22
	var line_height := 1.0
	var lines := 0
	var reading := challenge_step in ["read_messages", "local_reply"] and verified
	if reading and challenge_read_ids.has(desk.article_message_id) and not desk.article_text.is_empty():
		paragraph.width = body.size.x
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.add_string(desk.article_text, ThemeDB.fallback_font, font_size)
		# An empty TextParagraph still has a blank line. Only paginate evidence.
		lines = paragraph.get_line_count()
		for i in lines:
			line_height = maxf(line_height, ceilf(paragraph.get_line_size(i).y) + 2)
	var capacity := maxi(1, floori(body.size.y / line_height))
	var pages := ceili(float(lines) / capacity)
	var page := clampi(desk.article_page, 0, maxi(0, pages - 1))
	return {
		"compact":compact, "card":card, "body":body, "previous":previous, "next":next, "action":action,
		"paragraph":paragraph, "line_height":line_height, "capacity":capacity, "pages":pages, "page":page,
	}

func _draw_guide() -> void:
	if not challenge_active and not challenge_complete:
		var status := "Opening local Gnus…" if pending or verified else "Gnus unavailable. Close the exercise."
		if verified and not pending and desk.pack.get("threads", []).size() != Fleet.EPISODES.size():
			status = "Three local exercises required."
		center(status, Rect2(Vector2.ZERO, size), 20, ASH)
		return
	var state := challenge_progress()
	var guide := _guide_layout()
	var card:Rect2 = guide.card
	var x := card.position.x
	var width := card.size.x
	var compact:bool = guide.compact
	var fs := 14 if compact else 20
	var ep:Dictionary = Fleet.EPISODES[_episode] if _episode >= 0 else {}
	var title := String(ep.get("name", "Fleet Workbench"))
	var roles:Array = ep.get("cast", ["dispatch", "reader"])
	var holder := String(roles[0] if challenge_step in ["receive_device", "complete"] else roles[1]).capitalize()
	var heading := "GNUS   %d / %d   ·   %s" % [state.episode_number, state.episode_count, holder] if _episode >= 0 else "GNUS"
	if size.x >= 440: heading = "FLEET   /   " + heading
	txt(heading, x, 25, fs, AZURE, true)
	txt("Delivery off", x, 25, fs, ASH, true, width, HORIZONTAL_ALIGNMENT_RIGHT)
	var title_size := 18 if compact else 30
	txt(fit(title, title_size, width, true), x, 60, title_size, FOAM, true)
	var cell:float = (width + 4) / state.step_count
	for i in state.step_count:
		var r := Rect2(x + i * cell, 76, cell - 4, 36)
		var done:bool = i < state.step_index or state.complete
		var current:bool = i == state.step_index and not done
		box(r, BRASS if current else DUSK, 6)
		center(STEP_LABELS[i], r, 11 if size.x < 440 else fs, INK if current else (LIME if done else ASH))

	box(card, DUSK, 10)
	var count := "%d / %d opened" % [state.read_count, state.message_count]
	if guide.pages and state.messages_left: count += "  ·  %d left" % state.messages_left
	var counter := "%d left" % state.messages_left if state.messages_left else "All opened"
	if state.complete and state.receipt_verified: counter = "Receipt verified"
	txt(count, guide.body.position.x, card.position.y + 30, fs, LIME if not state.messages_left else AZURE, true)
	if guide.pages:
		counter = "Page %d / %d" % [guide.page + 1, guide.pages]
		var paragraph:TextParagraph = guide.paragraph
		var first:int = guide.page * guide.capacity
		for i in range(first, mini(first + guide.capacity, paragraph.get_line_count())):
			var pos:Vector2 = guide.body.position + Vector2(0, (i - first) * guide.line_height)
			paragraph.draw_line(get_canvas_item(), pos, i, FOAM)
	else:
		var body:Rect2 = guide.body
		var prompt := _evidence_prompt(state)
		var prompt_size := 16 if body.size.x < 540 else 28
		var middle := body.get_center().y
		center(prompt[0], Rect2(body.position.x, middle - 46, body.size.x, 44), prompt_size, LIME if state.receipt_verified else FOAM)
		center(prompt[1], Rect2(body.position.x, middle, body.size.x, 42), prompt_size - 3, ASH, false)
	txt(counter, guide.body.position.x, card.position.y + 30, fs, ASH, true, guide.body.size.x, HORIZONTAL_ALIGNMENT_RIGHT)

	if guide.pages > 1:
		var can_back:bool = guide.page > 0 and not pending
		var can_next:bool = guide.page + 1 < guide.pages and not pending
		box(guide.previous, DUSK, 8)
		box(guide.next, DUSK, 8)
		center("Prev" if compact else "Prev page", guide.previous, fs, FOAM if can_back else ASH)
		center("Next" if compact else "Next page", guide.next, fs, FOAM if can_next else ASH)
	else:
		var progress := "Step %d of %d" % [state.step_index + 1, state.step_count]
		center(progress, Rect2(x, guide.action.position.y, guide.next.end.x - x, 52), fs, ASH)
	var action:String = ["Pass tablet", "Open next", "Confirm locally", "Check receipt", "Return tablet"][state.step_index]
	if not verified or (challenge_step == "receipt" and _receipt_id.is_empty()): action = "Unavailable"
	elif pending: action = "Checking…" if challenge_step == "receipt" else "Working…"
	elif state.complete: action = "Returned"
	else: challenge_button_rect = guide.action
	box(guide.action, BRASS if challenge_button_rect.has_area() else DUSK, 8)
	center(action, guide.action, fs, INK if challenge_button_rect.has_area() else ASH)

func _evidence_prompt(state:Dictionary) -> Array[String]:
	var ep:Dictionary = Fleet.EPISODES[_episode] if _episode >= 0 else {}
	var roles:Array = ep.get("cast", ["dispatch", "reader"])
	var reader := String(roles[1]).capitalize()
	if not verified:
		return ["Local Gnus unavailable", "Close and reopen the exercise."]
	if challenge_step == "read_messages":
		return [reader + ", open the next message", "Check each page before confirming."]
	if challenge_step == "receipt":
		if pending: return ["Checking local receipt…", "No mail was sent."]
		return ["Receipt unverified", challenge_report]
	if state.handoff_ready:
		return ["Local receipt verified", String(ep.get("target", "Return the tablet to dispatch")) + "."]
	if state.complete:
		return [challenge_recognition, String(roles[0]).capitalize() + " has the tablet. No mail was sent."]
	return ["Pass the tablet to " + reader, "Open each message, then confirm locally."]
