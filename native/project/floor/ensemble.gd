extends Node3D
## Two live performers, directed from the actual imported cast rigs.
## All poses are recomputed from the authored clip each frame, so seeking is deterministic.

const BeadMotion=preload("res://floor/bead_motion.gd")
const PandaGrip=preload("res://floor/panda_grip.gd")
const RestHands=preload("res://floor/listening_pose.gd")
const Acting = preload("res://floor/line_acting.gd")
var speaker:=-1
var articulation:=Vector4.ZERO
var line_progress:=0.
var quiet_line:=false
var _mouth_edited:=[false,false]

func line_pose(index:int,packet:Vector4,elapsed:float,reduced:bool)->void:
	speaker=index
	articulation=packet
	line_progress=elapsed
	quiet_line=reduced

const Trunk = preload("res://floor/flex_trunk.gd")
const Runner = preload("res://arena/runner.gd")

const FEET := [Vector3(-1.43, 0.0, 0.42), Vector3(1.43, 0.0, 0.42)]
const HEIGHTS := [2.48, 2.52]
const FACING := [Vector3(0.20, 0.0, 1.0), Vector3(-0.20, 0.0, 1.0)]
const DEVICE_Y := 1.32
const TIGER_BOW_SCALE := .12
const HELD_X := [-1.10, 1.05]

var kit: Node
var low_detail := false
var actors: Array = []
var cast_ids: Array[String] = ["lion", "eagle"]
var _ready := false
var _last_grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _last_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _expected_hand_targets: Array[Dictionary] = [{}, {}]
var trunks := [null,null]
var _mala: Array[MeshInstance3D] = []
var _silk: Array[MeshInstance3D] = []
var count_start:=0
var count_span:=5
var _palm_height:=0.
var _active_seat:=0
var _stylus: MeshInstance3D
var _tip_mark:MeshInstance3D
var signal_error:=0.
var _last_action := ""
var _last_progress := 0.0


func setup(host: Node, low: bool) -> void:
	kit = host
	low_detail = low
	actors.clear()
	_ready = true
	for seat in 2:
		var actor: Node3D = Runner.new()
		actor.name = "Lion · left" if seat == 0 else "Eagle · right"
		add_child(actor)
		var artist := cast_ids[seat]
		if not actor.prepare(artist, low_detail):
			actor.queue_free()
			actors.append(null)
			push_warning("Ensemble could not prepare approved rig: " + artist)
		else:
			actors.append(actor)
	_build_mala()
	_build_stylus()


