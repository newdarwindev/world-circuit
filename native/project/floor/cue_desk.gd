extends RefCounted
## A single routing and confirmation boundary for the set, recognizer and typed cues.
## Store only normalized intent IDs for the lifetime of a command. No transcripts on the wire.
const Router = preload("res://floor/voice_router.gd")
const EDITS := {"apply-18":150,"discard-19":315,"restore-17":440}
const STATIONS := [["screen-a","left-screen","feed-a"],["screen-b","right-screen","feed-b"]]
const NAMES := {"show":"Show","gesture":"Gesture","close":"Close","switch":"Switch",
	"apply":"Apply","discard":"Discard","restore":"Restore","transport":"Playback","cue":"Cue","count":"Count"}
var router := Router.new()
var scope := []
var serial := 0
var capture_serial := -1
var next_request := 0
var waiting := {}
var pending := {}
var targets := []
var category := ""
var awaiting_station := false
var route_prompt := ""
var until := 0
var typed := ""
var previous := ""
var reason := ""
var sent := 0
var received := 0
var expired := 0
var last_id := ""

func reset(room) -> void:
	scope.clear()
	capture_serial=-2
	waiting={}
	_clear(room)
	typed=""
	previous=""

func _clear(room) -> void:
	room.pending_confirm=""
	pending={}
	targets=[]
	category=""
	awaiting_station=false
	route_prompt=""
	until=0
	router.clear_category()

func _unfinished() -> bool:
	return not pending.is_empty() or not waiting.is_empty() or category!="" or awaiting_station or typed!=""

func _set_scope(room,now:int) -> void:
	var s=room.s
	var seat=room.seat
	var who:int=room.focus_seat
	var at_desk:bool=room.route()=="stean"
	var station:String="deck" if at_desk else ("screen-a" if who==0 else "screen-b")
	var scored:bool=seat.season==2 if at_desk else s.mode in ["director-cut","zoo-shift"]
	var player:int=room.browser.pid if at_desk and room.browser.online else -1
	var key:=[who,room.control_mode,room.operator_seat,room.coop,room.speech_target,
		s.mode,s.scene,s.visit,s.shift.turn if s.mode=="zoo-shift" else -1,
		s.owner,s.paused,s.handover_count,s.cast[0],s.cast[1],_quiet(room),room.demo,
		room.route(),player,seat.active,seat.last_confirmed,seat.last_revision,seat.season,
		seat.writers.current,room.private_active(),room.ledger.playback,s.replaying]
	if scope!=key:
		var changed:=_unfinished()
		scope=key
		serial+=1
		router=Router.new()
		waiting={}
		typed=""
		_clear(room)
		if changed:
			expired+=1
			reason="focus-changed"
			if room.panel in ["voice-yes","voice-target","voice-type"]:
				room.panel="palette"
				room.notice("The scene or seat changed. Choose a new command.")
		for i in 2:
			router.set_seat_scored(i,scored)
			var slot:String=STATIONS[i][0]
			router.bind_seat_station(i,slot)
			router.bind_named_target(s.cast[i],i,slot)
			for name in STATIONS[i]:router.bind_named_target(name,i,slot)
		router.set_mode(["focused","named","seat"][room.speech_target],who)
	router.set_focus(who,station,scored,now,serial)

func clock_step(room,now:int) -> void:
	if capture_serial<0 and not _unfinished():return
	_set_scope(room,now)
	if waiting and now>int(waiting.until):
		waiting={}
		expired+=1
		_decline(room,"no-response","Stean did not return the command. Try again.")
	if pending and now>int(pending.expires_at) or category and now>until or awaiting_station and now>until:
		capture_serial=-1
		if pending:router.confirm(pending.ticket,false,now)
		_clear(room)
		expired+=1
		if room.panel in ["voice-target","voice-yes"]:room.panel="palette"
		_decline(room,"expired","That cue expired. Choose a new command.")

