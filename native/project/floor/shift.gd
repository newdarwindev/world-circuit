extends RefCounted
## Zoo Shift / studio shift. The four game variants keep separate mechanics.
## PB-01 uses the pinned local graph when available, otherwise a named practice subset.
const TRACKS:=["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"]
const PASS:=[
	["The review packet","Eagle has the brief. Get it to Lion for the offline rehearsal.",4,"tablet","brief"],
	["Controller check","Bear needs to pass the Deck. A lit button is not a physical test.",0,"handheld","stean"],
	["The display proof","Lion has the new scene for Cat. Hand over the preview.",1,"phone","media"],
	["Ferry notes","Take Ganesha’s meeting notes to Frog’s draft desk.",2,"tablet","notes"]
]
const JOBS:=[
	[24,"Try amber on a copy",["R17 original","R18 draft","R19 draft"],["Red","Blue","Amber"],1,2,34],
	[61,"The controller check failed",["Apply all","Discard R19","Delete R18"],["Keep R18","Keep R19","No tile"],1,0,64],
	[73,"Close Paper Bay",["Restore R17","Publish R19","Reset all"],["Amber","Halt","Blue"],0,2,91],
]
const SLIPS:=[
	[34,"F1","R18 amber","The edit was applied.",true],
	[43,"A1","Model ran","The model gate was skipped.",false],
	[61,"F2","R19 active","The draft failed its check.",false],
	[64,"F3","R18 retained","The failed draft was discarded.",true],
	[73,"B1","Buttons verified","No staffed test took place.",false],
	[91,"X1","R17 restored","Harbor returned to blue.",true]
]
const SHAPES:=["Circle","Cross","Square","Diamond"]
const GLYPHS:=["●","×","■","◆"]
const DEMOS:=[
	["Recipient-seat readability",0,"Compare the object from the receiving seat."],
	["Revision-bound handoff",1,"Show the build label and pass its device."],
	["Live partner feed",0,"Keep the other animal visible in the camera-ready take."]
]
const RIG_PAIRS:=[[1,1],[0,2],[2,0]]
const RIG_NAMES:=["Wide","Portrait","Macro"]
const DEMO_VIEWS:=[
	["Receiver view","Sender view"],
	["Untitled still","R18 on device"],
	["Partner in motion","Frozen frame"]
]
const SLIP_RESULTS:={"F1":"APPLIED","F3":"REOPENING","X1":"MATCH"}
const MARK_SECONDS:=1.1
var proof_source:=""

var track:=0
var seconds:=0.
var metric:=0.
var marker:=.5
var pin:=1
var turn:=0
var cursor:=[0,0]
var ready:=[false,false]
var success:=[false,false,false,false]
var pieces:=[]
var step:=0
var marks:=[]
var drawn:=0
var errors:=0
var misses:=0
var taps:=0
var streak:=0
var clear:={}
var speed:=.4
var threshold:=.18
var target:=.6
var random:=RandomNumberGenerator.new()
var seed_id:=1
var sequence:=[]
var orders:=[]
var harbor:=[]
var stage_receipts:=[]
var note:=""
var stopped:=false
var full_shift:=false
var waiting:=false
var expected_node:=0
var response_secs:=0.
var split:=false
## Contest bookkeeping is deliberately local to this run.  It is never a real
## mailbox receipt or an external approval.
var variant:=""
var submitted:=false
var delivered:=false
var acknowledged:=false
var cooldown:=0.
var handoff_owner:=0
var recovery_step:=0
var contest_order:=["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"]
var sequence_visible:=false
var fixture_kind:="unavailable"
var demo_choice:=0
var desk_phase:=0
## Explicit local rehearsal only. Session.setup/reset leaves this off.
var rehearsal_mode:=false

func _init()->void:
	var source:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://partners/paper-bay.json")) if FileAccess.file_exists("res://partners/paper-bay.json") else null
	if source is Dictionary and source.get("fixture_id","")=="PB-01" and source.nodes.size()==96:
		harbor=source.nodes
		fixture_kind="pinned PB-01 offline graph"
	else:
		make_portable_fixture()