func perform(cast: Array, owner: int, active: int, act: String, progress: float, t: float, prop: Node3D, holding: bool) -> void:
	if not _ready:
		return
	if cast.size() >= 2:
		for seat in 2:
			var name_id := str(cast[seat]).to_lower()
			if name_id != cast_ids[seat]:
				_replace_actor(seat, name_id)
	owner = clampi(owner, 0, 1)
	active = clampi(active, 0, 1)
	var p := clampf(progress, 0.0, 1.0)
	var action := act.to_lower()
	if _tip_mark:_tip_mark.hide()
	var device_live := is_instance_valid(prop) and prop.visible
	var held_z := 1.02 if owner == 0 else .96
	var device_center := Vector3(HELD_X[owner], DEVICE_Y, held_z)
	var receiver := 1 - owner
	if action == "hand-over":
		# The giver still owns the interaction until the final beat. The device
		# reaches the receiver's palms just before the session changes owner.
		var travel := smoothstep(0.10, 0.92, p)
		var receiver_z := 1.02 if receiver == 0 else .96
		device_center = Vector3(lerpf(HELD_X[owner], HELD_X[receiver], travel), DEVICE_Y + 0.09 * sin(PI * travel), lerpf(held_z, receiver_z, travel))
	elif action in ["show-screen", "show-page", "show-mail", "show-deck"]:
		device_center = Vector3(HELD_X[owner], DEVICE_Y + 0.10 * smoothstep(0.1, 0.8, p), held_z - 0.06)
	elif action == "write":
		device_center = Vector3(HELD_X[owner] * 0.90, 1.28, 0.64)
	elif action == "beads":
		device_center = Vector3(.02, 1.22, 1.32)
	elif not holding and action not in ["hand-over", "show-screen", "show-page", "show-mail", "show-deck", "read", "write", "beads"]:
		device_center = Vector3(0.0, 1.035, 1.28)
	if device_live:
		prop.global_position = device_center
		# Screen normal remains toward camera; a small lift and pitch make it readable.
		var pitch := -0.10
		if action in ["show-screen", "show-page", "show-mail", "show-deck"]:
			pitch = -0.20 - 0.08 * sin(PI * p)
		elif action == "write" or action=="beads":
			pitch = -1.02
		prop.global_rotation = Vector3(pitch, 0.0, 0.0)

	var grip_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	if device_live and prop.has_method("grip"):
		grip_targets[0] = prop.to_global(prop.call("grip", 0))
		grip_targets[1] = prop.to_global(prop.call("grip", 1))
		if action == "show-page":
			for i in 2:
				grip_targets[i] = prop.to_global(Vector3(-.405 if i==0 else .405,-.165,.00))
	else:
		grip_targets[0] = device_center + Vector3(-0.30, 0.0, 0.0)
		grip_targets[1] = device_center + Vector3(0.30, 0.0, 0.0)
	_last_grips = grip_targets.duplicate()
	_expected_hand_targets = [{}, {}]
	_last_action = action
	_active_seat=active
	_palm_height=0.
	_last_progress = p

	for seat in 2:
		var actor: Node3D = actors[seat] if actors.size() > seat else null
		if not is_instance_valid(actor):
			continue
		var feet: Vector3 = FEET[seat]
		if actor.artist == "ganesha" and seat == 0:
			feet = Vector3(-1.18, 0.0, 0.75)
		if action == "hand-over":
			var step_in := smoothstep(0.09, 0.46, p) * (1.0-smoothstep(.57,.96,p))
			feet.x += (0.60 if seat == 0 else -0.60) * step_in
		elif action in ["show-screen", "show-page", "show-mail", "show-deck"] and seat == owner:
			feet.x += (0.18 if seat == 0 else -0.18) * smoothstep(0.1, 0.45, p)
		elif action == "write" and seat == owner and actor.artist != "ganesha":
			feet.x += (0.52 if seat == 0 else -0.52)
			feet.z += 0.48
		var role := "idle"
		var strength := 0.22
		var gaze := Vector3(0.0, 1.85, 0.95)
		if action == "wave" and seat == active:
			role = "wave"
			strength = 0.92
		elif action == "bow":
			role = "bow"
			strength = 0.82 * _gesture_envelope(p)
		elif action == "raise" and seat == active:
			role = "wave"
			strength = 0.72 * _gesture_envelope(p)
		elif action in ["show-screen", "show-page", "show-mail", "show-deck"] and seat == owner:
			role = "reach"
			strength = 0.28 + 0.25 * _gesture_envelope(p)
		elif action == "hand-over":
			role = "reach"
			strength = 0.24 + 0.22 * _gesture_envelope(p)
		elif action == "write" and seat == owner:
			role = "reach"
			strength = 0.30
		elif action == "beads" and seat == owner:
			role = "idle"
			strength = 0.20
		elif action == "read" and seat == owner:
			role = "idle"
			strength = 0.17
		elif action in ["nod", "focus", "return"] and seat == active:
			role = "idle"
			strength = 0.26
		if _mouth_edited[seat]:Acting.reset_mouth(actor)
		var facing: Vector3 = FACING[seat]
		# Tiger's shorter right arm (0.50 m vs 0.90 m) needs the right
		# shoulder forward before balancing both wide grips.
		var wide_tiger: bool = (actor.artist == "tiger" and holding and device_live
			and prop.get("device_kind") in ["tablet", "handheld"]
			and action not in ["write", "show-page", "beads"] and (seat == owner or action == "hand-over"))
		if wide_tiger:
			var phase := p if seat == owner else 1.0 - p
			var fit := 1.0 - smoothstep(.14, .42, phase) if action == "hand-over" else 1.0
			feet.x = lerpf(feet.x, HELD_X[seat] + .17, fit)
			facing = facing.lerp(Vector3(-.42, 0.0, 1.0), fit)
			if action == "bow":
				strength *= TIGER_BOW_SCALE
		actor.perform(feet, facing, HEIGHTS[seat], role, t, strength)
		_mouth_edited[seat]=speaker==seat
		if speaker>=0:
			Acting.apply(actor,articulation,line_progress,seat!=speaker,seat,quiet_line,action=="write")
		actor.rig.force_update_all_bone_transforms()
		if action == "write" and actor.artist == "ganesha":
			if _stylus: _stylus.visible = false
			continue
		if (seat!=owner or not holding) and action not in ["write","beads","hand-over"] and not (seat==active and action in ["wave","raise"]):
			RestHands.apply(actor,seat,speaker==seat,line_progress,t,quiet_line)
		_apply_attention(actor, seat, owner, active, action, p, t, gaze, device_center, device_live, wide_tiger)
		_update_grip(actor, seat, owner, receiver, action, p, prop, device_live, holding, grip_targets, t)
		if trunks[seat]:
			if device_live and action not in ["write","beads"]:
				_fold_trunk(actor,trunks[seat],seat,prop,t)
			trunks[seat].refresh()
	_update_mala(owner, action, p, t, held_z)


