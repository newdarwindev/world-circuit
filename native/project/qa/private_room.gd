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
	check("mail opened",room.open_mail())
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
	print("PRIVATE_LIBRARY ",JSON.stringify({"checks":checks,"errors":failures}))
	room.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
