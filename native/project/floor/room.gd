extends "res://floor/studio.gd"
## The public-facing scene coordinates independent actors. State belongs to the
## game, the approved local chair or the private mailbox, never all three.
const Seat = preload("res://floor/workstation.gd")
const Gallery=preload("res://floor/gallery.gd")
var gallery:Gallery
var relay:=preload("res://floor/public_relay.gd").new()
var tape:=preload("res://floor/relay_tape.gd").new()
var relay_count:=0
var relay_tick:=-1
var _rendering_modes:=[]
const Journal = preload("res://floor/ledger.gd")
const Voice = preload("res://floor/voice.gd")
const Speech = preload("res://floor/speech.gd")
const MailPanel = preload("res://floor/mail_panel.gd")
const Pair := ["lion","eagle","fox","cat"]
const TRIGGERS := ["Confirmed","Cue script","Gesture"]
const SEEK := ["Rehearsal","Free seek","Scored"]
const VIEW := ["Separate","Picture in picture","Two seats"]
const COVER := ["Cover A","Enlarge B","Receiver"]
const DEVICE := ["Live","Still when away","Native"]
const TOUCH := ["Tap + lens","Front view","Point + press"]
const CONTROL := ["Pass control","One operator","Two operators"]
const DEPTH := ["Thumbnail","Back stack","Two levels"]
const COUCH := ["Solo","Two seats","Witness"]
const TARGET := ["Focused","Named","Seat"]
const PATH_ROOT := "local-inputs/"
const REVEAL := ["card-a","ask-dot","explain-card","paper","read-card","quiet-take"]
var seat := Seat.new()
var screens := preload("res://floor/screen_room.gd").new()
var circuit_input := preload("res://floor/circuit_input.gd").new()
var conduit := preload("res://partners/conduit_desk.gd").new()
var proposals := preload("res://partners/proposal_desk.gd").new()
var teammate := preload("res://floor/solo_partner.gd").new()
var assisted := {}
var partner_context := ""
const Inbound=preload("res://partners/inbound.gd")
var inbound:Dictionary={}
var _seat_timeout:=0.
var desk := preload("res://floor/desk_link.gd").new()
var coach:=preload("res://floor/rehearsal_coach.gd").new()
var ledger := Journal.new()
var _player_journal:Journal
var _demo_wait := 0.
var _demo_submitted := false
var demo_skips := []
var _demo_settings:Dictionary = {}
var voice := Voice.new()
var cues:=preload("res://floor/cue_desk.gd").new()
var speech := Speech.new()
var mail:MailPanel
var mailbox:SubViewport
var hud
var panel := ""
var activity := ""
var origin_data := ""
const Lines = preload("res://floor/line_cards.gd")
var line_panel:=Lines.new()
var choice_mode := false
var take_page := 0
var permissioned_voice := false
var message := ""
var message_time := 0.
var message_hue := 0
var notes := []
var scheduled := ""
var wait_for := 0.
var demo := false
var demo_clock := 0.
var demo_step := -1
var demo_cycle := 0
var demo_seen := {}
var private_take := false
var checked_take := false
const TakeReader = preload("res://partners/take_reader.gd")
var private_mail := false
var synthetic_mail := false
var fleet:=preload("res://floor/fleet_exercise.gd").new()
var aim_mode := 0
var control_mode := 0
var coop := 0
var speech_target := 0
var operator_seat := 0
var focus_seat := 0
var input_device := {}
var pending_confirm := ""
var target_stage := ""
var options := []
var held_keys := {}
var aim := [Vector2(.5,.5),Vector2(.61,.5)]
var magnify := false
var direct_focus := false
var presenter := false
var verification := false
var stage_age := 0.
var current_event := 0
var round_started := false
var returned := false
var library_path := ""
var captions := true
var credit := false
var air:=preload("res://floor/air_check.gd").new()
var action_mode := "stage"
var entered_from := ""
var gates:Dictionary = {}
var _crew := false
var _busy_move := false
var _linked := false
var _frame_budget := 0.
var _overruns := 0
var level := 0
var auto_detail := true
var _last_cmd := ""
var _prior_mode := ""
var _shared_prop := {}
var lines:Dictionary = {}
var _outro := false
var _interview_opening := false
var _activity_age := 0.
var _known_scene := ""
var _queued_scene := ""
var _scene_label := ""
var _track := "first"
var _speaker_line := ""
var desk_input:=preload("res://floor/desk_input.gd").new()
var _played_score := false
var _joystick := [Vector2.ZERO,Vector2.ZERO]
var _focus_key := ""
var _rebinding := ""
var binding := {"camera":KEY_C,"pause":KEY_P,"workspace":KEY_W,"lens":KEY_F,"mic":KEY_V,"panel":KEY_TAB,"confirm":KEY_ENTER}

func _ready() -> void:
	Input.joy_connection_changed.connect(_pad_connection)
	var args := OS.get_cmdline_user_args()
	verification = "--qa" in args
	var returning:=Engine.has_meta("wc_back_from_arcade")
	demo = "--showcase" in args and not returning
	library_path=ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().get_base_dir().path_join(PATH_ROOT)
	permissioned_voice = not verification and not demo and bool(ProjectSettings.get_setting("audio/driver/enable_input",false))
	build_set("--lite" in args or "--low" in args)
	if not demo:ledger.setup(verification)
	relay.setup(verification)
	add_child(seat)
	seat.setup(self)
	add_child(voice)
	add_child(speech)
	speech.output_muted = true
	voice.command.connect(spoken)
	voice.recovery.connect(_recovery)
	voice.routed_by_host=true
	_install_ui()
	conduit.setup(hud)
	proposals.setup(hud)
	screens.setup(self,lite)
	projection_desk=screens
	_load_controls()
	if demo:
		set_demo(true)
	elif returning:
		Engine.remove_meta("wc_back_from_arcade")
		enter("opening")
		panel="menu"
	elif "--shift" in args: enter("zoo-shift")
	elif "--open-studio" in args: enter("stage")
	elif "--stean" in args:
		enter("stage")
		open_seat()
		if args.has("--stean-entry") or args.has("--stean-fixture"):
			inbound=Inbound.parse(args)
			if not inbound.accepted:
				notice("Workshop selection was invalid. Choose a local fixture.",4.)
				inbound={}
	elif "--director" in args: enter("director-cut")
	else: enter("opening")
	update_set(.016)
	if args.has("--observer") and not demo and not returning:open_gallery(true)

func _install_ui() -> void:
	var Switcher:Script = load("res://floor/switcher.gd")
	hud=Switcher.new()
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.room=self

func private_active() -> bool:
	return private_take or private_mail

func notice(label:String,seconds:float=2.8) -> void:
	message=label
	message_time=seconds

func enter(which:String,carry:bool=false) -> void:
	air.reset()
	circuit_input.clear(self)
	if tape.active:tape.finish()
	rushes.reset(board)
	desk.online_evidence.clear()
	relay_count=0
	relay_tick=-1
	screens.end()
	if private_active(): close_private()
	if not verification and not demo and ledger.enabled: ledger.finish(s)
	if not carry:
		_shared_prop.clear()
		seat.interruption.clear()
	else:
		_shared_prop={"id":original_deck_id,"owner":str(s.cast[s.owner]),"revision":s.stean_active,"handoffs":s.handover_count,"kind":s.prop,"angle":s.shot}
	seat.queue.clear()
	seat.awaiting=""
	seat.request=-1
	if not _linked: seat.back_stack.clear()
	_back_to_room()
	speech.stop()
	voice.stop()
	cues.reset(self)
	s.replaying=false
	s.setup("stage" if which=="opening" else which,314159)
	if s.mode=="stage": s.cast=Pair.duplicate()
	if carry:
		s.prop=_shared_prop.kind
		s.owner=clampi(s.cast.find(_shared_prop.owner),0,1)
		s.stean_active=_shared_prop.revision
		s.flags["carried_revision"]=_shared_prop.revision
		s.flags["carried_handoffs"]=_shared_prop.handoffs
	backing=""
	written=false
	cut_now=true
	in_booth=false
	choice_mode=false
	_interview_opening=false
	_outro=false
	activity=which
	stage_age=0.
	_activity_age=0.
	_known_scene=""
	partner_context=""
	assisted={}
	message_time=0.
	_played_score=false
	if which=="opening":
		in_booth=true
		take.start_meeting()
		_interview_opening=true
		s.cast=Pair.duplicate()
		s.prop="tablet"
		s.owner=0
		s.active_role=0
		s.animate("nod","",0)
	if not demo and which=="director-cut" and ledger.friendship:
		s.flags["recognition"]=true
	ledger.begin(s,not demo and not in_booth and not _linked)
	if not demo and ledger.recovered: notice("Restored the previous local copy.")

func _back_to_room() -> void:
	line_panel=Lines.new()
	choice_mode=false
	panel=""
	magnify=false
	direct_focus=false
	browser_focused=false
	take_page=0
	pending_confirm=""
	options=[]
	target_stage=""
	_rebinding=""

func _load_controls() -> void:
	if verification or demo:return
	var config := ConfigFile.new()
	if config.load("user://meeting-controls.cfg")==OK:
		for cmd in binding:
			var key:Variant=config.get_value("keys",cmd,binding[cmd])
			if key is int and key>0: binding[cmd]=key
		credit=config.get_value("access","credit",false)==true
		captions=config.get_value("access","captions",true)==true
		freeze_motion=config.get_value("access","quiet",false)==true

func save_controls() -> void:
	if verification or demo:return
	var config:=ConfigFile.new()
	for cmd in binding:config.set_value("keys",cmd,binding[cmd])
	config.set_value("access","credit",credit)
	config.set_value("access","captions",captions)
	config.set_value("access","quiet",freeze_motion)
	config.save("user://meeting-controls.cfg")

