extends Node3D
## Shared articulated 3D game performer. Geometry and authored animation come
## from the native cast GLBs; this script adds deterministic locomotion/action
## poses after each seek and never changes the game simulation.
const Production = preload("res://app/production.gd")
const Catalog = preload("res://app/catalog.gd")
const Motion = preload("res://app/motion.gd")

const ACTIONS := ["idle", "run", "dash", "jump", "stretch", "reach", "celebrate", "wave", "stagger", "bow", "throw", "catch", "block", "crouch"]
const STRIDE := {"fox": 30.0, "wolf": 29.0, "bat": 23.0, "frog": 27.0, "beetle": 24.0, "owl": 18.0, "eagle": 18.0}

var unit := Production.new()
var aim := Motion.new()
var artist := ""
var source := ""
var rig: Skeleton3D
var mixer: AnimationPlayer
var take: StringName
var take_length := 8.0
var size_ref := Vector3.ONE
var base_min_y := 0.0
var base_offset := Vector3.ZERO
var low_detail := false
var prepared := false
var last_facing := Vector3.FORWARD


func prepare(name_id: String, low: bool) -> bool:
	artist = name_id.to_lower()
	low_detail = low
	if artist not in Catalog.ARTISTS:
		return false
	var lod := "lod2" if low else "cast"
	var root := "res://assets/variants/" if artist in ["owl","frog"] else "res://"
	source = root+"%s/%s.glb" % [lod, artist]
	if not FileAccess.file_exists(source):
		return false

	add_child(unit)
	unit.detail_level = 2 if low else 0
	unit.artist = artist
	unit.stats = {"actor": artist, "detail": unit.detail_level, "arena_runner": true}
	unit.puppet = unit.import_glb(source, Production.ACTOR_LAYER, "cast")
	if not unit.puppet:
		return false
	unit.add_child(unit.puppet)
	var skeletons := unit.puppet.find_children("*", "Skeleton3D", true, false)
	var players := unit.puppet.find_children("*", "AnimationPlayer", true, false)
	if skeletons.is_empty() or players.is_empty():
		return false
	rig = skeletons.front()
	mixer = players.front()
	unit.rig = rig
	unit.mixer = mixer
	unit.lids.setup(artist, rig)
	rig.add_child(unit.lids)
	aim.bind(artist, rig)

	var names := mixer.get_animation_list()
	for clip in names:
		if clip == &"RESET":
			continue
		take = clip
		break
	if take == &"":
		return false
	var clip: Animation = mixer.get_animation(take)
	take_length = maxf(0.1, clip.length)
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mixer.play(take)

	var bounds := AABB()
	var found := false
	var frame := unit.puppet.global_transform.affine_inverse()
	for mesh_node in unit.puppet.find_children("*", "MeshInstance3D", true, false):
		var item := mesh_node as MeshInstance3D
		if not item.visible or not item.mesh:
			continue
		# Ganesha has a skinned trunk and a rigid, bone-parented body.
		# Measuring the skin alone makes a seated performer three times too tall.
		if not item.skin:
			if artist == "ganesha":
				var rigid := frame * item.global_transform * item.get_aabb()
				bounds = bounds.merge(rigid) if found else rigid
				found = true
			continue
		for surface in item.mesh.get_surface_count():
			var arrays: Array = item.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				for vertex in vertices:
					bounds = _grow(bounds, frame * item.global_transform * vertex, found)
					found = true
			else:
				for index in indices:
					bounds = _grow(bounds, frame * item.global_transform * vertices[index], found)
					found = true
	if not found or bounds.size.x < .08 or bounds.size.y < .2 or bounds.size.z < .02:
		return false
	size_ref = bounds.size
	base_min_y = bounds.position.y
	base_offset = Vector3(-bounds.get_center().x, 0.0, -bounds.get_center().z)
	unit.position = Vector3(base_offset.x, -base_min_y, base_offset.z)
	pose(0.0)
	prepared = true
	return true


func _grow(bounds: AABB, point: Vector3, found: bool) -> AABB:
	return bounds.expand(point) if found else AABB(point, Vector3.ZERO)


