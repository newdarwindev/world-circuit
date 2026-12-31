extends SceneTree
## Headless round-trip with the actual Room and original offline PB-01 player.
const Stage:=preload("res://floor/room.tscn")
var room
var browser
var seat
var s
var paper:Dictionary:
	get:return room.paper
var _checks:=0
var _failures:=[]
var _trace:=[]

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool,what:String) -> bool:
	_checks+=1
	if not ok:
		_failures.append(what)
		print("FAIL ",what," ",JSON.stringify({"mode":paper.get("mode"),"at":paper.get("time_seconds"),
			"view":paper.get("view_revision"),"request":seat.request,"message":room.message,
			"phase":seat.interruption.get("phase"),"issue":browser.problem}))
	return ok

func _until(predicate:Callable,timeout_ms:int=4600) -> bool:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while not predicate.call():
		if browser.problem or Time.get_ticks_msec()>deadline:return false
		await process_frame
	return true

func _confirmed(seconds:int) -> bool:
	return await _until(func():return seat.last_confirmed==seconds and seat.request<0 and seat._pending.is_empty())

func _mode(mode:String) -> bool:
	return await _until(func():return paper.get("mode")==mode and seat._pending.is_empty())

func _run() -> void:
	if "--qa" not in OS.get_cmdline_user_args() or DisplayServer.get_name()!="headless":
		quit(2)
		return
	room=Stage.instantiate()
	root.add_child(room)
	seat=room.seat
	s=room.s
	browser=room.browser
	_check(room.running and room.hud!=null and room.verification and room.speech.output_muted,"headless studio controls loaded and muted")
	if _check(room.command("workspace") and await _until(func():return browser.online and browser.received>0 and seat.last_confirmed==0,18000),"original local seat opens"):
		room.command("back")
		await _exercise()
	print("WORKSTATION RECOVERY ",JSON.stringify({"checks":_checks,"failed":_failures,"ledger":_trace,"fresh":seat.revision_ledger}))
	room.queue_free()
	await process_frame
	await process_frame
	quit(0 if _failures.is_empty() else 1)