func _process(delta:float) -> void:
	if not running:return
	if panel=="shield":
		hud.queue_redraw()
		return
	if gallery:
		gallery.advance(delta)
		if gallery.left:close_gallery()
		return
	if panel=="duel-brief":
		message_time=0.
		hud.queue_redraw()
		return
	if screens.kind=="arcade" and screens.arcade.at_hub:
		circuit_input.clear(self)
		screens.end()
		_back_to_room()
		panel="screen-room"
		message_time=0.
	desk_input.frame(self)
	message_time=maxf(0,message_time-delta)
	screens.hold(s.paused or (screens.kind=="arcade" and (s.act=="hand-over" or not panel.is_empty())))
	circuit_input.frame(self)
	if not s.paused:
		stage_age+=delta
		_activity_age+=delta
	if in_booth and not s.paused: take.advance(delta)
	var viewing := ledger.playback
	ledger.advance(s,delta)
	if viewing and not ledger.playback:
		notice(ledger.last_error if ledger.last_error else "Playback complete. No extra result awarded.")
	if not s.paused and not s.replaying: _run_story(delta)
	if private_mail and fleet.active():fleet.advance(self)
	if not private_active() and not s.replaying:
		seat.tick(delta)
		if inbound:
			_seat_timeout+=delta
			if browser.online and panel=="stean" and browser.received>0 and not browser.problem:
				seat.current_entry=seat.entries.find(inbound.entry)
				if seat.action(inbound.fixture):inbound={}
			if _seat_timeout>15 or browser.problem:
				notice("The local fixture could not launch. Choose the scene to rehearse here.",4.)
				inbound={}
		if not s.shift.rehearsal_mode:desk.tick(self)
	nested_return=_linked
	split=feed_layout==2 or coop==1 or paired_window()
	voice.set_focus(focus_seat,"deck" if route()=="stean" else "screen",seat.season==2 or s.mode in ["director-cut","zoo-shift"])
	voice.set_suppressed(speech.speaking or s.act=="beads" or s.flags.has("bead_count") or demo or private_active() or ledger.playback or s.replaying)
	cues.clock_step(self,Time.get_ticks_msec())
	voice.step(delta)
	_aim_input(delta)
	mouth_sample=speech.mouth_cue()
	update_set(delta)
	if tape.active:
		if not permit_tape():tape.finish()
		elif not s.paused:
			tape.advance(s)
			if tape.issue:notice(tape.issue,4.)
	if demo and not s.paused: _showcase(delta)
	if auto_detail and not verification: _budget(delta)
	if hud: hud.queue_redraw()

func _budget(dt:float) -> void:
	if stage_age<2.:return
	_frame_budget+=dt
	if dt>.016667: _overruns+=1
	if _frame_budget>=3.:
		# Change quality only for sustained pressure. This is not an FPS waiver.
		if _overruns>=105 and level<2:
			level+=1
			set_detail(level)
		_overruns=0
		_frame_budget=0.

func _run_story(dt:float) -> void:
	if _known_scene!=s.scene:
		_known_scene=s.scene
		_activity_age=0.
		if not panel and s.scene=="ask-dot" and s.card_compare: panel="compare"
		if s.scene in ["read-card","notes-show"] and not demo: s.shot=0
		if s.scene in ["last","prayer"]: speech.stop()
		if s.scene=="first-look" and cover_mode==2: s.shot=0
		if s.scene=="quiet-take" and s.spoken: speech.say("eagle",s.spoken.get_slice("): ",1))
		if s.scene=="witness":cut_now=true
		if s.scene=="result" or s.scene=="shift-end":
			if not demo and ledger.finish(s):
				_played_score=true
				if ledger.last_error: notice(ledger.last_error,4.)
			if _linked: seat.receipt("completed")
		if s.scene=="relay" and s.shift.track==0:
			returned=false
	if s.mode=="director-cut" and s.flags.get("recognition") and s.scene=="invite" and s.takes==0:
		s.animate("wave","",1)
	if scheduled:
		wait_for-=dt
		if wait_for<=0. and not s.blocked():
			var next:=scheduled
			scheduled=""
			command(next,focus_seat,"queue")

func open_take(type:String) -> bool:
	if tape.active:tape.finish()
	screens.end()
	if demo:return false
	if private_active(): close_private()
	if type in ["practice","question"]:
		var candidate:=Interview.new()
		var kind:="take" if type=="practice" else "question"
		var shelf:=library_path.path_join("roleplay")
		var checked:=shelf.path_join("verified")
		checked_take=false
		if DirAccess.dir_exists_absolute(checked):
			var reader:=TakeReader.new()
			if not reader.setup(checked.path_join(kind+".json"),kind):
				notice("Local review required. "+reader.status.capitalize(),4.)
				return false
			candidate=reader.interview
			checked_take=reader.integrity_ok
		elif not candidate.setup(shelf.path_join(kind+".json")):
			notice("That reviewed take is available only in its local library.",4.)
			return false
		_end_bridge()
		take=candidate
		private_take=true
	else:
		if type=="tutorial": take.start_tutorial()
		else: take.start_meeting()
	s.setup("stage")
	s.cast=Pair.duplicate()
	s.prop="tablet"
	s.owner=0
	s.active_role=0
	ledger.begin(s,false)
	in_booth=true
	_interview_opening=type=="meeting"
	activity=type
	choice_mode=false
	take_page=0
	panel="prologue" if private_take else ""
	backing=""
	_outro=false
	_speaker_line=""
	return true

func duet_action(id:String,who:int)->bool:
	if not in_booth or s.paused or demo or not take or panel=="shield":return false
	if id=="open":
		if private_take and not checked_take:
			notice("A reviewed take is required for two-role rehearsal.")
			return false
		if not take.stage_duet():return false
		speech.stop()
		_back_to_room()
		take_page=0
		_outro=false
		return true
	if not take.duet_mode:return false
	if id=="normal":
		speech.stop()
		take.leave_duet()
		take_page=0
		_outro=false
		_back_to_room()
		return true
	var playing:=take.duet.snapshot()
	if who not in [0,1] or (coop==1 and playing.actor>=0 and who!=playing.actor and id!="restart-take"):
		notice("That speaker belongs to the other seat.")
		return false
	if id=="take-turn" and speech.speaking:
		notice("Let the line finish before accepting it.")
		return false
	if not take.operate_duet(id):return false
	if message in ["That speaker belongs to the other seat.","Let the line finish before accepting it."]:notice("",0.)
	take_page=0
	speech.stop()
	var turn:=take.snapshot()
	if id.begins_with("cue-"):
		s.active_role=turn.actor
		if not s.blocked():s.animate("nod","",turn.actor)
		speech.say(s.cast[turn.actor],turn.line,private_take)
	if id=="retry-turn":notice("Same words, another take.")
	if turn.finished:
		_outro=true
		if private_take:panel="epilogue"
	elif id=="restart-take":_outro=false
	return true

func duet_controls()->Array:
	var view:=take.duet.snapshot()
	var actions:=[]
	if view.finished:return [["duet-restart-take","Repeat duet"],["duet-normal","Standard cues"],["start-meeting","Check evidence"]]
	var who:String="Lion" if view.actor==0 else "Eagle"
	var key:String="cue-interviewer" if view.actor==0 else "cue-you"
	if view.role=="OMITTED":
		actions.append(["duet-take-turn","Continue past omission"])
	elif not view.cued:
		actions.append(["duet-"+key,"Cue "+who])
	else:
		if not take.snapshot().speaking and not speech.speaking:actions.append(["duet-take-turn","Accept "+who])
		actions.append(["duet-retry-turn","Retry line"])
	if take.line_page(take_page,188).next_offset>=0 or take_page:actions.append(["take-more","More text"])
	actions.append(["duet-normal","Standard cues"])
	return actions

func _perform_line(action:String) -> bool:
	if not in_booth:return false
	if take.duet_mode and action!="more":return false
	if action=="choose":
		if panel=="lines" or choice_mode:
			_back_to_room()
			return true
		if take.snapshot().speaking:return false
		line_panel=Lines.new()
		if not line_panel.setup(take.alternatives(),760.,510.,hud.regular):
			notice("There is no following turn to choose.")
			return false
		choice_mode=true
		panel="lines"
		return true
	if action=="more":
		var view:=take.line_page(take_page,188)
		take_page=maxi(0,int(view.next_offset))
		return true
	if action=="next" and take.snapshot().speaking:
		take.handle("pause")
	if action.begins_with("exact-"):
		if not take.select_line(action):
			notice("That line belongs to a different turn. Try the other reply.")
			return false
		_back_to_room()
	elif not take.handle(action):return false
	var turn:=take.snapshot()
	if action=="pause":
		speech.stop()
		return true
	if turn.finished:
		speech.stop()
		_outro=true
		panel="epilogue" if private_take else ""
		return true
	if action!="cue":
		take_page=0
		speech.stop()
	if action in ["next","select-next","previous","restart"] or action.begins_with("exact-"): take.handle("cue")
	var role:=int(turn.actor)
	s.active_role=role
	if turn.role!="OMITTED":
		if not s.blocked(): s.animate("nod","",role)
		speech.say(s.cast[role],turn.line,private_take)
	return true

func _end_bridge() -> void:
	air.reset()
	screens.end()
	if browser.pid>0: browser.stop()
	seat.active=seat.BAY
	seat.queue.clear()
	seat.awaiting=""
	seat.back_stack.clear()
	seat.returning={}
	_linked=false
	seat.last_picture=-1
	seat.interruption.clear()
	seat.request=-1
	seat.latest=-1
	seat.last_revision=""
	saved_view=null
	_back_to_room()

