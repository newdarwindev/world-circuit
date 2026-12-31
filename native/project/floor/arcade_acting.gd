extends RefCounted
## A performance layer driven only by the verified game presentation.
## Each committed motion or verdict has a single cue.
const RestHands=preload("res://floor/listening_pose.gd")
# WCScene's public Windowball readout. Never infer a point from a ball rebound.
var _court_pattern:=RegEx.create_from_string("^([0-9]{1,3}) – ([0-9]{1,3})(?: · Crossings ([0-9]{1,5}))?$")
var _readout:=""
var _score:=Vector2i(-1,-1)
var _crossings:=-1
var _sample_tick:=-1
var _sample_age:=0.
var _sample:=Vector2.ZERO
var _lead:=Vector2.ZERO
var _eyes:=Vector2.ZERO
var epoch:=-1
var active:=false
var terminal:=false
var reactions:=0
var judgments:=0
var actor:=-1
var cue:=""
var last:=""
var age:=0.
var elapsed:=0.
var gaze:=Vector2.ZERO
var strength:=0.
var events:=[]
var low_motion:=false

func _release_look()->void:
	elapsed=0.
	strength=0.
	gaze=Vector2.ZERO
	_eyes=Vector2.ZERO
	_sample_tick=-1
	_lead=Vector2.ZERO

func _clear_court()->void:
	_readout=""
	_score=Vector2i(-1,-1)
	_crossings=-1

func reset(seq:int)->void:
	epoch=seq
	active=false
	terminal=false
	actor=-1
	age=0.
	_release_look()
	_clear_court()
	cue=""
	last=""
	reactions=0
	judgments=0
	events.clear()

func acknowledge(name:String,key:String)->void:
	if last==key or terminal:return
	cue=name
	last=key
	age=0.
	reactions+=1
	if name in ["win","loss","draw"]:
		terminal=true
		judgments+=1
	events.append(name)
	if events.size()>24:events.pop_front()

func _court_cue(readout:String,phase:String,variant:String)->void:
	if phase=="ready":
		_clear_court()
		cue=""
		last=""
		return
	if phase!="play" or readout==_readout:return
	var found:=_court_pattern.search(readout)
	if not found:return
	_readout=readout
	var score:=Vector2i(int(found.get_string(1)),int(found.get_string(2)))
	var crossings:=-1 if found.get_start(3)<0 else int(found.get_string(3))
	var change:=score-_score
	var previous:=_crossings
	var first:=_score.x<0
	_score=score
	_crossings=crossings
	# Joining mid-game or resuming after several unseen points is not a cue.
	if first or change.x<0 or change.y<0:return
	if change.x+change.y==1:
		# In two-player Classic, acknowledge a good play from either seat.
		# Prop ownership is independent of who controls each paddle.
		acknowledge("cheer" if change.x==1 or variant=="classic-two" else "miss",readout)
	elif change==Vector2i.ZERO and previous>=0 and crossings>previous:
		# A crossing is a smaller beat. Let a point finish first.
		if cue not in ["cheer","miss"] or age>=1.04:acknowledge("rally",readout)

func _follow(frame:Dictionary,board:Dictionary,mode:String,dt:float)->void:
	var point=frame.get("point")
	var target:=Vector2.ZERO
	var tracked:=false
	if point is Array and point.size()==2:
		target=Vector2(float(point[0]),float(point[1]))-.5*Vector2.ONE
		tracked=true
	elif mode=="windowball":
		for item in board.get("items",[]):
			if item.size()>2 and item[0]=="ball":
				target=Vector2(float(item[1])/1200.-.5,float(item[2])/420.-.5)
				tracked=true
				break
	# Lead by five 60 Hz game ticks. Ignore cuts and new serves, and ease
	# back to the observed position if the feed stops advancing.
	var tick:=int(frame.get("tick",-1))
	if not tracked or terminal or board.get("phase","")!="play":
		_sample_tick=-1
		_lead=Vector2.ZERO
	elif tick!=_sample_tick:
		var span:=tick-_sample_tick
		var travel:=target-_sample
		_lead=Vector2.ZERO
		if _sample_tick>=0 and span>0 and span<=9 and travel.length()<.035*span:
			_lead=(travel*5./span).limit_length(.10)
		_sample=target
		_sample_tick=tick
		_sample_age=0.
	else:_sample_age+=dt
	var prediction:=_lead*(1.-smoothstep(.08,.18,_sample_age))
	var aim:=(target+prediction).clamp(-.5*Vector2.ONE,.5*Vector2.ONE).limit_length(.6)
	_eyes=_eyes.lerp(aim,1.-exp(-dt*23.))
	gaze=gaze.lerp(aim,1.-exp(-dt*7.))

