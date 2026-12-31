extends RefCounted
## Performance marks never become circuit badges, live mail or real approvals.
const Shift=preload("res://floor/shift.gd")
const PROTOCOL:="wc-floor/1"
const ACTIVITIES:=["director-cut","zoo-shift","stage","preview"]
const DURATION:={"wave":1.65,"bow":1.68,"beads":4.95,"show-page":2.65,"show-screen":2.46,"hand-over":2.38,"write":5.95,"nod":1.05,"focus":1.3,"raise":1.36,"return":2.05,"read":2.1,"show-deck":1.75,"show-mail":1.48}
const CAST:=[
	["bear","wolf","fox","owl"],
	["lion","cat","owl","eagle"],
	["ganesha","frog","panda","tiger"],
	["fox","bear","wolf","owl"],
	["eagle","lion","cat","frog"],
	["tiger","panda","bat","ganesha"],
	["leopard","otter","frog","cat"],
	["beetle","fox","bear","wolf"]
]
const CHAPTERS:=["Arrival","The amber board","Two live feeds","A shared screen","The printed cue","A written note","The final cut"]
var mode:="preview"
var scene:="welcome"
var act:=""
var state_age:=0.
var act_age:=0.
var instant:=0.
var act_duration:=0.
var queued:=""
var active_role:=0
var owner:=0
var origin:=0
var beat:=0
var visit:=0
var paused:=false
var paused_for_focus:=false
var witness:=0
var proof_b:=-1
var last_b:=-1
var last_a:=-1
var step:=0
var errors:=0
var round_id:=0
var chosen:=0
var shot:=0
var score:=0
var wins:={}
var flags:={}
var last_input:=""
var caption:=""
var response_time:=0.
var handover_count:=0
var paper:="ferry"
var prop:="handheld"
var face:="call"
var cut:="two"
var live_a:=true
var live_b:=true
var history:=[]
var shift=Shift.new()
var requested:=""
var new_event:=0
var new_view:=0
var takes:=0
var show_card:=false
var replaying:=false
var seed_value:=123
var cast:=[]
var stean_cue:=0
var stean_active:="R17"
var route:="call"
var inspect:=""

func _init()->void:
	setup("preview")

func setup(kind:String,seed_number:=123)->void:
	if kind not in ACTIVITIES:return
	mode=kind
	seed_value=seed_number
	paused=false
	paused_for_focus=false
	instant=0.
	round_id+=1
	history.clear()
	replaying=false
	flags={}
	wins={}
	owner=0
	step=0
	score=0
	errors=0
	handover_count=0
	active_role=0
	origin=0
	requested=""
	response_time=0.
	act=""
	queued=""
	caption=""
	face="call"
	cut="two"
	prop="handheld"
	paper="ferry"
	route="call"
	inspect=""
	live_a=true
	live_b=true
	show_card=false
	proof_b=-1
	last_b=-1
	last_a=-1
	witness=0
	takes=0
	stean_cue=0
	stean_active="R17"
	shot=0
	change_cast(0)
	match mode:
		"director-cut":
			live_a=false
			live_b=false
			face="sealed"
			prop="tablet"
			route="privacy"
			jump("invite",0)
		"zoo-shift":
			shift.reset(seed_value)
			change_cast(4)
			route="mail"
			face="mail"
			prop="phone"
			jump("shift",0)
		"stage":jump("studio",0)
		_:jump("welcome",0)

func change_cast(index:int)->void:
	chosen=posmod(index,CAST.size())
	cast=CAST[chosen].duplicate()
	new_view+=1

func jump(where:String,chapter:=-1)->void:
	scene=where
	visit+=1
	state_age=0.
	if chapter>=0:beat=chapter
	shot=0
	new_view+=1

func message(s:String,period:=2.45)->void:
	caption=s
	response_time=period
	new_event+=1

func award(mark:String,points:=100)->bool:
	if wins.has(mark):return false
	wins[mark]=points
	score+=points
	return true

func wrong(s:String)->bool:
	errors+=1
	message(s,3.1)
	return false

func blocked()->bool:
	return not act.is_empty()

func amount()->float:
	return clampf(act_age/maxf(act_duration,.001),0.,1.) if blocked() else 0.

