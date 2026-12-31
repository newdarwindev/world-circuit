extends Node
## The sole owner of seat commands. Wait for observable player state.
## No mailbox data, private lines, or desktop pixels on this channel.
const SEAT := "wc-seat/1"
const BAY := "paper-bay/PB-01"
const SHIFT := "world-circuit/play-shift"
const STUDIO := "world-circuit/free-studio"
const MARKS := {0:"Blue",115:"Preview",150:"Accepted",285:"Rejected",315:"Discarded",440:"Restored"}
const PERF := {0:"nod",115:"raise",150:"show-screen",285:"bow",315:"hand-over",440:"wave"}
const BUTTONS := {"blue":0,"preview":115,"accept":150,"reject":285,"discard":315,"restore":440}
const REVISIONS := {0:"R17",115:"R17",150:"R18",285:"R18",315:"R18",440:"R17"}
const COMMANDS := ["wave","bow","show-page","write","show-screen","beads","hand-over","raise","nod","read","show-deck","show-mail","switch-board","pause","resume","stop","close-a","close-b","next","play-shift","free-studio","start-meeting"]
var writers:=preload("res://floor/two_seats.gd").new()
var room
var browser
var active := BAY
var latest := -1
var last_confirmed := -1
var last_revision := ""
var request := -1
var request_age := 0.
var revision_ledger := []
var event_log := []
var attempts := 0
var passed := false
var interruption := {}
var locks := false
var lock_pending := false
var receipt_seq := 0
var return_count := 0
var return_wait := 0.
var last_picture := -1
var last_accepted := 0
var awaiting := ""
var queue := []
var current_entry := 0
var entries := ["catalog","workspace","task"]
var trigger := 0
var season := 0
var recursion := 0
var back_stack := []
var returning := {}
var rolled_back := false
var observed := ""
var _need_init := true
var _last_return := ""
var _player_pid := -1
var _view := 0
var _pending := {}
var _writers_suspended := false
var _exit_deadline := 0

func setup(host) -> void:
	room = host
	browser = room.browser
	browser.event.connect(dispatch)
	browser.failed.connect(_failed)
	browser.appeared.connect(_appeared)

func _failed(reason:String) -> void:
	_cancel_write(reason)
	room.notice(reason)

func _appeared() -> void:
	room.notice("Stean is live. Tap the screen or bring it closer.")

func _check_player() -> void:
	# The player serial starts over in each new bridge process. Opening the
	# existing player again must preserve both its run and the two seat cursors.
	if _player_pid==browser.pid:return
	_player_pid=browser.pid
	_cancel_write("The player reopened.")
	_view=0
	room.paper={}
	latest=-1
	last_confirmed=-1
	last_revision=""
	observed=""
	revision_ledger.clear()
	queue.clear()
	awaiting=""
	passed=false
	writers.setup(false)
	_writers_suspended=false
	_exit_deadline=0
	_need_init=true

func _sync_writers() -> void:
	# Nested scenes can have different controls. Returning to the same
	# PB-01 must not silently synchronize the operator who missed an edit.
	if room._linked:
		if writers.enabled:
			_writers_suspended=true
			writers.enabled=false
		return
	if _writers_suspended:
		_writers_suspended=false
		writers.enabled=true
		if writers.current!=_view:writers.last_actor=-1
		writers.observe(_view)
	var coupled:bool=room.coop==1 and room.control_mode==2 and room.s.mode=="stage" and active==BAY
	if writers.enabled!=coupled:writers.setup(coupled,_view)

func open() -> bool:
	if room.private_active() or room.s.replaying or interruption:return false
	if browser.problem or browser.pid<=0:
		browser.stop()
		if not browser.start(): return false
		_check_player()
	if browser.online: browser.send({"op":"resume"})
	room.backing = "stean"
	room.s.prop = "handheld"
	room.browser_focused = true
	return true

