extends RefCounted
## Device-space anchors are authored for the actual right wrist of each
## character. Reaching with the elbow leaves the wrist plane independent.
const HELD := {
	"bear":[Vector3(-.756,-.163,-.022),Vector3(0.,0.,0.)],
	"wolf":[Vector3(-.674,-.327,-.053),Vector3(0.,0.,0.)],
	"fox":[Vector3(-.420,-.117,-.184),Vector3(0.,0.,0.)],
	"otter":[Vector3(-.439,-.319,-.215),Vector3(12.,-2.,-3.)],
}

static func fit(actor,holder:Node3D,id:String,f:int) -> void:
	if not id in HELD: return
	var rig:Skeleton3D=actor.rig
	var wrist:int=actor.bones["hand.r"]
	var fore:=rig.get_bone_parent(wrist)
	var upper:=rig.get_bone_parent(fore)
	var rest:=rig.get_bone_global_rest(wrist)
	var ref:Transform3D=rig.global_transform.affine_inverse()*holder.global_transform
	var coordinates:Vector3=HELD[id][0]
	var target:Vector3=ref*coordinates
	var a:=rig.get_bone_global_pose(upper).origin
	var b:=rig.get_bone_global_pose(fore).origin
	var c:=rig.get_bone_global_pose(wrist).origin
	var u:=a.distance_to(b)
	var v:=b.distance_to(c)
	var axis:=a.direction_to(target)
	var d:=clampf(a.distance_to(target),absf(u-v)+.0001,u+v-.0001)
	var reach:=(d*d+u*u-v*v)/(2.*d)
	var normal:=(rig.get_bone_global_rest(fore).origin-a).slide(axis).normalized()
	var motion:float=sin(f*TAU/96.)*.018+.03*actor.reach
	var elbow:=a+axis*reach+normal.rotated(axis,motion)*sqrt(maxf(.0,u*u-reach*reach))
	actor.aim_joint(upper,fore,elbow)
	actor.aim_joint(fore,wrist,target)
	var parent:=rig.get_bone_global_pose(fore).basis.orthonormalized()
	var turn:=Basis.from_euler(HELD[id][1]*(PI/180.))
	var desired:=ref.basis.orthonormalized()*turn*rest.basis.orthonormalized()
	rig.set_bone_pose_rotation(wrist,(parent.inverse()*desired).get_rotation_quaternion().normalized())