func movement()->float:
	return smoothstep(.20,.80,amount())

func animate(name:String,after:="",seat:=-1)->bool:
	if blocked() or not DURATION.has(name):return false
	act=name
	act_duration=DURATION[name]
	act_age=0.
	queued=after
	active_role=seat if seat>=0 else owner
	origin=owner
	new_event+=1
	takes+=1
	return true

func observe(a:int,b:int)->void:
	# Advance witness evidence only on distinct presented video frames.
	if live_a and a>last_a:last_a=a
	if live_b and b>last_b:
		last_b=b
		if scene=="witness" and not live_a and proof_b>=0 and b>proof_b:
			witness+=1

func advance(dt:float)->void:
	if paused:return
	var d:=clampf(dt,0.,.12)
	instant+=d
	state_age+=d
	response_time=maxf(0.,response_time-d)
	if mode=="zoo-shift" and not blocked():shift.advance(self,d)
	if not blocked():return
	act_age+=d
	if act_age>=act_duration:complete_take()

func complete_take()->void:
	var done:=act
	var next:=queued
	act=""
	queued=""
	if done=="hand-over":
		owner=1-origin
		handover_count+=1
		message("%s has the %s."%[str(cast[owner]).capitalize(),{"phone":"phone","tablet":"tablet"}.get(prop,"Deck")],1.8)
	if mode=="zoo-shift":
		shift.after(self,done,next)
		return
	match next:
		"permission":
			face="amber"
			route="amber"
			live_a=true
			live_b=true
			jump("amber",1)
		"chosen":
			flags["amber"]=true
			award("amber")
			jump("close-turn")
		"counter":
			face="counter"
			route="counter"
			step=0
			jump("counter")
		"two-live":
			prop="handheld"
			route="call"
			face="call"
			witness=0
			jump("feeds",2)
		"reveal":
			jump("pass",3)
		"receive":
			award("transfer")
			jump("read-back")
		"ferry":
			cut="right"
			prop="phone"
			paper="ferry"
			face="quiet"
			route="quiet"
			jump("ask-dot",4)
		"print":
			flags["shown"]=true
			jump("read-card")
		"witnessed":
			prop="tablet"
			face="notes"
			route="notes"
			owner=0
			change_cast(2)
			jump("notes",5)
		"ink":
			award("notes")
			flags["ink"]=true
			jump("notes-show")
		"thanks":
			award("present")
			jump("prayer")
		"quiet":
			award("quiet")
			jump("last")
		"end":
			award("wrap")
			jump("result",6)

func title()->String:
	match mode:
		"director-cut":return "Director’s Cut"
		"zoo-shift":return shift.title(scene)
		"stage":return "Open studio"
	return "World Circuit"

const SCRIPT:={
	"welcome":["The two-screen studio",["start-meeting","Director’s Cut"],["play-shift","Zoo Shift"],["free-studio","Direct a scene"]],
	"invite":["Bear and Wolf have a call to rehearse.",["ask","Ask about the board"],["agree","Join rehearsal"],["stop","Decline"]],
	"ask":["Two turns. Only the owner can edit a board.",["agree","Join rehearsal"],["stop","Decline"]],
	"amber":["Wolf owns this board. Ask him to choose amber.",["raise","Raise a paw"],["request","Ask Wolf"],["switch-board","Swap early"]],
	"close-turn":["Wolf chose amber. Give Bear the next turn.",["switch-board","Close turn 1"],["raise","Raise a paw"]],
	"counter":["Set Bear’s counter to 3. A raised paw only asks to speak.",["subtract","–   One"],["add","+   One"],["seal","Show counter"]],
	"feeds":["Leave Fox on air. Close only feed A.",["close-b","Close B"],["close-a","Close A"],["inspect","Frame the call"]],
	"witness":["Watch the open screen. Is Fox still moving?",["retry","Reset feeds"],["confirm","B kept moving"]],
	"first-look":["Show Fox the handheld screen.",["show-screen","Show screen"],["show-page","Show paper"]],
	"pass":["Bear has finished. Put the Deck in Wolf’s paws.",["hand-over","Pass the Deck"],["wave","Wave"]],
	"read-back":["Return Fox’s greeting on the call.",["wave","Wave back"],["raise","Ask to speak"]],
	"ask-dot":["A fresh turn for Ferry 7. Wolf chose captions only.",["quiet","Agree to card B"],["ask-card","Ask about sharing"],["stop","Decline"]],
	"explain-card":["One printed timetable. No recording or spoken answer.",["quiet","Agree to card B"],["stop","Decline"]],
	"paper":["Lift the printed timetable so the camera sees it.",["show-page","Show printout"],["show-screen","Show phone"]],
	"read-card":["When does Ferry 7 depart?",["early","18:10"],["depart","18:40"],["inspect","Check the print"]],
	"notes":["Ganesha takes the minutes. Draw the handoff.",["write","Write on iPad"],["wave","Wave"]],
	"notes-show":["Turn the iPad around to share the diagram.",["show-screen","Show iPad"],["hand-over","Pass iPad"]],
	"prayer":["A quiet moment. Count japa beads with Ganesha.",["beads","Count beads"],["continue","Continue quietly"]],
	"last":["Bow to close the take.",["wave","Wave"],["bow","Bow together"]],
	"result":["That’s a wrap.",["play-shift","Zoo Shift"],["repeat","Replay take"],["home","Return"]],
	"stopped":["The rehearsal has stopped.",["start-meeting","New invitation"],["home","Return"]],
	"studio":["On the call",["wave","Wave"],["show-screen","Show screen"],["hand-over","Pass"],["show-page","Printout"],["write","Take notes"],["beads","Japa"],["bow","Bow"]]
}

