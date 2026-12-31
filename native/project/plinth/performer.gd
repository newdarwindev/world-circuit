extends Node3D
## A complete board-scale performer using the authored cast rig and take.
## This node is intentionally independent of Production's room and device set.
const Production = preload("res://app/production.gd")
const Catalog = preload("res://app/catalog.gd")
const Motion = preload("res://app/motion.gd")

var unit := Production.new()
var aim := Motion.new()
var artist := ""
var source := ""
var rig: Skeleton3D
var mixer: AnimationPlayer
var take_name: StringName
var size_ref := Vector3.ONE
var used := 0
var last_visit := -1
var last_pos := Vector2.ZERO
var movement := Vector2.ZERO
var raised := false
var _sheet: Array = []
var _marked := false
var _cue_action := -1
var _cue_fraction := 0.0
var _cue_mimic := false
var _cue_supplied := false


func prepare(name_id: String) -> bool:
	artist = name_id.to_lower()
	if artist not in Catalog.ARTISTS or artist == "ganesha":
		return false
	if artist in ["owl", "frog"] and FileAccess.file_exists("res://assets/variants/lod2/%s.glb" % artist):
		source = "res://assets/variants/lod2/%s.glb" % artist
	else:
		source = "res://lod2/%s.glb" % artist
	if not FileAccess.file_exists(source):
		return false

	add_child(unit)
	unit.detail_level = 2
	unit.artist = artist
	unit.stats = {"actor": artist, "detail": 2, "performer": true}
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

	var take := Animation.new()
	var seen := {}
	for clip in mixer.get_animation_list():
		if clip == &"RESET":
			continue
		var authored: Animation = mixer.get_animation(clip)
		for track in authored.get_track_count():
			var key := "%s#%d" % [authored.track_get_path(track), authored.track_get_type(track)]
			if seen.has(key):
				continue
			authored.copy_track(track, take)
			seen[key] = true
	if take.get_track_count() == 0:
		return false
	take.length = 8.0
	take.loop_mode = Animation.LOOP_LINEAR
	var library := AnimationLibrary.new()
	if library.add_animation(&"Take", take) != OK:
		return false
	if mixer.add_animation_library(&"performer", library) != OK:
		return false
	take_name = &"performer/Take"
	mixer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mixer.play(take_name)

	# Measure the real skinned mesh source bounds in the performer's own frame.
	var bounds := AABB()
	var found := false
	var performer_frame := unit.puppet.global_transform.affine_inverse()
	for mesh_node in unit.puppet.find_children("*", "MeshInstance3D", true, false):
		var item := mesh_node as MeshInstance3D
		if not item.visible or not item.skin or not item.mesh:
			continue
		for surface in item.mesh.get_surface_count():
			var arrays: Array = item.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				for vertex in vertices:
					var point := performer_frame * item.global_transform * vertex
					if not found:
						bounds = AABB(point, Vector3.ZERO)
						found = true
					else:
						bounds = bounds.expand(point)
			else:
				for index in indices:
					var point := performer_frame * item.global_transform * vertices[index]
					if not found:
						bounds = AABB(point, Vector3.ZERO)
						found = true
					else:
						bounds = bounds.expand(point)
	if not found or bounds.size.x < 0.08 or bounds.size.y < 0.2 or bounds.size.z < 0.02:
		return false
	size_ref = bounds.size
	unit.position = -bounds.get_center()
	used = int(unit.stats.get("cast", {}).get("triangles", 0))
	for frame in 192:
		_sheet.append({"emotion": "focus", "intensity": 0.36, "pose": "idle", "eye_target": "eyes"})
	pose(0.0)
	raised = true
	return true


func pose(seconds: float) -> void:
	if mixer:
		mixer.seek(fposmod(seconds, 8.0), true)


func act(t: float, move: Vector2, marked: bool) -> void:
	if not raised or not rig:
		return
	var frame := posmod(int(round(t * 24.0)), 192)
	var point := Vector2(0.5, 0.5) + move.limit_length(1.0) * 0.12
	if _cue_supplied:
		aim.observation = {"point": [point.x, point.y], "pose": "", "mood": "", "tick": frame}
		aim.tracking = (point - Vector2(0.5, 0.5)) * Vector2(14.0, 12.0)
		aim.gesture = Vector3.ZERO
	else:
		aim.follow({"point": [point.x, point.y], "pose": "wave" if marked else "think", "tick": frame}, 1.0 / 60.0)
	if marked != _marked:
		_marked = marked
		for index in 192:
			_sheet[index] = {"emotion": "delight" if marked else "focus", "intensity": 0.66 if marked else 0.36, "pose": "idle", "eye_target": "eyes"}
	pose(t)
	aim.perform(_sheet, frame, false, "", "", 0.0)
	_apply_cue(t)
	unit.lids.evaluate(t, aim)


func cue(action: int, fraction: float, mimic: bool) -> void:
	# Store the source event only. act() rebuilds its pose after seeking the
	# authored take, so arbitrary seeks and replay order produce the same pose.
	_cue_action = action if action >= 0 and action <= 5 else -1
	_cue_fraction = clampf(fraction, 0.0, 1.0)
	_cue_mimic = mimic
	_cue_supplied = true