func capture(room) -> void:
	_set_scope(room,Time.get_ticks_msec())
	capture_serial=serial

func recognizer(room,action:String,target:String) -> bool:
	# One result per capture. A manual choice can supersede an in-flight result.
	if capture_serial==-1:return false
	var now:=Time.get_ticks_msec()
	_set_scope(room,now)
	var old:=capture_serial
	capture_serial=-1
	if old!=serial:
		return _decline(room,"capture-changed","The scene or seat changed during listening. Try again.")
	return _resolve(room,router.resolve_intent(action,target,"recognizer",now),now)

func phrase(room,text:String,source:String="typed") -> bool:
	capture_serial=-1
	var now:=Time.get_ticks_msec()
	_set_scope(room,now)
	return _resolve(room,router.resolve_phrase(text,source,now),now)


func _resolve(room,result:Dictionary,now:int) -> bool:
	pending={}
	room.pending_confirm=""
	if not result.get("ok",false):
		if awaiting_station:
			awaiting_station=false
			targets=[]
			route_prompt=""
			router.clear_pending_route()
			if room.panel=="voice-target":room.panel="palette"
		return _decline(room,str(result.get("reason","unknown")))
	match str(result.get("status","")):
		"need-target":
			targets=[]
			category=result.category
			awaiting_station=false
			route_prompt=""
			targets=result.targets.duplicate()
			if targets.is_empty():
				_clear(room)
				return _decline(room,"named-target-required")
			until=now+Router.CATEGORY_MAX_AGE_MS
			room.panel="voice-target"
			return true
		"need-station":
			category=""
			awaiting_station=true
			route_prompt=str(result.action).replace("-"," ")+" "+str(result.target).replace("-"," ")
			targets=result.targets.duplicate()
			if targets.is_empty():
				_clear(room)
				return _decline(room,"named-target-required")
			until=now+Router.CATEGORY_MAX_AGE_MS
			room.panel="voice-target"
			return true
		"confirm":
			category=""
			awaiting_station=false
			pending=result
			room.pending_confirm=result.action.replace("-"," ")+" "+result.target.replace("-"," ")
			room.panel="voice-yes"
			return true
		"cancelled":
			restore(room)
			return true
		"dispatch":
			_clear(room)
			var accepted:=_dispatch(room,result)
			if not accepted and room.panel in ["voice-target","voice-yes"]:room.panel="palette"
			return accepted
	return false

func decision(room,yes:bool,who:int) -> bool:
	var now:=Time.get_ticks_msec()
	_set_scope(room,now)
	if pending.is_empty():return _decline(room,"expired","No current confirmation.")
	if int(pending.seat)!=who:return _decline(room,"other-seat","Confirm from the seat that asked.")
	return _resolve(room,router.confirm(pending.ticket,yes,now),now)

func _action(room,action:String,t:String) -> String:
	match action:
		"meeting":return "start-meeting"
		"show":
			if t in Router.ANIMALS and t in [room.s.cast[0],room.s.cast[1]]:return "shot-3"
			if t in ["screen-a","left-screen","feed-a"]:return "shot-1"
			if t in ["screen-b","right-screen","feed-b"]:return "shot-2"
			return {"paper":"show-page","mail":"show-mail","deck":"show-deck","screen":"show-screen","board":"switch-board"}.get(t,"")
		"close":
			if t in STATIONS[0]:return "close-a"
			if t in STATIONS[1]:return "close-b"
		"switch":return "switch-board"
		"gesture","transport":return t
		"cue":return "next"
		"count":return "beads"
		"hand-over","write":return action
		"apply":
			if t=="amber":return "apply-18"
		"discard":
			if t=="draft":return "discard-19"
		"restore":
			if t=="blue":return "restore-17"
	return ""

func _quiet(room) -> bool:
	return room.s.act=="beads" or room.s.flags.has("bead_count")