func line()->String:
	if mode=="zoo-shift":return shift.line(self)
	if scene=="studio":return "%s and %s on set"%[str(cast[0]).capitalize(),str(cast[1]).capitalize()]
	return SCRIPT.get(scene,[""])[0]

func choices()->Array:
	if mode=="zoo-shift":return shift.choices(self)
	return SCRIPT.get(scene,[""]).slice(1)

func feed_action(name:String)->bool:
	if name=="close-a" and live_a:
		if not live_b:return wrong("Feed B is closed. Reset both before this cut.")
		if last_a<0 or last_b<0:return wrong("Wait for both pictures before cutting.")
		live_a=false
		proof_b=last_b
		witness=0
		if mode=="director-cut":jump("witness")
		message("A closed. Keep an eye on B.")
		return true
	if name=="close-b" and live_b:
		live_b=false
		if mode=="director-cut":
			jump("witness")
			return wrong("That cut took Fox off air. Reset the feeds and try again.")
		return true
	if name=="retry":
		live_a=true
		live_b=true
		proof_b=-1
		witness=0
		if mode=="director-cut":jump("feeds")
		return true
	return false

func direct(id:String)->bool:
	match scene:
		"invite","ask":
			if id=="ask":jump("ask");return true
			if id=="agree":
				flags["agreed"]=true
				owner=1
				return animate("nod","permission",0)
		"amber":
			if id=="request":
				message("Bear asks. Wolf changes his own board.")
				return animate("focus","chosen",1)
			if id=="switch-board":return wrong("Wait for Wolf’s choice before closing his turn.")
		"close-turn":
			if id=="switch-board":
				owner=0
				return animate("nod","counter",1)
		"counter":
			if id in ["add","subtract"]:
				step=clampi(step+(1 if id=="add" else -1),0,9)
				return true
			if id=="seal":
				if step!=3:return wrong("Bear’s board still reads "+str(step)+". Aim for 3.")
				award("turns")
				return animate("show-screen","two-live",0)
		"feeds","witness":
			if id=="confirm":
				if live_a or not live_b:return wrong("Reset both pictures and close A.")
				if witness<40:
					message("B is moving. Watch until the counter reaches 40.")
					return false
				award("survivor",150)
				jump("first-look")
				return true
			return feed_action(id)
		"first-look":
			if id=="show-screen":return animate(id,"reveal")
			if id=="show-page":return wrong("Fox needs the moving screen.")
		"pass":
			if id=="hand-over":return animate(id,"receive")
			if id=="wave":return animate("wave")
		"read-back":
			if id=="wave":
				award("greeting")
				return animate("wave","ferry")
		"ask-dot","explain-card":
			if id=="ask-card":jump("explain-card");return true
			if id=="quiet":
				flags["card_agreed"]=true
				jump("paper")
				return true
		"paper":
			if id=="show-page":
				show_card=true
				return animate(id,"print")
			if id=="show-screen":return wrong("Wolf has the printed copy.")
		"read-card":
			if id=="early":return wrong("That is the boarding time. Check the second line.")
			if id=="depart":
				award("caption",150)
				show_card=false
				return animate("nod","witnessed")
		"notes":
			if id=="write":return animate("write","ink")
			if id=="wave":return animate("wave","",1)
		"notes-show":
			if id=="show-screen":return animate(id,"thanks")
			if id=="hand-over":return wrong("Panda is watching remotely. Face the diagram toward the lens.")
		"prayer":
			if id=="beads":return animate(id,"quiet")
			if id=="continue":jump("last");return true
		"last":
			if id=="bow":return animate("bow","end")
			if id=="wave":return animate("wave")
	if id=="raise" and scene in ["amber","close-turn","read-back"]:
		message("A raised paw asks to speak. The same animal still owns the turn.")
		return animate("raise","",1-owner)
	return false

