extends "res://qa/prop_visibility.gd"
## Try elbow poles around the shoulder-to-wrist line without changing length
## or hiding any part of the sleeve. These diagnostic angles do not ship as poses.
class Candidate extends "res://floor/ensemble.gd":
	var swivel:=0.
	var twist:=0.
	var hand_side:="r"

	func _solve_hand(actor:Node3D,side:String,world_target:Vector3,weight:float)->void:
		super._solve_hand(actor,side,world_target,weight)
		if hand_side!=side or weight<.99:return
		var bones:=_limb(actor.aim,side)
		var rig:Skeleton3D=actor.rig
		rig.force_update_all_bone_transforms()
		var a:=rig.get_bone_global_pose(bones.x).origin
		var b:=rig.get_bone_global_pose(bones.y).origin
		var c:=rig.get_bone_global_pose(bones.z).origin
		if swivel!=0.:
			var pole:=a+(b-a).rotated((c-a).normalized(),deg_to_rad(swivel))
			actor.aim.aim_joint(bones.x,bones.y,pole)
			rig.force_update_all_bone_transforms()
			actor.aim.aim_joint(bones.y,bones.z,c)
			rig.force_update_all_bone_transforms()
		if twist!=0.:
			var current:=rig.get_bone_global_pose(bones.y).origin
			var parent:=rig.get_bone_global_pose(rig.get_bone_parent(bones.y)).basis.orthonormalized().get_rotation_quaternion()
			var delta:=Quaternion((c-current).normalized(),deg_to_rad(twist))
			rig.set_bone_pose_rotation(bones.y,(parent.inverse()*delta*parent*rig.get_bone_pose_rotation(bones.y)).normalized())
			rig.force_update_all_bone_transforms()

func layout()->void:
	await tap("menu")
	await tap("free-studio")
	room.set_process(false)
	room.receiver.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	room.ensemble.hide()
	var candidate=Candidate.new()
	room.kit.add_child(candidate)
	candidate.setup(room.kit,room.lite)
	room.ensemble=candidate
	var im:=Image.create(256,256,false,Image.FORMAT_RGBA8)
	im.fill(Color("12ec38"))
	atlas=ImageTexture.create_from_image(im)
	var name_id:="panda"
	if args.has("--tiger"):name_id="tiger"
	elif args.has("--eagle"):name_id="eagle"
	if args.has("--left"):candidate.hand_side="l"
	var prop:="phone" if name_id=="panda" else "tablet"
	for swivel in ([0] if args.has("--roll") else [0,25,-25,50,-50,75,-75,100,-100]):
		for twist in ([0,-25,-34,-38,-42,-46,-50,-55,-62,-70,-90,25,35,45,55,70,90] if args.has("--roll") else [0,35,-35,70,-70]):
			candidate.swivel=swivel
			candidate.twist=twist
			for side in 2:
				await probe(name_id,side,prop,.52 if side==0 else -.52,false)
				rows.back().swivel=swivel
				rows.back().twist=twist
				if side==0 and (twist==0 or swivel==0):
					room.receiver.get_texture().get_image().save_png(out.path_join("pose-%d-%d.png"%[swivel,twist]))
	check("no grip displaced",rows.all(func(r):return r.error<.005))
	FileAccess.open(out.path_join("samples.json"),FileAccess.WRITE).store_string(JSON.stringify(rows))