func note(kind:String,info:Dictionary={}) -> void:
	event_log.append({"type":kind,"at":roundi(room.live_time*1000),"info":info})
	if event_log.size()>240: event_log.pop_front()

func action(id:String) -> bool:
	if room.private_active() or room.s.replaying:return false
	if id=="release":return release_hold()
	if interruption and id!="recover":
		room.notice("Resume the held take before editing Paper Bay.")
		return false
	if id=="open": return open()
	if not browser.online:
		room.notice("The local player is warming up.")
		return false
	if _exit_deadline>Time.get_ticks_msec():return false
	if BUTTONS.has(id): return advance_to(BUTTONS[id])
	match id:
		"shift","studio":
			if _pending:
				room.notice("Wait for Paper Bay to confirm the edit.")
				return false
			if back_stack.size()>=4 or not returning.is_empty():
				room.notice("Go back one view before opening another.")
				return false
			if active!=BAY and recursion!=1:
				room.notice("Return to the preceding view first.")
				return false
			return browser.action("launch_fixture",{"fixtureId":SHIFT if id=="shift" else STUDIO,"entry":entries[current_entry]})
		"return":
			if returning or (active==BAY and not room._linked):return false
			if not browser.action("exit_fixture",{}):return false
			_exit_deadline=Time.get_ticks_msec()+4000
			return true
		"toggle": return paper_action("play_pause")
		"step": return paper_action("next_cue")
		"slips": return paper_action("open_receipts")
		"restart": return paper_action("repeat_fixture")
		"stop": return paper_action("stop_run")
		"entry":
			current_entry = (current_entry+1)%3
			return true
		"cue":
			trigger = (trigger+1)%3
			queue.clear()
			awaiting = ""
			return browser.action("cue_mode",{"value":["guided","manual","hold"][trigger]})
		"scoring":
			season = (season+1)%3
			lock_pending = true
			browser.action("lock_seek",{"locked":season==2})
			return browser.action("stage_mode",{"value":["rehearsal","preview","show"][season]})
		"stack":
			recursion = (recursion+1)%3
			return true
		"break": return interrupt_take()
		"recover": return recover()
		"match": return perform(awaiting)
		"start","hello":
			return browser.action("fixture_command",{"id":"start-meeting" if id=="start" else "wave"})
		"next":
			return browser.action("fixture_command",{"id":"next"})
	return false

func paper_action(op:String,args:Dictionary={},actor:int=-1) -> bool:
	if interruption:return false
	return _submit(op,args,actor)

func _submit(op:String,args:Dictionary,actor:int=-1,transition:String="") -> bool:
	if room.private_active() or room.s.replaying:return false
	if actor==-1:actor=room.focus_seat
	if actor not in [0,1]:return false
	if not browser.online or active!=BAY:
		room.notice("Return to Paper Bay first.")
		return false
	if _pending or _view<=0:
		room.notice("Wait for Paper Bay to confirm the current view.")
		return false
	var envelope:={"action":op,"args":args}
	if op in writers.WRITES:
		_sync_writers()
		if writers.enabled and not writers.begin(actor,op,Time.get_ticks_msec()):
			room.notice(writers.refusal)
			return false
		envelope.expected_revision=_view
	var sent:bool=browser.action("paper_action",envelope)
	if not sent:writers.cancel("Could not reach the local player.")
	elif op in writers.WRITES:
		request=int(args.get("time_seconds",-1))
		request_age=0.
		_pending={"op":op,"before":_view,"id":"","after":0,"transition":transition}
	return sent

func advance_to(seconds:int,actor:int=-1) -> bool:
	if locks or lock_pending or season==2 or request>=0 or seconds not in [0,115,150,165,285,315,440,450]:return false
	# The original player's advance_to accepts a zero-step no-op. In stage
	# view the run position survives inspection and guards all input paths.
	if room.s.mode=="stage" and seconds<=latest and not (seconds==0 and room.paper.get("mode") in ["Ready","Step mode"]):
		room.notice("That cue has already played. Choose a later cue or start a new run.")
		return false
	if not paper_action("advance_to",{"time_seconds":seconds},actor):return false
	note("run",{"at":seconds})
	return true