func stop()->void:
	paused=false
	act=""
	queued=""
	live_a=false
	live_b=false
	face="sealed"
	route="privacy"
	prop=""
	show_card=false
	response_time=0.
	proof_b=-1
	witness=0
	flags.clear()
	cut="two"
	inspect=""
	if mode=="zoo-shift":shift.cancel()
	jump("stopped")

func studio(id:String)->bool:
	if id=="swap-cast":
		change_cast(chosen+1)
		owner=0
		return true
	if id in ["close-a","close-b","retry"]:return feed_action(id)
	if id=="switch-board":
		face="mail" if face=="stean" else "call" if face=="mail" else "stean"
		route=face
		prop="phone" if face=="mail" else "handheld"
		return animate("show-screen")
	if id=="next":return studio(["wave","bow","show-screen","hand-over","show-page","write","beads"][takes%7])
	if id in DURATION:
		if id=="write":
			if not "ganesha" in cast.slice(0,2):change_cast(2)
			owner=0
			prop="tablet"
			face="notes"
			route="notes"
			flags["ink"]=true
		if id=="show-page":
			paper="harbor" if face=="stean" else "ferry"
			show_card=false
		if id in ["show-mail","show-deck"]:
			prop="phone" if id=="show-mail" else "handheld"
			face="mail" if id=="show-mail" else "stean"
			route=face
		return animate(id)
	return false

func can_repeat()->bool:
	return scene in ["result","shift-end"] and not history.is_empty() and not paused

func handle(id:String,source:="player")->bool:
	if id.is_empty() or id.length()>40:return false
	var tick:=roundi(instant*1000.)
	var before:=scene
	var last:=round_id
	var accepted:=_dispatch(id)
	if round_id==last and history.size()<1024:
		history.append({"ms":tick,"scene":before,"id":id,"ok":accepted,"source":source,"after":scene,"score":score,"take":takes})
	if accepted:last_input=id
	return accepted

func _dispatch(id:String)->bool:
	match id:
		"exit","arcade","classic-zoo","classic-cut","mailbox","bench":
			requested=id
			return true
		"stop":
			stop()
			return true
		"home":
			setup("preview",seed_value)
			return true
		"pause","resume":
			var was:=paused
			paused=id=="pause"
			paused_for_focus=false
			return paused!=was
		"repeat":
			if not can_repeat():return false
			requested="repeat"
			return true
	if paused:return false
	if id=="camera":
		shot=(shot+1)%4
		return true
	if id=="inspect":
		shot=0 if shot!=0 else 2 if scene in ["paper","read-card"] else 1
		return true
	if blocked():return false
	if id in ["start-meeting","play-shift","free-studio"]:
		setup({"start-meeting":"director-cut","play-shift":"zoo-shift","free-studio":"stage"}[id],seed_value)
		return true
	if scene=="stopped":return false
	if mode=="zoo-shift":return shift.handle(self,id)
	if mode=="director-cut":return direct(id)
	if mode=="preview":
		if id not in DURATION and id not in ["swap-cast","switch-board","next"]:return false
		setup("stage",seed_value)
	return studio(id)