func _fold_trunk(actor,skin,seat:int,deck,t:float)->void:
	# Bend articulated joints along a curl above the screen. Keep every
	# segment at its measured rest length and preserve the writing pose.
	var rig:Skeleton3D=actor.rig
	var joints:PackedInt32Array=skin.joints
	rig.force_update_all_bone_transforms()
	var at:=rig.to_global(rig.get_bone_global_pose(joints[0]).origin)
	var reach:=absf(deck.global_position.x-at.x)
	var weight:=1.-smoothstep(.4,1.38,reach)
	if weight<.001:return
	var outer:=-1. if seat==0 else 1.
	for i in joints.size()-1:
		var origin:=rig.get_bone_global_pose(joints[i]).origin
		var old:=rig.get_bone_global_pose(joints[i+1]).origin
		var a:=float(i)/float(joints.size()-2)
		var wave:=.115*sin(2.4*t+a*1.24)
		var curl:=lerpf(.02,2.13,a)+wave
		var heading:=Vector3(outer*sin(curl),-cos(curl),.06-.54*a+.09*sin(t*1.8+a)).normalized()
		var target:=origin+rig.global_basis.inverse()*heading
		actor.aim.aim_joint(joints[i],joints[i+1],old.lerp(target,weight))
		rig.force_update_all_bone_transforms()

func _replace_actor(seat: int, name_id: String) -> void:
	if name_id.is_empty():
		return
	if actors.size() > seat and is_instance_valid(actors[seat]):
		actors[seat].queue_free()
		actors[seat] = null
	trunks[seat] = null
	var actor: Node3D = Runner.new()
	actor.name = name_id.capitalize() + (" · left" if seat == 0 else " · right")
	add_child(actor)
	if actor.prepare(name_id, low_detail):
		# Replace the seated source's attached pencil with the tracked stylus.
		if name_id == "ganesha":
			var skin := Trunk.new()
			if skin.bind(actor,low_detail):
				trunks[seat]=skin
			else:
				skin.free()
			for part in actor.unit.puppet.find_children("*","MeshInstance3D",true,false):
				if part.name in [&"Graphite writing point", &"Slim writing pencil"] or "WritingGrip" in String(part.name):
					part.visible = false
		actors[seat] = actor
		cast_ids[seat] = name_id
	else:
		actor.queue_free()
		push_warning("Ensemble could not prepare approved rig: " + name_id)


func _apply_attention(actor: Node3D, seat: int, owner: int, active: int, action: String, p: float, t: float, neutral_target: Vector3, device_center: Vector3, device_live: bool, wide_tiger: bool) -> void:
	var target := neutral_target
	if device_live and action in ["read", "show-screen", "show-page", "show-mail", "show-deck", "write", "beads", "hand-over"]:
		target = device_center + Vector3(0.0, 0.05, 0.05)
	if action == "beads":
		target = _bead_center(owner)
	if action == "hand-over":
		var look_blend := smoothstep(0.1, 0.62, p) if seat == 1 - owner else (1.0 - smoothstep(0.58, 0.95, p))
		target = target.lerp(Vector3(0.0, 1.8, 1.0), look_blend * 0.48)
	var local_target := actor.to_local(target)
	var yaw := clampf(rad_to_deg(atan2(local_target.x, maxf(0.15, local_target.z))),-25.,25.)
	var pitch := clampf(rad_to_deg(atan2(1.98-local_target.y, maxf(.7, Vector2(local_target.x, local_target.z).length()))),-7.,20.)
	if wide_tiger:
		# Lift the muzzle as the top edge rises toward the whiskers.
		pitch = minf(pitch, 10. - 8. * smoothstep(DEVICE_Y, DEVICE_Y + .10, device_center.y))
	actor.aim.turn("neck", Vector3(pitch * 0.30, yaw * 0.30, 0.0))
	actor.aim.turn("head", Vector3(pitch * 0.56, yaw * 0.56, 0.0))
	var breathe := sin(t * 1.25 + float(seat) * 0.8)
	if action == "nod" and seat == active:
		var nod := sin(PI * clampf(p, 0.0, 1.0))
		actor.aim.turn("head", Vector3((5. if wide_tiger else 7.0) * nod, 0.0, 0.0))
	if action == "bow":
		var bow := _gesture_envelope(p) * (TIGER_BOW_SCALE if wide_tiger else 1.)
		actor.aim.turn("spine", Vector3(10.0 * bow, 0.0, 0.0))
		actor.aim.turn("head", Vector3(7.0 * bow, 0.0, 0.0))
	if action == "beads" and seat == owner:
		var count := sin(t * 5.6) * 5.0
		actor.aim.turn("head", Vector3(4.0 + count * 0.10, 0.0, 0.0))
	if action == "write" and seat == owner:
		actor.aim.turn("head", Vector3(7.0, 0.0, 0.0))
	actor.aim.turn("spine", Vector3(0.0, 0.0, (1.3 if seat == 0 else -1.3) * breathe))


