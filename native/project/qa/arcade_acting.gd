extends SceneTree
## Synthetic, read-only observer frames and the two on-set rigs. No browser.
const Acting=preload("res://floor/arcade_acting.gd")
const Runner=preload("res://arena/runner.gd")

class Game:
	var shot:={}
	var last:={"round":{}}
	func scene_frame()->Dictionary:return shot

class Arcade:
	var game:=Game.new()
	var mode:="windowball"
	var active:=true
	func complete()->bool:return game.last.round.get("status","")=="complete"

var cast:=Acting.new()
var arcade:=Arcade.new()
var desk:={"kind":"arcade","paused":false,"epoch":1,"arcade":arcade}
var game:=arcade.game
var issues:=[]
var passed:=0

func _initialize()->void:
	call_deferred("run")

func check(name:String,ok:bool)->void:
	if ok:passed+=1
	else:issues.append(name)

func advance(count:=1,owner:=0,reduced:=false)->void:
	for i in count:cast.advance(desk,owner,.05,reduced,false)

func start(mode:="windowball")->void:
	desk.epoch+=1
	desk.paused=false
	arcade.mode=mode
	game.last.round={}
	game.shot={"mode":mode,"tick":12,"point":[.5,.5],"readout":"0 – 0 · Crossings 0",
		"board":{"phase":"play","variant":"classic-two"}}
	advance(8)

func tracking()->void:
	start()
	check("no invented initial cue",cast.events.is_empty() and cast.gaze==Vector2.ZERO)
	game.shot.tick=15
	game.shot.point=[.53,.47]
	advance()
	var lead:Vector3=cast.pose(0).eyes
	check("eyes lead the moving ball",lead.y>.30 and lead.x<-.18 and cast.gaze.x<.03)
	advance(12)
	check("stalled feed drops the lead",absf(cast.gaze.x-.03)<.002)
	game.shot.point=[.09,.5]
	game.shot.tick=18
	advance(12)
	check("serve cut clears look-ahead",absf(cast.gaze.x+.41)<.01)
	game.shot.erase("point")
	game.shot.tick=36
	game.shot.board.items=[["paddle",92,210],["ball",960,315]]
	advance(16)
	check("board ball fallback",cast.gaze.distance_to(Vector2(.3,.25))<.01)
	game.shot={}
	advance(22)
	check("missing point relaxes",cast.gaze.length()<.001 and cast.pose(0).eyes.length()<.001)
	start("camera-tag")
	game.shot.point=[.18,.26]
	game.shot.tick=24
	advance(12)
	check("runner tracked too",cast.pose(0).eyes.y<-3. and cast.pose(0).eyes.x<0. and cast.reactions==0)

func court()->void:
	start()
	game.shot.readout="0 – 0 · Crossings 1"
	advance(2)
	check("partner waits for crossing",cast.pose(0).happy>0. and cast.pose(1).lift==0.)
	advance(5)
	check("supportive rally",cast.events==["rally"] and cast.pose(1).lift>.45 and cast.pose(0).lift==0.)
	advance(10)
	check("one crossing then release",cast.reactions==1 and cast.pose(1).lift==0.)
	game.shot.readout="0 – 1 · Crossings 2"
	var original:=game.shot.duplicate(true)
	advance(12)
	check("both seats can earn support",cast.events==["rally","cheer"] and cast.pose(1).lift>.95)
	check("observer frame unchanged",game.shot==original)
	game.shot.readout="0 – 1 · Crossings 3"
	advance()
	check("rally cannot interrupt point",cast.reactions==2 and cast.cue=="cheer")
	var before:=cast.pose(1)
	desk.paused=true
	advance(20)
	check("pause holds pose",cast.pose(1)==before)
	cast.advance(desk,0,.05,false,true)
	check("handoff yields to authored pose",not cast.active and cast.pose(0).is_empty() and cast.pose(1).is_empty())
	advance(1,1)
	check("receiver clears old gesture",cast.cue=="" and cast.pose(0).lift==0. and cast.strength==0.)
	desk.paused=false
	advance(10,1)
	check("old point stays consumed",cast.reactions==2 and cast.actor==1)
	game.shot.readout="1 – 1 · Crossings 3"
	advance(12,1)
	check("free hand switches seats",cast.reactions==3 and cast.pose(1).lift==0. and cast.pose(0).lift>.9)
	var angle:Vector3=cast.pose(0).degrees
	cast.advance(desk,1,0.,true,false)
	check("reduced motion",cast.pose(0).lift==0. and cast.pose(0).degrees.is_equal_approx(angle*.28))
	start()
	game.shot.board.variant="classic-cpu"
	game.shot.readout="0 – 1"
	advance(10)
	check("CPU goal signals concern",cast.events==["miss"] and cast.pose(0).concern>.9 and cast.pose(1).lift==0.)
	game.shot.readout="unsupported"
	advance()
	game.shot.board.phase="finish"
	game.shot.readout="5 – 1"
	advance()
	check("no verdict from score",not cast.terminal and cast.reactions==1)
	desk.epoch+=1
	game.shot.board.phase="play"
	game.shot.readout="2 – 2 · Crossings 9"
	advance()
	check("joining mid-game is quiet",cast.events.is_empty())
	game.shot.readout="3 – 3 · Crossings 12"
	advance()
	check("skipped points are not guessed",cast.events.is_empty())
	game.shot.board.phase="ready"
	game.shot.readout="0 – 0 · Crossings 0"
	advance()
	game.shot.board.phase="play"
	advance()
	game.shot.readout="0 – 0 · Crossings 1"
	advance(7)
	check("rematch resets crossing counter",cast.events==["rally"])

