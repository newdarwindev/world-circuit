extends SceneTree
## Local owner library integrity. No text, subjects, headers, audio or images
## may leave this test. Run only with --headless --audio-driver Dummy.
const Stage=preload("res://floor/room.tscn")
var room
var failures := []
var checks := []
func _initialize():call_deferred("run")
func check(test:String,value:bool) -> void:
	checks.append({"test":test,"passed":value})
	if not value:failures.append(test)

func wait_mail() -> bool:
	var until:=Time.get_ticks_msec()+22000
	while room.mail.desk.io._busy and Time.get_ticks_msec()<until:
		await process_frame
	return room.mail.verified and not room.mail.pending

func run() -> void:
	if DisplayServer.get_name()!="headless" or not "--qa" in OS.get_cmdline_user_args():
		quit(2)
		return
	room=Stage.instantiate()
	root.add_child(room)
	await process_frame
	for name in ["practice","question"]:
		check(name+" opened",room.open_take(name))
		var source:Variant=JSON.parse_string(FileAccess.get_file_as_string(room.library_path.path_join("roleplay/take.json" if name=="practice" else "roleplay/question.json")))
		if not source is Dictionary:
			check(name+" local source",false)
			continue
		check(name+" public relay refused",not room.save_relay() and not room.open_gallery(true) and room.gallery==null)
		check(name+" ordered hash check",room.checked_take)
		check(name+" private",room.private_take and room.browser.pid<0 and not room.ledger.enabled and not room.speech.enabled)
		room.command("begin")
		var turns:=0
		var exact:=true
		for i in room.take.snapshot().total:
			var cue:Dictionary=room.take.snapshot()
			for line in cue.original_lines:
				exact = exact and turns<source.turns.size() and source.turns[turns].text==line and source.turns[turns].role==cue.role
				turns+=1
			if i==1 and name=="practice":
				var candidates:Array=room.take.alternatives()
				var selected:=false
				for choice in candidates:
					if choice[0]!="exact-2":
						check("incorrect line held",not room.command(choice[0]) and room.take.snapshot().index==1)
						selected=true
						break
				check("different original options",selected)
			room.command("take-next")
		check(name+" exact order",exact and turns==source.turns.size() and room.take.snapshot().finished and room.panel=="epilogue")
		check(name+" public tape free",room.ledger.history.is_empty() and room.ledger.last_tape.is_empty())
		room.command("home")
		check(name+" closed",not room.private_active() and not room.take.snapshot().private)
		check(name+" duet review",room.open_take(name) and room.checked_take and room.command("duet-open") and room.take.duet_mode)
		var paired:bool=room.command("duet")
		for i in source.turns.size():
			var raw:Dictionary=source.turns[i]
			var staged:Dictionary=room.take.duet.snapshot()
			paired=paired and staged.line==raw.text and staged.role==raw.role and staged.index==i
			var actor:=maxi(0,int(staged.actor))
			if staged.role!="OMITTED":
				var id:="duet-cue-you" if actor else "duet-cue-interviewer"
				paired=paired and not room.command(id,1-actor) and room.command(id,actor)
				paired=paired and not room.command("duet-take-turn",actor)
				# Clock advance checks ordering only. The public rendered tutorial
				# separately checks real-time pause, playback and retry.
				room.take.advance(3600.)
			paired=paired and room.command("duet-take-turn",actor)
		check(name+" duet exact order",paired and room.take.duet.snapshot().takes==source.turns.size() and room.take.snapshot().finished and room.panel=="epilogue")
		check(name+" duet private",room.private_take and not room.ledger.enabled and room.ledger.history.is_empty() and not room.speech.enabled and room.browser.pid<0)
		var controller=room.take.duet
		room.command("solo")
		room.command("home")
		check(name+" duet released",not room.private_active() and not controller.snapshot().ready and not room.take.duet_mode)
	check("mail opened",room.open_mail())
	check("private Gnus relay refused",not room.save_relay() and not room.open_gallery(true) and room.gallery==null)
	var loaded:=await wait_mail()
	check("Emacs Gnus ready",loaded)
	if loaded:
		var mail=room.mail
		var rows:Array=mail.desk.io.latest.threads
		check("three real tasks",rows.size()==3)
		var count:=0
		for j in rows.size():
			count+=rows[j].message_ids.size()
			room.command("mail-task-"+str(j))
			check("local task "+str(j),await wait_mail() and mail.desk.io.latest.selected==rows[j].id)
		check("five selected letters",count==5)
		for op in ["focus","read","unread","submit","receipts","return"]:
			var issued:bool=room.command("mail-"+op)
			var result:=await wait_mail()
			var d:Dictionary=mail.desk.io.latest
			check("Gnus "+op,issued and result and d.get("action")==op and d.get("network")==false and d.get("sending")==false)
			if op=="receipts":
				var seen:=0
				for section in d.sections:
					if section.kind=="receipts":seen+=section.items.size()
				check("one local receipt",seen==1)
	room.command("home")
	check("closed private desk",room.mail==null and not room.private_active())
	for part in 3:await dispatch(part)
	print("PRIVATE_LIBRARY ",JSON.stringify({"checks":checks,"errors":failures}))
	room.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)