func make_portable_fixture()->void:
	## Limited local fallback: only the six named, approved cue IDs and revision
	## labels are represented. It cannot claim a live Paper Bay action occurred.
	harbor.resize(96)
	for i in 96:
		harbor[i]={"active":{"revision":"R17"},"slip":{}}
	var active_by_cue={24:"R17",34:"R18",43:"R18",61:"R18",64:"R18",73:"R18",91:"R17"}
	for cue in active_by_cue: harbor[cue-1].active.revision=active_by_cue[cue]
	for row in SLIPS:
		harbor[row[0]-1].slip={"id":row[1]}
	fixture_kind="portable safe fixture · no live validation"

func reset(seed_number:int)->void:
	seed_id=seed_number
	rehearsal_mode=false
	proof_source=""
	turn=0
	step=0
	desk_phase=0
	track=0
	success=[false,false,false,false]
	clear.clear()
	stage_receipts.clear()
	full_shift=false
	recovery_step=0
	submitted=false
	delivered=false
	acknowledged=false
	cancel()
	stopped=false
	misses=0
	streak=0

func set_rehearsal_mode(enabled:bool)->void:
	## Room may opt in after Session.setup and before starting a route.
	rehearsal_mode=enabled

func cancel()->void:
	stopped=true
	waiting=false
	seconds=0.
	pieces.clear()
	sequence.clear()
	orders.clear()
	ready=[false,false]
	expected_node=0

func title(s:String)->String:
	if s in ["shift","stopped","shift-end"]:return "Zoo Shift"
	return TRACKS[track]

func label()->String:
	return "%d / 4   ·   %s"%[track+1,TRACKS[track]]

func harbor_node(index:int)->Dictionary:
	return harbor[index-1] if index>=1 and index<=harbor.size() else {}

func start(s,which:int,resume:=false)->void:
	if which<0 or which>=4:return
	stopped=false
	track=which
	if not resume:recovery_step=0
	random.seed=seed_id+which*137
	turn=mini(recovery_step,[4,3,4,6][which]-1) if resume else 0
	waiting=false
	step=0
	drawn=0
	errors=0
	seconds=[48.,72.,75.,46.][which]
	marker=.1
	metric=.0
	threshold=.20
	target=.62
	speed=.55
	s.owner=0
	s.active_role=0
	s.live_a=true
	s.live_b=true
	s.shot=0
	s.show_card=false
	s.response_time=0.
	s.flags={}
	note=""
	match track:
		0:prepare_relay(s)
		1:
			s.change_cast(0)
			s.cast=["owl","bear","fox","lion"]
			s.prop="handheld"
			s.face="stean"
			s.route="stean"
			prepare_desk(s)
		2:
			s.change_cast(3)
			s.cast=["fox","owl","bear","lion"]
			s.face="signal"
			s.route="signal"
			s.prop="handheld"
			prepare_signal(s)
		3:
			s.change_cast(1)
			s.cast=["fox","bear","owl","lion"]
			s.prop="phone"
			s.face="mail"
			s.route="mail"
			var bag:=[0,1,2,3,4,5]
			orders.clear()
			while not bag.is_empty():orders.append(bag.pop_at(random.randi_range(0,bag.size()-1)))
			prepare_receipt(s)

func prepare_relay(s)->void:
	var parcel:Array=PASS[turn]
	variant="device pass" if turn%2==0 else "revision-bound build"
	handoff_owner=0
	submitted=false
	delivered=false
	acknowledged=false
	cooldown=0.
	s.change_cast(parcel[2])
	s.owner=0
	s.prop=parcel[3]
	s.route=parcel[4]
	s.face=parcel[4]
	if turn%2==0:
		s.face="call"
		s.route="call"
	if turn==1: s.cast[1]="owl"
	marker=0.
	metric=0.
	target=[.64,.26,.73,.40][turn]
	threshold=.19-.018*turn
	speed=.5+turn*.085
	s.jump("relay",track)

func prepare_desk(s)->void:
	cursor=[0,0]
	ready=[false,false]
	waiting=false
	desk_phase=0
	variant="paired camera rigs"
	proof_source=""
	submitted=false
	delivered=false
	acknowledged=false
	cooldown=0.
	pin=int(JOBS[turn][0])
	s.stean_cue=pin
	s.stean_active=str(harbor_node(pin).get("active",{}).get("revision",""))
	s.jump("raid",track)