func seek(seconds:int) -> bool:
	if season==2 or locks or lock_pending:
		room.notice("Scored play follows the original timeline. Rehearse to seek.")
		return false
	if seconds < 0 or seconds > 475 or seconds%5: return false
	if request>=0:
		room.notice("Waiting for the active revision.")
		return false
	if not paper_action("seek_cue",{"time_seconds":seconds}): return false
	note("seek",{"seconds":seconds})
	return true

func _cancel_write(reason:String) -> void:
	writers.cancel(reason)
	request=-1
	_pending={}
	if interruption:
		interruption.phase="changed"

func _whole(value:Variant,limit:int=2147483647) -> int:
	if value is int or value is float:
		if value>=0 and value<=limit and floor(value)==value:return int(value)
	return -1

func _paper_event(kind:String,d:Dictionary) -> void:
	# Parent-page clicks share this stream. Only a matching, fenced action
	# can bind a request ID. A pipe ACK or a different result is insufficient.
	if not _pending or d.get("action")!=_pending.op:return
	var id:Variant=d.get("requestId")
	if not id is String or id.is_empty():return
	if kind=="paper.action":
		if _pending.id!="" or d.get("expected_revision")!=_pending.before:return
		if request>=0 and (not d.get("args") is Dictionary or d.args.get("time_seconds")!=request):return
		_pending.id=id
		writers.event(kind,d)
		return
	if id!=_pending.id or _pending.after>0 or not d.get("result") is Dictionary:return
	var result:Dictionary=d.result
	var serial:=_whole(d.get("view_revision"))
	if result.get("accepted")!=true or serial<=_pending.before:
		var reason:=_refusal(str(result.get("reason","")))
		_cancel_write(reason)
		room.notice(reason)
		return
	_pending.after=serial
	_pending.result=d
	_settle_write()

func _refusal(reason:String) -> String:
	match reason:
		"stale_revision":return "Paper Bay changed. Review the current view before editing."
		"close_panel_first":return "Close the receipts panel before advancing."
		"new_run_required","forward_only":return "Start a new run to revisit that cue."
		"control_unavailable":return "That control is unavailable in the current view."
	return "Paper Bay did not confirm a change. Check the current take."

func _settle_write() -> void:
	if not _pending or _pending.after==0 or _view<_pending.after:return
	var mode:String=room.paper.mode
	var transition:String=_pending.transition
	var matches:bool=_view==_pending.after
	if _pending.op=="advance_to":
		matches=matches and mode=="Paused" and room.paper.time_seconds==request
		if REVISIONS.has(request):matches=matches and _revision(room.paper)==REVISIONS[request]
	elif _pending.op=="seek_cue":
		matches=matches and mode=="Inspect only" and room.paper.time_seconds==request
	if transition:
		matches=matches and _same_take() and mode==("Paused" if transition=="hold" else "Playing")
		if transition=="resume":
			matches=matches and room.paper.time_seconds==interruption.second and _revision(room.paper)==interruption.revision
	if not matches:
		_cancel_write("Paper Bay changed before confirmation.")
		room.notice("Paper Bay changed before confirmation. Check the current view.")
		return
	# Only a confirmed matching view counts as the other operator's edit.
	writers.event("paper.result",_pending.result)
	_pending={}
	request=-1
	if transition=="hold":_save_hold()
	elif transition=="resume":_finish_hold("resume")

