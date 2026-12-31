extends SceneTree
## Wrist constraints in world units, independent of renderer visibility.
const Kit=preload("res://arena/kit.gd")
const Ensemble=preload("res://floor/ensemble.gd")
const Prop=preload("res://floor/deck_prop.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var host:=Kit.new()
	root.add_child(host)
	var low:bool="--low" in args
	host.start(low)
	var cast:=Ensemble.new()
	host.add_child(cast)
	cast.setup(host,low)
	var deck:=Prop.new()
	host.add_child(deck)
	deck.setup(host,low)
	await process_frame
	var max_error:=0.
	var measured:=0
	for animal in (["eagle","panda","ganesha"] if "--small" in args else ["eagle","fox","bear","lion","panda","ganesha","owl","bat","tiger","frog","cat","wolf"]):
		for kind in ["handheld","tablet","phone"]:
			for side in 2:
				var names:Array=[animal,"bear"] if side==0 else ["fox",animal]
				deck.present(kind,null,"",1.0,false)
				for tick in (1 if "--small" in args else 8):
					cast.perform(names,side,side,"",0.,1.+tick*.47,deck,true)
					var actor=cast.actors[side]
					var rig:Skeleton3D=actor.rig
					var grip:Dictionary=cast.grip_metrics()
					max_error=maxf(max_error,grip.max_error)
					measured+=grip.samples
					if "--details" not in args or tick!=0:continue
					var pts:=[actor.global_position.snappedf(.01)]
					for arm in ["l","r"]:
						var joints:=cast._limb(actor.aim,arm)
						var s:=rig.to_global(rig.get_bone_global_pose(joints.x).origin)
						var e:=rig.to_global(rig.get_bone_global_pose(joints.y).origin)
						var w:=rig.to_global(rig.get_bone_global_pose(joints.z).origin)
						pts.append(s.snappedf(.01))
						pts.append(snappedf(e.distance_to(w)+e.distance_to(s),.01))
						pts.append(w.snappedf(.01))
					print(animal," ",side," ",kind," ",pts," ",grip.max_error)
		await process_frame
	print("CRADLE_TEST ",measured," wrist samples / max ",max_error)
	host.queue_free()
	await process_frame
	quit(0 if measured>0 and max_error<=.035 else 1)