func _update_grip(actor: Node3D, seat: int, owner: int, receiver: int, action: String, p: float, prop: Node3D, device_live: bool, holding: bool, grip_targets: Array[Vector3], t: float) -> void:
	var should_hold := device_live and (holding or action in ["hand-over", "show-screen", "show-page", "show-mail", "show-deck", "read", "write", "beads"])
	var weight := 1.0 if should_hold and seat==owner else 0.0
	var hand_sides := ["l", "r"]
	if action == "write" and seat == owner and device_live and prop.has_method("screen_point") and prop.has_method("grip"):
		var support: Vector3 = prop.to_global(prop.call("grip", 0))
		var line_start := 0.20 if owner == 0 else 0.72
		var uv := Vector2(line_start + 0.10 * sin(t * 1.4), 0.12 + 0.05 * sin(t * 3.2))
		var contact: Vector3 = prop.call("screen_point", uv)
		var normal := prop.global_transform.basis.z.normalized()
		_solve_hand(actor, "l", support, 0.94)
		_solve_hand(actor, "r", contact + normal * 0.13, 0.94)
		_expected_hand_targets[seat]["l"] = support
		_expected_hand_targets[seat]["r"] = contact + normal * 0.13
		if _stylus:
			var tip := contact + normal * 0.012
			var grip := contact + normal * 0.17
			var shaft := grip - tip
			_stylus.global_position = (grip + tip) * 0.5
			_stylus.quaternion = Quaternion(Vector3.UP, shaft.normalized())
			_stylus.scale=Vector3(.016,shaft.length(),.016)
			_stylus.visible = true
		return
	if action != "write" and _stylus:
		_stylus.visible = false
	if action == "beads" and seat == owner:
		var edge:=_bead_center(owner)
		var points:={}
		for side in hand_sides:
			var sign_x:=-1. if side=="l" else 1.
			var pull:=_bead_pull(p) if side=="r" else 0.
			var at:=edge+Vector3(sign_x*(.241-.037*pull),.006+.035*pull,-.095)
			if actor.artist=="ganesha":at+=Vector3(sign_x*.044,-.08,-.018)
			points[side]=[at,1.]
		_balance(actor,points)
		for side in points:
			var joint:Vector3=points[side][0]
			_solve_hand(actor,side,joint,1.)
			if actor.artist=="ganesha":_turn_palm(actor,side,Vector3(.46,.09 if side=="l" else -.09,-.35 if side=="l" else .27))
			_expected_hand_targets[seat][side]=joint
		return
	var goals := {}
	var tiger_pass: bool = (action == "hand-over" and actor.artist == "tiger" and device_live
		and prop.get("device_kind") in ["tablet", "handheld"])
	for side in hand_sides:
		var hand_side := 0 if side == "l" else 1
		var target := grip_targets[hand_side]
		var blend := weight
		if action in ["wave","raise"] and seat==_active_seat and hand_side==seat:
			# The outside wrist must release the prop. The inside wrist keeps
			# the same grip target throughout the greeting.
			blend=0.
		if action == "hand-over":
			# The outside paw lets go first. The supporting palm slides along
			# the lower rim as both performers step in, share, and separate.
			var phase := p if seat==owner else 1.0-p
			if hand_side == seat:
				blend = 1.0-smoothstep(.04,.21,phase)
			else:
				blend = 1.0-smoothstep(.55,.76,phase)
				var slide := smoothstep(.13,.405,phase)
				target = target.lerp(grip_targets[seat],slide)
				target.y -= .14 * sin(PI*slide)
				if tiger_pass and prop.get("device_kind") == "tablet":
					# Slide the thick paw along the back of the tablet, clear of the glass.
					target.z -= .115 * smoothstep(.09, .18, phase) * (1.0 - smoothstep(.36, .46, phase))
				else:
					target.z -= .035 * sin(PI*slide)
		if blend > .001:
			goals[side] = [target,blend]
	_balance(actor,goals)
	for side in goals:
		var target:Vector3 = goals[side][0]
		var reach:float = goals[side][1]
		_solve_hand(actor, side, target, reach, tiger_pass and reach >= .90)
		if device_live and prop.get("device_kind") in ["phone","handheld","tablet"] and action!="show-page":
			_cradle(actor,side,prop,reach)
		if reach >= .90:
			_expected_hand_targets[seat][side] = target
	if action in ["wave","raise"] and seat==_active_seat:
		_lift_palm(actor,seat,p,grip_targets[seat],action=="wave",should_hold and owner==seat)
	_last_targets[seat] = (grip_targets[0] + grip_targets[1]) * 0.5