func dispatch(kind:String,d:Dictionary) -> void:
	if not room.running or room.private_active() or room.s.replaying:return
	_check_player()
	if kind in ["paper.action","paper.result"]:
		_paper_event(kind,d)
		return
	if interruption and kind in ["fixture.command","fixture.launch","fixture.exit","native.point"]:return
	match kind:
		"fixture.launch":
			if room.route()!="stean" and not room._linked: return
			var code := str(d.get("fixtureId",""))
			if code not in [BAY,SHIFT,STUDIO]: return
			if code==active and code!=BAY and room._linked and returning.is_empty():return
			if active!=BAY and active!=code and recursion==1 and returning.is_empty() and back_stack.size()<4:
				var previous:Dictionary=room.suspend_layer()
				if previous:back_stack.append(previous)
			active = code
			var entry:=entries.find(str(d.get("entry","")))
			if entry>=0:current_entry=entry
			last_picture = -1
			return_wait = .12
			note("launch",{"id":code,"entry":str(d.get("entry","catalog"))})
			if not returning.is_empty():
				if code==returning.code:
					room.resume_layer(returning)
					returning={}
					receipt("resumed")
				else:
					returning={}
					room.notice("The selected view changed before it resumed.")
			elif code!=BAY:
				room.from_seat("play-shift" if code==SHIFT else "free-studio")
				receipt("started")
			elif room._linked:
				room.return_from_seat()
		"fixture.exit":
			if returning or d.get("previousFixture",active)!=active:return
			if active==BAY and not room._linked:return
			_exit_deadline=0
			last_picture=-1
			if not back_stack.is_empty():
				returning=back_stack.pop_back()
				active=BAY
				current_entry=maxi(0,entries.find(returning.entry))
				if not browser.action("launch_fixture",{"fixtureId":returning.code,"entry":entries[current_entry]}):
					back_stack.append(returning)
					returning={}
					room.notice("The previous workspace could not reopen.")
				return
			active = BAY
			room.return_from_seat()
			note("exit")
		"fixture.command":
			if room.route()!="stean" and active==BAY: return
			var id := str(d.get("id",""))
			if d.has("nonce"):
				if room.cues.echo(room,id,int(d.nonce)):note("command",{"id":id})
				return
			if id in COMMANDS:
				room.from_seat(id)
				note("command",{"id":id})
			elif id in ["apply-18","discard-19","restore-17"]:
				advance_to({"apply-18":150,"discard-19":315,"restore-17":440}[id])
		"paper.state":
			if d.get("state") is Dictionary: confirm_state(d.state)
		"options.change":
			var opts:Dictionary = d.get("options",{})
			var fired := ["guided","manual","hold"].find(opts.get("cueMode"))
			var mode := ["rehearsal","preview","show"].find(opts.get("stage"))
			if fired>=0: trigger=fired
			if mode>=0 and mode!=season:
				season=mode
				lock_pending=true
				browser.action("lock_seek",{"locked":season==2})
		"native.image":
			if active!=BAY and d.get("accepted",false) and d.get("frame")==last_picture and last_picture>last_accepted:
				last_accepted = int(d.frame)
				return_count += 1
		"native.point":
			if active==BAY or recursion==0: return
			if d.get("x") is float and d.get("y") is float:
				room.return_tap(Vector2(d.x,d.y),recursion)
		"rejected":
			note("declined")
			room.notice("Stean declined that command. Check the selected take.")

func _revision(data:Dictionary) -> String:
	var raw:=str(data.get("visible_fixture_text",""))
	return "R18" if raw.contains("R18") else ("R17" if raw.contains("R17") else "")

