extends "res://floor/ink.gd"
const Native = preload("res://partners/dispatch.gd")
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
var _awaiting_receipt:=false

const CHALLENGE_STEPS := ["receive_device", "read_messages", "local_reply", "receipt", "handoff", "complete"]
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

func start() -> void:
	if not open:
		open = true
		desk.setup(self)
		if desk.io: desk.io.updated.connect(_changed)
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
	var index := CHALLENGE_STEPS.find(challenge_step)
	return {
		"active": challenge_active,
		"step": challenge_step,
		"step_index": maxi(0, index),
		"step_count": CHALLENGE_STEPS.size() - 1,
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
	_awaiting_receipt = false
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

func _challenge_observe(d:Dictionary) -> void:
	if not challenge_active or not verified:
		return
	var action := String(d.get("action", ""))
	if action == "select" and String(d.get("selected", "")) == challenge_thread_id and challenge_step == "receive_device":
		challenge_step = "read_messages"
		challenge_report = "Device received. Read each message in this thread."
	elif action == "read" and challenge_step == "read_messages":
		for section in d.get("sections", []):
			if section.get("kind", "") != "article":
				continue
			var item: Dictionary = section.get("item", {})
			if String(item.get("thread_id", "")) == challenge_thread_id:
				var message_id := String(item.get("id", ""))
				if message_id in challenge_message_ids:
					challenge_read_ids[message_id] = true
		if challenge_read_ids.size() >= challenge_message_ids.size():
			challenge_step = "local_reply"
			challenge_report = "All messages reviewed. Confirm a simulated local reply."
		elif not challenge_message_ids.is_empty():
			challenge_report = "Reviewed %d of %d messages." % [challenge_read_ids.size(), challenge_message_ids.size()]
	elif action == "unread":
		var unread_id := String(d.get("selected", ""))
		if unread_id in challenge_message_ids and challenge_read_ids.has(unread_id):
			challenge_read_ids.erase(unread_id)
			challenge_step = "read_messages"
			challenge_report = "A message is marked unread. Review it again before confirming."
	elif action == "submit" and challenge_step == "local_reply" and d.get("selected","")==challenge_thread_id and d.get("sending", true) == false and d.get("network", true) == false:
		_awaiting_receipt=true
		challenge_step = "receipt"
		challenge_report = "Local confirmation recorded. Verifying its Gnus receipt."
		desk.io.send_cmd("receipts")
		pending=desk.io._busy
	elif action == "receipts" and challenge_step == "receipt" and _awaiting_receipt:
		for section in d.get("sections", []):
			if section.get("kind", "") != "receipts":
				continue
			for item in section.get("items", []):
				if String(item.get("thread_id", "")) == challenge_thread_id and String(item.get("id","")).begins_with("receipt-"):
					_awaiting_receipt=false
					challenge_step = "handoff"
					challenge_report = "Receipt verified. Hand the practice device back to dispatch."
					break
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
			desk.io.send_cmd("receipts")
			pending = desk.io._busy
			return true
		"handoff":
			challenge_step = "complete"
			challenge_complete = true
			challenge_active = false
			challenge_recognition = "Local Gnus handoff complete"
			challenge_report = "%d messages opened. Local receipt verified and tablet returned. No message was sent." % challenge_message_ids.size()
			_emit_challenge()
			return true
	return false

func select(kind:String) -> bool:
	if not verified or pending or not open: return false
	if on_stage and kind not in ["next-page","previous-page"]:return false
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
	if challenge_button_rect.has_point(uv * size):
		if on_stage:
			challenge_tapped.emit()
			return true
		return _advance_challenge()
	if on_stage:return false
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
	if desk.io:
		desk.io.finish()
		desk.io.latest={}
	desk.pack.clear()
	desk.article_text=""
	desk.article_message_id=""
	challenge_thread_id=""
	challenge_read_ids.clear()
	challenge_message_ids.clear()
	challenge_requested_id=""
	_awaiting_receipt=false
	on_stage=false
	open=false
	verified=false
	challenge_requested=false
	challenge_requested_id=""
	challenge_active=false
	queue_redraw()

func _draw() -> void:
	box(Rect2(Vector2.ZERO,size),INK)
	if not open: return
	tall=size.y>size.x
	txt("FLEET",25,49,28,BRASS,true)
	txt("Workbench",135,49,28,FOAM,true)
	txt("Local exercise    /    Delivery off",27,86,18,ASH)
	desk.paint(tall)
	challenge_button_rect = Rect2()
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
