extends RefCounted
## Shared free-arm pose for the room and its small participant cameras. Set
## the elbow and wrist directions separately without changing segment lengths.

static func bone(aim:Variant,names:Array)->int:
	for id in names:
		if aim.bones.has(id):return aim.bones[id]
	return -1

static func limb(aim:Variant,side:String)->Vector3i:
	var suffix:="."+side
	return Vector3i(
		bone(aim,["arm.upper"+suffix,"armupper"+suffix,"armup"+suffix,"upperarm"+suffix,"shoulder"+suffix,"wing"+suffix]),
		bone(aim,["arm.fore"+suffix,"armfore"+suffix,"armlow"+suffix,"forearm"+suffix,"wrist"+suffix,"wingtip"+suffix]),
		bone(aim,["hand"+suffix,"wingtip"+suffix,"wrist"+suffix,"finger"+suffix])
	)

static func apply(actor,seat:int,spoken:bool,p:float,t:float,still:bool,blend:=1.)->void:
	if blend<=.0001 or not actor or not actor.rig:return
	var rig:Skeleton3D=actor.rig
	var emphasis:=sin(PI*clampf(p,0.,1.))
	var wave:=(.74+.26*cos(p*TAU*1.65))*emphasis if spoken and not still else 0.
	var breathe:=0. if still else sin(t*1.58+.63*seat)*.026
	var wings:bool=actor.artist in ["eagle","owl"]
	for i in 2:
		var side:="l" if i==0 else "r"
		var dir:=-1. if i==0 else 1.
		var ids:=limb(actor.aim,side)
		if ids.x<0 or ids.y<0 or ids.z<0 or ids.y==ids.z:continue
		var pulse:=wave*(1. if i!=seat else .18)
		var elbow:=Vector3(dir*(.28+.17*pulse),-.83+.23*pulse,.31+.54*pulse)
		var wrist:=Vector3(-dir*(.42-.31*pulse),.10+breathe+.98*pulse,.85-.3*pulse)
		if wings:
			elbow=Vector3(dir*.31,-.74+.15*pulse,.38+.40*pulse)
			wrist=Vector3(-dir*(.42-.3*pulse),-.10+breathe+.85*pulse,.87)
		for j in 2:
			rig.force_update_all_bone_transforms()
			var old:=rig.get_bone_pose_rotation(ids[j])
			var base:=rig.get_bone_global_pose(ids[j]).origin
			var direction:=elbow if j==0 else wrist
			actor.aim.aim_joint(ids[j],ids[j+1],base+rig.global_basis.inverse()*direction)
			if blend<1.:rig.set_bone_pose_rotation(ids[j],old.slerp(rig.get_bone_pose_rotation(ids[j]),blend))
		if wings:
			# The longest flight feathers point past a short hand joint.
			# Their bind-space axes differ on the two sides of the same GLB.
			var axis:=Vector3(.28,.87,.42) if i==0 else Vector3(.29,.48,-.83)
			if actor.artist=="owl":axis=Vector3(.28,.93,.25) if i==0 else Vector3(.45,.84,.29)
			var orientation:=Vector3(-dir*.54,-.47+.76*pulse,.60-.28*pulse)
			rig.force_update_all_bone_transforms()
			var bone_basis:=rig.global_basis*rig.get_bone_global_pose(ids.z).basis
			var turn:=Quaternion((bone_basis*axis).normalized(),orientation.normalized())
			var parent:=rig.global_basis*rig.get_bone_global_pose(rig.get_bone_parent(ids.z)).basis
			var pivot:=parent.orthonormalized().get_rotation_quaternion()
			var hand:=rig.get_bone_pose_rotation(ids.z)
			rig.set_bone_pose_rotation(ids.z,hand.slerp((pivot.inverse()*turn*pivot*hand).normalized(),blend))
	rig.force_update_all_bone_transforms()
