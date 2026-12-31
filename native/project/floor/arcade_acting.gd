extends RefCounted
## A performance layer driven only by the verified game presentation.
## Each committed motion or verdict has a single cue.
const RestHands=preload("res://floor/listening_pose.gd")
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

func reset(seq:int)->void:
	epoch=seq
	active=false
	terminal=false
	actor=-1
	age=0.
	elapsed=0.
	gaze=Vector2.ZERO
	strength=0.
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

func advance(source,owner:int,delta:float,reduced:bool,blocked:bool)->void:
	active=false
	if not source or source.kind!="arcade" or not source.arcade.active:
		if epoch!=-1:reset(-1)
		return
	if epoch!=source.epoch:reset(source.epoch)
	var player=source.arcade
	if blocked:return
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
	elif not terminal and phase=="play" and action.get("phase","")=="live" and int(action.get("action",-1))>=0:
		var note:String=board.get("info",{}).get("note","")
		var id:="%s/%d/%d"%[board.get("variant",""),int(action.get("index",-1)),int(action.action)]
		if note.contains("+100") or note.contains("+70"):acknowledge("cheer",id)
		elif note.begins_with("Wanted ") or note.begins_with("Too "):acknowledge("miss",id)
	var point=frame.get("point")
	var glance:=Vector2.ZERO
	if point is Array and point.size()==2:
		glance=(Vector2(float(point[0]),float(point[1]))-.5*Vector2.ONE).limit_length(.6)
	elif player.mode=="windowball":
		for item in board.get("items",[]):
			if item.size()>2 and item[0]=="ball":
				glance=Vector2(float(item[1])/1200.-.5,float(item[2])/420.-.5)
				break
	gaze=gaze.lerp(glance,1.-exp(-dt*7.))
	strength=smoothstep(0.,.34,elapsed)

func pose(seat:int)->Dictionary:
	if not active or seat not in [0,1]:return {}
	var sign_x:=1. if seat==0 else -1.
	var player:=actor==seat
	var delay:=0. if player else .14
	var q:=clampf((age-delay)/(2.4 if terminal else .90),0.,1.)
	var response:=sin(PI*q) if cue else 0.
	var pos:=response if cue in ["win","cheer"] else 0.
	var concern:=response if cue in ["loss","miss"] else 0.
	var settle:=smoothstep(0.,.42,age) if terminal else 0.
	var look:=strength*(1.-settle)
	var turn:=sign_x*(6. if player else 15.)*look+gaze.x*12.*look
	var pitch:=((12. if player else 6.)+6.*gaze.y)*look
	var nod:=sin(TAU*q)*response
	var weight:=.28 if low_motion else 1.
	var reaction:=Vector3(-9.*pos+6.*concern+nod*5.,sign_x*response*13.,sign_x*response*(3. if player else -4.))
	return {"degrees":(Vector3(pitch,turn,0.)+reaction)*weight,"happy":pos,"concern":concern,
		"focus":look*.78,"beat":q,"lift":pos*(0. if player or low_motion else 1.),"cue":cue}

func animate(who,seat:int,companion_view:=false)->void:
	if not active or not who or not who.rig:return
	var note:=pose(seat)
	if note.is_empty():return
	var limb:Vector3=note.degrees
	if companion_view:limb*=.74
	who.aim.turn("neck",limb*.35)
	who.aim.turn("head",limb*.65)
	who.aim.expression_rig(elapsed*1.17,note.focus,note.happy,note.concern)
	if note.lift>.001:
		RestHands.apply(who,seat,true,note.beat,elapsed,false,note.lift)
	who.rig.force_update_all_bone_transforms()