func _cradle(actor:Node3D,side:String,prop:Node3D,weight:float)->void:
	# Orient the weighted palm surface around its own joint. Verify bind
	# directions with qa/grip_axes.gd in both levels of detail.
	if actor.artist=="eagle":return
	var hand:=_limb(actor.aim,side).z
	if hand<0:return
	var rig:Skeleton3D=actor.rig
	var axis:=Vector3.UP
	if actor.artist=="owl":axis=Vector3(.28,.93,.25) if side=="l" else Vector3(.45,.84,.29)
	if actor.artist=="panda" and side=="r":
		axis=Vector3(-.88,.18,.28)
		if prop.device_kind=="phone":
			PandaGrip.roll_cuff(rig,_limb(actor.aim,side),weight)
			axis=PandaGrip.RIGHT_PALM_AXIS
	if actor.artist in ["cat","leopard"] and side=="l":axis=Vector3(-.79,.58,.2)
	if actor.artist in ["fox","wolf"] and side=="r":axis=Vector3(.13,.99,-.09)
	var toward:=-1. if side=="l" else 1.
	var desired:=Vector3(toward*.36,-.64,-.72)
	if prop.device_kind=="phone":desired=Vector3(-toward*.24,-.45,-.80)
	if actor.artist=="owl":desired=Vector3(toward*.35,-.35,-.85)
	rig.force_update_all_bone_transforms()
	var basis:=rig.global_basis*rig.get_bone_global_pose(hand).basis
	var offset:=Quaternion((basis*axis).normalized(),(prop.global_basis*desired).normalized())
	var parent:=rig.global_basis*rig.get_bone_global_pose(rig.get_bone_parent(hand)).basis
	var pivot:=parent.orthonormalized().get_rotation_quaternion()
	var turn:=pivot.inverse()*offset*pivot
	var before:=rig.get_bone_pose_rotation(hand)
	rig.set_bone_pose_rotation(hand,before.slerp((turn*before).normalized(),smoothstep(.04,.91,weight)))

func _turn_palm(actor:Node3D,side:String,rotation:Vector3)->void:
	var hand:=_limb(actor.aim,side).z
	if hand<0:return
	var rig:Skeleton3D=actor.rig
	rig.force_update_all_bone_transforms()
	var parent:=rig.global_basis*rig.get_bone_global_pose(rig.get_bone_parent(hand)).basis
	var turn:=parent.orthonormalized()
	var world_delta:=turn.inverse()*Basis.from_euler(rotation)*turn
	rig.set_bone_pose_rotation(hand,world_delta.get_rotation_quaternion()*rig.get_bone_pose_rotation(hand))