func _exercise() -> void:
	var initial:=paper.duplicate(true)
	if not _check(seat.seek(150) and await _mode("Inspect only"),"inspection reached the original scrubber"):return
	_check(seat.revision_ledger==[0] and not seat.action("break") and not s.paused,"inspection cannot save or score a live cue")
	if not _check(seat.action("preview") and await _confirmed(115),"advance follows the underlying run"):return
	var preview:=paper.duplicate(true)
	_check(seat.action("accept"),"submit amber once")
	var sent:int=browser.input_seq
	seat.dispatch("paper.result",{"requestId":"other","action":"advance_to","result":{"accepted":false}})
	_check(seat.request==150 and not seat.action("accept") and not seat.action("break") and browser.input_seq==sent,
		"a different receipt cannot clear an edit or enable a duplicate")
	if not _check(await _confirmed(150),"original player accepted amber"):return
	sent=browser.input_seq
	seat.dispatch("fixture.command",{"id":"apply-18"})
	_check(not seat.action("accept") and not seat.action("preview") and browser.input_seq==sent,"repeated and backward actions stay local")
	seat.dispatch("paper.state",{"state":initial})
	seat.confirm_state(preview)
	for invalid in [null,0,1.5,"99",2147483648]:
		var wrong:=preview.duplicate()
		wrong.view_revision=invalid
		seat.confirm_state(wrong)
	var contradictory:=preview.duplicate()
	contradictory.view_revision=paper.view_revision
	seat.confirm_state(contradictory)
	_check(seat.revision_ledger==[0,115,150] and seat.last_revision=="R18" and paper.time_seconds==150,"late state cannot rewind a run")
	_check(room.command("seat-break") and s.paused and seat.interruption.second==150 and not seat.hold_changed(),"save paused amber")
	_check(room.choices()[0][0]=="seat-recover" and not room._allowed("work-input",0,"surface") and not seat.action("step")
		and not seat.action("studio") and not seat.seek(0) and not seat.action("release"),"held player cannot be edited")
	_check(room.command("resume") and not s.paused and paper.mode=="Paused" and browser.input_seq==sent,"resume a paused player without toggling it")

	if not _check(await _set_stage("preview") and await _set_stage("show") and seat.locks and not seat.seek(0),"enable scored play with the seek lock active"):return
	if not _check(seat.action("toggle") and await _mode("Playing"),"start the real player clock"):return
	await create_timer(1.15).timeout
	if not _check(seat.action("break") and s.paused and not seat.action("recover"),"freeze stage while the player confirms the pause"):return
	if not _check(await _mode("Paused") and seat.interruption.get("phase")=="held","PB-01 confirms the pause"):return
	var saved:Dictionary=seat.interruption.duplicate()
	var gesture_time:float=s.act_age
	_check(saved.second>150 and saved.second==paper.time_seconds and saved.view==paper.view_revision and saved.revision=="R18",
		"hold the actual second between marked cues")
	await create_timer(.22).timeout
	_check(s.act_age==gesture_time and paper.view_revision==saved.view and seat.last_confirmed==150,"hold preserves motion and cue history")
	_check(room.command("seat-recover") and s.paused and not room.command("pause"),"resume waits for the player exactly once")
	if not _check(await _mode("Playing") and not s.paused and seat.interruption.is_empty(),"native and original clocks resume"):return
	if not _check(seat.action("toggle") and await _mode("Paused"),"pause the original clock again"):return
	if not _check(seat.locks and await _set_stage("rehearsal") and not seat.locks,"recovery preserved the seek lock until rehearsal"):return
	if not _check(seat.action("step") and await _until(func():return seat._pending.is_empty() and seat.latest>saved.second),"next cue still works"):return
	var moment:int=seat.latest
	if not _check(seat.action("break") and seat.interruption.second==moment and moment!=seat.last_confirmed,"hold an unmarked cue"):return
	# A second interaction on the page can change the serial without changing
	# the tile, the cue or its visible time. An old hold is no longer valid.
	var held:int=paper.view_revision
	if not _check(browser.action("paper_action",{"action":"open_receipts","args":{}}) and await _until(func():return paper.view_revision>held),"original receipts open"):return
	var opened:int=paper.view_revision
	if not _check(browser.action("paper_action",{"action":"close_receipts","args":{}}) and await _until(func():return paper.view_revision>opened),"original receipts close"):return
	sent=browser.input_seq
	_check(seat.hold_changed() and room.choices()[0][0]=="seat-release" and not room.command("resume") and s.paused and paper.time_seconds==moment and browser.input_seq==sent,
		"new view of the same R18 cannot silently recover")
	_check(room.command("seat-release") and not s.paused and not seat.interruption and browser.input_seq==sent,"explicit release preserves the new view")
	await _conflicts()
	room.command("set-control")
	room.command("set-control")
	room.command("duet")
	await process_frame
	await process_frame
	_check(room.focus_seat==0 and not seat.advance_to(285,2),"invalid operator cannot submit")
	if not _check(seat.advance_to(285,1) and seat.writers.pending.actor==1 and await _confirmed(285)
		and seat.writers.edits.back().seat==1 and room.focus_seat==0,"nonfocused seat owns the requested edit"):return
	_check(not seat.advance_to(315,0) and room.command("seat-sync",0),"other operator must sync")
	if not _check(room.command("seat-discard",0) and await _confirmed(315),"synced operator discards"):return
	if not _check(browser.action("fixture_command",{"id":"restore-17"}) and await _confirmed(440),"Stean command restores original blue"):return
	_check(seat.passed and seat.writers.accepted==3 and seat.last_revision=="R17" and not seat.writers.ready(1),"complete trace retains independent seat revisions")
	room.private_take=true
	sent=browser.input_seq
	_check(not seat.action("toggle") and not seat.interrupt_take() and not seat.receipt("on set") and browser.input_seq==sent,"private takes emit no player command")
	room.private_take=false
	await _round_trip()
	_trace=seat.revision_ledger.duplicate()
	await _reopen()

func _set_stage(stage:String) -> bool:
	return room.command("seat-scoring") and await _until(func():
		return browser.last.get("options",{}).get("stage")==stage and not seat.lock_pending)

