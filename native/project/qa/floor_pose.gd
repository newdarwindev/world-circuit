extends SceneTree
## Offline joint evidence for a wave, a single-bead count and a five-bead sequence.
const Kit=preload("res://arena/kit.gd")
const Ensemble=preload("res://floor/ensemble.gd")
const Prop=preload("res://floor/deck_prop.gd")

func _initialize() -> void:
	call_deferred("run")

func read(actor,cast:String,move:String,frame:int) -> Dictionary:
	var points:={}
	var rig:Skeleton3D=actor.rig
	rig.force_update_all_bone_transforms()
	for side in ["l","r"]:
		var chain:Vector3i=actor.get_parent()._limb(actor.aim,side)
		if chain.x<0 or chain.y<0 or chain.z<0:continue
		for idx in 3:
			points[side+str(idx)]=rig.to_global(rig.get_bone_global_pose(chain[idx]).origin)
	if frame in [0,18] and "--details" in OS.get_cmdline_user_args():
		print(cast," ",move," ",frame," ",points)
	return points

func run() -> void:
	var host:=Kit.new()
	root.add_child(host)
	var low:bool="--low" in OS.get_cmdline_user_args()
	host.start(low)
	var cast:=Ensemble.new()
	host.add_child(cast)
	cast.setup(host,low)
	var deck:=Prop.new()
	host.add_child(deck)
	deck.setup(host,low)
	await process_frame
	var failures:=[]
	var summary:={}
	var performers:=["lion","eagle","ganesha"]
	if "--all" in OS.get_cmdline_user_args():
		performers.append_array(["owl","bear","cat","bat","fox","wolf","panda","tiger","frog","beetle","otter","leopard"])
	var seat:=1 if "--other" in OS.get_cmdline_user_args() else 0
	for animal in performers:
		for move in ["wave","beads"]:
			var peak:=-1.
			var min_x:=1e6
			var max_x:=-1e6
			var drift:=0.
			var samples:=0
			for tick in 36:
				var p:=tick/35.
				deck.present("tablet",null,"",p,false)
				cast.perform([animal,"bear"] if seat==0 else ["fox",animal],seat,seat,move,p,p*1.65,deck,move!="beads")
				var pts:=read(cast.actors[seat],animal,move,tick)
				if pts.is_empty():failures.append("No measured bones for "+animal)
				var grip:Dictionary=cast.grip_metrics()
				drift=maxf(drift,grip.max_error)
				if grip.samples:samples+=1
				if move=="wave":
					if p>.26 and p<.74 and not pts.is_empty():
						var hand:Vector3=pts.l2 if seat==0 else pts.r2
						peak=maxf(peak,hand.y-(pts.l0.y if seat==0 else pts.r0.y))
						min_x=minf(min_x,hand.x)
						max_x=maxf(max_x,hand.x)
				else:
					for j in 27:
						if not (cast._mala[j].visible and cast._silk[j].visible and cast._silk[j].scale.y<.105):
							failures.append("Strand gap")
				if tick in [0,18]:await process_frame
			var k:String=animal+" "+move
			summary[k]={"drift":drift,"contact_ticks":samples}
			if samples!=36 or drift>.045:failures.append(k+" grip")
			if move=="wave":
				summary[k]["above_shoulder"]=peak
				summary[k]["side_travel"]=max_x-min_x
				if peak<.25 or max_x-min_x<.13:failures.append(k+" gesture")
	var s=load("res://floor/session.gd").new()
	s.setup("stage",531)
	if not s.handle("bead-open"):failures.append("Cannot begin")
	for n in 27:
		if not s.handle("bead-next") or s.handle("bead-next"):failures.append("Duplicate step")
		for j in 62:s.advance(1./60.)
		if int(s.flags.get("bead_count",-1))!=n+1 or s.score!=0:failures.append("Count")
	if s.handle("bead-next") or not s.handle("bead-again") or int(s.flags.bead_count)!=0:failures.append("End")
	if not s.handle("bead-end") or s.flags.has("bead_count"):failures.append("Leave")
	print("GESTURES ",JSON.stringify(summary))
	print("POSE CHECK ","PASS" if not failures else "FAIL", " ",failures.slice(0,10))
	host.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
