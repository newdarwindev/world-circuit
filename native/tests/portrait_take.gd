extends SceneTree
## Native take, gesture and gameplay reaction conformance. No saved game writes.
const Shot=preload("res://portrait/booth.gd")
var failures:=[]
var results:={}
func _initialize()->void: run.call_deferred()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var to:=args.find("--out")
	if to<0 or to+1>=args.size() or not args[to+1].is_absolute_path():
		quit(2)
		return
	for name in Shot.PORTRAIT_LENS:
		var actor:=Shot.new()
		root.add_child(actor)
		if not actor.prepare(name,0):
			failures.append(name+" unavailable")
			actor.queue_free()
			continue
		var row:={}
		var t:=3.17
		actor.sample(0.)
		var rest:=[actor.left.transform,actor.right.transform,actor.clothes.position,actor.beads.tail.transform,actor.unit.rig.get_bone_global_pose(actor.info.joint)]
		actor.sample(8.)
		row.loop=rest==[actor.left.transform,actor.right.transform,actor.clothes.position,actor.beads.tail.transform,actor.unit.rig.get_bone_global_pose(actor.info.joint)]
		actor.sample(t)
		var before:=actor.right.transform
		row.offers=not rest[1].is_equal_approx(before)
		actor.follow({"point":[.95,.07]})
		actor.evaluate(t+.05,.05,false)
		row.live_tracking=actor.gaze.x>.10 and actor.gaze.y<-.10
		actor.follow({})
		row.unbound=actor.live_mark==Vector2.ZERO
		actor.outcome(true)
		actor.evaluate(t+.4,.4,false)
		row.reward=actor.won and actor.reaction>0. and actor.performer.expression=="delight"
		var old:=[actor.reaction,actor.response,actor.right.transform,actor.beads.tail.transform,actor.gaze]
		actor.evaluate(t+.4,.4,true)
		row.paused=old==[actor.reaction,actor.response,actor.right.transform,actor.beads.tail.transform,actor.gaze]
		actor.evaluate(6.,2.5,false)
		row.decays=actor.response<0. and actor.reaction<0.
		actor.outcome(false)
		actor.evaluate(6.4,.4,false)
		row.concern=not actor.won and actor.performer.expression=="concern" and actor.reaction<0.
		actor.watch(Vector2(.12,.88))
		actor.evaluate(6.5,.10,false)
		row.pointer=actor.gaze.x<0 and actor.gaze.y>0
		actor.watch(Vector2(-1,-1))
		row.clear_pointer=actor.interest==Vector2.ZERO
		for test in row:
			if not row[test]:failures.append(name+"/"+test)
		results[name]=row
		actor.queue_free()
		await process_frame
	var file:=FileAccess.open(args[to+1],FileAccess.WRITE)
	if not file: quit(2); return
	var passed:=results.size()==12 and failures.is_empty()
	file.store_line(JSON.stringify({"schema":"wc-stage-gesture/1","actors":results,"failures":failures,"passed":passed},"  "))
	file.close()
	print("GESTURE ",results.size()," ",passed," ",failures)
	quit(0 if passed else 1)