func _reopen() -> void:
	if not _check(room.command("seat-break",0) and s.paused,"hold before a player restart"):return
	browser.stop()
	_check(seat.hold_changed() and not room.command("resume") and room.command("seat-release",0) and not s.paused,
		"an offline hold can be released without claiming a resume")
	if not _check(room.command("workspace") and await _until(func():return browser.online and browser.received>0 and seat.last_confirmed==0,18000),
		"fresh player accepts its own initial serial"):return
	_check(seat.revision_ledger==[0] and not seat.passed and seat.writers.accepted==0 and seat.writers.ready(0)
		and seat.writers.ready(1) and paper.time_seconds==0,"old cue credits and operator cursors do not cross processes")

func _conflicts() -> void:
	if not _check(room.command("seat-toggle") and await _mode("Playing"),"restart playback before a conflicting edit"):return
	# Send a genuine page-level edit ahead of Hold in the same pipe batch.
	# The player should reject the stale toggle, leaving it paused at Next.
	var before:int=paper.time_seconds
	if not _check(browser.action("paper_action",{"action":"next_cue","args":{}}) and room.command("seat-break"),"race Next with a hold on the old serial"):return
	if not _check(await _mode("Paused") and paper.time_seconds>before and s.paused and seat.hold_changed() and not room.command("resume"),"stale hold cannot undo the other edit"):return
	_check(room.command("seat-release") and not s.paused,"release after a declined pause")
	if not _check(room.command("seat-toggle") and await _mode("Playing") and room.command("seat-break"),"begin a second pause"):return
	# Simulate the host's receipt timeout before the next pipe read. A late
	# packet still updates the display, but must never reopen this transaction.
	seat.tick(4.1)
	_check(await _mode("Paused") and s.paused and seat.hold_changed() and not room.command("resume"),"late pause result cannot resurrect a timed-out hold")
	_check(room.command("seat-release") and not s.paused,"timeout can be cleared without a second toggle")

func _native_receipt(fixture:String,paused:bool=false,status:String="") -> bool:
	var data=browser.last.get("native")
	return data is Dictionary and data.fixture==fixture and data.paused==paused and data.seq==seat.receipt_seq \
		and (status.is_empty() or data.status==status)

func _round_trip() -> void:
	var current_view:int=paper.view_revision
	var cursors:Array=seat.writers.seen.duplicate()
	room.command("seat-stack")
	if not _check(room.command("seat-studio") and await _until(func():return room._linked and _native_receipt(seat.STUDIO,false,"started")),"Stean displays the native launch receipt"):return
	var round_id:int=room.s.round_id
	seat.dispatch("fixture.launch",{"fixtureId":seat.STUDIO,"entry":"catalog"})
	seat.dispatch("fixture.exit",{"previousFixture":seat.SHIFT})
	_check(room.s.round_id==round_id and seat.active==seat.STUDIO,"duplicate launch and stale exit leave the take intact")
	if not _check(room.command("pause") and await _until(func():return _native_receipt(seat.STUDIO,true)),"Stean sees a native pause without waiting for motion"):return
	if not _check(room.command("resume") and await _until(func():return _native_receipt(seat.STUDIO)),"Stean sees a native resume"):return
	var outer=room.s
	if not _check(room.command("seat-shift") and await _until(func():return room.s!=outer and seat.back_stack.size()==1 and _native_receipt(seat.SHIFT,false,"started")),"open Zoo Shift from the linked studio"):return
	var stopped_at:float=outer.instant
	await create_timer(.15).timeout
	_check(outer.instant==stopped_at,"outer take is suspended")
	if not _check(room.command("seat-return") and not room.command("seat-return") and not seat.receipt("on set"),"one return per click burst and no stale status while leaving"):return
	if not _check(await _until(func():return room.s==outer and seat.back_stack.is_empty() and _native_receipt(seat.STUDIO,false,"resumed")),"restore the same studio and confirm the resumed receipt"):return
	if not _check(room.command("seat-return") and await _until(func():return not room._linked and seat.active==seat.BAY and browser.last.get("native")==null),"return from studio clears the active native receipt"):return
	seat.dispatch("native.image",{"frame":1,"accepted":true,"depth":1})
	_check(seat.return_count==0 and seat.passed and paper.view_revision==current_view and seat.last_revision=="R17" and paper.time_seconds==440,
		"nested return preserves PB-01 and ignores obsolete image receipts")
	await process_frame
	var sent:int=browser.input_seq
	_check(seat.writers.enabled and seat.writers.seen==cursors and seat.writers.accepted==3 and not room.command("seat-step",1)
		and browser.input_seq==sent,"returning does not sync the operator who missed the restore")