func prepare_signal(s)->void:
	variant="stylus marks" if turn%2==0 else "hand / wing gestures"
	submitted=false
	delivered=false
	acknowledged=false
	cooldown=0.
	handoff_owner=0
	sequence_visible=true
	s.owner=0
	s.active_role=0
	s.prop="tablet" if turn%2==0 else "handheld"
	drawn=0
	random.seed=seed_id+track*137+turn*1879
	sequence.clear()
	for n in (3+mini(turn,2)):
		sequence.append(random.randi_range(0,3))
	step=0
	s.jump("reveal",track)

func receipt()->Array:
	return SLIPS[orders[turn]]

## Public, neutral inspection readout. It returns only the displayed claim and
## the cue's source detail; validation and hidden outcomes are never exposed.
func inspection()->Dictionary:
	if track!=3:return {}
	if turn>=3 and turn<6:
		var demo_index:=turn-3
		var demo:Array=DEMOS[demo_index]
		var views:Array=DEMO_VIEWS[demo_index]
		var demo_ids:=["DEMO-A","DEMO-B","DEMO-C"]
		return {"id":demo_ids[demo_index],"claim":str(demo[0]),"source":"Camera demonstration brief","detail":"Compare %s with %s. %s"%[str(views[0]),str(views[1]),str(demo[2])],"revision":"R18" if demo_index==1 else ""}
	if turn<0 or turn>=3 or orders.size()<=turn:return {}
	var slip:Array=receipt()
	var cue:=int(slip[0])
	var source_node:=harbor_node(cue)
	var detail:=str(slip[3])
	var revision:=""
	var source_label:="Zoo Shift game brief fallback · no PB-01 validation"
	if fixture_kind.begins_with("pinned") and not source_node.is_empty():
		var pinned_slip:Variant=source_node.get("slip",{})
		var active:Variant=source_node.get("active",{})
		if pinned_slip is Dictionary and str(pinned_slip.get("id",""))==str(slip[1]):
			detail=str(pinned_slip.get("detail",detail))
			source_label="PB-01 pinned offline graph"
		if active is Dictionary:revision=str(active.get("revision",""))
	elif not source_node.is_empty():
		var fallback_active:Variant=source_node.get("active",{})
		if fallback_active is Dictionary:revision=str(fallback_active.get("revision",""))
	return {"id":str(slip[1]),"claim":str(slip[2]),"source":source_label,"detail":detail,"revision":revision}

func prepare_receipt(s)->void:
	variant="urgent mail reply" if turn<3 else "camera-ready demonstration"
	submitted=false
	delivered=false
	acknowledged=false
	cooldown=0.
	if turn>=3:
		var demo:Array=DEMOS[turn-3]
		demo_choice=int(demo[1])
		metric=0.
		speed=.48+turn*.086
		marker=0.
		target=random.randf_range(.45,.76)
		threshold=.19-.014*turn
		s.jump("duel",track)
		return
	pin=receipt()[0]
	metric=0.
	speed=.48+turn*.086
	marker=0.
	target=random.randf_range(.45,.76)
	threshold=.19-.014*turn
	var r:Dictionary=harbor_node(pin)
	if not r.get("slip") is Dictionary or r.slip.get("id","")!=receipt()[1]:
		fail(s,"The Stean source slip is missing.")
		return
	s.stean_active=r.active.revision
	s.stean_cue=pin
	s.jump("duel",track)

