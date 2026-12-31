extends "res://floor/ink.gd"
const Native = preload("res://partners/dispatch.gd")
var desk := Native.new()
var open := false
var tall := false
var pending := false
var verified := false
var marked := 0
signal settled(op:String,ok:bool)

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
	queue_redraw()

func select(kind:String) -> bool:
	if not verified or pending or not open: return false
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
	desk.act(uv*size,tall)
	if desk.io: pending=desk.io._busy
	queue_redraw()
	return true

func close() -> void:
	if desk.io:
		desk.io.finish()
		desk.io.latest={}
	desk.pack.clear()
	open=false
	verified=false
	queue_redraw()

func _draw() -> void:
	box(Rect2(Vector2.ZERO,size),INK)
	if not open: return
	tall=size.y>size.x
	txt("FLEET",25,49,28,BRASS,true)
	txt("Workbench",135,49,28,FOAM,true)
	txt("Local exercise    /    Delivery off",27,86,18,ASH)
	desk.paint(tall)
