extends RefCounted
## Physical blocking for three owner-reviewed tasks in the local Gnus library.
## This controller retains only roles, a step number and the observed prop count.
## No mail is transmitted. Reading a page never confirms human understanding.

const EPISODES := [
	{"cast":["bear","lion"],"name":"Check the input evidence","target":"Return the evidence to Bear"},
	{"cast":["eagle","lion"],"name":"Relay the offline result","target":"Return the review to Eagle"},
	{"cast":["lion","cat"],"name":"Show what reached the display","target":"Show Lion the display record"}
]
var slot:=-1
var expected:=-1
var before:=0
var done:=false
var fault:=""
var caption:=""
var page_offered:=false

func start(room,index:int,rehearsal:=false)->bool:
	if index<0 or index>=EPISODES.size() or room.private_active() or room.demo:return false
	if rehearsal:
		if not room.open_mail(true):return false
	elif not room.open_mail():return false
	slot=index
	var ep:Dictionary=EPISODES[slot]
	room.s.cast=ep.cast.duplicate()
	room.s.owner=0
	room.s.active_role=0
	room.mail.on_stage=true
	room.mail.challenge_tapped.connect(func():step(room,room.focus_seat))
	room.mail.challenge_progressed.connect(func(state):_update(room,state))
	room.panel=""
	caption="Opening the fictional Gnus exercise." if rehearsal else "Opening the reviewed Gnus exercise."
	return true

func active()->bool:
	return slot>=0

func reset()->void:
	slot=-1
	expected=-1
	before=0
	done=false
	caption=""
	fault=""
	page_offered=false

func advance(room)->void:
	if not active() or not room.private_mail or done or fault or room.s.paused:return
	var m=room.mail
	if not m or not m.desk.io:return
	if expected>=0:
		if room.s.blocked():return
		var receiver:=expected
		expected=-1
		if room.s.owner!=receiver or room.s.handover_count!=before+1 or room.s.prop!="tablet":
			fault="The tablet changed hands out of sequence. Reopen the exercise."
			return
		if receiver==1:
			if not m.observe_transfer(1):fault="Gnus could not select the reviewed thread."
		elif not m.observe_transfer(0):
			fault="The exercise needs its original local receipt."
		return
	if m.challenge_active or m.challenge_requested:return
	if m.desk.io._busy:return
	if not m.verified:
		fault="Reviewed excerpts and local Emacs Gnus are required. No message was sent."
		return
	var rows:Array=m.desk.pack.get("threads",[])
	if rows.size()!=EPISODES.size() or rows[slot].get("message_ids",[]).is_empty():
		fault="Open the three-task reviewed library to run this exercise."
		return
	if not m.activate_challenge(String(rows[slot].id)):
		fault="The reviewed local thread is unavailable."

func _update(room,state:Dictionary)->void:
	if not active():return
	var m=room.mail
	var ep:Dictionary=EPISODES[slot]
	match state.step:
		"receive_device":caption=ep.name+". Pass the tablet to "+str(ep.cast[1]).capitalize()+"."
		"read_messages":
			caption="Open each message on the tablet. %d of %d opened."%[state.read_count,state.message_count]
			if state.read_count==0:room.panel="mail"
		"local_reply":caption="Check the final page. Confirm a local reply when ready."
		"receipt":caption="Checking the local Gnus receipt. No mail leaves the rehearsal."
		"handoff":
			room.panel=""
			caption="Local receipt verified. "+str(ep.target)+"."
		"complete":
			done=true
			room.panel=""
			caption="Tablet returned. %d messages opened. Local receipt only. Delivery and human response unknown."%state.read_count
			if not room.s.blocked():room.s.animate("nod","",0)
	if not m.desk.article_text.is_empty():page_offered=true

func label(room)->String:
	if fault:return "Close"
	if done:return "Finish"
	if expected>=0:return "Passing…"
	if not room.mail or room.mail.pending:return "Opening…"
	match room.mail.challenge_step:
		"receive_device":return "Pass tablet"
		"read_messages":return "Open next"
		"local_reply":return "Confirm locally"
		"receipt":return "Verify receipt"
		"handoff":return "Return tablet"
	return "Preparing…"

func controls(room,opened:bool)->Array:
	var buttons:=[]
	if fault or done:return [["home","Finish exercise"]]
	if expected<0 and room.mail and room.mail.challenge_active and not room.mail.pending:
		buttons.append(["dispatch-step",label(room)])
		if room.mail.challenge_step in ["read_messages","local_reply","receipt"]:
			if not opened:buttons.append(["mail","Open Gnus"])
			if opened and page_offered:
				buttons.append(["mail-previous-page","Previous page"])
				buttons.append(["mail-next-page","Next page"])
			if not opened:buttons.append(["show-screen","Show tablet"])
	if opened:buttons.append(["back","To set"])
	buttons.append(["home","Close exercise"])
	return buttons

func step(room,who:int)->bool:
	if not active() or done or fault or expected>=0 or not room.private_mail or room.s.paused or room.s.blocked():return false
	var m=room.mail
	if not m or not m.verified or m.pending or not m.challenge_active:return false
	if room.coop==1 and who!=room.s.owner:
		room.notice("The holder needs to confirm this step.")
		return false
	if m.challenge_step in ["receive_device","handoff"]:
		var sender:=0 if m.challenge_step=="receive_device" else 1
		if room.s.owner!=sender or room.s.prop!="tablet":return false
		if not room.s.animate("hand-over"):return false
		room.panel=""
		before=room.s.handover_count
		expected=1-sender
		caption="Passing the tablet to "+str(room.s.cast[expected]).capitalize()+"."
		return true
	if room.s.owner!=1:return false
	if m.challenge_step in ["read_messages","local_reply"]:room.panel="mail"
	return m.request_step()
