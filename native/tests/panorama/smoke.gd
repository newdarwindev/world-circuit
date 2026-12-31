extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass absolute path to grid.gd")
		quit(2)
		return
	var script: Script = load(args[0])
	if script == null:
		printerr("Could not load grid script: ", args[0])
		quit(3)
		return
	var grid: Node3D = script.new()
	root.add_child(grid)
	grid.position = Vector3(0.0, 1.39, 2.716)
	grid.build()
	if grid.get_child_count() != 16:
		printerr("Expected background shell plus 15 fiducials; found ", grid.get_child_count())
		quit(4)
		return
	var expected := {"east_plus_x": Vector3(2.4, 0.0, 0.0), "west_minus_x": Vector3(-2.4, 0.0, 0.0)}
	for marker_id in expected:
		var marker := grid.get_node("fiducial_" + marker_id) as Node3D
		if marker == null or marker.position.distance_to(expected[marker_id]) > 0.001:
			printerr("Axis placement mismatch for ", marker_id, ": ", marker.position if marker else "missing")
			quit(5)
			return
	print("PANORAMA_GRID_PARSE_OK markers=15 nodes=16 eye=", grid.position)
	quit(0)