func open_mail(rehearsal:=false) -> bool:
	if tape.active:tape.finish()
	if demo:return false
	if private_active(): close_private()
	circuit_input.clear(self)
	magnify=false
	screens.end()
	_end_bridge()
	speech.stop()
	s.setup("stage")
	s.cast=Pair.duplicate()
	s.owner=0
	s.prop="tablet"
	in_booth=false
	ledger.begin(s,false)
	private_mail=true
	synthetic_mail=rehearsal
	mail=MailPanel.new()
	mailbox=_panel(mail)
	mail_face=mailbox.get_texture()
	backing="mail"
	activity="mail"
	mail.settled.connect(_mail_updated)
	mail.start(rehearsal)
	panel="mail"
	return true

func _mail_updated(op:String,ok:bool) -> void:
	if not private_mail or not ok: return
	if fleet.active():
		if op=="read" and not s.blocked():s.animate("read","",s.owner)
		return
	if op=="submit":
		notice("Reply submitted to the exercise mailbox. Delivery and receipt remain unknown.",5.)
		if not s.blocked(): s.animate("hand-over")
	elif op=="select" and not s.blocked(): s.animate("show-screen")
	elif op=="focus" and not s.blocked(): s.animate("read")

func close_private() -> void:
	fleet.reset()
	voice.stop()
	cues.reset(self)
	speech.stop()
	if mail:
		mail.close()
		mail_face=null
		if mailbox:
			mailbox.render_target_update_mode=SubViewport.UPDATE_DISABLED
			mailbox.queue_free()
			mailbox=null
		mail=null
	private_mail=false
	synthetic_mail=false
	if private_take:
		take.duet.clear()
		take=Interview.new()
	private_take=false
	checked_take=false
	in_booth=false
	_back_to_room()
	backing=""
	_last_cmd=""
	options=[]
	_speaker_line=""

func open_seat() -> bool:
	if tape.active:tape.finish()
	screens.end()
	if private_active(): close_private()
	if s.mode!="stage" or in_booth:
		enter("stage",true)
	panel="stean"
	activity="stean"
	return seat.open()

func from_seat(action:String,who:int=-1) -> bool:
	var named:=who!=-1
	if who==-1:who=focus_seat
	if who not in [0,1] or private_active() or action not in seat.COMMANDS:return false
	if action in ["start-meeting","play-shift","free-studio"]:
		_linked=true
		entered_from=seat.entries[seat.current_entry]
		enter({"start-meeting":"director-cut","play-shift":"zoo-shift","free-studio":"stage"}[action],true)
		backing=""
		panel=""
		if action=="free-studio":
			s.cast=Pair.duplicate()
			s.prop="handheld"
			s.owner=0
			s.animate("wave","",0)
		notice("Launched via "+entered_from+". Open Stean or use Back to return.")
		return true
	elif action=="next" and s.mode!="stage":
		var row:=s.choices()
		return not row.is_empty() and command(row[0][0],who,"fixture")
	return command(action,who,"voice" if named else "fixture")

func paired_window() -> bool:
	return _linked and entered_from=="workspace" and browser.online and not private_active()

func return_from_seat() -> void:
	_linked=false
	enter("stage",true)
	open_seat()
	notice("Back in Stean. The original fixture is still here.")

func return_tap(uv:Vector2,depth:int) -> void:
	if private_active() or depth==0:return
	var hit:=world_click(uv)
	if hit.get("where")=="deck" and route()=="stean":
		notice("End of live view. Return one level to operate this screen.")
	elif hit.get("where") in ["deck","wall"]:
		command("inspect",focus_seat,"return")
	else:
		command("camera",focus_seat,"return")

func title_text() -> String:
	if in_booth:
		if activity=="question":return "One question"
		if private_take:return "Interview room"
		if activity=="tutorial":return "Cue practice"
		return "The amber edit"
	if private_mail and fleet.active():return fleet.EPISODES[fleet.slot].name
	if private_mail:return "Fleet Workbench"
	if activity=="stean":return "Paper Bay"
	if s.scene=="result":return "That’s a wrap"
	if s.mode=="director-cut":return ["On the record","The amber edit","Stay on air","The handoff","Ferry 7","Field notes","Final take"][s.beat]
	return s.title()

func subtitle_text() -> String:
	if screens.kind=="arcade":return "ON SET   /   "+screens.headline.to_upper()
	if screens.opened:return "PROJECTION   /   "+screens.headline.to_upper()
	if s.mode=="stage" and activity=="stage":return "MEETINGS LAB   /   OPEN STUDIO"
	if in_booth and take.duet_mode:return ("ROLEPLAY DESK" if private_take else "REHEARSAL")+"   /   TWO ROLES"
	if in_booth:return "ROLEPLAY DESK" if private_take else "MEETINGS LAB   /   04"
	if synthetic_mail:return "GNUS   /   FICTIONAL EXERCISE"
	if private_mail:return "FLEET MAIL   /   LOCAL"
	if activity=="stean":return "STEAN   /   PB-01"
	if s.mode=="director-cut":return "DIRECTOR’S CUT   /   %02d"%[s.beat+1]
	if s.mode=="zoo-shift" and s.shift.rehearsal_mode:return "ZOO SHIFT   /   PRACTICE"
	if s.mode=="zoo-shift":return "ZOO SHIFT   /   %02d"%[s.shift.track+1]
	return "DIRECTOR’S CUT   /   PRACTICE"

func cue_text() -> String:
	if seat.interruption:
		if seat.hold_changed():return "The held view changed. Continue with the current Paper Bay view or return Home."
		if seat.interruption.get("phase","")!="held":return "Waiting for Paper Bay to confirm the player state."
		return "The player and the cast are on hold. Resume the confirmed take when ready."
	if screens.kind=="take":
		if screens.screening.ended():return "Take complete. Watch again, pass the recording or choose another scene."
		return screens.status()+"   /   The inner camera follows the recorded performance."
	if screens.kind=="arcade":
		if screens.arcade.trouble:return screens.arcade.trouble
		if s.act=="hand-over":return "Game paused for the pass. The new player can take over when the device lands."
		if screens.paused:return "The game is on hold. Select Play to continue."
		if screens.arcade.complete():return screens.arcade.outcome()+"   /   Try again or choose a game in Sources."
		if not screens.arcade.ready_for_input():return screens.status()
		if circuit_input.focused:return "You control the game. Press Esc, F2 or pad Back to return to the studio."
		if magnify:return "Tap the game to play. Reduce returns to the set."
		return "Tap the game to play. Enlarge the view to see small controls."
	if s.mode=="zoo-shift" and s.shift.rehearsal_mode:
		if s.scene=="shift":return "Unscored rehearsal. Use local cues without the browser. Progress stays here."
		if s.scene=="raid" and s.shift.waiting:return "Confirm the practice cue before the three-second timer runs out."
		if s.scene=="shift-end":return "Practice complete. No results or receipts were saved."
	if s.flags.has("bead_count"):
		return "A quiet count   ·   %d of 27. No score or time limit."%int(s.flags.bead_count)
	if s.act=="write" and s.cast[0]=="ganesha":return "Ganesha   ·   "+LineActing.notes_caption(s.amount())
	if s.act=="beads":
		return "A moment of silence   ·   %d of 5"%mini(5,1+floori(s.amount()*5))
	if in_booth:
		if _outro:return "Now check the evidence in the meeting log."
		return take.line_page(take_page,188).text
	if private_mail:
		if fleet.active():return fleet.fault if fleet.fault else fleet.caption
		if not mail or not mail.desk.io:return "This exercise needs the local Gnus Workbench."
		return mail.desk.io.status
	if air.on_set(self):return air.prompt(self)
	if s.response_time>0 and s.caption:return s.caption
	if s.scene=="quiet-take" and s.caption:return s.caption
	if activity=="stean":
		if not browser.online: return browser.problem if browser.problem else "Opening the local Paper Bay player…"
		if seat.awaiting: return "Perform “"+seat.awaiting.replace("-"," ")+"” to match the fixture."
		if paper:return str(paper.get("caption","Choose a cue in Paper Bay."))
		return "Select the first cue to begin."
	return s.line()

func role_label() -> String:
	if screens.kind=="arcade":return str(s.cast[s.owner]).to_upper()+"    /    "+screens.headline.to_upper()+"    /    "+("GAME" if circuit_input.focused else "STUDIO")
	if in_booth:return "DIRECTOR" if _outro else str(take.snapshot().speaker).to_upper()
	if s.scene=="witness":return "EAGLE   /   %d OF 40"%mini(40,s.witness)
	if s.scene in ["quiet-take","read-card"]:return "BOARD OWNER   /   EAGLE"
	if s.scene=="invite":return "LION   /   REQUESTER"
	if s.mode=="zoo-shift" and teammate.enabled and coop==0 and not private_active() and not demo and not ledger.playback and not s.replaying and not _linked and not panel:
		var hint:String=teammate.intent(s)
		if hint:return str(s.cast[teammate.seat]).capitalize()+"   ·   "+hint
	if s.mode=="zoo-shift":return s.shift.variant.to_upper() if s.shift.variant else "FLOOR MANAGER"
	if activity=="stean":return "CUE  %02d / 96     %s"%[s.stean_cue,s.stean_active]
	return "DIRECTOR"