func _lift_palm(actor:Node3D,seat:int,p:float,grip:Vector3,wave:bool,from_grip:bool)->void:
	var side:="l" if seat==0 else "r"
	var rig:Skeleton3D=actor.rig
	var bones:=_limb(actor.aim,side)
	if bones.x<0 or bones.y<0 or bones.z<0:return
	rig.force_update_all_bone_transforms()
	var shoulder:=rig.to_global(rig.get_bone_global_pose(bones.x).origin)
	var elbow:=rig.to_global(rig.get_bone_global_pose(bones.y).origin)
	var palm:=rig.to_global(rig.get_bone_global_pose(bones.z).origin)
	var span:=shoulder.distance_to(elbow)+elbow.distance_to(palm)
	var envelope:=smoothstep(.015,.255,p)*(1.-smoothstep(.755,.985,p))
	var sweep:=sin((p-.25)*TAU*3.6) if wave else 0.
	var direction:=-1. if seat==0 else 1.
	var reach:=Vector3(direction*(.38+.19*sweep),.71-.05*sweep*sweep,.32+.05*sin(TAU*p))
	var target:=shoulder+span*reach.limit_length(.95)
	var start:=grip if from_grip else palm
	var lifted:=start.lerp(target,envelope)
	lifted.z+=.145*sin(PI*envelope)
	_solve_hand(actor,side,lifted,1.)
	if actor.artist=="eagle":
		_turn_palm(actor,side,Vector3((1.39+.16*sweep)*envelope,0.,direction*.33*envelope))
	rig.force_update_all_bone_transforms()
	_palm_height=rig.to_global(rig.get_bone_global_pose(bones.z).origin).y-shoulder.y

func _limb(aim:Variant,side:String)->Vector3i:
	return RestHands.limb(aim,side)

func _balance(actor: Node3D, goals: Dictionary) -> void:
	# Step forward only as far as the current grips require. This keeps
	# the shoulder within the reach sphere without stretching the artwork.
	if goals.is_empty(): return
	var rig: Skeleton3D = actor.rig
	rig.force_update_all_bone_transforms()
	var step := Vector3.ZERO
	for side in goals:
		var ids := _limb(actor.aim,side)
		if ids.x<0 or ids.y<0 or ids.z<0: continue
		var a := rig.to_global(rig.get_bone_global_pose(ids.x).origin)
		var b := rig.to_global(rig.get_bone_global_pose(ids.y).origin)
		var c := rig.to_global(rig.get_bone_global_pose(ids.z).origin)
		var length := a.distance_to(b)+b.distance_to(c)-.009
		var difference:Vector3 = goals[side][0]-a
		var factor := smoothstep(.12,.90,goals[side][1])
		var spread := sqrt(maxf(.0,length*length-difference.y*difference.y))
		if absf(difference.x)>spread*.74:
			step.x += (difference.x-signf(difference.x)*spread*.74)*factor
		var forward := sqrt(maxf(.0,spread*spread-pow(difference.x-step.x,2)))
		step.z = maxf(step.z,(difference.z-forward)*factor)
	# The short supporting wing needs a deeper lean when the other one waves.
	var reach_limit:=.72 if _last_action in ["wave","raise"] and goals.size()==1 else .55
	if actor.artist=="eagle" and _last_action!="beads" and goals.size()==2:
		# A short wing has very little reserve at the far edge. Reconcile
		# both reach spheres before solving either elbow.
		# Prefer stepping along the desk to leaning a coat through the glass.
		var cap:=.49
		step.z=minf(cap,step.z)
		for pass_id in 4:
			for side in goals:
				var ids:=_limb(actor.aim,side)
				var a:=rig.to_global(rig.get_bone_global_pose(ids.x).origin)
				var b:=rig.to_global(rig.get_bone_global_pose(ids.y).origin)
				var c:=rig.to_global(rig.get_bone_global_pose(ids.z).origin)
				var reach:=a.distance_to(b)+b.distance_to(c)-.004
				var v:Vector3=goals[side][0]-a-step
				var distance:=v.length()
				if distance<=reach:continue
				var mix:=smoothstep(.35,.93,goals[side][1])
				var allowance:=sqrt(maxf(0.,reach*reach-v.y*v.y-v.z*v.z))
				var move_x:=v.x-clampf(v.x,-allowance,allowance)
				step.x+=clampf(move_x,-.23,.23)*mix
				v=goals[side][0]-a-step
				if v.length()>reach:step+=v.normalized()*(v.length()-reach)*mix
		step.y=clampf(step.y,-.05,.05)
		reach_limit=.72
	var max_shift:=.78 if actor.artist=="eagle" and goals.size()==2 and _last_action!="beads" else .41
	actor.position+=Vector3(clampf(step.x,-max_shift,max_shift),step.y,clampf(step.z,0.,reach_limit))


