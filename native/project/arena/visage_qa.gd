extends SceneTree
const Runner = preload("res://arena/runner.gd")
const Visage = preload("res://arena/visage.gd")
var out_dir := "native/visage-proof"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for who in ["cat", "owl", "lion", "fox", "bear", "otter", "panda", "wolf", "tiger", "bat", "frog", "eagle"]:
		for angle in [0.0, 45.0]:
			await capture(who, angle)
	quit()

func capture(who: String, angle: float) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("171a24")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.65, 0.73)
	e.ambient_light_energy = 0.52
	env.environment = e
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-22, -26, 0)
	key.light_energy = 1.25
	world.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.4, 1.2, -0.5)
	fill.light_energy = 5.0
	fill.omni_range = 5.0
	world.add_child(fill)
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = 44.0
	var theta := deg_to_rad(angle)
	world.add_child(camera)
	camera.position = Vector3(sin(theta) * 1.85, 0.81, -cos(theta) * 1.85)
	camera.look_at(Vector3(0.0, 0.76, 0.0), Vector3.UP)
	var p = Runner.new()
	world.add_child(p)
	if not p.prepare(who, false):
		print("PREPARE FAIL ", who)
		world.queue_free()
		await process_frame
		return
	p.perform(Vector3.ZERO, Vector3.FORWARD, 1.0, "idle", 1.3, 1.0)
	var face = Visage.new()
	face.name = "Visage"
	p.add_child(face)
	var ok: bool = face.bind(p)
	face.animate(1.3, "idle")
	print("VISAGE ", who, " angle=", angle, " bind=", ok, " details=", face.get_child_count())
	await process_frame
	await process_frame
	RenderingServer.force_draw(false, 0.0)
	var image := get_root().get_texture().get_image()
	var filename := "%s/%s-%02d.png" % [out_dir, who, int(angle)]
	image.save_png(filename)
	world.queue_free()
	await process_frame
