extends SceneTree

const DeskScript = preload("res://studio/desk.gd")
const ANIMALS := ["owl", "cat", "beetle", "ganesha", "lion", "bear", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard"]
const EXPECTED_MODES := ["portal-arcade", "zoo-shift", "game-mutation", "camera-tag", "world-anarchy", "windowball", "perspective-break", "director-cut"]

var launches: Array[String] = []
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var canvas := Control.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var desk = DeskScript.new()
	canvas.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.launch_requested.connect(_on_launch)
	for actor in ANIMALS:
		var plate: Texture2D = desk._plate_texture(actor)
		_check(plate != null, "runtime plate loads: " + actor)
		if plate != null:
			_check(plate.get_width() <= 320 and plate.get_height() <= 240, "plate thumbnail bounded: " + actor)
	_check(desk.snapshot().get("plate_cache_count") == 15, "plate thumbnail cache stays bounded")
	desk._release_plate_cache()
	_check(desk.snapshot().get("plate_cache_count") == 0, "plate cache releases thumbnails")
	for actor in ANIMALS:
		_check(desk._plate_texture(actor) != null, "plate reloads after release: " + actor)

	desk.configure("owl", "Owl’s Study", Vector2(1024, 576))
	desk.seek(4.25)
	await _capture("owl-roster-after.png")
	desk.configure("bear", "Bear’s Call Corner", Vector2(1024, 576))
	await _capture("bear-call-after.png")
	desk.configure("cat", "City Review", Vector2(1024, 576))
	desk.act(Vector2(0.49, 0.10))
	desk.act(Vector2(0.42, 0.78))
	_check(desk.snapshot().get("local_selection") == 1, "landscape review row selection")
	desk.seek(5.5)
	await _capture("cat-review-after.png")
	desk.configure("beetle", "Garden Gallery", Vector2(1024, 576))
	desk.seek(7.0)
	await _capture("beetle-gallery-after.png")
	for animal in ["lion", "cat", "wolf", "frog", "eagle"]:
		desk.configure(animal, animal.capitalize() + " Study", Vector2(1024, 576))
		await _capture(animal + "-dashboard-landscape.png")
		match animal:
			"lion": desk.act(Vector2(0.30, 0.75))
			"cat": desk.act(Vector2(0.20, 0.78))
			"wolf": desk.act(Vector2(0.70, 0.85))
			"frog": desk.act(Vector2(0.70, 0.81))
			"eagle": desk.act(Vector2(0.80, 0.81))
		var expected := {"lion":1, "cat":0, "wolf":2, "frog":3, "eagle":8}
		_check(desk.snapshot().get("local_selection") == expected[animal], "custom landscape pointer: " + animal)

	for animal in ANIMALS:
		desk.configure(animal, animal.capitalize() + " Room", Vector2(1024, 576))
		desk.seek(4.25)
		var state: Dictionary = desk.snapshot()
		_check(state.get("animal") == animal, "animal configuration: " + animal)
		_check(state.get("orientation") == "landscape", "landscape orientation: " + animal)
		_check(state.get("offline") == true and state.get("external_sources") == false, "offline metadata: " + animal)
		_check(not String(desk.description()).is_empty(), "accessible description: " + animal)
		if animal in ["frog", "panda", "otter", "fox"]:
			await _capture(animal + "-mobile-landscape-after.png")
			desk.act(Vector2(0.20, 0.48) if animal == "frog" else Vector2(0.20, 0.63))
			_check(desk.snapshot().get("local_selection") == 0, "mobile local selection: " + animal)

	desk.configure("bat", "Moonlit Wall", Vector2(1024, 576))
	await _capture("bat-preview-after.png")
	desk.act(Vector2(0.823, 0.729))
	var bat_state: Dictionary = desk.snapshot()
	_check(bat_state.get("preview_cells", []).size() == 9, "bat preview has nine local cells")
	_check(bat_state.get("preview_cells", [])[5].get("active", false), "bat preview cell responds to pointer")
	_check(bat_state.get("preview_cells", [])[5].get("status", "") == "live-simulated", "bat selected cell is simulated live")
	await _capture("bat-preview-selected-after.png")

	desk.configure("owl", "Owl’s Study", Vector2(1024, 576))
	desk.act(Vector2(0.66, 0.10))
	_check(desk.snapshot().get("tab") == "arcade", "landscape arcade tab input")
	await _capture("arcade-landscape-after.png")
	for i in EXPECTED_MODES.size():
		var col := i % 4
		var row: int = i / 4
		var px := (93.0 + col * 226.0 + 100.0) / 1024.0
		var py := (174.0 + row * 138.0 + 60.0) / 576.0
		desk.act(Vector2(px, py))
		desk.act(Vector2(0.9, 0.89))
	_check(launches == EXPECTED_MODES, "all eight exact launch mode IDs")

	root.size = Vector2i(540, 940)
	desk.configure("beetle", "Garden Portrait", Vector2(540, 940))
	await _capture("beetle-portrait-after.png")
	_check(desk.snapshot().get("orientation") == "portrait", "portrait orientation")
	desk.act(Vector2(0.8, 0.11))
	_check(desk.snapshot().get("tab") == "arcade", "portrait arcade tab input")
	await _capture("arcade-portrait-after.png")
	desk.act(Vector2(0.26, 0.725))
	_check(desk.snapshot().get("selected_mode") == "perspective-break", "portrait arcade card pointer selection")
	desk.act(Vector2(0.82, 0.89))
	_check(launches.back() == "perspective-break", "portrait arcade pointer launch")
	desk.configure("beetle", "Garden Portrait", Vector2(540, 940))
	desk.act(Vector2(0.8, 0.11))
	desk.key_action(KEY_RIGHT)
	_check(desk.snapshot().get("selected_mode") == "zoo-shift", "keyboard arcade selection")
	desk.key_action(KEY_ENTER)
	_check(launches.back() == "zoo-shift", "keyboard launch")

	desk.configure("owl", "Owl Portrait", Vector2(540, 940))
	desk.act(Vector2(0.42, 0.11))
	_check(desk.snapshot().get("tab") == "review", "portrait review tab input")
	await _capture("owl-portrait-review-after.png")
	desk.act(Vector2(0.34, 0.755))
	_check(desk.snapshot().get("local_selection") == 2, "portrait review row selection")
	await _capture("owl-portrait-review-selected-after.png")
	for animal in ["frog", "panda", "otter", "fox"]:
		desk.configure(animal, animal.capitalize() + " Pocket", Vector2(540, 940))
		await _capture(animal + "-mobile-portrait-after.png")
		desk.act(Vector2(0.90, 0.26) if animal == "frog" else Vector2(0.90, 0.30))
		_check(desk.snapshot().get("local_selection") == 3, "portrait mobile navigation: " + animal)
		desk.act(Vector2(0.25, 0.35))
		_check(desk.snapshot().get("local_selection") == 0, "portrait mobile local selection: " + animal)
	for animal in ["lion", "cat", "wolf", "eagle"]:
		desk.configure(animal, animal.capitalize() + " Study", Vector2(540, 940))
		await _capture(animal + "-dashboard-portrait.png")
		match animal:
			"lion": desk.act(Vector2(0.30, 0.52))
			"cat": desk.act(Vector2(0.20, 0.63))
			"wolf": desk.act(Vector2(0.70, 0.80))
			"eagle": desk.act(Vector2(0.70, 0.77))
		var expected := {"lion":2, "cat":1, "wolf":1, "eagle":2}
		_check(desk.snapshot().get("local_selection") == expected[animal], "custom portrait pointer: " + animal)
	desk.configure("bat", "Moonlit Portrait", Vector2(540, 940))
	await _capture("bat-preview-portrait-after.png")
	desk.act(Vector2(0.50, 0.593))
	_check(desk.snapshot().get("preview_cells", [])[4].get("active", false), "portrait bat cell pointer")

	if failures.is_empty():
		print("DESK CHECK PASS · 15 profiles/plates · landscape/portrait · 8 exact modes · pointer/keyboard")
		quit(0)
	else:
		for item in failures:
			push_error(item)
		quit(1)

func _on_launch(mode: String) -> void:
	launches.append(mode)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)

func _capture(filename: String) -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	var texture := root.get_texture()
	if texture != null:
		var image := texture.get_image()
		if image != null and not image.is_empty():
			var inputs:=OS.get_cmdline_user_args()
			var k:=inputs.find("--out")
			if k<0 or k+1>=inputs.size() or not inputs[k+1].is_absolute_path():
				_check(false,"An absolute --out directory is required for rendered checks")
				return
			DirAccess.make_dir_recursive_absolute(inputs[k+1])
			var output := inputs[k+1].path_join(filename)
			_check(image.save_png(output) == OK, "capture saved: " + filename)