func line(s)->String:
	match s.scene:
		"shift":return "Pick a game or play a full shift."
		"relay":return PASS[turn][1]
		"raid":
			if waiting:return "Checking the revision and receipt together…"
			if desk_phase==0:return "Rig the shot   ·   Owl %s, Bear %s."%[RIG_NAMES[RIG_PAIRS[turn][0]],RIG_NAMES[RIG_PAIRS[turn][1]]]
			return str(JOBS[turn][1])+". Match the edit with its result."
		"reveal":return "Watch Fox trace the marks." if turn%2==0 else "Watch Fox signal in order."
		"conceal":return "Receiver, take the Deck. The pattern is hidden."
		"answer":return "Repeat the caller’s signs in order.  %d / %d"%[step,sequence.size()]
		"duel":return (str(DEMOS[turn-3][2])+"  ·  Select the camera take on the mark." if turn>=3 else "Stamp a true claim on the mark. Hold a false one. · "+variant)
		"retry":return note
		"break":return TRACKS[track]+" filmed."
		"stopped":return "The shift has stopped."
		"shift-end":return "All four activities complete." if success.count(true)==4 else TRACKS[track]+" complete."
	return ""

func choices(s)->Array:
	match s.scene:
		"shift":return [["all","Full shift"],["pipeline","Pipeline"],["desk-raid","Desk Raid"],["signal","Signal Jam"],["deadline","Deadline Duel"]]
		"relay":return [["hand-over","Pass on the mark"],["show-screen","Check screen"]]
		"raid":
			if waiting:
				var waiting_choices:Array=[["cancel","Cancel"]]
				if rehearsal_mode:
					var request:Dictionary=board_snapshot().get("practice_cue",{})
					if not request.is_empty():
						waiting_choices.append(["practice-cue","Use %s · %s · %s"%[request.cue,request.revision,request.slip]])
				return waiting_choices
			return [["left","A   ‹"],["right","A   ›"],["lock-a","A ready" if not ready[0] else "Change A"],["other-left","B   ‹"],["other-right","B   ›"],["lock-b","B ready" if not ready[1] else "Change B"]]
		"reveal":return [["hand-over","Hide & pass"]]
		"conceal":return [["receiver","I have the Deck"]]
		"answer":return [["s0","Circle"],["s1","Cross"],["s2","Square"],["s3","Diamond"]]
		"duel":return [["demo-a","A   ·   "+DEMO_VIEWS[turn-3][0]],["demo-b","B   ·   "+DEMO_VIEWS[turn-3][1]],["inspect","View cue"]] if turn>=3 else [["stamp","Stamp"],["withhold","Hold"],["inspect","View slip"]]
		"retry":return [["try","Retry activity"],["jobs","Choose another"]]
		"break":return [["further","Next activity"],["jobs","Choose another"]]
		"shift-end":return [["repeat","Replay shift"],["start-meeting","Director’s Cut"],["home","Return"]]
		"stopped":return [["play-shift","New shift"],["home","Return"]]
	return []

func advance(s,dt:float)->void:
	if stopped or s.scene not in ["relay","raid","reveal","conceal","answer","duel"]:return
	cooldown=maxf(0.,cooldown-dt)
	if waiting:
		response_secs+=dt
		if response_secs>3.:
			waiting=false
			expected_node=0
			ready=[false,false]
			cooldown=0.
			s.message("The paired players missed their three-second confirmation window. Try the same step again.")
		return
	seconds=maxf(0.,seconds-dt)
	if seconds<=.000001:
		fail(s,"Out of time. Retry this activity to keep your earlier marks.")
		return
	if s.scene=="reveal":
		drawn=mini(sequence.size(),int(s.state_age/MARK_SECONDS)+1)
	metric+=dt*speed
	marker=pingpong(metric,1.)

func on_mark()->bool:
	return absf(marker-target)<=threshold

func fail(s,reason:String)->void:
	note=reason
	recovery_step=turn
	stopped=true
	waiting=false
	expected_node=0
	misses+=1
	s.jump("retry")

func miss(s,why:String)->bool:
	errors+=1
	streak=0
	s.wrong(why)
	if errors>=3:
		fail(s,"Three misses. "+why)
	return false

func signed(s,what:String,pts:int)->void:
	stage_receipts.append({"step":turn,"subgame":TRACKS[track],"evidence":what,"at":int(s.instant*1000.)})
	s.award(str(track)+"/"+str(turn),pts)
	streak+=1
	submitted=true
	# Delivery and human acknowledgment stay distinct from simulated submission.
	delivered=false
	acknowledged=false
	recovery_step=turn