func until(check_state:Callable,ms:int=18000)->bool:
	var end:=Time.get_ticks_msec()+ms
	while not check_state.call() and Time.get_ticks_msec()<end:
		if room.fleet.fault:return false
		await process_frame
	return check_state.call()

func dispatch(part:int)->void:
	var name:="dispatch %d "%part
	if not room.command("dispatch-"+str(part)):
		check(name+"open",false)
		return
	room.command("duet")
	var m=room.mail
	var first:bool=await until(func():return m.verified and m.challenge_step=="receive_device")
	check(name+"reviewed exercise",first and m.on_stage and room.private_mail and not room.ledger.enabled and room.s.cast==room.fleet.EPISODES[part].cast)
	if not first:
		room.command("home")
		return
	check(name+"no premature advance",not m.request_step() and not room.command("dispatch-step",1) and not room.command("mail-submit",0) and not room.command("hand-over",0))
	check(name+"first transfer started",room.command("dispatch-step",0) and room.s.act=="hand-over" and room.s.owner==0 and not room.command("dispatch-step",0))
	check(name+"read after arrival",await until(func():return m.challenge_step=="read_messages") and room.s.handover_count==1 and room.s.owner==1 and room.panel=="mail")
	var total:int=m.challenge_progress().message_count
	check(name+"review size",total==[1,3,1][part])
	var all_opened:=true
	for i in total:
		var received:bool=room.command("dispatch-step",1) and not room.command("dispatch-step",1)
		if not received or not await until(func():return m.challenge_read_ids.size()==i+1 and not room.s.blocked() and not m.pending):
			all_opened=false
			break
		all_opened=all_opened and m.desk.article_text.length()>0 and m.desk.article_message_id==m.challenge_message_ids[i]
		check(name+"page controls "+str(i),room.command("mail-next-page",1) and room.command("mail-previous-page",1))
	check(name+"opened ordered messages",all_opened and m.challenge_step=="local_reply")
	if not all_opened:
		room.command("home")
		return
	check(name+"holder confirms",not room.command("dispatch-step",0) and room.command("dispatch-step",1) and not room.command("dispatch-step",1))
	var relay_ready:bool=await until(func():return m.challenge_step=="handoff")
	check(name+"receipt precedes return",relay_ready and not m.challenge_complete and not m.request_step() and room.s.owner==1)
	if relay_ready:
		var receipts:=0
		for section in m.desk.io.latest.sections:
			if section.kind=="receipts":
				for item in section.items:
					if item.thread_id==m.challenge_thread_id:receipts+=1
		check(name+"exactly one Gnus record",receipts==1 and not m.desk.io.latest.sending and not m.desk.io.latest.network)
		check(name+"return started",room.command("dispatch-step",1) and room.s.act=="hand-over" and not m.challenge_complete)
		check(name+"return completed",await until(func():return room.fleet.done) and room.s.owner==0 and room.s.handover_count==2 and m.challenge_complete and not room.command("dispatch-step",1))
	check(name+"private with no tape",room.ledger.history.is_empty() and room.ledger.last_tape.is_empty() and not room.speech.enabled and room.browser.pid<0)
	room.command("solo")
	room.command("home")
	check(name+"cleared",not room.private_active() and not room.fleet.active() and room.mail==null and m.challenge_read_ids.is_empty() and m.desk.article_text.is_empty())
