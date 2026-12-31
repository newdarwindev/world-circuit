extends "res://qa/ledger_restore.gd"
## Headless, Dummy audio, --qa. Also run with --showcase --stean --observer.
## Reuse the fictional episode fixture and its per-process save directory.

class RoomProbe extends "res://floor/room.gd":
	var entries:=[]
	var launch_attempts:=[]

	func enter(which:String,carry:bool=false)->void:
		entries.append(which)
		super.enter(which,carry)

	# Treat even an attempted optional launch as a failure. Do not start it.
	func open_seat()->bool:
		launch_attempts.append("workstation")
		return false

	func open_gallery(_inbox:bool)->bool:
		launch_attempts.append("gallery")
		return false

var room:RoomProbe
var saved_files:={}
var pending_files:={}
var player:Ledger
var memory:=[]
var replay:={}

func _files()->Dictionary:
	var files:={}
	for slot in SAVE_FILES:
		for suffix in SUFFIXES:
			var path:String=journal._path(slot)+suffix
			if FileAccess.file_exists(path): files[slot+suffix]=FileAccess.get_sha256(path)
	return files

func _isolated()->bool:
	var book:=room.ledger
	return room.demo and book!=player and book.file_dir.is_empty() and not book.enabled \
		and book.history.is_empty() and book.last_tape.is_empty() and not book.friendship \
		and not room.private_active() and not room.permissioned_voice and not room.speech.enabled

func _restored()->bool:
	return not room.demo and room.ledger==player and player.history==memory and player.last_tape==replay \
		and player.friendship and player.recovered and player.file_dir==journal.file_dir and _files()==saved_files

func _opening()->bool:
	return room.activity=="opening" and room.in_booth and room.take.snapshot().mode=="meeting" \
		and not room.take.snapshot().private and room.take.snapshot().index==0 and room.s.shot==0 \
		and room.s.score==0 and room.s.handover_count==0 and not room.ledger.enabled

func _demo_result()->bool:
	# Exercise real animation completion and the room's result boundary.
	# No live frame, speech, external proof or private source is needed.
	room.enter("director-cut")
	if not check(_isolated() and not room.s.flags.has("recognition"),"no player greeting in demo"): return false
	for motion in [["hand-over","receive"],["bow","end"]]:
		if not check(room.s.animate(motion[0],motion[1]),"stage "+motion[0]): return false
		for i in 180:
			if not room.s.blocked(): break
			room.ledger.advance(room.s,Ledger.STEP)
	if not check(room.s.scene=="result" and room.s.score>0 and room.s.handover_count==1,"demo result"): return false
	room._run_story(0.)
	return check(_isolated() and not room.ledger.finish(room.s) and _files()==saved_files,"no demo award or disk change")

func _protected_states()->void:
	for flag in ["private_take","private_mail"]:
		# Only simulate the boundary flag. Never open an interview or mailbox.
		room.set(flag,true)
		check(not room.command("demo") and room.get(flag) and not room.demo and room.ledger==player,
			"refuse showcase during "+flag)
		room.set(flag,false)
	check(room.command("replay") and room.s.replaying and player.playback,"real saved replay available")
	check(not room.command("demo") and not room.demo and room.s.replaying and player.playback,"refuse during replay")
	for frame in 1000:
		if not player.playback: break
		player.advance(room.s,.1)
	check(not player.playback and player.last_error.is_empty() and room.s.scene=="result" \
		and not room.command("demo") and room.s.replaying,"refuse while reviewing completed playback")
	check(room.command("end-replay") and _opening(),"leave replay")

