extends SceneTree
## Diagnostic of the direction of the authored palm from its wrist in bind space.
const Runner=preload("res://arena/runner.gd")
const Ensemble=preload("res://floor/ensemble.gd")
const ACTORS:=["fox","eagle","lion","bear","owl","ganesha","frog","cat","tiger","bat","wolf","panda","beetle","otter","leopard"]

func _initialize()->void: run.call_deferred()

func report(actor,hand:int)->Dictionary:
	var rig:Skeleton3D=actor.rig
	var points:=PackedVector3Array()
	var name_id:=rig.get_bone_name(hand)
	var meshes:={}
	for m in actor.unit.puppet.find_children("*","MeshInstance3D",true,false):
		var skin:Skin=m.skin
		if not skin or not m.visible or not m.mesh or m.name=="Guard hairs":continue
		var id:=-1
		for i in skin.get_bind_count():
			if skin.get_bind_name(i)==name_id or (skin.get_bind_name(i)==&"" and skin.get_bind_bone(i)==hand):id=i;break
		if id<0:continue
		var bind:=skin.get_bind_pose(id)
		for k in m.mesh.get_surface_count():
			var a:Array=m.mesh.surface_get_arrays(k)
			if a[Mesh.ARRAY_BONES]==null or a[0].size()==0:continue
			var n:int=a[Mesh.ARRAY_BONES].size()/a[0].size()
			for j in a[0].size():
				for b in n:
					if a[Mesh.ARRAY_BONES][j*n+b]==id and a[Mesh.ARRAY_WEIGHTS][j*n+b]>.65:
						points.append(bind*a[0][j])
						meshes[str(m.name)]=meshes.get(str(m.name),0)+1
						break
	var mean:=Vector3.ZERO
	var length:=0.
	var basis:=rig.global_basis*rig.get_bone_global_pose(hand).basis
	for p in points:
		mean+=p
		length=maxf(length,(basis*p).length())
	mean/=maxi(1,points.size())
	return {"hand":name_id,"count":points.size(),"axis":mean.normalized(),"palm":basis*mean,"reach":length,"meshes":meshes}

func run()->void:
	var helper:=Ensemble.new()
	root.add_child(helper)
	for id in ACTORS:
		var actor:=Runner.new()
		root.add_child(actor)
		if not actor.prepare(id,"--lite" in OS.get_cmdline_user_args()):quit(3);return
		actor.perform(Vector3.ZERO,Vector3(0,0,1),2.48,"idle",0.,.28)
		actor.rig.force_update_all_bone_transforms()
		for side in ["l","r"]:
			var hand:int=helper._limb(actor.aim,side).z
			var m:=report(actor,hand)
			print("PALM ",id," ",side," ",m.hand," ",m.axis.snappedf(.01)," ",m.palm.snappedf(.01)," ",snappedf(m.reach,.01)," ",m.count)
			if "--meshes" in OS.get_cmdline_user_args():print(str(m.meshes).left(195))
		actor.queue_free()
		await process_frame
	helper.queue_free()
	await process_frame
	quit()