func choices() -> Array:
	if ledger.playback or s.replaying:return [["end-replay","Leave playback"]]
	if seat.interruption:
		if seat.hold_changed():return [["seat-release","Use current view"],["home","Home"]]
		return [["seat-recover","Resume confirmed take"],["home","Home"]]
	if s.paused:return [["resume","Resume"],["settings","Controls"],["home","Back to opening"]]
	if s.flags.has("bead_count"):
		return [["bead-next","Next bead"] if int(s.flags.bead_count)<27 else ["bead-again","Begin again"],["shot-1","Close view"],["shot-0","Two shot"],["bead-end","End practice"]]
	if pending_confirm:return [["confirm-voice","Confirm"],["cancel-voice","Cancel"]]
	if in_booth:
		if take.duet_mode:return duet_controls()
		if _outro:return [["start-meeting","Check evidence"],["take-restart","Replay interview"]]
		var t:=take.snapshot()
		var items:=[]
		if choice_mode and not t.speaking:return [["take-choose","Cue mode"]]
		items.append(["take-pause","Pause cue"] if t.speaking else ["take-cue","Cue "+str(s.cast[t.actor]).capitalize()])
		items.append(["take-next","Next turn" if t.index+1<t.total else "Finish"])
		if take.line_page(take_page,188).next_offset>=0 or take_page: items.append(["take-more","More text"])
		if t.index:items.append(["take-previous","Previous"])
		if _interview_opening:items.append(["start-meeting","Find the log"])
		elif t.index+1<t.total:items.append(["take-choose","Pick a line"])
		if not t.speaking and not _interview_opening and not t.index:items.append(["duet-open","Two roles"])
		return items
	if air.returned(self):return [["air-bay","Check Paper Bay"],["home","Finish exercise"]]
	if private_mail and fleet.active():return fleet.controls(self,false)
	if private_mail:return [["mail","Open inbox"],["show-screen","Show tablet"],["hand-over","Pass tablet"],["home","Close private desk"]]
	if air.offered(self):return s.choices()+[["air-mail","Next · Gnus relay"]]
	if air.on_set(self) and not seat.awaiting:return air.controls(self)
	if _linked and s.scene in ["result","shift-end"]:return [["seat-return","Return to Stean"]]+s.choices()
	if activity=="stean":
		if not browser.online:return [["workspace","Retry Stean"],["free-studio","Studio"]]
		if seat.awaiting:return [["seat-match","Match "+seat.awaiting.replace("-"," ")],["stean","Workspace"]]
		return [["stean","Workspace"],["seat-toggle","Play / pause"],["seat-step","Next cue"],["hand-over","Pass Deck"],["seat-break","Hold take"]]
	if s.mode=="stage" and screens.kind=="arcade":
		if not screens.arcade.active:
			return [["film-retry","Retry"],["screen-room","Sources"],["film-stop","Live cameras"]]
		var lens:=["lens","Reduce" if magnify else "Enlarge"]
		var small:bool=hud.compact_actions()
		if screens.arcade.complete():
			var final:=[["film-retry","Try again"],["hand-over","Pass result"],["camera","Camera"],["screen-room","Sources"],["film-stop","Live cameras"]]
			if small:final.insert(2,lens)
			return final
		var live:=[["film-hold","Play" if screens.manual_hold else "Pause"],
			["hand-over","Pass game"],lens if small else ["film-input","Release keys" if circuit_input.focused else "Game keys"],
			["film-native","Original view" if screens.arcade.wanted_board else "3D board"],
			["film-slope","Turn board"] if screens.arcade.wanted_board else ["camera","Camera"],["screen-room","Sources"]]
		return live
	if s.mode=="stage" and screens.kind=="take":
		var repeat:bool=screens.screening.ended()
		return [["film-replay","Watch again"] if repeat else ["film-hold","Play" if screens.manual_hold else "Pause"],
			["hand-over","Pass device"],["film-lens","Inner camera"],["lens","Reduce" if magnify else "Enlarge"] if hud.compact_actions() else ["camera","Outer camera"],
			["screen-room","Sources"],["film-stop","Live cameras"]]
	if s.mode=="stage" and screens.opened:
		return [["film-hold","Play" if screens.paused else "Hold frame"],["hand-over","Pass device"],["show-screen","Show screen"],["camera","Next camera"],["screen-room","Sources"],["film-stop","Live cameras"]]
	if s.mode=="stage":return [["wave","Wave"],["hand-over","Pass Deck"],["show-page","Printout"],["write","Write"],["beads","Japa"],["more","More"]]
	var offered := s.choices()
	if s.mode=="zoo-shift" and not _linked and not demo:
		if s.scene=="shift":
			offered.append(["training-shift","Play for score" if s.shift.rehearsal_mode else "Rehearse"])
		elif s.scene=="shift-end" and s.shift.rehearsal_mode:
			return [["training-reset","Rehearse again"],["play-shift","Play for score"],["home","Home"]]
		elif s.scene=="relay" and s.shift.rehearsal_mode:
			var hint:=coach.hint(s)
			offered[0]=["coach-pass","Pass now" if not hint.is_empty() else "Wait for green"]
	if teammate.enabled and coop==0 and not private_active() and not s.blocked() and not demo and not ledger.playback and not s.replaying and not _linked:
		var token := "%s/%d/%s/%d/%s/%d"%[s.mode,s.visit,s.scene,s.owner,s.witness>=40,s.shift.turn]
		if partner_context!=token or (not assisted.is_empty() and not teammate.is_current(s,assisted)):
			assisted=teammate.propose(s)
			partner_context=token
		if not assisted.is_empty():
			offered=offered.duplicate(true)
			offered.append(["assist-"+str(assisted.action_id),str(s.cast[1]).capitalize()+"   ·   "+str(assisted.label)])
	return offered