func _solve_hand(actor: Node3D, side: String, world_target: Vector3, weight: float, refine := false) -> void:
	var rig: Skeleton3D = actor.rig
	var aim = actor.aim
	var joints := _limb(aim,side)
	var upper := joints.x
	var fore := joints.y
	var hand := joints.z
	if upper < 0:
		return
	var target := rig.to_local(world_target)
	if fore >= 0 and hand >= 0 and fore != hand:
		# A second pass accounts for nonuniform scale in the animated spine
		# while the grip slides across the lower edge. Rotate the wrist once.
		for pass_id in (2 if refine else 1):
			rig.force_update_all_bone_transforms()
			var shoulder: Vector3 = rig.get_bone_global_pose(upper).origin
			var elbow: Vector3 = rig.get_bone_global_pose(fore).origin
			var palm: Vector3 = rig.get_bone_global_pose(hand).origin
			if weight < .9:
				target = palm.lerp(target,smoothstep(.0,.9,weight))
			var len_a := shoulder.distance_to(elbow)
			var len_b := elbow.distance_to(palm)
			var delta := target - shoulder
			var distance := clampf(delta.length(), absf(len_a - len_b) + 0.002, maxf(0.003, len_a + len_b - 0.002))
			if delta.length_squared() > 0.00001:
				var axis := delta.normalized()
				var bend := (elbow - shoulder).slide(axis).normalized()
				if bend.length_squared() < 0.001:
					bend = Vector3.FORWARD.slide(axis).normalized()
				var reach := (distance * distance + len_a * len_a - len_b * len_b) / (2.0 * distance)
				var knee := shoulder + axis * reach + bend * sqrt(maxf(0.0, len_a * len_a - reach * reach))
				var pole := knee
				aim.aim_joint(upper, fore, pole)
				rig.force_update_all_bone_transforms()
				aim.aim_joint(fore, hand, target)
	else:
		var end_bone := hand if hand >= 0 else fore
		if end_bone >= 0 and end_bone != upper:
			aim.aim_joint(upper, end_bone, target)
	if hand >= 0 and actor.artist=="eagle":
		# The primary feathers extend past each joint. Fold them away from
		# the camera behind the held edge to keep both sides of the glass clear.
		var feather := Vector3(.66,.24,.36) if side=="l" else Vector3(.48,-.62,.22)
		var folded := Vector3(-.38 if side=="l" else .38,-.56,-.78)
		var rest := rig.get_bone_global_rest(hand).basis.orthonormalized()
		var wanted := Basis(Quaternion(feather.normalized(),folded.normalized()))*rest
		var parent := rig.get_bone_global_pose(rig.get_bone_parent(hand)).basis.orthonormalized()
		var local_pose := (parent.inverse()*wanted).get_rotation_quaternion()
		rig.set_bone_pose_rotation(hand,rig.get_bone_pose_rotation(hand).slerp(local_pose,smoothstep(.01,.8,weight)))
	elif hand >= 0:
		aim.turn(rig.get_bone_name(hand).to_lower(), Vector3(-8.0, 0.0, 0.0))


func _bone(aim: Variant, names: Array[String]) -> int:
	for name in names:
		if aim.bones.has(name):
			return int(aim.bones[name])
	return -1


func _gesture_envelope(p: float) -> float:
	return smoothstep(0.04, 0.34, p) * (1.0 - smoothstep(0.70, 0.98, p))


func _build_mala() -> void:
	var count := 27
	var beads := [Color("276253"), Color("b66832"), Color("e7b45f"), Color("286451")]
	for i in count:
		var size := BeadMotion.diameter(i)
		var bead: MeshInstance3D = kit.orb(self, Vector3.ZERO, Vector3.ONE * size, beads[i % beads.size()], 0.18 if i % 3 else 0.36, 0.0)
		bead.name = "Japa bead %02d" % i
		bead.visible = false
		_mala.append(bead)
		var strand:MeshInstance3D=kit.post(self,Vector3.ZERO,.006,.03,Color("d3a161"),.23)
		strand.visible=false
		_silk.append(strand)


func _build_stylus() -> void:
	_stylus = kit.bar(self, Vector3.ZERO, Vector3(0.0, 0.16, 0.0), 0.007 if not low_detail else 0.0055, Color("c98652"), 0.68)
	_stylus.name = "Copper stylus held between writing paw digits"
	_stylus.visible = false
	_tip_mark=kit.orb(self,Vector3.ZERO,Vector3.ONE*.026,Color("ffbf74"),.64,.12)
	_tip_mark.visible=false