func perform(feet: Vector3, facing: Vector3, height: float, action: String, t: float, strength := 1.0) -> void:
	if not prepared:
		return
	var mode := action.to_lower()
	if mode not in ACTIONS:
		mode = "idle"
	var power := clampf(strength, 0.0, 1.5)
	var direction := Vector3(facing.x, 0.0, facing.z)
	if direction.length_squared() > 0.0001:
		last_facing = direction.normalized()
	position = feet
	rotation.y = atan2(last_facing.x, last_facing.z)
	var target_height := maxf(.12, height)
	var scale_factor := target_height / maxf(.01, size_ref.y)
	unit.scale = Vector3.ONE * scale_factor
	unit.position = Vector3(base_offset.x * scale_factor, -base_min_y * scale_factor, base_offset.z * scale_factor)

	var cycle := fposmod(t, take_length)
	var phase := TAU * t * (3.15 if mode == "dash" else 2.18)
	var gait := 1.0 if mode == "run" else 1.28 if mode == "dash" else 0.0
	var hop := 0.0
	if mode == "jump":
		hop = pow(maxf(0.0, sin(PI * fposmod(t * 1.2, 1.0))), 0.72) * .31 * target_height * power
		position.y += hop

	pose(cycle)
	var breathe := sin(TAU * cycle / take_length)
	_turn_first(["spine", "chest", "torso"], Vector3(-1.2 * breathe, 0.0, 0.0))
	_turn_first(["head", "neck"], Vector3(1.1 * sin(phase * .19), 3.0 * sin(phase * .11), 0.0))
	if gait > 0.0:
		_locomote(phase, gait, power)
	else:
		_idle_legs(phase, mode, power)
	_apply_action(mode, phase, t, power)
	aim.expression_rig(TAU * cycle / take_length, .12, .10 if mode == "celebrate" else 0.0, .18 if mode in ["stagger", "block"] else 0.0)
	unit.lids.evaluate(cycle, aim)


func pose(seconds: float) -> void:
	if mixer:
		mixer.seek(fposmod(seconds, take_length), true)


func _locomote(phase: float, gait: float, power: float) -> void:
	var amplitude: float = float(STRIDE.get(artist, 22.0)) * gait * power
	var s := sin(phase)
	var left := _leg_names("l")
	var right := _leg_names("r")
	_turn_first(["spine", "chest", "torso", "root"], Vector3(-7.5 * gait * power + 2.7 * sin(2.0 * phase), 0.0, 0.0))
	var arm_swing := 28.0 * gait * power * s
	_arm("l", -arm_swing, 8.0 * maxf(0.0, sin(phase + PI * .5)), 0.0)
	_arm("r", arm_swing, 8.0 * maxf(0.0, sin(phase - PI * .5)), 0.0)
	_tail(7.0 * sin(phase * .5) * gait)
	var stride := size_ref.y * (.25 if artist in ["owl", "eagle"] else .31) * gait
	if not str(left.upper).is_empty() and not str(left.lower).is_empty():
		_plant_gait_leg(left, phase, 0.0, stride, size_ref.y * .13)
		_plant_gait_leg(right, phase, .5, stride, size_ref.y * .13)
	elif not str(left.upper).is_empty() and not str(left.foot).is_empty():
		_plant_single_leg(left, phase, 0.0, stride, size_ref.y * .11)
		_plant_single_leg(right, phase, .5, stride, size_ref.y * .11)
	else:
		var left_lift := maxf(0.0, sin(phase + PI * .5))
		var right_lift := maxf(0.0, sin(phase - PI * .5))
		_animate_leg(left, amplitude * s, 42.0 * left_lift * gait, -amplitude * s * .42)
		_animate_leg(right, -amplitude * s, 42.0 * right_lift * gait, amplitude * s * .42)


func _plant_gait_leg(names: Dictionary, phase: float, offset: float, stride: float, lift: float) -> void:
	var upper := int(aim.bones.get(str(names.upper), -1))
	var lower := int(aim.bones.get(str(names.lower), -1))
	var foot := int(aim.bones.get(str(names.foot), -1))
	if upper < 0 or lower < 0 or foot < 0:
		return
	var step := fposmod(phase / TAU + offset, 1.0)
	var forward_offset: float
	var lift_y := 0.0
	if step < .62:
		forward_offset = lerpf(stride * .42, -stride * .50, step / .62)
	else:
		var swing := (step - .62) / .38
		forward_offset = lerpf(-stride * .50, stride * .42, swing)
		lift_y = sin(PI * swing) * lift
	var lateral := -.105 if offset == 0.0 else .105
	var target_world := global_transform * Vector3(lateral * size_ref.y, lift_y + .025 * size_ref.y, forward_offset)
	var target := rig.to_local(target_world)
	var a := rig.get_bone_global_pose(upper).origin
	var b := rig.get_bone_global_pose(lower).origin
	var c := rig.get_bone_global_pose(foot).origin
	var length_a := a.distance_to(b)
	var length_b := b.distance_to(c)
	var delta := target - a
	var distance := clampf(delta.length(), absf(length_a-length_b)+.0001, length_a+length_b-.0001)
	var axis := delta.normalized()
	var reach := (distance*distance + length_a*length_a - length_b*length_b) / (2.0*distance)
	var perpendicular := (b-a).slide(axis).normalized()
	if perpendicular.length_squared() < .0001:
		perpendicular = Vector3.FORWARD.slide(axis).normalized()
	if perpendicular.length_squared() < .0001:
		perpendicular = Vector3.RIGHT.slide(axis).normalized()
	var knee := a + axis * reach + perpendicular * sqrt(maxf(.0, length_a*length_a-reach*reach))
	aim.aim_joint(upper, lower, knee)
	aim.aim_joint(lower, foot, target)