func _dispatch(room,out:Dictionary) -> bool:
	if room.private_active() or room.ledger.playback or room.s.replaying or room.demo:
		return _decline(room,"restricted-view","Return to a live rehearsal to cue this action.")
	if _quiet(room):return _decline(room,"quiet","Wait for the quiet moment to finish.")
	var id:=_action(room,out.action,out.target)
	var who:int=out.seat
	if id=="":return _decline(room,"invalid-operation","Choose Apply amber or Restore blue for this fixture.")
	if not room._allowed(id,who,"voice"):return false
	if room.s.paused and id=="pause":
		return _decline(room,"already-paused","Already paused. Choose Resume to continue.")
	if room.s.paused and id not in ["resume","stop","pause"]:
		return _decline(room,"paused","Resume the scene before giving that cue.")
	if id=="shot-3":
		var index:int=room.s.cast.find(out.target)
		if out.target in STATIONS[0]:index=0
		if out.target in STATIONS[1]:index=1
		if index not in [0,1]:return _decline(room,"not-on-set")
		restore(room,true)
		room.s.active_role=index
		return room.command(id,who,"voice")
	var desk:bool=room.browser.online and room.route()=="stean"
	if id in EDITS:
		if not desk or room.seat.active!=room.seat.BAY:
			return _decline(room,"needs-workspace","Open Paper Bay to edit a revision.")
		if room.seat.season==2 or room.seat.locks or room.seat.lock_pending:
			return _decline(room,"scored-seek","Scored playback follows the original cues. Seeking is disabled.")
		if not room._allowed("work-input",who,"voice"):return false
		if int(EDITS[id])<=int(room.seat.latest):
			return _decline(room,"forward-only","This cue is behind you. Restart Paper Bay for another take.")
	if desk and (id in room.seat.COMMANDS or id in EDITS):
		if waiting or room.seat.request>=0:return _decline(room,"pending","Wait for the previous cue.")
		next_request=next_request%2000000000+1
		waiting={"nonce":next_request,"serial":serial,"id":id,"who":who,"until":Time.get_ticks_msec()+4400}
		if not room.browser.action("fixture_command",{"id":id,"nonce":next_request}):
			waiting={}
			return _decline(room,"no-bridge","Open the local workspace again.")
		sent+=1
		restore(room,id not in EDITS)
		return true
	if id=="show-mail":return _decline(room,"private","Use the private library for local mail.")
	restore(room,true)
	if id=="show-deck":return room.open_seat()
	if id=="stop":return room.command("home",who,"voice")
	return room.command(id,who,"voice")

func echo(room,id:String,nonce:int) -> bool:
	## A delayed acknowledgement can never become a second untagged command.
	var now:=Time.get_ticks_msec()
	_set_scope(room,now)
	if waiting.is_empty() or nonce!=int(waiting.nonce) or id!=waiting.id:return false
	var item:=waiting
	waiting={}
	if item.serial!=serial or now>item.until or room.route()!="stean":return false
	if not room._allowed(id,item.who,"voice"):return false
	if id in EDITS:
		if not room._allowed("work-input",item.who,"voice"):return false
		# A named cue can belong to the other writer while focus stays here.
		if not room.seat.advance_to(EDITS[id],int(item.who)):return _decline(room,"rejected","The workspace could not make that change.")
	elif not room.from_seat(id,int(item.who)):return _decline(room,"stage-busy","The scene did not accept that cue. Wait for the current action to finish.")
	received+=1
	last_id=id
	return true

func _decline(room,why:String,hint:String="") -> bool:
	reason=why
	if not hint:hint={
		"named-target-required":"Name an animal on set, or use the left or right screen.",
		"named-target-requires-named-mode":"Choose Named under Voice target to address an animal.",
		"target-belongs-to-other-seat":"That target belongs to the other seat.",
		"unbound-named-target":"That animal is off set.",
		"target-without-category":"Choose a category before naming a target."
	}.get(why,"Choose one command from the panel.")
	room.notice(hint,2.6)
	if room.panel=="voice-yes" and pending.is_empty():room.panel="palette"
	return false