func confirm_state(data:Dictionary) -> void:
	if room.private_active() or room.s.replaying:return
	if data.get("fixture")!="PB-01" or data.get("source")!="synthetic / offline": return
	var serial:=_whole(data.get("view_revision"))
	if serial<=0 or serial<_view:return
	var seconds:=_whole(data.get("time_seconds"),480)
	if seconds<0:return
	if not data.get("visible_fixture_text") is String:return
	if data.get("mode") not in ["Ready","Step mode","Playing","Paused","Complete","Inspect only","Fixture replay","Stopped"]:return
	var revision:=_revision(data)
	if revision.is_empty(): return
	# A focus/scroll update can share a serial, but cannot replace the
	# selected cue, mode or revision with an older snapshot.
	if serial==_view:
		if data.mode!=room.paper.mode or data.visible_fixture_text!=room.paper.visible_fixture_text:return
		if seconds<room.paper.time_seconds or int(seconds/5.)!=int(room.paper.time_seconds/5.):return
	_view=serial
	writers.observe(serial)
	room.paper = data
	_settle_write()
	if data.mode in ["Inspect only","Fixture replay","Stopped"]:return
	if room.route()=="stean" and room.s.mode!="zoo-shift" and not room.s.replaying:
		room.s.stean_cue = mini(96,int(seconds/5.)+1)
		room.s.stean_active = revision
	if room.s.mode=="zoo-shift" or room.s.replaying:return
	if latest==seconds and last_revision==revision: return
	var was := latest
	latest = seconds
	last_revision = revision
	if not MARKS.has(seconds) or revision!=REVISIONS[seconds]: return
	if seconds>0 and data.get("mode") not in ["Playing","Paused","Complete"]:return
	var caption := str(data.get("caption","")).to_lower()
	if seconds==285 and not (caption.contains("reject") and caption.contains("r19")): return
	if seconds==315 and not (caption.contains("discard") and caption.contains("r19")): return
	note("confirmed",{"revision":revision,"at":seconds,"cue":room.s.stean_cue,"restart":seconds<was,"view":serial})
	if seconds==0 or was>seconds:
		revision_ledger.clear()
		passed = false
		attempts += 1
	last_confirmed = seconds
	observed = MARKS[seconds]
	if not revision_ledger.has(seconds): revision_ledger.append(seconds)
	passed = revision_ledger==[0,115,150,285,315,440]
	if passed: room.notice("Revision trace complete. The original blue tile is back.")
	if room.route()!="stean" or active!=BAY or interruption: return
	var motion:String = PERF[seconds]
	if trigger == 0:
		if seconds in [150,285,315,440]: _enqueue(motion)
	elif trigger == 1: _enqueue(motion)
	else:
		awaiting = motion
		room.notice("Match the cue with “"+awaiting.replace("-"," ")+"”.")

func _enqueue(id:String) -> void:
	if queue.size()<12 and not id.is_empty(): queue.append(id)

func perform(id:String) -> bool:
	if awaiting.is_empty() or id!=awaiting or room.s.paused: return false
	_enqueue(id)
	awaiting = ""
	return true

func interrupt_take() -> bool:
	if room.private_active() or room.s.replaying or room.s.paused or interruption:return false
	if not browser.online or active!=BAY or room.route()!="stean" or room.s.mode!="stage":return false
	if _pending or writers.pending or _view<=0 or room.paper.get("mode") not in ["Playing","Paused","Ready","Step mode","Complete"]:
		room.notice("Return to the run and wait for the current cue before holding.")
		return false
	# Bridge pause freezes screenshots only. Stop the actual PB-01 clock
	# with a fenced toggle and wait for the Paused state before saving.
	var playing:bool=room.paper.mode=="Playing"
	if playing and not _submit("play_pause",{},-1,"hold"):return false
	interruption={"phase":"holding","playing":playing,"owner":room.s.owner,"round":room.s.round_id,
		"take":room.s.takes,"act":room.s.act,"ms":roundi(room.s.act_age*1000.)}
	room.s.handle("pause","stean")
	if not playing:_save_hold()
	return true

func _save_hold() -> void:
	interruption.phase="held"
	interruption.second=int(room.paper.time_seconds)
	interruption.revision=_revision(room.paper)
	interruption.view=_view
	note("interrupted",interruption.duplicate())
	room.notice("Holding %s at %02d:%02d."%[interruption.revision,int(interruption.second/60.),interruption.second%60])