func _bead_center(owner: int) -> Vector3:
	if is_instance_valid(actors[owner]) and actors[owner].artist == "ganesha":
		return Vector3(-1.09 if owner == 0 else 1.09, 1.42, 1.33)
	return Vector3(HELD_X[owner], 1.43, 1.09)


# One small pull, slow release and a rest on each bead. The curved strand
# runs across the top and hangs under gravity between the two hands.
func _bead_pull(p:float)->float:
	var phase:=fposmod(p*count_span,1.)
	return smoothstep(.05,.36,phase)*(1.-smoothstep(.55,.94,phase))

func _strand_at(u:float,pull:float)->Vector3:
	return BeadMotion.at(u,pull)

func _update_mala(owner:int,action:String,progress:float,_t:float,_held_z:float)->void:
	if action!="beads":
		for i in _mala.size():
			_mala[i].visible=false
			_silk[i].visible=false
		return
	var center:=_bead_center(owner)
	var pull:=_bead_pull(progress)
	var whole:=floorf(progress*count_span)
	var offset:=float(count_start)+whole+smoothstep(.14,.66,progress*count_span-whole)
	var count:=_mala.size()
	for i in count:
		var u:=(float(i)-offset)/float(count)
		var point:=center+_strand_at(u,pull)
		var axis:=center+_strand_at(u+1./count,pull)-point
		_mala[i].global_position=point
		_mala[i].visible=true
		_silk[i].global_position=point+axis*.5
		_silk[i].quaternion=Quaternion(Vector3.UP,axis.normalized())
		_silk[i].scale=Vector3(.012,axis.length(),.012)
		_silk[i].visible=true


func grip_metrics() -> Dictionary:
	var errors: Array[float] = []
	var details: Array[Dictionary] = []
	for seat in actors.size():
		var actor: Node3D = actors[seat]
		if not is_instance_valid(actor) or actor.rig == null:
			continue
		actor.rig.force_update_all_bone_transforms()
		for side in _expected_hand_targets[seat]:
			var hand := _bone(actor.aim, ["hand." + side, "wingtip." + side, "wrist." + side])
			if hand < 0:
				continue
			var point: Vector3 = actor.rig.to_global(actor.rig.get_bone_global_pose(hand).origin)
			var target: Vector3 = _expected_hand_targets[seat][side]
			var distance := point.distance_to(target)
			errors.append(distance)
			details.append({"seat": seat, "side": side, "point": point, "target": target, "error": distance})
	var mean_error := 0.0
	var max_error := 0.0
	for error in errors:
		mean_error += error
		max_error = maxf(max_error, error)
	if not errors.is_empty():
		mean_error /= float(errors.size())
	return {"samples": errors.size(), "mean_error": mean_error, "max_error": max_error, "action": _last_action, "progress": _last_progress, "hands": details}

func relay_mark(trace:RefCounted, prop:Node3D) -> void:
	if trace.symbol<0 or not is_instance_valid(actors[0]) or not prop.visible:return
	var actor:Node3D=actors[0]
	var normal:=prop.global_basis.z.normalized()
	var right:=prop.global_basis.x.normalized()
	var target:Vector3=prop.screen_point(trace.tip)
	var support:Vector3=prop.to_global(prop.grip(0))
	# Hold the tablet toward the camera. The far paw clears the text while
	# the point stays on the exact animated stroke on the 3D glass.
	var pencil:= (right*.82+normal*.29+Vector3(0,.31,0)).normalized()
	var nib:=target+normal*(.004 if trace.contact else .055)
	var palm:=nib+pencil*.202 if trace.drawing else target+normal*.09+right*.076
	_balance(actor,{"l":[support,1.],"r":[palm,1.]})
	_expected_hand_targets[0]={"l":support,"r":palm}
	_solve_hand(actor,"l",support,1.)
	_solve_hand(actor,"r",palm,1.)
	actor.rig.force_update_all_bone_transforms()
	var id:=_limb(actor.aim,"r").z
	if id<0:return
	var actual:Vector3=actor.rig.to_global(actor.rig.get_bone_global_pose(id).origin)
	signal_error=actual.distance_to(palm)
	if trace.drawing:
		var axis:=actual-nib
		_stylus.global_position=(actual+nib)*.5
		_stylus.quaternion=Quaternion(Vector3.UP,axis.normalized())
		_stylus.scale=Vector3(.018,axis.length(),.018)
		_stylus.show()
		_tip_mark.global_position=nib
		_tip_mark.show()