func director()->void:
	start("director-cut")
	game.shot.board={"variant":"director-cut-0","phase":"play",
		"cue":{"phase":"live","index":0,"action":3},"info":{"note":"+100"}}
	advance(18)
	game.shot.board.cue.index=1
	game.shot.board.info.note="+70"
	advance(18)
	game.shot.board.cue.index=2
	game.shot.board.info.note="Wanted Hop"
	advance(18)
	game.shot.board.phase="watch"
	game.shot.board.cue.index=3
	game.shot.board.info.note="+100"
	advance()
	check("Director committed beats only",cast.events==["cheer","cheer","miss"])

func verdicts()->void:
	for result in ["win","loss","draw"]:
		start()
		game.last.round={"status":"complete","outcome":result}
		game.shot.readout="3 – 2 · Crossings 9"
		var original:=game.last.duplicate(true)
		advance(18)
		check(result+" once",cast.events==[result] and cast.judgments==1 and cast.terminal and game.last==original)
		if result=="win":check("Director victory thresholds",cast.pose(0).happy>.64 and cast.pose(1).lift>.5)
		if result=="loss":check("loss without celebration",cast.pose(0).concern>.8 and cast.pose(1).lift==0.)
		if result=="draw":check("draw acknowledgement",cast.pose(1).degrees.length()>5. and cast.pose(1).happy==0.)
		game.last.round={}
		advance(45)
		check(result+" settles and stays final",cast.reactions==1 and cast.pose(1).degrees.length()<.001 and cast.pose(1).lift==0.)
		arcade.active=false
		advance()
		check(result+" stop releases cast",cast.pose(0).is_empty() and cast.events.is_empty() and not cast.terminal)
		arcade.active=true

func rigs(owner:int,low:bool)->void:
	start()
	game.shot.point=[.8,.7]
	game.shot.readout="1 – 0 · Crossings 3"
	advance(12,owner)
	for seat in 2:
		var artist:String=["lion","eagle"][seat]
		var label:=artist+(" holder" if seat==owner else " partner")
		var actor:=Runner.new()
		root.add_child(actor)
		var loaded:=actor.prepare(artist,low)
		check(label+" prepared",loaded)
		if not loaded:
			actor.free()
			continue
		var bones:Dictionary=actor.aim.bones
		var head:int=bones.head
		var left:int=bones["hand.l" if seat==0 else "wingtip.l"]
		var right:int=bones["hand.r" if seat==0 else "wingtip.r"]
		var eye:int=bones.get("eye.l",head)
		var t:float=(25. if seat==0 else 26.)/24.
		actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",t)
		var initial:=actor.rig.get_bone_global_pose(head)
		var wrist_l:=actor.rig.get_bone_global_pose(left)
		var wrist_r:=actor.rig.get_bone_global_pose(right)
		var iris:=actor.rig.get_bone_pose_rotation(eye)
		cast.animate(actor,seat)
		var posed:=actor.rig.get_bone_global_pose(head)
		check(label+" head follows",not posed.is_equal_approx(initial))
		check(label+" blink follows",actor.unit.lids.visible and actor.unit.lids.transform.is_equal_approx(posed*actor.unit.lids.rest_inverse))
		var still_l:=wrist_l.is_equal_approx(actor.rig.get_bone_global_pose(left))
		var still_r:=wrist_r.is_equal_approx(actor.rig.get_bone_global_pose(right))
		check(label+" only partner gestures",(still_l and still_r)==(seat==owner))
		if seat==1:check(label+" eye moves independently",iris.angle_to(actor.rig.get_bone_pose_rotation(eye))>.01)
		for i in 8:
			actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",t)
			cast.animate(actor,seat)
		check(label+" no drift",actor.rig.get_bone_global_pose(head).is_equal_approx(posed))
		actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",t)
		cast.animate(actor,seat,true)
		var portrait:=actor.rig.get_bone_global_pose(head)
		check(label+" portrait motion softened",not portrait.is_equal_approx(initial) and not portrait.is_equal_approx(posed))
		cast.advance(desk,owner,.05,false,true)
		actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",t)
		cast.animate(actor,seat)
		check(label+" release restores authored head and eye",
			actor.rig.get_bone_global_pose(head).is_equal_approx(initial) and actor.rig.get_bone_pose_rotation(eye).is_equal_approx(iris))
		cast.advance(desk,owner,0.,false,false)
		actor.free()

func run()->void:
	tracking()
	court()
	director()
	verdicts()
	rigs(0,true)
	rigs(1,false)
	print("ARCADE_ACTING ",JSON.stringify({"checks":passed,"issues":issues}))
	quit(1 if issues else 0)