func _plant_single_leg(names: Dictionary, phase: float, offset: float, stride: float, lift: float) -> void:
	var upper := int(aim.bones.get(str(names.upper), -1))
	var foot := int(aim.bones.get(str(names.foot), -1))
	if upper < 0 or foot < 0:
		return
	var step := fposmod(phase / TAU + offset, 1.0)
	var forward_offset: float
	var lift_y := 0.0
	if step < .62:
		forward_offset = lerpf(stride * .32, -stride * .38, step / .62)
	else:
		var swing := (step - .62) / .38
		forward_offset = lerpf(-stride * .38, stride * .32, swing)
		lift_y = sin(PI * swing) * lift
	var lateral := -.105 if offset == 0.0 else .105
	var world_target := global_transform * Vector3(lateral * size_ref.y, lift_y + .02 * size_ref.y, forward_offset)
	aim.aim_joint(upper, foot, rig.to_local(world_target))


func _idle_legs(phase: float, mode: String, power: float) -> void:
	var crouch := 0.0
	if mode == "crouch": crouch = 26.0 * power
	if mode == "stagger": crouch = 14.0 * power * (0.5 + 0.5 * sin(phase))
	if mode in ["stretch", "celebrate"]: crouch = -5.0 * power
	var settle := sin(phase * .35) * 2.2
	var left := _leg_names("l")
	var right := _leg_names("r")
	_animate_leg(left, settle - crouch, crouch * .65, crouch * .30)
	_animate_leg(right, settle + crouch, crouch * .65, -crouch * .30)
	if crouch > 0.0:
		_turn_first(["spine", "chest", "torso"], Vector3(-6.0 * power, 0.0, 0.0))


func _leg_names(side: String) -> Dictionary:
	var suffix := "." + side
	if artist in ["fox", "wolf", "bat"]:
		return {"upper": "thigh" + suffix, "lower": "shin" + suffix, "foot": "foot" + suffix}
	if artist in ["frog", "beetle"]:
		return {"upper": "legup" + suffix, "lower": "leglow" + suffix, "foot": "foot" + suffix}
	if artist in ["owl", "eagle"]:
		return {"upper": "hip" + suffix, "lower": "", "foot": "foot" + suffix}
	# Several seated studio casts have no articulated hind-leg bones. They keep
	# their authored lower-body silhouette while their forelimbs and torso act.
	return {"upper": "", "lower": "", "foot": ""}


func _animate_leg(names: Dictionary, hip: float, knee: float, ankle: float) -> void:
	var upper := str(names.upper)
	var lower := str(names.lower)
	var foot := str(names.foot)
	if not upper.is_empty(): _turn_index(int(aim.bones.get(upper, -1)), Vector3(hip, 0.0, 0.0))
	if not lower.is_empty(): _turn_index(int(aim.bones.get(lower, -1)), Vector3(knee, 0.0, 0.0))
	if not foot.is_empty(): _turn_index(int(aim.bones.get(foot, -1)), Vector3(ankle, 0.0, 0.0))


func _turn_index(index: int, angles: Vector3) -> void:
	if index >= 0 and index < rig.get_bone_count():
		aim.turn(rig.get_bone_name(index).to_lower(), angles)


