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

func setup(host) -> void:
	room = host
	browser = room.browser
	browser.event.connect(dispatch)
	browser.failed.connect(_failed)
	browser.appeared.connect(_appeared)

func _failed(reason:String) -> void:
	room.notice(reason)

func _appeared() -> void:
	writers.setup(room.coop==1 and room.control_mode==2)
	room.notice("Stean is live. Tap the screen or bring it closer.")
	_need_init = true

func open() -> bool:
	if browser.problem or browser.pid<=0:
		browser.stop()
		if not browser.start(): return false
	if browser.online: browser.send({"op":"resume"})
	room.backing = "stean"
	room.s.prop = "handheld"
	room.browser_focused = true
	return true

func note(kind:String,info:Dictionary={}) -> void:
	event_log.append({"type":kind,"at":roundi(room.live_time*1000),"info":info})
	if event_log.size()>240: event_log.pop_front()

func action(id:String) -> bool:
	if id=="open": return open()
	if not browser.online:
		room.notice("The local player is warming up.")
		return false
	if BUTTONS.has(id): return advance_to(BUTTONS[id])
	match id:
		"shift","studio":
			if back_stack.size()>=4 or not returning.is_empty():
				room.notice("Go back one view before opening another.")
				return false
			if active!=BAY and recursion!=1:
				room.notice("Return to the preceding view first.")
				return false
			return browser.action("launch_fixture",{"fixtureId":SHIFT if id=="shift" else STUDIO,"entry":entries[current_entry]})
		"return": return browser.action("exit_fixture",{})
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

func paper_action(op:String,args:Dictionary={}) -> bool:
	if not browser.online or active!=BAY:
		room.notice("Return to Paper Bay first.")
		return false
	var envelope:={"action":op,"args":args}
	if writers.enabled and op in writers.WRITES and room.s.mode=="stage":
		if not writers.begin(room.focus_seat,op,Time.get_ticks_msec()):
			room.notice(writers.refusal)
			return false
		envelope.expected_revision=writers.current
	var sent:bool=browser.action("paper_action",envelope)
	if not sent:writers.cancel("Could not reach the local player.")
	return sent

func advance_to(seconds:int) -> bool:
	if locks or lock_pending or season==2 or request>=0 or seconds not in [0,115,150,165,285,315,440,450]:return false
	if not paper_action("advance_to",{"time_seconds":seconds}):return false
	request=seconds
	request_age=0.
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
	request = seconds
	request_age = 0.
	note("seek",{"seconds":seconds})
	return true

func dispatch(kind:String,d:Dictionary) -> void:
	if not room.running or room.private_active(): return
	if kind in ["paper.action","paper.result"]:
		writers.event(kind,d)
		if kind=="paper.result" and not d.get("result",{}).get("accepted",false):
			var reason:String=d.get("result",{}).get("reason","")
			if d.get("action") in ["seek_cue","advance_to"]:request=-1
			if reason=="stale_revision":room.notice("The other seat changed the view. Sync first.")
			elif d.get("action")=="next_cue":room.notice("Press Play before stepping through cues.")
			else:room.notice("That action is unavailable here. Check the current take.")
		return
	match kind:
		"fixture.launch":
			if room.route()!="stean" and not room._linked: return
			var code := str(d.get("fixtureId",""))
			if code not in [BAY,SHIFT,STUDIO]: return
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
			if d.get("accepted",false):
				last_accepted = int(d.frame)
				return_count += 1
		"native.point":
			if active==BAY or recursion==0: return
			if d.get("x") is float and d.get("y") is float:
				room.return_tap(Vector2(d.x,d.y),recursion)
		"rejected":
			note("declined")
			room.notice("Stean declined that command. Check the selected take.")

func confirm_state(data:Dictionary) -> void:
	if data.get("fixture")!="PB-01" or data.get("source")!="synthetic / offline": return
	var seconds := int(data.get("time_seconds",-1))
	if seconds<0 or seconds>480: return
	writers.observe(int(data.get("view_revision",0)))
	var raw := str(data.get("visible_fixture_text",""))
	var revision := "R18" if raw.contains("R18") else ("R17" if raw.contains("R17") else "")
	if revision.is_empty(): return
	room.paper = data
	if str(data.get("mode","")) in ["Inspect only","Fixture replay"]:
		if seconds==request:request=-1
		return
	if data.get("mode") not in ["Ready","Step mode","Playing","Paused","Complete"]:return
	if room.route()=="stean" and room.s.mode!="zoo-shift" and not room.s.replaying:
		room.s.stean_cue = mini(96,int(seconds/5.)+1)
		room.s.stean_active = revision
	if request>=0 and seconds==request: request=-1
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
	note("confirmed",{"revision":revision,"at":seconds,"cue":room.s.stean_cue,"restart":seconds<was})
	if seconds==0 or was>seconds:
		revision_ledger.clear()
		passed = false
		attempts += 1
	last_confirmed = seconds
	observed = MARKS[seconds]
	if not revision_ledger.has(seconds): revision_ledger.append(seconds)
	passed = revision_ledger==[0,115,150,285,315,440]
	if passed: room.notice("Revision trace complete. The original blue tile is back.")
	if room.route()!="stean" or active!=BAY: return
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
	if last_confirmed<0 or room.s.paused: return false
	interruption = {"owner":room.s.owner,"second":last_confirmed,"revision":last_revision,"take":room.s.takes,"act":room.s.act,"ms":roundi(room.s.act_age*1000.)}
	room.s.handle("pause","stean")
	browser.send({"op":"pause"})
	note("interrupted",interruption.duplicate())
	return true

func recover() -> bool:
	if interruption.is_empty() or not room.s.paused: return false
	if room.s.owner!=int(interruption.owner) or room.s.takes!=int(interruption.take):
		room.notice("The take changed before recovery.")
		return false
	browser.send({"op":"resume"})
	room.s.handle("resume","stean")
	if last_revision!=interruption.revision or latest!=int(interruption.second):
		if not seek(interruption.second): return false
	note("resume",interruption.duplicate())
	interruption.clear()
	return true

func receipt(status:String) -> bool:
	if room.private_active() or not browser.online: return false
	receipt_seq+=1
	return browser.receipt({"schema":SEAT,"seq":receipt_seq,"ack":browser.ack,"fixture":active,
		"scene":room.s.scene,"status":status,"paused":room.s.paused,"frame":room.live_frames,
		"operator":room.s.owner,"score":room.s.score,"revision":last_revision})

func tick(delta:float) -> void:
	if not browser.online or room.private_active(): return
	var coupled:bool=room.coop==1 and room.control_mode==2 and room.s.mode=="stage" and active==BAY
	if writers.enabled!=coupled:writers.setup(coupled)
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
	if request>=0:
		request_age+=delta
		if request_age>4:
			note("unconfirmed",{"second":request})
			request = -1
			room.notice("The cue was not confirmed. Try again.")
	if room.s.paused: return
	if queue and active==BAY and room.route()=="stean" and not room.s.blocked():
		var move:String = queue.pop_front()
		if room.s.mode=="stage" and room.s.animate(move): note("motion",{"action":move})
	if active==BAY: return
	var stamp := "%s/%s/%s/%d"%[room.s.scene,room.s.act,room.s.owner,room.s.score]
	if stamp!=_last_return:
		_last_return = stamp
		receipt(room.s.act if room.s.act else "on set")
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