func command(id:String,who:int=0,source:String="player") -> bool:
	if id.is_empty() or not running: return false
	if panel=="shield":
		if who not in [0,1] or source not in ["player","keyboard"] or id not in ["resume","home"]:return false
		if id=="resume":
			if s.paused and not ledger.perform(s,"resume",source):return false
			panel="mail" if private_mail else ""
			return true
	if gallery:
		if id in ["close","back"]:return gallery.direct("close")
		return false
	if panel=="duel-brief":
		if id in ["inspect","back","resume","menu"]:
			panel="menu" if id=="menu" else ""
			return true
		return false
	if seat.interruption and id in ["pause","resume"]:
		if not _allowed("seat-recover",who,source):return false
		return seat.action("recover")
	if id=="relay-go":return toggle_tape()
	if id=="relay-share":return save_relay()
	if id in ["relay-audience","relay-view"]:return open_gallery(id=="relay-audience")
	# A visible partner proposal needs a fresh player confirmation. Do not let
	# a queued cue clear demo mode or confirm through another view.
	if id.begins_with("assist-") or id=="coach-pass":
		if private_active() or s.replaying or ledger.playback or _linked:return false
		if demo or source not in ["player", "keyboard"] or who not in [0, 1]:return false
		if panel or pending_confirm or seat.interruption or s.blocked():return false
	var took_over:=demo and source not in ["demo","fixture","queue"]
	if took_over:
		set_demo(false)
		# A tap on a performance control must not perform it on a fresh run.
		if id not in ["menu","home","settings","start-meeting","play-shift","free-studio","review","library","workspace","open-circuit"]:return true
	if id in ["confirm-voice","cancel-voice"]:
		return cues.decision(self,id=="confirm-voice",who)
	if id=="back" and panel in ["voice-type","voice-groups","voice-target","voice-yes","palette"]:
		cues.cancel(self)
		return true
	if id.begins_with("assist-"):
		if not teammate.enabled or coop!=0 or private_active() or s.replaying or ledger.playback or _linked or demo:return false
		var proposal:=assisted
		partner_context=""
		assisted={}
		if not teammate.is_current(s,proposal) or proposal.action_id!=id.trim_prefix("assist-"):return false
		return command(proposal.action_id,int(proposal.seat),str(proposal.source))
	if not _allowed(id,who,source):return false
	if id=="card-zoom" and panel=="compare":return hud.toggle_card_zoom()
	if id.begins_with("air-"):return air.act(self,id,who,source)
	if id.begins_with("game-lens-"):
		if screens.kind!="arcade" or not magnify or panel:return false
		return hud.game_lens_action(id)
	if screens.kind=="arcade" and id in ["hand-over","pause","menu","settings","screen-room","lens","film-native","film-slope","film-hold"]:
		circuit_input.clear(self)
		if id=="hand-over":magnify=false
	if screens.kind=="take" and id=="hand-over":magnify=false
	focus_seat=clampi(who,0,1)
	if id=="palette":
		if panel=="palette":cues.cancel(self)
		else:cues.open(self)
		return true
	if id.begins_with("cue-") or id.begins_with("say-"):
		return cues.button(self,id.trim_prefix("cue-"))
	if id.begins_with("film-"):return screen_action(id.trim_prefix("film-"))
	if id.begins_with("card-review-"):return review_action(id.trim_prefix("card-review-"))
	if id=="bead-open":
		speech.stop()
		voice.stop()
		cues.reset(self)
	if id in ["pan-left","pan-right"] and panel=="stean":
		hud.pan_fraction=clampf(hud.pan_fraction+(.46 if id=="pan-right" else -.46),0.,1.)
		return true
	if id=="seat-zoom":
		hud.pan_fraction=0.
		if not browser.online or seat.active!=seat.BAY:return false
		desk_input.cancel(self)
		direct_focus=false
		return browser.action("set_layout",{"mode":"full" if browser.last.get("layout","")=="focus" else "focus"})
	if id in ["seat-up","seat-down"]:
		return desk_input.wheel(self,Vector2(.46,.58),-324 if id=="seat-up" else 324)
	if id=="seat-sync":
		var ok:=seat.writers.refresh(focus_seat)
		notice("Synced the new screen for seat "+("A." if focus_seat==0 else "B.") if ok else "Wait for the active edit to finish.",1.45)
		return ok
	if id.begins_with("seat-"):
		if id=="seat-break":
			desk_input.cancel(self)
			direct_focus=false
			magnify=false
		var handled:bool=seat.action(id.trim_prefix("seat-"))
		if handled and id in ["seat-break","seat-release","seat-recover"]:panel=""
		return handled
	if id.begins_with("duet-"):return duet_action(id.trim_prefix("duet-"),who)
	if id.begins_with("line-"):
		if panel!="lines" or not choice_mode or not in_booth:return false
		var selected_line:=line_panel.activate(id)
		return _perform_line(selected_line) if selected_line else true
	if id.begins_with("take-"): return _perform_line(id.trim_prefix("take-"))
	if id.begins_with("exact-"):return _perform_line(id)
	if id in ["training-shift","training-reset"]:
		if s.mode!="zoo-shift" or s.paused or private_active() or _linked or demo or s.replaying or ledger.playback:return false
		if id=="training-reset":
			if s.scene!="shift-end" or not s.shift.rehearsal_mode:return false
		elif s.scene!="shift":return false
		var practice:bool=id=="training-reset" or not s.shift.rehearsal_mode
		# Discard transient rehearsal counters before the next scored route.
		enter("zoo-shift")
		desk.reset(self)
		desk.previous=-1
		desk.online_evidence.clear()
		s.shift.set_rehearsal_mode(practice)
		ledger.begin(s,not practice)
		if practice:
			notice("Local practice. No scores, unlocks or receipts will be saved.",3.)
		else:notice("Scored shift. Check the source on the board.")
		return true
	if id=="coach-pass":
		if s.scene!="relay" or not s.shift.rehearsal_mode or not _allowed("hand-over",who,source):return false
		var confirmation:=coach.hint(s)
		if confirmation.is_empty() or not coach.is_current(s,confirmation):
			notice("Wait for the marker to enter the green band.",.6)
			return false
		return command("hand-over",who,"rehearsal")
	if id=="dispatch-step":return fleet.step(self,who)
	if id=="sample-library":
		if private_active() or s.replaying or ledger.playback or demo:return false
		panel="sample-library"
		return true
	if id in ["sample-0","sample-1","sample-2"]:
		if ledger.playback or s.replaying or private_active() or demo:return false
		return fleet.start(self,int(id.right(1)),true)
	if id in ["dispatch-0","dispatch-1","dispatch-2"]:return fleet.start(self,int(id.right(1)))
	if private_mail and fleet.active() and (id in ["hand-over","show-page","swap-cast","write","next","beads","bead-open","cue"] or id.begins_with("gesture-")):return false
	if id.begins_with("mail-") and id!="mail-question":return mail.select(id.trim_prefix("mail-")) if private_mail else false
	if id.begins_with("set-"):return _configure(id.trim_prefix("set-"))
	if id.begins_with("bind-"):
		_rebinding=id.trim_prefix("bind-")
		notice("Press a replacement key. Escape cancels.")
		return true
	if id.begins_with("shot-"):
		var slot:=int(id.trim_prefix("shot-"))
		if slot<0 or slot>3:return false
		for i in posmod(slot-s.shot,4):ledger.perform(s,"camera","camera")
		cut_now=true
		return true
	if id.begins_with("gesture-"):
		var gesture:=id.trim_prefix("gesture-")
		panel=""
		if not seat.awaiting.is_empty(): return seat.perform(gesture)
		if s.mode!="stage":enter("stage")
		return ledger.perform(s,gesture,source)
	match id:
		"screen-room","conduit","proposals":
			if private_active() or s.replaying:return false
			panel=id
			return true
		"inspect-handoff":
			if private_active() or panel!="conduit":return false
			return conduit.inspect_room(self)
		"begin":panel="";return true
		"back":
			if panel=="rehearsals":panel="screen-room";return true
			if panel=="sample-library":panel="library";return true
			if panel=="prologue":enter("opening");return true
			if panel=="epilogue":enter("director-cut");return true
			if panel or magnify:
				if panel=="stean":freeze_browser()
				_back_to_room()
			elif _linked:
				return seat.action("return")
			elif private_active():enter("opening")
			else:panel="menu"
			return true
		"menu","more","view","settings","inputs","library","log","extras","review","caption","tools","co-op":
			panel="" if panel==id else id
			return true
		"mail":
			if private_mail:panel="mail";return true
			return open_mail()
		"stean":
			if _linked: panel="stean";browser_focused=true;return true
			if activity!="stean":return open_seat()
			panel="stean"
			browser_focused=true
			return true
		"workspace":
			if _linked:panel="stean";browser_focused=true;return true
			return open_seat()
		"lens":
			magnify=not magnify
			if magnify:
				browser_focused=true
				panel=""
				if surface_kind==1:browser.send({"op":"resume"})
			else:
				freeze_browser()
				browser_focused=false
			return true
		"home":
			_end_bridge()
			enter("opening")
			return true
		"start-meeting","play-shift","free-studio":
			var next_mode:String={"start-meeting":"director-cut","play-shift":"zoo-shift","free-studio":"stage"}[id]
			enter(next_mode,not took_over and not private_active())
			return true
		"practice","question","tutorial":return open_take(id)
		"open-circuit":
			_go_arcade()
			return true
		"demo":return set_demo(true)
		"replay","checkpoint","repeat":
			if ledger.last_tape.is_empty():
				notice("Finish a full take to make its replay available.")
				return false
			_end_bridge()
			if private_active():close_private()
			speech.stop()
			in_booth=false
			activity=ledger.last_tape.mode
			panel=""
			backing=""
			return ledger.play(s,ledger.last_tape.checkpoints.size()-1 if id=="checkpoint" else 0)
		"end-replay":
			enter("opening")
			return true
		"partner":
			teammate.set_enabled(not teammate.enabled)
			partner_context=""
			coop=0
			feed_layout=0
			notice("Partner suggestions on. Confirm the animal’s action to use it." if teammate.enabled else "Solo controls restored.")
			return true
		"solo","duet","witness":
			teammate.set_enabled(false)
			coop=["solo","duet","witness"].find(id)
			feed_layout=2 if coop==1 else 0
			return true
		"voice":
			return listen("timed",true)
		"voice-retry":return listen("timed",true)
		"aim":
			return projection(aim[focus_seat],focus_seat,false)
		"reset-feeds":id="retry"
	if ledger.playback:return false
	if panel in ["compare","log","palette","more"] and id not in ["pause"]:panel=""
	if seat.awaiting==id: return seat.perform(id)
	if id=="pause" and s.paused: id="resume"
	if id in ["pause","resume"]:
		if browser.online:browser.send({"op":id})
		if id=="pause":speech.stop()
	if s.mode=="stage" and not in_booth:
		if id=="write":
			backing=""
			s.cast=["ganesha","eagle","fox","cat"]
		if id=="show-screen" and s.face=="notes" and written:backing="notes"
		if id=="swap-cast":
			var next:=s.chosen+1
			if next>=6:next=0
			s.chosen=next-1
	if id=="camera":cut_now=true
	if id=="hand-over" and control_mode==0:operator_seat=s.owner
	var ok := ledger.perform(s,id,source)
	if ok:
		if source=="voice" and s.mode=="stage" and id in ["wave","bow","raise","nod"] and s.act==id:s.active_role=who
		if id=="show-page" and s.scene=="paper":s.shot=0
		if id=="write" and not freeze_motion:s.shot=2
		if id=="write" and s.act=="write" and s.cast[0]=="ganesha" and not private_active() and not demo and not s.replaying:speech.say("ganesha",LineActing.NOTES)
		if id=="compare" and s.scene=="ask-dot":panel="compare"
		if id=="inspect-log":panel="log"
		if id=="inspect" and s.mode=="zoo-shift" and s.scene=="duel" and not s.replaying and not demo:
			panel="duel-brief"
			voice.stop()
			held_keys.clear()
		if id in ["pause","resume"]:panel=""
		_last_cmd=id
	elif s.blocked():notice("Let the current gesture finish.",1.1)
	return ok

func _allowed(id:String,who:int,source:String) -> bool:
	if seat.interruption and id in ["work-input","aim","hand-over","apply-18","discard-19","restore-17"]:return false
	if who<0 or who>1:return false
	if source in ["demo","fixture","queue"]:return true
	if coop==0:return true
	if id in ["view","camera","lens","pause","resume","back","menu","settings","inspect","co-op"] or id.begins_with("shot-"):return true
	if coop==2 and who==1:
		if id in ["confirm","read-depart","read-early","caption-depart","caption-early","receiver","continue"]:return true
		notice("Seat B is witnessing the take. Use the camera or confirm evidence.")
		return false
	if coop==1 and s.mode=="zoo-shift" and s.scene in ["conceal","answer"] and id in ["receiver","s0","s1","s2","s3"] and who!=s.owner:
		notice("The receiving seat must acknowledge the device and repeat the signs.")
		return false
	if coop==1 and s.scene=="raid":
		if (id in ["other-left","other-right","lock-b"] and who!=1) or (id in ["left","right","lock-a"] and who!=0):
			notice("Use the controls for your own seat.")
			return false
	if coop==1 and id=="work-input" and source!="arcade" and seat.writers.enabled and not seat.writers.ready(who):
		notice(seat.writers.refusal)
		return false
	if coop==1 and _owns_command(id):
		var expected:int=s.owner if control_mode==0 else operator_seat
		if control_mode!=2 and who!=expected:
			notice("Seat "+("A" if expected==0 else "B")+" controls the device.")
			return false
	return true

func _owns_command(id:String)->bool:
	return id in ["hand-over","show-screen","show-page","apply-18","discard-19","restore-17","aim","work-input"] or id.begins_with("seat-")

func _configure(key:String) -> bool:
	match key:
		"feed":feed_layout=(feed_layout+1)%3
		"cover":cover_mode=(cover_mode+1)%3
		"surface":
			surface_kind=(surface_kind+1)%3
			if surface_kind==1:freeze_browser()
			else:saved_view=null
		"touch":aim_mode=(aim_mode+1)%3
		"control":control_mode=(control_mode+1)%3
		"seat":operator_seat=1-operator_seat
		"target":speech_target=(speech_target+1)%3
		"couch":coop=(coop+1)%3
		"depth":seat.recursion=(seat.recursion+1)%3
		"sound":
			speech.set_enabled(not speech.enabled)
			speech.output_muted=not speech.enabled or demo or verification
			if speech.enabled and in_booth: _perform_line("cue")
		"motion":freeze_motion=not freeze_motion
		"captions":captions=not captions
		"credit":credit=not credit
		"quality":
			if auto_detail:
				auto_detail=false
				level=0
			elif level<2:level+=1
			else:level=0;auto_detail=true
			set_detail(level)
		"zoom":magnify=not magnify
		"compact":presenter=not presenter
		"release":held_keys.clear()
		_:return false
	save_controls()
	return true