func advance(source,owner:int,delta:float,reduced:bool,blocked:bool)->void:
	active=false
	if not source or source.kind!="arcade" or not source.arcade.active:
		if epoch!=-1:reset(-1)
		return
	if epoch!=source.epoch:reset(source.epoch)
	var player=source.arcade
	if blocked:return
	if actor>=0 and actor!=owner and not terminal:
		# Let the transfer's authored looks land before tracking again. Keep
		# the last event id so a held score doesn't replay on the receiver.
		_release_look()
		cue=""
	active=true
	actor=owner
	low_motion=reduced
	if source.paused:return
	var dt:=clampf(delta,0.,.12)
	elapsed+=dt
	age+=dt
	var frame:Dictionary=player.game.scene_frame()
	var board:Dictionary=frame.get("board",{})
	var action:Dictionary=board.get("cue",{})
	var phase:String=board.get("phase","")
	if player.complete():
		var verdict:String=player.game.last.round.get("outcome","")
		if verdict in ["win","loss","draw"]:acknowledge(verdict,"result")
	elif not terminal and player.mode=="windowball":
		_court_cue(frame.get("readout",""),phase,board.get("variant",""))
	elif not terminal and phase=="play" and action.get("phase","")=="live" and int(action.get("action",-1))>=0:
		var note:String=board.get("info",{}).get("note","")
		var id:="%s/%d/%d"%[board.get("variant",""),int(action.get("index",-1)),int(action.action)]
		if note.contains("+100") or note.contains("+70"):acknowledge("cheer",id)
		elif note.begins_with("Wanted ") or note.begins_with("Too "):acknowledge("miss",id)
	_follow(frame,board,player.mode,dt)
	strength=smoothstep(0.,.34,elapsed)

func pose(seat:int)->Dictionary:
	if not active or seat not in [0,1]:return {}
	var sign_x:=1. if seat==0 else -1.
	var player:=actor==seat
	var rally:=cue=="rally"
	var delay:=0. if player else (.08 if rally else .14)
	var duration:=2.4 if terminal else (.46 if rally else .90)
	var q:=clampf((age-delay)/duration,0.,1.)
	var response:=sin(PI*q) if cue and q<1. else 0.
	if rally:response*=.18 if player else .53
	var pos:=response if cue in ["win","cheer","rally"] else 0.
	var concern:=response if cue in ["loss","miss"] else 0.
	var settle:=smoothstep(0.,.42,age) if terminal else 0.
	var look:=strength*(1.-settle)
	var turn:=sign_x*(6. if player else 15.)*look+gaze.x*12.*look
	var pitch:=((12. if player else 6.)+6.*gaze.y)*look
	var nod:=sin(TAU*q)*response
	var weight:=.28 if low_motion else 1.
	var reaction:=Vector3(-9.*pos+6.*concern+nod*5.,sign_x*response*13.,sign_x*response*(3. if player else -4.))
	var eyes:=Vector3(6.*_eyes.y,10.*_eyes.x,0.)*look
	if not player:eyes.y+=sign_x*response*4.
	return {"degrees":(Vector3(pitch,turn,0.)+reaction)*weight,"eyes":eyes*weight,"happy":pos,"concern":concern,
		"focus":look*.78,"beat":q,"lift":pos*(0. if player or low_motion else 1.),"cue":cue}

func animate(who,seat:int,companion_view:=false)->void:
	if not active or not who or not who.rig:return
	var note:=pose(seat)
	if note.is_empty():return
	var limb:Vector3=note.degrees
	if companion_view:limb*=.74
	if who.aim.bones.has("neck"):
		who.aim.turn("neck",limb*.35)
		who.aim.turn("head",limb*.65)
	else:
		who.aim.turn("head",limb)
	for side in [".l",".r"]:who.aim.turn("eye"+side,note.eyes)
	who.aim.expression_rig(elapsed*1.17,note.focus,note.happy,note.concern)
	if note.lift>.001:
		RestHands.apply(who,seat,true,note.beat,elapsed,false,note.lift)
	who.rig.force_update_all_bone_transforms()
	# Runner evaluated the blink before this additive head turn.
	var lids=who.unit.lids
	if lids.visible and lids.head>=0:
		lids.transform=who.rig.get_bone_global_pose(lids.head)*lids.rest_inverse