func board_snapshot()->Dictionary:
	var total:int=[4,3,4,6][track]
	var task:String=TRACKS[track]
	var ordered:Array=[]
	var clue:=variant
	var gate:=threshold
	var now:=marker
	if track==2 and sequence_visible:
		ordered=sequence.slice(0,drawn)
	var owner_name:="A" if handoff_owner==0 else "B"
	if track==0: owner_name="courier" if handoff_owner==0 else "receiver"
	var source_label:="Local cues" if fixture_kind.begins_with("pinned") else "Practice"
	if proof_source=="paper-bay-live":source_label="PB-01 · confirmed"
	var public_practice_cue:Dictionary={}
	var public_station_options:Dictionary={}
	if rehearsal_mode and track==1 and turn<JOBS.size() and desk_phase==1 and not waiting:
		public_station_options={"a":JOBS[turn][2].duplicate(),"b":JOBS[turn][3].duplicate()}
	if rehearsal_mode and waiting:
		var local_row:=harbor_node(expected_node)
		var active:Variant=local_row.get("active",{})
		var slip_row:Variant=local_row.get("slip",{})
		if active is Dictionary and slip_row is Dictionary and not str(slip_row.get("id","")).is_empty():
			public_practice_cue={"cue":expected_node,"revision":str(active.get("revision","")),"slip":str(slip_row.get("id","")),"source":"local practice fixture"}
	if rehearsal_mode:source_label="REHEARSAL · local fixture · no production receipt"
	return {"title":"ZOO SHIFT / "+task.to_upper(),"task":task,"variant":clue,"turn":turn,"total":total,"progress":float(turn)/float(maxi(1,total)),"step":step,"step_total":sequence.size() if track==2 else 0,"ordered":ordered,"gate":gate,"target":target,"marker":now,"seconds":seconds,"owner":owner_name,"submitted":submitted,"delivered":delivered,"acknowledged":acknowledged,"cooldown":cooldown,"waiting":waiting,"recovery":recovery_step,"note":note,"source":source_label,"rehearsal_mode":rehearsal_mode,"practice_cue":public_practice_cue,"station_options":public_station_options}

func after(s,_act:String,next:String)->void:
	if _act=="hand-over": handoff_owner=s.owner
	if stopped or next!="next-step":return
	turn+=1
	if turn>=[4,3,4,6][track]:
		stopped=true
		success[track]=true
		clear[track]=true
		if not false in success:
			s.award("full-shift",250)
			s.jump("shift-end")
		else:s.jump("break")
		return
	match track:
		0:prepare_relay(s)
		1:prepare_desk(s)
		2:prepare_signal(s)
		3:prepare_receipt(s)

func handle(s,id:String)->bool:
	if s.blocked():return false
	if id=="jobs":
		cancel()
		s.jump("shift")
		return true
	match s.scene:
		"shift":
			var k:=["pipeline","desk-raid","signal","deadline"].find(id)
			full_shift=id=="all"
			if full_shift:k=success.find(false)
			if k<0:return false
			start(s,k)
			return true
		"break":
			if id!="further":return false
			var slot:=(track+1)%4
			for n in 4:
				if not success[slot]:break
				slot=(slot+1)%4
			start(s,slot)
			return true
		"retry":
			if id!="try":return false
			start(s,track,true)
			return true
		"relay":
			if id=="show-screen":return s.animate(id)
			if id!="hand-over":return false
			if not on_mark():return miss(s,"Wait until the shuttle enters the green band.")
			if turn%2==1:s.flags["revision_bound_build"]=true
			signed(s,PASS[turn][0],100)
			return s.animate(id,"next-step")
		"raid":return desk_pick(s,id)
		"reveal":
			if id!="hand-over":return false
			sequence_visible=false
			s.jump("conceal")
			return s.animate("hand-over")
		"conceal":
			if id!="receiver":return false
			step=0
			s.jump("answer")
			return true
		"answer":
			if id not in ["s0","s1","s2","s3"]:return false
			var choice:=int(id[1])
			if choice!=sequence[step]:
				prepare_signal(s)
				return miss(s,"The sign did not match. Study it and try again.")
			step+=1
			if step==sequence.size():
				signed(s,"Order checked",125)
				return s.animate("wave","next-step")
			return true
		"duel":
			if id=="inspect":
				return not inspection().is_empty()
			if turn>=3:
				if id not in ["demo-a","demo-b"]:return false
				if not on_mark():return miss(s,"Choose the take while the camera mark is inside the striped band.")
				var choice:=0 if id=="demo-a" else 1
				if choice!=demo_choice:return miss(s,"That take misses the requested camera proof. Retry the same demonstration.")
				signed(s,"Camera demo %d"%(turn-2),125)
				s.flags["camera_demo_submitted"]=true
				s.message(str(DEMOS[turn-3][2]))
				return s.animate("show-screen","next-step")
			if id not in ["stamp","withhold"]:return false
			var ok:bool=receipt()[4]
			if id=="stamp" and not on_mark():return miss(s,"Stamp only while the letter is in the green band.")
			if (id=="stamp")!=ok:return miss(s,receipt()[3])
			signed(s,receipt()[1],100)
			if turn<3:s.flags["simulated_mail_submission"]=true
			s.message(receipt()[3])
			return s.animate("nod" if ok else "raise","next-step")
	return false