func listen(mode:String,enabled:bool) -> bool:
	if panel=="shield" or private_active():return false
	if not permissioned_voice:
		if enabled:
			cues.open(self)
		return false
	if enabled and voice.snapshot().state in ["listening","processing","confirming"]:return false
	if enabled and speech.speaking:
		notice("Let the animal finish speaking first.")
		return false
	if enabled:
		if private_active() or s.replaying or ledger.playback or demo or s.act=="beads" or s.flags.has("bead_count") or not cues.pending.is_empty():return false
		options.clear()
		target_stage=""
		cues.capture(self)
	voice.capture(mode,enabled)
	return true

func _recovery(stage:String,items:Array,_heard:String) -> void:
	if panel=="shield" or private_active() or demo:return
	cues.capture_serial=-1
	target_stage=stage
	options=items.duplicate()
	if stage=="palette":
		if not s.paused:command("pause",focus_seat,"voice")
		panel="palette"
	elif stage=="target":
		notice("Name the target or select it from the panel.")
		panel="palette"
	else:notice("Try one command, or choose a button.")

func spoken(action:String,target:String) -> void:
	if panel=="shield" or private_active() or demo:return
	cues.recognizer(self,action,target)

func projection(uv:Vector2,who:int,second:bool) -> bool:
	var hit := world_click(uv,second)
	var where:String = hit.get("where","")
	if not where:return false
	if where=="button":
		if screens.kind=="arcade":return circuit_input.press_button(self,hit.key,who)
		match hit.key:
			"A":return command("seat-step" if activity=="stean" else "hand-over",who)
			"B":return command("back",who)
			"X":return command("lens",who)
			"Y":return command("camera",who)
		return false
	if screens.opened and where in ["deck","wall"] and screens.picture(where=="wall"):
		if screens.kind=="arcade":
			return circuit_input.direct(self,who,screens.arcade_wall_uv(hit.uv) if where=="wall" else hit.uv)
		return command("film-hold",who)
	if nested_return and route()=="stean" and where in ["deck","wall"]:
		return command("stean",who)
	if route()=="stean" and browser.online and (where=="deck" or wall_browser or where=="wall" and s.mode!="zoo-shift"):
		if not _allowed("work-input",who,"surface"):return false
		if surface_kind==2:panel="stean";return true
		if surface_kind==1 and not browser_focused:
			browser_focused=true
			notice("Live view resumed. Check the revision before editing.")
			return true
		return browser.pointer("click",hit.uv)
	if private_mail and where=="deck":return mail.touch(hit.uv)
	if where=="deck" and s.scene in ["pass","relay","reveal"]: return command("hand-over",who)
	if where=="wall" and s.scene=="feeds":return command("close-a" if hit.uv.x<.5 else "close-b",who)
	if s.scene=="card-a":return command("compare",who)
	return command("lens",who)

func _aim_input(dt:float) -> void:
	if aim_mode!=2 or not hud:return
	for seat_id in 2:
		var v:Vector2=_joystick[seat_id]
		if seat_id==0:
			v+=Vector2(float(held_keys.has(KEY_RIGHT))-float(held_keys.has(KEY_LEFT)),float(held_keys.has(KEY_DOWN))-float(held_keys.has(KEY_UP)))
		if v.length()>.18:
			aim[seat_id]=(aim[seat_id]+v.limit_length()*.60*dt).clamp(Vector2(.01,.01),Vector2(.99,.99))
			focus_seat=seat_id

func _shield_input(ev:InputEvent) -> void:
	# Ignore the old view's hit boxes until the opaque panel has drawn.
	if hud._last_panel!="shield":return
	if ev is InputEventMouseButton or ev is InputEventScreenTouch:
		if ev.device==InputEvent.DEVICE_ID_EMULATION or not ev.pressed:return
		if ev is InputEventMouseButton and ev.button_index!=MOUSE_BUTTON_LEFT:return
		command(hud.hit(ev.position),focus_seat)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.alt_pressed or ev.meta_pressed or ev.ctrl_pressed:return
		if ev.keycode in [KEY_UP,KEY_LEFT]:hud.move(-1,focus_seat)
		elif ev.keycode in [KEY_DOWN,KEY_RIGHT]:hud.move(1,focus_seat)
		elif ev.keycode in [KEY_ENTER,KEY_KP_ENTER,binding.confirm]:hud.choose(focus_seat)
	elif ev is InputEventJoypadButton and ev.pressed:
		var who:=_pad(ev.device)
		if who<0:return
		match ev.button_index:
			JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP:hud.move(-1,who)
			JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN:hud.move(1,who)
			JOY_BUTTON_A:hud.choose(who)

func _input(ev:InputEvent) -> void:
	if not running or not hud: return
	if panel=="shield":
		_shield_input(ev)
		get_viewport().set_input_as_handled()
		return
	if gallery:
		gallery.process_input(ev)
		get_viewport().set_input_as_handled()
		return
	if screens.kind=="arcade" and circuit_input.handle(self,ev):
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventMouseMotion:
		hud.hover=ev.position
		if not seat.interruption and ev.device!=InputEvent.DEVICE_ID_EMULATION:desk_input.hover(self,ev.position)
		return
	if ev is InputEventScreenDrag:
		desk_input.drag(self,ev)
		return
	if ev is InputEventMouseButton or ev is InputEventScreenTouch:
		if ev is InputEventMouseButton and ev.button_index!=MOUSE_BUTTON_LEFT:
			if ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var dist:=roundi(maxf(.2,ev.factor)*128.)*(-1 if ev.button_index==MOUSE_BUTTON_WHEEL_UP else 1)
				desk_input.wheel(self,desk_input.uv_for(self,ev.position),dist)
			return
		if ev is InputEventMouseButton and ev.device==InputEvent.DEVICE_ID_EMULATION:return
		if ev.pressed:
			var pt:Vector2 = ev.position
			var action:String = hud.hit(pt)
			var seat_id:int = hud.seat_for(pt) if coop or action in ["confirm-voice","cancel-voice"] or action.begins_with("cue-") else 0
			if action:
				command(action,seat_id)
				return
			var uv:Vector2=hud.browser_at(pt)
			if uv.x>=0 and browser.online:
				desk_input.begin(self,ev,uv,seat_id)
				return
			if panel=="mail" and hud.article.has_point(pt):
				mail.touch((pt-hud.article.position)/hud.article.size)
				return
			if panel:return
			if magnify and hud.glass.has_point(pt):
				var zoom:Vector2=(pt-hud.glass.position)/hud.glass.size
				if private_mail:mail.touch(zoom)
				else:command("lens",seat_id)
				return
			var other:bool = hud.second_view.has_point(pt)
			var rect:Rect2 = hud.second_view if other else hud.main_view
			if not rect.has_point(pt):return
			var ray_uv:Vector2=(pt-rect.position)/rect.size
			aim[seat_id]=ray_uv
			focus_seat=seat_id
			if aim_mode==1:command("lens",seat_id)
			elif aim_mode==0:projection(ray_uv,seat_id,other)
			else:notice("Point selected. Confirm with Enter or A.")
		else:desk_input.release(self,ev)
		return
	if ev is InputEventJoypadMotion:
		var seat_id:=_pad(ev.device)
		if seat_id<0:return
		if ev.axis==JOY_AXIS_LEFT_X:_joystick[seat_id].x=ev.axis_value
		if ev.axis==JOY_AXIS_LEFT_Y:_joystick[seat_id].y=ev.axis_value
		return
	if ev is InputEventJoypadButton:
		var seat_id:=_pad(ev.device)
		if seat_id<0:return
		focus_seat=seat_id
		if ev.button_index==JOY_BUTTON_RIGHT_SHOULDER:
			listen("hold",ev.pressed)
			return
		if not ev.pressed:return
		match ev.button_index:
			JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP:hud.move(-1,seat_id)
			JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN:hud.move(1,seat_id)
			JOY_BUTTON_A:
				if aim_mode==2 and not panel:projection(aim[seat_id],seat_id,split and seat_id==1)
				else:hud.choose(seat_id)
			JOY_BUTTON_B:command("back",seat_id)
			JOY_BUTTON_Y:command("camera",seat_id)
			JOY_BUTTON_X:command("lens",seat_id)
			JOY_BUTTON_LEFT_SHOULDER:command("view",seat_id)
			JOY_BUTTON_START:command("pause",seat_id)
			JOY_BUTTON_BACK:command("menu",seat_id)
		return
	if not ev is InputEventKey or ev.echo:return
	var key:int=ev.keycode
	if not ev.pressed:
		held_keys.erase(key)
		if key==binding.mic and permissioned_voice:listen("hold",false)
		return
	if _rebinding:
		if key!=KEY_ESCAPE:
			var prior:int=binding[_rebinding]
			for key_id in binding:
				if binding[key_id]==key:binding[key_id]=prior
			binding[_rebinding]=key
			save_controls()
		_rebinding=""
		return
	if key==KEY_ESCAPE:
		command("back",focus_seat)
		return
	if ev.ctrl_pressed or ev.meta_pressed or ev.alt_pressed:return
	if panel=="voice-type":
		cues.type_key(self,ev)
		return
	if direct_focus and browser.online and (panel=="stean" or magnify and not panel) and key!=KEY_F2:
		desk_input.key(self,ev)
		return
	if key==KEY_F2:direct_focus=false;return
	if key==KEY_F12:command("open-circuit");return
	if key==KEY_F1:command("settings");return
	held_keys[key]=true
	if key==binding.mic:listen("hold",true);return
	if key==binding.panel:command("menu",focus_seat);return
	if key==binding.confirm or key==KEY_SPACE:
		if aim_mode==2 and not panel:projection(aim[focus_seat],focus_seat,split and focus_seat==1)
		else:hud.choose(focus_seat)
		return
	if key>=KEY_1 and key<=KEY_9:
		hud.number(key-KEY_1,focus_seat)
		return
	if key==KEY_Q and coop!=0:focus_seat=1-focus_seat;return
	if key in [KEY_UP,KEY_LEFT,KEY_RIGHT,KEY_DOWN]:
		if aim_mode!=2 or panel:hud.move(-1 if key in [KEY_LEFT,KEY_UP] else 1,focus_seat)
		return
	if coop==1 and s.scene=="raid":
		var mappings:={KEY_A:["left",0],KEY_D:["right",0],KEY_S:["lock-a",0],KEY_J:["other-left",1],KEY_L:["other-right",1],KEY_K:["lock-b",1]}
		if mappings.has(key):
			command(mappings[key][0],mappings[key][1],"keyboard")
			return
	for token in ["pause","camera","workspace","lens"]:
		if key==binding[token]:command(token,focus_seat);return