func _same_take() -> bool:
	return not interruption.is_empty() and room.s.paused and active==BAY and room.route()=="stean" \
		and room.s.round_id==interruption.round and room.s.owner==interruption.owner \
		and room.s.takes==interruption.take and room.s.act==interruption.act \
		and roundi(room.s.act_age*1000.)==interruption.ms

func hold_changed() -> bool:
	if not interruption:return false
	if interruption.phase=="changed" or not browser.online or not _same_take():return true
	return interruption.phase=="held" and (interruption.view!=_view or interruption.second!=room.paper.time_seconds or interruption.revision!=last_revision)

func recover() -> bool:
	if not interruption or room.private_active() or room.s.replaying:return false
	if hold_changed():
		room.notice("The held view changed. Use the current view or return Home.")
		return false
	if interruption.phase!="held":
		room.notice("Waiting for Paper Bay to confirm playback.")
		return false
	if interruption.playing:
		if not _submit("play_pause",{},-1,"resume"):return false
		interruption.phase="resuming"
	else:_finish_hold("resume")
	return true

func release_hold() -> bool:
	if room.private_active() or room.s.replaying or not hold_changed():return false
	queue.clear()
	awaiting=""
	_finish_hold("released")
	return true

func _finish_hold(kind:String) -> void:
	if room.s.paused:room.s.handle("resume","stean")
	note(kind,interruption.duplicate())
	interruption.clear()

func receipt(status:String) -> bool:
	if room.private_active() or room.s.replaying or not browser.online or not room._linked:return false
	if _exit_deadline>Time.get_ticks_msec():return false
	receipt_seq+=1
	var sent:bool=browser.receipt({"schema":SEAT,"seq":receipt_seq,"ack":browser.ack,"fixture":active,
		"scene":room.s.scene,"status":status,"paused":room.s.paused,"frame":room.live_frames,
		"operator":room.s.owner,"score":room.s.score,"revision":last_revision})
	if sent:_last_return=_return_stamp()
	return sent

func _return_stamp() -> String:
	return "%s/%s/%s/%s/%d/%s"%[active,room.s.scene,room.s.act,room.s.owner,room.s.score,room.s.paused]

func tick(delta:float) -> void:
	if not browser.online or room.private_active() or room.s.replaying:return
	_check_player()
	_sync_writers()
	writers.step(Time.get_ticks_msec())
	if browser.last.get("paper") is Dictionary:
		confirm_state(browser.last.paper)
	if browser.last.has("seekLocked"):
		locks = bool(browser.last.seekLocked)
		if locks==(season==2): lock_pending=false
	if _need_init:
		_need_init = false
		browser.action("stage_mode",{"value":["rehearsal","preview","show"][season]})
		browser.action("lock_seek",{"locked":season==2})
	if _pending:
		request_age+=delta
		if request_age>4:
			note("unconfirmed",{"second":request})
			_cancel_write("No receipt arrived.")
			room.notice("No receipt arrived. Check the current view before trying again.")
	if _exit_deadline>Time.get_ticks_msec():return
	if active!=BAY and room._linked and _return_stamp()!=_last_return:
		receipt(room.s.act if room.s.act else "on set")
	if room.s.paused: return
	if queue and active==BAY and room.route()=="stean" and not room.s.blocked():
		var move:String = queue.pop_front()
		if room.s.mode=="stage" and room.s.animate(move): note("motion",{"action":move})
	if active==BAY: return
	return_wait -= delta
	if return_wait>0 or room.live_frames<4: return
	return_wait = .20 if recursion else 1.
	if DisplayServer.get_name()=="headless" or not room.is_visible_in_tree(): return
	# The program camera excludes the private UI. The second live level uses a
	# second camera with no interactive return at level three.
	var depth := 2 if recursion==2 else 1
	if depth==1 and recursion==0 and last_picture>0: return
	var image:Image = room.program.get_texture().get_image()
	if browser.return_picture(image,room.live_frames,depth): last_picture=room.live_frames

func close() -> void:
	room = null
	browser = null