func desk_pick(s,id:String)->bool:
	if waiting:
		if id=="practice-cue" and rehearsal_mode:
			var row:=harbor_node(expected_node)
			var active:Variant=row.get("active",{})
			var slip_row:Variant=row.get("slip",{})
			if not active is Dictionary or not slip_row is Dictionary:return false
			return from_stean(s,expected_node,str(active.get("revision","")),str(slip_row.get("id","")),"practice")
		if id!="cancel":return false
		expected_node=0
		waiting=false
		ready=[false,false]
		return true
	var seat:=0 if id in ["left","right","lock-a"] else 1 if id in ["other-left","other-right","lock-b"] else -1
	if seat<0:return false
	if id.begins_with("lock"):
		ready[seat]=not ready[seat]
		handoff_owner=seat
	else:
		cursor[seat]=posmod(cursor[seat]+(1 if id.ends_with("right") else -1),3)
		ready[seat]=false
	if not (ready[0] and ready[1]):return true
	if desk_phase==0:
		var rig:Array=RIG_PAIRS[turn]
		if cursor[0]!=rig[0] or cursor[1]!=rig[1]:
			ready=[false,false]
			return miss(s,"The two camera rigs must pair before the workstation opens.")
		desk_phase=1
		variant="shared workstation"
		cursor=[0,0]
		ready=[false,false]
		s.flags["camera_rigs_matched"]=true
		s.message("Both camera rigs are paired. Now assemble the shared workstation.")
		return true
	var check:Array=JOBS[turn]
	if cursor[0]!=check[4] or cursor[1]!=check[5]:
		ready=[false,false]
		return miss(s,["Change a copy of R17 to amber.","Keep the good tile. Only the failed edit should go.","Use the entry copy, the blue R17 tile."][turn])
	expected_node=check[6]
	response_secs=0.
	waiting=true
	cooldown=3.
	s.requested="advance-stean"
	return true

func from_stean(s,cue:int,revision:String,slip:String,source:String)->bool:
	if stopped or not waiting or s.scene!="raid" or cue!=expected_node:return false
	if source not in ["paper-bay-live","graph-offline","practice"]:return false
	if (source=="practice")!=rehearsal_mode:return false
	if source=="paper-bay-live" and not fixture_kind.begins_with("pinned"):return false
	var row:=harbor_node(cue)
	if not row or not row.get("slip") is Dictionary or revision!=row.active.revision or slip!=row.slip.id:return false
	s.requested=""
	proof_source=source
	waiting=false
	s.stean_active=revision
	s.stean_cue=cue
	if source=="practice":
		s.flags["practice_cue_verified"]=true
		s.message("Practice cue verified · %s / %s · no production receipt or points."%[slip,revision])
	else:
		signed(s,slip+"/"+revision+"/"+source,175)
		s.message("%s    ·    %s    ·    %s"%[slip,revision,{"graph-offline":"Local cue sheet","paper-bay-live":"Stean player"}[source]])
	expected_node=0
	return s.animate("show-screen","next-step",0)