func _apply_action(mode: String, phase: float, t: float, power: float) -> void:
	var pulse := sin(TAU * fposmod(t * .9, 1.0))
	match mode:
		"jump":
			_turn_first(["spine", "chest", "torso"], Vector3(-12.0 * power, 0.0, 0.0))
			var legs_l := _leg_names("l")
			var legs_r := _leg_names("r")
			_animate_leg(legs_l, -18.0 * power, 38.0 * power, -17.0 * power)
			_animate_leg(legs_r, -18.0 * power, 38.0 * power, -17.0 * power)
			_arm("l", 54.0 * power, -25.0 * power, -8.0 * power)
			_arm("r", 54.0 * power, -25.0 * power, 8.0 * power)
			_animate_bird_wings(23.0 * power * (0.65 + 0.35 * pulse))
		"stretch":
			_turn_first(["spine", "chest", "torso"], Vector3(-9.0 * power, 0.0, 0.0))
			_arm("l", 68.0 * power, -18.0 * power, -7.0 * power)
			_arm("r", 68.0 * power, -18.0 * power, 7.0 * power)
			_turn_first(["head", "neck"], Vector3(-10.0 * power, 0.0, 0.0))
		"reach":
			_turn_first(["spine", "chest", "torso"], Vector3(-7.0 * power, 0.0, 0.0))
			_arm("r", 36.0 * power, -52.0 * power, 2.0 * power)
			_turn_first(["head"], Vector3(0.0, 0.0, 0.0))
		"celebrate":
			_arm("l", 76.0 * power, -32.0 * power, -15.0 * power)
			_arm("r", 76.0 * power, -32.0 * power, 15.0 * power)
			_turn_first(["spine", "chest", "torso"], Vector3(-8.0 * power + 1.6 * pulse, 0.0, 0.0))
			_animate_bird_wings(36.0 * power)
		"wave":
			_arm("r", 75.0 * power, -45.0 * power, 24.0 * sin(phase * 1.8) * power)
			_turn_first(["head"], Vector3(0.0, 8.0 * power, -4.0 * power))
		"stagger":
			_turn_first(["spine", "chest", "torso"], Vector3(0.0, 0.0, 13.0 * pulse * power))
			_turn_first(["head", "neck"], Vector3(0.0, -12.0 * pulse * power, 0.0))
			_arm("l", -28.0 * pulse * power, 24.0 * power, 0.0)
			_arm("r", 40.0 * pulse * power, -18.0 * power, 0.0)
		"bow":
			_turn_first(["spine", "chest", "torso"], Vector3(22.0 * power, 0.0, 0.0))
			_turn_first(["head", "neck"], Vector3(17.0 * power, 0.0, 0.0))
			_arm("l", -15.0 * power, 16.0 * power, 0.0)
			_arm("r", -15.0 * power, 16.0 * power, 0.0)
		"throw":
			var release := sin(PI * fposmod(t * 1.2, 1.0))
			_arm("r", -28.0 * power + 66.0 * release * power, -38.0 * power, 0.0)
			_turn_first(["spine", "chest", "torso"], Vector3(-4.0 * power, 0.0, -13.0 * release * power))
			_turn_first(["head"], Vector3(0.0, 17.0 * release * power, 0.0))
		"catch":
			var catch_in := maxf(0.0, sin(PI * fposmod(t * 1.1, 1.0)))
			_arm("l", 33.0 * power + 15.0 * catch_in, -26.0 * power, 0.0)
			_arm("r", 33.0 * power + 15.0 * catch_in, -26.0 * power, 0.0)
			_turn_first(["spine", "chest", "torso"], Vector3(-5.0 * catch_in, 0.0, 0.0))
		"block":
			_arm("l", 42.0 * power, -54.0 * power, -2.0 * power)
			_arm("r", 42.0 * power, -54.0 * power, 2.0 * power)
			_turn_first(["spine", "chest", "torso"], Vector3(4.0 * power, 0.0, 0.0))
		"crouch":
			_arm("l", 18.0 * power, -12.0 * power, 0.0)
			_arm("r", 18.0 * power, -12.0 * power, 0.0)


func _arm(side: String, shoulder: float, elbow: float, wrist: float) -> void:
	var upper := _first_bone(["arm.upper." + side, "armup." + side, "shoulder." + side, "wing." + side])
	var fore := _first_bone(["arm.fore." + side, "armlow." + side, "forearm." + side, "wrist." + side])
	var hand := _first_bone(["hand." + side, "wingtip." + side])
	var sign := -1.0 if side == "l" else 1.0
	if upper >= 0: _turn_index(upper, Vector3(0.0, 0.0, sign * shoulder))
	if fore >= 0: _turn_index(fore, Vector3(elbow, 0.0, sign * elbow * .14))
	if hand >= 0: _turn_index(hand, Vector3(wrist, 0.0, sign * wrist * .35))


func _animate_bird_wings(amount: float) -> void:
	for side in ["l", "r"]:
		var wing := _first_bone(["wing." + side])
		var wrist := _first_bone(["wingtip." + side, "wrist." + side])
		var sign := -1.0 if side == "l" else 1.0
		if wing >= 0: _turn_index(wing, Vector3(-amount * .28, 0.0, sign * amount))
		if wrist >= 0: _turn_index(wrist, Vector3(-amount * .18, 0.0, sign * amount * .45))


func _tail(amount: float) -> void:
	for entry in [["tail.base", .55], ["tail.mid", .8], ["tail.tip", 1.0], ["tail.01", .5], ["tail.02", .85], ["tail", 1.0]]:
		var bone := _first_bone([entry[0]])
		if bone >= 0: _turn_index(bone, Vector3(0.0, amount * entry[1], 2.0 * amount * entry[1]))


func _first_bone(names: Array) -> int:
	for name in names:
		var key := str(name).to_lower()
		if aim.bones.has(key):
			return int(aim.bones[key])
	return -1


func _turn_first(names: Array, angles: Vector3) -> void:
	var bone := _first_bone(names)
	if bone >= 0: _turn_index(bone, angles)