func open(room) -> void:
	previous="stean" if room.panel=="stean" else ""
	room.direct_focus=false
	room.panel="palette"
	typed=""

func restore(room,to_set:bool=false) -> void:
	if to_set and room.panel=="stean":
		room.panel=""
		room.direct_focus=false
		room.browser_focused=false
	if room.panel in ["voice-target","voice-yes","voice-type","voice-groups","palette"]:
		room.panel="" if to_set else previous
	typed=""
	previous=""

func cancel(room) -> void:
	capture_serial=-1
	if pending:router.confirm(pending.ticket,false)
	_clear(room)
	restore(room)

func button(room,id:String) -> bool:
	capture_serial=-1
	var now:=Time.get_ticks_msec()
	_set_scope(room,now)
	if id.begins_with("group-"):return phrase(room,id.trim_prefix("group-"),"palette")
	if id.begins_with("pick-"):
		return _resolve(room,router.resolve_intent("target",id.trim_prefix("pick-"),"palette",now),now)
	if id.begins_with("say-"):return phrase(room,id.trim_prefix("say-").replace("-"," "),"palette")
	match id:
		"type":
			typed=""
			room.panel="voice-type"
		"send":
			if room.panel!="voice-type":return false
			var text:=typed
			typed=""
			return phrase(room,text)
		"groups":
			typed=""
			_clear(room)
			room.panel="voice-groups"
		_:return false
	return true

func type_key(room,ev:InputEventKey) -> void:
	if ev.keycode==KEY_BACKSPACE:typed=typed.left(maxi(0,typed.length()-1))
	elif ev.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		button(room,"send")
	elif ev.unicode>=32 and ev.unicode<=126 and typed.length()<Router.MAX_INPUT_CHARS:
		typed+=String.chr(ev.unicode)

func menu(room) -> Array:
	var mode:String=room.panel
	var items:=[]
	var lead:=""
	match mode:
		"voice-yes":
			lead="Seat %s   /   %s   ·   Confirm once before this request expires."%["A" if int(pending.get("seat",room.focus_seat))==0 else "B",room.pending_confirm.capitalize()]
			items=[["confirm-voice","Confirm cue"],["cancel-voice","Cancel"]]
		"voice-groups":
			lead="Choose an action. Then tap or say its target."
			for key in NAMES:items.append(["cue-group-"+key,NAMES[key]])
		"voice-target":
			lead=("Choose an animal or screen for “%s” or say “target” and its name."%route_prompt) if awaiting_station else "Choose a target for “%s” or hold the voice control and say “target” followed by its name."%category
			for key in targets:items.append(["cue-pick-"+key,str(key).replace("-"," ").capitalize()])
			items.append(["cue-groups","Other actions"])
		"voice-type":
			lead="Type one command and press Enter. Examples include “wave”, “show paper” and “pass the deck”."
			items=[["cue-send",typed+"  ▏" if typed else "Type here  ▏"],["cue-groups","Browse commands"]]
		_:
			lead=("Hold %s or the right shoulder button, or tap Listen for four seconds."%OS.get_keycode_string(room.binding.mic)) if room.permissioned_voice else "The microphone is off. Choose a command or type one to direct the scene."
			items=[["cue-groups","Browse commands"],["cue-type","Type a command"],["say-wave","Wave"],["say-pass-the-deck","Pass device"],["say-show-screen","Show screen"],["say-show-paper","Show printout"],["say-count-beads","Japa"],["set-target","Voice target",room.TARGET[room.speech_target]],["say-resume","Resume"] if room.s.paused else ["say-pause","Pause"]]
			if room.permissioned_voice:items.push_front(["voice","Listen once"])
			else:items.append(["say-show-deck","Show Stean"])
	return [lead,items]
