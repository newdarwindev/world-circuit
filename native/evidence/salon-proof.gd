extends SceneTree

func _initialize() -> void:
	_render.call_deferred()

func _render() -> void:
	var lite:bool = OS.get_cmdline_user_args().has("--low")
	var Kit = preload("res://arena/kit.gd")
	var Salon = preload("res://floor/salon.gd")
	var host = Kit.new()
	root.add_child(host)
	host.start(lite)
	host.lens.position = Vector3(0,1.92,5.92)
	host.lens.look_at(Vector3(0,1.54,.35),Vector3.UP)
	host.lens.fov = 36.0
	var room = Salon.new()
	host.add_child(room)
	room.setup(host,lite)
	room.advance(0.7,0,false)
	print("salon draw nodes=",_meshes(room))
	await create_timer(1.2).timeout
	var image = root.get_texture().get_image()
	image.save_png("native/evidence/salon-proof.png")
	quit(0)

func _meshes(node:Node) -> int:
	var count := 1 if node is GeometryInstance3D else 0
	for child in node.get_children(): count += _meshes(child)
	return count