func _apply_cue(t: float) -> void:
	if _cue_action < 0 or artist not in ["fox", "cat", "beetle"]:
		return
	var f := _cue_fraction
	var ease_in := smoothstep(0.0, 0.14, f)
	var ease_out := 1.0 - smoothstep(0.84, 1.0, f)
	var hold := ease_in * ease_out
	var pulse := sin(PI * f) * hold
	var side := -1.0 if _cue_mimic and _cue_action in [0, 3] else 1.0
	var mimic_yaw := 0.0
	if _cue_mimic:
		mimic_yaw = [0.0, 0.0, 13.0, -13.0, 0.0, 8.0][_cue_action]

	# The game owns translation and jump height. These cues only articulate the
	# existing torso, head, arms and face, with feet left in their authored take.
	match _cue_action:
		0: # Bow
			_turn_first(["spine", "torso"], Vector3(24.0 * pulse, 0.0, 3.0 * side * pulse))
			_turn_first(["neck"], Vector3(11.0 * pulse, mimic_yaw, 0.0))
			_turn_first(["head"], Vector3(17.0 * pulse, mimic_yaw, -3.0 * side * pulse))
			_arm("l", -19.0 * pulse, 18.0 * pulse, -7.0 * pulse)
			_arm("r", -19.0 * pulse, 18.0 * pulse, 7.0 * pulse)
			_expression(t, 0.46 * pulse, 0.0, 0.08 * pulse)
		1: # Hop prep and landing; the host supplies world-space lift.
			var spring := sin(TAU * f) * hold
			_turn_first(["spine", "torso"], Vector3(-11.0 * pulse + 7.0 * spring, 0.0, 0.0))
			_turn_first(["head"], Vector3(-5.0 * pulse - 4.0 * spring, mimic_yaw, 0.0))
			_arm("l", 54.0 * pulse, -34.0 * pulse, -10.0 * pulse)
			_arm("r", 54.0 * pulse, -34.0 * pulse, 10.0 * pulse)
			_expression(t, 0.30 * pulse, 0.10 * pulse, 0.0)
		2: # Wave: one clearly lifted arm and a readable wrist beat.
			var beat := sin(TAU * (2.0 * f + 0.12)) * pulse
			_turn_first(["spine", "torso"], Vector3(-2.0 * pulse, mimic_yaw, 4.0 * pulse))
			_turn_first(["head", "neck"], Vector3(1.0 * pulse, 8.0 * side * pulse, -4.0 * pulse))
			_arm("r", 78.0 * pulse, -42.0 * pulse, 22.0 * beat)
			_arm("l", 5.0 * pulse, -3.0 * pulse, 0.0)
			_expression(t, 0.12 * pulse, 0.20 * pulse, 0.0)
		3: # Gasp: recoil, raised shoulders and hands drawn toward the face.
			_turn_first(["spine", "torso"], Vector3(-10.0 * pulse, mimic_yaw, -2.0 * side * pulse))
			_turn_first(["neck"], Vector3(-7.0 * pulse, mimic_yaw, 0.0))
			_turn_first(["head"], Vector3(-11.0 * pulse, mimic_yaw, 0.0))
			_arm("l", 47.0 * pulse, -58.0 * pulse, -12.0 * pulse)
			_arm("r", 47.0 * pulse, -58.0 * pulse, 12.0 * pulse)
			_expression(t, 0.0, 0.0, 0.86 * pulse)
		4: # Grin: open chest, arms open and a bright face.
			_turn_first(["spine", "torso"], Vector3(-5.0 * pulse, 0.0, 0.0))
			_turn_first(["neck"], Vector3(-1.0 * pulse, mimic_yaw, 0.0))
			_turn_first(["head"], Vector3(-4.0 * pulse, mimic_yaw, 0.0))
			_arm("l", 29.0 * pulse, -12.0 * pulse, -7.0 * pulse)
			_arm("r", 29.0 * pulse, -12.0 * pulse, 7.0 * pulse)
			_expression(t, 0.0, 0.92 * pulse, 0.0)
		5: # Cut: a compact handoff across the stage, feet remain planted.
			_turn_first(["spine", "torso"], Vector3(2.0 * pulse, mimic_yaw, -8.0 * side * pulse))
			_turn_first(["neck"], Vector3(0.0, -16.0 * side * pulse + mimic_yaw, 0.0))
			_turn_first(["head"], Vector3(0.0, -22.0 * side * pulse + mimic_yaw, 0.0))
			_arm("l", 40.0 * pulse, -20.0 * pulse, -8.0 * pulse)
			_arm("r", -20.0 * pulse, 25.0 * pulse, 8.0 * pulse)
			_expression(t, 0.16 * pulse, 0.0, 0.0)


func _turn_first(names: Array, angles: Vector3) -> void:
	for key in names:
		if aim.bones.has(str(key).to_lower()):
			aim.turn(str(key).to_lower(), angles)
			return


func _arm(side: String, shoulder: float, elbow: float, hand: float) -> void:
	var upper := "shoulder." + side if artist == "fox" else "arm.upper." + side if artist == "cat" else "armup." + side
	var fore := "forearm." + side if artist == "fox" else "arm.fore." + side if artist == "cat" else "armlow." + side
	var wrist := "hand." + side
	var sign := -1.0 if side == "l" else 1.0
	if aim.bones.has(upper): aim.turn(upper, Vector3(0.0, 0.0, sign * shoulder))
	if aim.bones.has(fore): aim.turn(fore, Vector3(elbow, 0.0, sign * elbow * 0.16))
	if aim.bones.has(wrist): aim.turn(wrist, Vector3(hand, 0.0, sign * hand * 0.4))


func _expression(t: float, focus: float, joy: float, concern: float) -> void:
	aim.expression_rig(TAU * fposmod(t, 8.0) / 8.0, focus, joy, concern)
	aim.expression = "concern" if concern > joy and concern > focus else "delight" if joy > focus else "focus"
	aim.weight = maxf(focus, maxf(joy, concern))