# Bind on first use, not plug-in, and retain the surviving controller's
# original seat when the other one is unplugged.
func _pad_connection(device:int,connected:bool)->void:
	if connected or not input_device.has(device):return
	var lost:int=input_device[device]
	input_device.erase(device)
	_joystick[lost]=Vector2.ZERO
	if not coop:_joystick[0]=Vector2.ZERO
	if not running:return
	if screens.kind=="arcade" and screens.opened and not screens.arcade.complete():
		circuit_input.clear(self)
		if not screens.manual_hold:screens.toggle()
		notice("Controller disconnected. Connect a pad, then choose Play.",3.2)
	elif not demo and not gallery and not s.paused and not s.replaying and not ledger.playback:
		voice.stop()
		desk_input.cancel(self)
		command("pause",lost,"controller")
		notice("A controller disconnected. Reconnect to resume.",3.2)

func _pad(device:int) -> int:
	if not input_device.has(device):
		if input_device.size()>=2:return -1
		input_device[device]=1 if 0 in input_device.values() else 0
	return input_device[device] if coop else 0

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and running and not verification and not demo:
		_pause_for_focus()

func _pause_for_focus() -> void:
	if gallery:
		gallery.held=true
		gallery.queue_redraw()
		return
	held_keys.clear()
	circuit_input.clear(self)
	voice.stop()
	cues.reset(self)
	speech.stop()
	desk_input.cancel(self)
	if not s.paused and not ledger.playback:
		command("pause",focus_seat,"focus")
		s.paused_for_focus=true
	if private_active():
		_rebinding=""
		panel="shield"
		hud.queue_redraw()

func _go_arcade() -> void:
	if verification and "--travel" not in OS.get_cmdline_user_args():return
	if private_active():close_private()
	Engine.set_meta("wc_arcade",{"results":ledger.history.size()})
	get_tree().change_scene_to_file("res://app/stage.tscn")

func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_pad_connection):Input.joy_connection_changed.disconnect(_pad_connection)
	if tape.active:tape.finish()
	if running:
		screens.end()
		voice.stop()
		cues.reset(self)
		speech.stop()
		if mail:mail.close()
		seat.close()
		close_set()

func set_demo(on:bool) -> bool:
	if on and (private_active() or gallery or ledger.playback or s.replaying or tape.active):return false
	if not demo and not on:return false
	if on and not demo:
		if _linked or seat.interruption or pending_confirm or not cues.pending.is_empty():return false
		if ledger.enabled:ledger.finish(s)
		_player_journal=ledger
		_demo_settings={"coop":coop, "control":control_mode, "feed":feed_layout,
			"trigger":seat.trigger, "season":seat.season, "entry":seat.current_entry,
			"permission":permissioned_voice, "focus":focus_seat, "operator":operator_seat}
	# Every public loop runs on an unbound journal, including any subscene.
	# No progress is loaded at CLI startup until a real player takes control.
	demo=on
	demo_clock=0.
	demo_step=-1
	_demo_wait=0.
	_demo_submitted=false
	inbound={}
	scheduled=""
	wait_for=0.
	circuit_input.clear(self)
	desk_input.cancel(self)
	_end_bridge()
	voice.stop()
	speech.set_enabled(false)
	speech.output_muted=true
	permissioned_voice=false
	if on:
		ledger=Journal.new()
		coop=0
		control_mode=0
		feed_layout=0
		focus_seat=0
		operator_seat=0
		seat.trigger=0
		seat.season=0
		seat.current_entry=0
	else:
		if _player_journal:
			ledger=_player_journal
			_player_journal=null
		else:
			ledger=Journal.new()
			ledger.setup(verification)
		ledger.enabled=false
		if _demo_settings:
			coop=_demo_settings.coop
			control_mode=_demo_settings.control
			feed_layout=_demo_settings.feed
			seat.trigger=_demo_settings.trigger
			seat.season=_demo_settings.season
			seat.current_entry=_demo_settings.entry
			permissioned_voice=_demo_settings.permission
			focus_seat=_demo_settings.focus
			operator_seat=_demo_settings.operator
			_demo_settings={}
		_load_controls()
	enter("opening")
	if not on:notice("Your turn. Start with Lion’s question.")
	return true

const REEL := [
	[0.,"opening"],[.6,"take-cue"],[4.2,"take-next"],[8.6,"take-next"],
	[12.5,"director"],[13.3,"agree"],[15.1,"request"],[17.0,"switch-board"],
	[18.9,"inspect-log"],[21.4,"mail-question"],[23.5,"continue"],[25.4,"continue"],
	[28.5,"close-a"],[32.1,"confirm"],[32.7,"show-screen"],[35.7,"hand-over"],
	[39.1,"wave"],[41.6,"show-card-a"],[44.8,"compare"],[47.4,"quiet"],
	[48.5,"show-page"],[52.,"read-depart"],[54.1,"caption-depart"],[56.6,"continue"],
	[59.1,"write"],[65.6,"shot-0"],[66.3,"show-screen"],[69.0,"beads"],[74.8,"bow"],
	[78.6,"desk"],[81.5,"seat-preview"],[84.5,"seat-accept"],[87.6,"seat-reject"],
	[90.3,"seat-discard"],[94.4,"seat-restore"],[97.7,"seat-studio"],[102.4,"seat-return"],
	[105.,"signal"],[106.8,"inner-shot"],[108.3,"pass-take"],[111.5,"portrait-take"],
	[117.7,"finish-take"],[120.,"again"]
]

func _showcase(dt:float) -> void:
	if demo_step+1>=REEL.size():return
	var frame:Array=REEL[demo_step+1]
	var due:float=frame[0]
	var delta:=clampf(dt,0.,.1)
	demo_clock=minf(due,demo_clock+delta)
	if demo_clock<due:return
	var step:String=frame[1]
	if step=="again":
		demo_cycle+=1
		set_demo(true)
		return
	# Wait on the actual state, keeping all subsequent beats at their full length.
	if _demo_cue(step):
		demo_step+=1
		demo_seen[step]=demo_seen.get(step,0)+1
		_demo_wait=0.
		_demo_submitted=false
		return
	_demo_wait+=delta
	if _demo_wait<6. and not (step.begins_with("seat-") and browser.problem):return
	# Missing optional workstation inputs or a lost video feed must not hang
	# the room. A skipped segment never contributes to the accepted cue count.
	var fallback:="desk" if due<78.6 else ("signal" if due<105. else "again")
	demo_skips.append({"step":step,"next":fallback})
	if demo_skips.size()>12:demo_skips.pop_front()
	while REEL[demo_step+1][1]!=fallback:demo_step+=1
	demo_clock=float(REEL[demo_step+1][0])-1.
	_demo_wait=0.
	_demo_submitted=false
	notice("This view is unavailable. Continuing with the next scene.",1.)

func _demo_cue(step:String) -> bool:
	match step:
		"opening":
			return in_booth and activity=="opening"
		"director":
			enter("director-cut",true)
			return s.mode=="director-cut"
		"desk":
			if not _demo_submitted:
				enter("stage",true)
				_demo_submitted=true
				open_seat()
				panel=""
			return browser.online and browser.received>0 and seat.last_confirmed==0
		"signal":
			if _demo_submitted:return false
			_demo_submitted=true
			_end_bridge()
			enter("stage")
			return play_on_set("signal")
		"inner-shot":
			if screens.kind!="take" or not screens.screening.picture():return false
			screens.screening.turn()
			return not screens.screening.fault
		"pass-take":
			if not _demo_submitted and not s.blocked():
				_demo_submitted=command("hand-over",0,"demo")
			return _demo_submitted and s.owner==1 and not s.blocked()
		"portrait-take":
			if screens.kind!="take":return false
			s.shot=1
			cut_now=true
			return true
		"finish-take":
			if not screens.screening.ended():return false
			s.shot=0
			cut_now=true
			return true
	if s.blocked() and step not in ["take-cue","shot-0"]:return false
	if step=="confirm" and s.scene=="witness" and s.witness<40:return false
	if step.begins_with("seat-"):
		if not _demo_submitted:
			if not browser.online or seat.request>=0:return false
			_demo_submitted=command(step,0,"demo")
			return false
		match step:
			"seat-studio":return _linked and seat.return_count>0
			"seat-return":return not _linked and seat.active==seat.BAY
			_:return seat.request<0 and seat.last_confirmed==seat.BUTTONS.get(step.trim_prefix("seat-"),-2)
	if step not in ["compare","inspect-log"]:panel=""
	return command(step,0,"demo")

