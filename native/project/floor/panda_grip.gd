extends RefCounted
## Measured Panda wrist alignment for a phone hold; no geometry is hidden.

const RIGHT_PALM_AXIS := Vector3(-0.79, 0.22, 0.57)
const PHONE_INWARD_AXIS := Vector3(-0.24, -0.45, -0.80)

# The oversized cuff is weighted to Forearm.R. A wrist-only correction
# leaves it across the phone. Rotate around the actual solved limb axis.
const ROLL_DEGREES:=-42.

static func roll_cuff(rig:Skeleton3D,joints:Vector3i,weight:float)->void:
	if joints.y<0 or joints.z<0 or joints.z==joints.y:return
	var parent:=rig.get_bone_parent(joints.y)
	if parent<0:return
	rig.force_update_all_bone_transforms()
	var elbow:=rig.get_bone_global_pose(joints.y).origin
	var wrist:=rig.get_bone_global_pose(joints.z).origin
	if wrist.distance_squared_to(elbow)<.000001:return
	var pivot:=rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var roll:=Quaternion((wrist-elbow).normalized(),deg_to_rad(ROLL_DEGREES)*smoothstep(.04,.91,weight))
	var rotation:=pivot.inverse()*roll*pivot*rig.get_bone_pose_rotation(joints.y)
	rig.set_bone_pose_rotation(joints.y,rotation.normalized())
	rig.force_update_all_bone_transforms()

static func alignment_error_degrees(actor: Node3D, prop: Node3D) -> float:
	if not is_instance_valid(actor) or not is_instance_valid(prop) or not actor.aim.bones.has("hand.r"):
		return INF
	var hand: int = int(actor.aim.bones["hand.r"])
	var basis: Basis = actor.rig.global_basis * actor.rig.get_bone_global_pose(hand).basis
	var actual := (basis * RIGHT_PALM_AXIS.normalized()).normalized()
	var desired := (prop.global_basis * PHONE_INWARD_AXIS.normalized()).normalized()
	return rad_to_deg(actual.angle_to(desired))
