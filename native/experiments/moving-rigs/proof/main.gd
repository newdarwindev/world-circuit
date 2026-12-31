extends Node3D

const ASSET_DIR := "assets/"
const ACTORS := ["cat", "lion", "bear", "panda", "leopard", "tiger"]
const POSES := ["idle", "walk", "launch", "block"]
var actor_index := 0
var pose_index := 0
var current: Node3D
var cam: Camera3D
var light: DirectionalLight3D
var env: WorldEnvironment
var errors: Array[String] = []
var capturing := false

func _ready() -> void:
	get_viewport().size = Vector2i(1000, 900)
	var world := World3D.new()
	env = WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.045, 0.08)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.54, 0.57, 0.68)
	e.ambient_light_energy = 0.85
	env.environment = e
	add_child(env)
	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32, -24, 0)
	light.light_energy = 2.0
	add_child(light)
	cam = Camera3D.new()
	cam.position = Vector3(0, 1.0, 4.0)
	cam.current = true
	cam.fov = 37
	add_child(cam)
	cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
	_next()

func _process(_delta: float) -> void:
	if current == null or capturing: return
	capturing = true
	await get_tree().process_frame
	var skeletons := current.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_apply_pose(skeletons[0] as Skeleton3D, POSES[pose_index])
		(skeletons[0] as Skeleton3D).force_update_all_bone_transforms()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var out_dir := ProjectSettings.globalize_path("res://proof")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var pose: String = POSES[pose_index]
	var actor: String = ACTORS[actor_index]
	var err := image.save_png(out_dir + "/" + actor + "_" + pose + ".png")
	if err != OK: errors.append(actor + "/" + pose + " save error " + str(err))
	pose_index += 1
	if pose_index >= POSES.size():
		pose_index = 0
		actor_index += 1
	if actor_index >= ACTORS.size():
		print("PROOF_DONE errors=", errors)
		get_tree().quit(1 if not errors.is_empty() else 0)
	else:
		_next()
	capturing = false

func _next() -> void:
	if current: current.queue_free()
	var actor: String = ACTORS[actor_index]
	var path := ProjectSettings.globalize_path("res://" + ASSET_DIR + actor + "_mobile.glb")
	if not FileAccess.file_exists(path):
		path = ProjectSettings.globalize_path("res://assets/" + actor + "_mobile.glb")
	var packed: PackedScene = load("res://assets/" + actor + "_mobile.glb")
	if packed == null:
		errors.append(actor + " failed to load " + path)
		return
	current = packed.instantiate() as Node3D
	add_child(current)
	for p in current.find_children("*", "AnimationPlayer", true, false):
		(p as AnimationPlayer).stop()
	var skeletons := current.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		errors.append(actor + " no Skeleton3D")
		return
	var rig := skeletons[0] as Skeleton3D
	for side in ["L", "R"]:
		for name in ["thigh." + side, "shin." + side, "foot." + side]:
			if rig.find_bone(name) < 0: errors.append(actor + " missing " + name)
			else: print("BONE ",actor," ",name," rest=",rig.get_bone_rest(rig.find_bone(name)).origin," global=",rig.get_bone_global_pose(rig.find_bone(name)).origin)
	_apply_pose(rig, POSES[pose_index])
	print("PROOF_ACTOR ", actor, " pose=", POSES[pose_index], " bones=", rig.get_bone_count())

func _apply_pose(rig: Skeleton3D, pose: String) -> void:
	var sign := 1.0
	var thigh := 0.0
	var shin := 0.0
	var foot := 0.0
	match pose:
		"walk": thigh = 28.0; shin = -24.0; foot = -8.0
		"launch": thigh = -43.0; shin = 32.0; foot = 14.0
		"block": thigh = 42.0; shin = -51.0; foot = 6.0
	for side in ["L", "R"]:
		sign = 1.0 if side == "L" else -1.0
		var i := rig.find_bone("thigh." + side)
		if i >= 0: rig.set_bone_pose_rotation(i, Quaternion(Vector3.RIGHT, deg_to_rad(thigh * sign)))
		i = rig.find_bone("shin." + side)
		if i >= 0: rig.set_bone_pose_rotation(i, Quaternion(Vector3.RIGHT, deg_to_rad(shin * sign)))
		i = rig.find_bone("foot." + side)
		if i >= 0: rig.set_bone_pose_rotation(i, Quaternion(Vector3.RIGHT, deg_to_rad(foot * sign)))
	if pose == "launch" and rig.find_bone("thigh.L") >= 0:
		print("POSECHECK thighL=",rig.get_bone_pose_rotation(rig.find_bone("thigh.L"))," local=",rig.get_bone_pose(rig.find_bone("thigh.L")))