func _takeovers(showcase:bool,episode:Dictionary)->bool:
	if not check(room.running and room.verification and room.demo==showcase,"requested launch mode"): return false
	check(room.entries==["opening"] and room.launch_attempts.is_empty() and room.inbound.is_empty(),
		"only the public opening starts")
	if showcase:
		if not check(_isolated() and _opening(),"CLI showcase does not attach a save directory"): return false
		check(_files()==pending_files,"CLI demo leaves an interrupted player save untouched")
		check(room.command("camera") and not room.demo and _opening(),"CLI tap consumed by takeover")
		check(room.ledger.recovered and _files()==saved_files,"CLI takeover recovers the committed pair exactly once")
	player=room.ledger
	if not check(player.file_dir==journal.file_dir and player.history.size()==1 and player.history[0].run==episode.run \
			and player.last_tape.get("run")==episode.run and player.friendship,"load prior player save"): return false
	_protected_states()
	# A disk reload alone would lose this additional in-memory result and flag.
	var local:Dictionary=player.history[0].duplicate(true)
	local.run="qa-memory-only"
	player.history.push_front(local)
	player.recovered=true
	memory=player.history.duplicate(true)
	replay=player.last_tape.duplicate(true)
	room.coop=1
	room.feed_layout=2
	check(room.command("start-meeting") and player.enabled,"start manual showcase from an eligible player run")
	for action in ["camera","menu","play-shift"]:
		if not check(room.command("demo") and _isolated() and _opening(),"manual demo before "+action): return false
		room._showcase(.05)
		check(room.coop==0 and room.feed_layout==0,"demo has independent controls")
		if not _demo_result(): return false
		if action=="camera":
			check(room.set_demo(true) and _isolated() and _opening(),"loop keeps the player journal parked")
			if not _demo_result(): return false
		check(room.command(action) and _restored(),"restore journal and memory on "+action)
		check(room.coop==1 and room.feed_layout==2,"restore player controls")
		match action:
			"camera": check(_opening() and room.panel.is_empty(),"generic input starts fresh without taking a shot")
			"menu": check(_opening() and room.panel=="menu","menu input opens the menu")
			"play-shift":
				check(room.activity=="zoo-shift" and room.s.scene=="shift" and player.enabled \
					and not room.s.shift.rehearsal_mode and not room.in_booth and not room._linked,"eligible player shift")
				check(room.s.handover_count==0 and room.s.score==0 and room.s.owner==0 and room.s.prop=="phone" \
					and not room.s.flags.has("carried_handoffs") and room._shared_prop.is_empty(),"fresh shift defaults")
				check(player.record.events.is_empty() \
					and player.record.checkpoints.size()==1 and player.record.checkpoints[0].session.handover_count==0,
					"no demo transfer in the scored checkpoint")
	return check(room.launch_attempts.is_empty() and room.browser.pid<0 and not room.gallery and _files()==saved_files,
		"no workstation, gallery or save side effects")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("--qa") or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	for arg in args:
		if arg not in ["--qa","--low","--lite","--showcase"] and not (args.has("--showcase") \
				and arg in ["--shift","--director","--open-studio","--stean","--observer"]):
			quit(2)
			return
	var qa_dir:="user://meeting-floor-test-"+str(OS.get_process_id())
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(qa_dir)):
		printerr("DEMO TAKEOVER requires a new QA directory")
		quit(2)
		return
	journal.setup(true)
	if not check(journal.file_dir==qa_dir,"process-local fixtures"):
		quit(1)
		return
	var episode:=record_episode(41)
	saved_files=_files()
	if check(not episode.is_empty() and saved_files.size()==2,"paired save fixture"):
		if args.has("--showcase"):
			# A committed but unpublished fixture exposes premature setup() calls
			# even when the resulting journal would immediately be discarded.
			var progress:={"schema":Ledger.PROGRESSION,"results":journal.history,"gestures":journal.friendship}
			interrupt({},{"take":journal.last_tape,"progress":progress},"publish")
			pending_files=_files()
			check(pending_files.has("pair") and pending_files.size()==3,"unpublished pair fixture")
		room=RoomProbe.new()
		root.add_child(room)
		room.set_process(false)
		room.set_process_input(false)
		check(_takeovers(args.has("--showcase"),episode),"completed takeover cases")
		room.queue_free()
		await process_frame
		await process_frame
	clear_fixtures()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(qa_dir))
	print("DEMO TAKEOVER ",checks," checks ",failures)
	quit(0 if failures.is_empty() else 1)