func suspend_layer() -> Dictionary:
	# Only runtime game objects are kept. No document, audio or image enters
	# this stack, and the suspended simulation receives no clock updates.
	if not _linked or private_active() or in_booth:return {}
	var layer:={"session":s,"journal":ledger,"activity":activity,"written":written,
		"frame_time":live_time,"entry":entered_from,"code":seat.active,
		"operator":operator_seat,"shot":s.shot,"scene":_known_scene}
	s=Session.new()
	ledger=Journal.new()
	if not demo:ledger.setup(verification)
	relay.setup(verification)
	return layer

func resume_layer(layer:Dictionary) -> void:
	if layer.is_empty() or not _linked or private_active():return
	_back_to_room()
	s=layer.session
	ledger=layer.journal
	activity=layer.activity
	written=layer.written
	live_time=layer.frame_time
	entered_from=layer.entry
	operator_seat=layer.operator
	_known_scene=layer.scene
	s.shot=layer.shot
	cut_now=true
	backing=""
	in_booth=false
	partner_context=""
	notice("Back to "+s.title()+"   ·   "+str(s.score)+" points")

func screen_action(action:String) -> bool:
	if private_active() or s.replaying or ledger.playback or demo:return false
	match action:
		"takes":
			panel="rehearsals"
		"signal","saved","inbox":
			return play_on_set(action)
		"lens","replay":
			if screens.kind!="take" or not screens.opened:return false
			if action=="lens":screens.screening.turn()
			else:
				screens.screening.restart()
				if screens.manual_hold:screens.toggle()
			message_time=0.
		"input":
			if circuit_input.focused:circuit_input.clear(self)
			else:return circuit_input.place(self,focus_seat)
		"native","slope":
			if screens.kind!="arcade" or not screens.opened:return false
			if action=="native":
				screens.arcade.request_board(not screens.arcade.wanted_board)
				if screens.arcade.wanted_board and not screens.arcade.game.scene_frame().has("board"):notice("The 3D board appears when play begins.")
			else:screens.arcade.change_angle()
		"aperture":
			screens.output=(screens.output+1)%screens.PORTS.size()
		"actor":screens.next_actor()
		"mode":screens.next_mode()
		"stop":
			circuit_input.clear(self)
			magnify=false
			screens.end()
			panel=""
			notice("Back on the two live cameras.")
		"hold":
			if not screens.toggle():return false
			panel=""
			if screens.kind not in ["arcade","take"]:notice(screens.status())
			else:message_time=0.
		"retry":
			if screens.kind!="arcade":return false
			screens.target_mode=screens.Insert.HIGHLIGHTS.find(screens.arcade.mode)
			return screen_action("arcade")
		"highlight","stream","reel","cinema","arcade":
			if _linked or (s.mode!="stage" and s.scene not in ["result","shift-end"]):
				notice("Finish the current take or return to Open studio before changing video.")
				return false
			if in_booth or s.mode!="stage" or activity!="stage":enter("stage")
			circuit_input.clear(self)
			magnify=false
			if browser.pid>0:_end_bridge()
			if not screens.start(action):
				panel="screen-room"
				notice(screens.fault,3.4)
				return false
			panel=""
			backing="call"
			s.prop="handheld"
			s.shot=0
			cut_now=true
			if screens.kind not in ["arcade","take"]:notice(screens.status())
			else:message_time=0.
		_:return false
	return true

func play_on_set(source:String) -> bool:
	if source not in ["signal","saved","inbox"] or private_active() or (demo and source!="signal") or gallery or s.replaying or ledger.playback or _linked:return false
	if s.mode!="stage" and s.scene not in ["result","shift-end"]:
		notice("Finish the current take or return to Open studio first.")
		return false
	var saved:Dictionary
	var label:="Signal Jam"
	if source=="signal":
		const BUILT_IN:="res://cinema/signal-jam.json"
		if FileAccess.get_sha256(BUILT_IN)!="e1d57d4f548c4ff713db167694439b0dca7b0ca6e941893a24d52709f5c40863":
			notice("The original Signal Jam recording is unavailable.")
			return false
		var packet:Variant=JSON.parse_string(FileAccess.get_file_as_string(BUILT_IN))
		if not packet is Dictionary:return false
		saved=relay.validate_packet(packet)
	else:
		saved=relay.read_slot("outbox" if source=="saved" else "inbox")
		label="Your take" if source=="saved" else "Received take"
	if not saved.get("accepted",false) or int(saved.packet.end_tick)>Gallery.MAX_VIEW_TICKS:
		notice("Choose a public take under five minutes. Signal Jam is included.",3.2)
		return false
	# Validate against a fresh shadow before releasing the current screen.
	var proof:=saved.packet.duplicate(true) as Dictionary
	proof.serial=1
	var validator:=preload("res://floor/public_relay.gd").new()
	if not validator.receive(proof).get("accepted",false):
		notice("This take cannot be replayed here. The current screen is unchanged.")
		return false
	if in_booth or s.mode!="stage" or activity!="stage":enter("stage")
	circuit_input.clear(self)
	magnify=false
	if browser.pid>0:_end_bridge()
	if not screens.project(proof,label):
		panel="screen-room"
		notice(screens.fault,3.4)
		return false
	panel=""
	backing="call"
	s.prop="tablet"
	s.shot=0
	cut_now=true
	message_time=0.
	return true

func review_action(action:String) -> bool:
	if private_active() or s.replaying or ledger.playback or panel!="proposals":return false
	match action:
		"next":
			var list:=proposals.entries.keys()
			if list.is_empty():return false
			return proposals.select(list[(list.find(proposals.selected_id)+1)%list.size()])
		"compare":return proposals.handle("compare",{"left":"P01","right":"P02"})
		"stage":return proposals.handle("stage",{"revision":"P02"})
		"clear":return proposals.handle("clear-stage")
		"observe":
			if in_booth or s.mode not in ["director-cut","zoo-shift"] or s.mode!=proposals.staged.get("proposal_id","") or live_frames<1:
				notice("Open the staged meeting or shift and observe it here.")
				return false
			return proposals.handle("observe",{"schema":"wc-proposal-observation/1","mode":s.mode,"frame":live_frames,"scene":s.scene,"event":"room-state"})
		"open":
			var mode:String=proposals.staged.get("proposal_id","")
			if mode not in ["director-cut","zoo-shift"]:
				notice("Use the arcade wing for this mode. The current desk records room scenes.")
				return false
			if _linked:return false
			enter(mode)
			return true
	return false

func handoff_size() -> Vector2i:
	return monitor_vp.size if is_instance_valid(monitor_vp) else Vector2i.ZERO

## The gallery reads only reviewed public event IDs. File transport is external
## to the game. These slots have no path selector, network client or command API.
func permit_tape()->bool:
	return not (private_active() or gallery or in_booth or demo or _linked or ledger.playback or s.replaying or s.shift.rehearsal_mode or screens.opened) and s.mode in relay.MODES and s.instant<Gallery.MAX_VIEW_TICKS/60.

func toggle_tape()->bool:
	if tape.active:
		if permit_tape():tape.advance(s,true)
		if tape.active:tape.finish()
		notice(tape.issue if tape.issue else "Local screening closed. %d updates saved."%tape.written)
		return true
	if not permit_tape():return false
	tape.start(relay.slot_dir)
	tape.advance(s,true)
	if not tape.active:
		notice(tape.issue)
		return false
	panel=""
	notice("Public game cues only. Saving updates to the local screening file.")
	return true

func save_relay(next_update:=false)->bool:
	if gallery or private_active() or in_booth or demo or _linked or ledger.playback or s.replaying or s.shift.rehearsal_mode:return false
	if s.mode not in relay.MODES or s.instant>Gallery.MAX_VIEW_TICKS/60.:
		notice("Choose a short public Director or Zoo Shift rehearsal.")
		return false
	var serial:int=relay_count+1 if next_update else 1
	var packet:=relay.packet_from_session(s,serial)
	if not packet.has("schema") or (next_update and int(packet.end_tick)<=relay_tick) or not relay.write_slot("outbox",packet):
		notice("This take needs evidence outside the public replay. The previous take is safe.",4.)
		return false
	relay_count=serial
	relay_tick=int(packet.end_tick)
	notice("Public take saved locally. %d cues. No delivery claim."%packet.count,2.5)
	return true

func open_gallery(inbox:bool)->bool:
	if gallery or private_active() or demo or _linked or browser.online or ledger.playback or s.replaying or screens.opened:
		notice("Return to the public room and close the workspace to screen a take.")
		return false
	var packet:Dictionary={}
	if not inbox:
		var saved:=relay.read_slot("outbox")
		if not saved.get("accepted",false):
			notice("Save a public take first.")
			return false
		packet=saved.packet.duplicate(true)
		packet.serial=1
	speech.stop()
	voice.stop()
	cues.reset(self)
	desk_input.cancel(self)
	held_keys.clear()
	if tape.active:tape.finish()
	gallery=Gallery.new()
	gallery.relay.slot_dir=relay.slot_dir
	_rendering_modes.clear()
	for target in find_children("*","SubViewport",true,false):
		_rendering_modes.append([target,target.render_target_update_mode])
		target.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(gallery)
	gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.hide()
	if not gallery.open_stage(packet,lite,inbox):
		close_gallery()
		notice("That public take does not play on this edition.")
		return false
	return true

func close_gallery()->void:
	if not gallery:return
	gallery.hide()
	gallery.queue_free()
	gallery=null
	for row in _rendering_modes:
		if is_instance_valid(row[0]):row[0].render_target_update_mode=row[1]
	_rendering_modes.clear()
	panel="review"
	hud.show()
	hud.queue_redraw()
