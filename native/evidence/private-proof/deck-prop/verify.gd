extends SceneTree

const Kit = preload("res://arena/kit.gd")
const DeckProp = preload("res://floor/deck_prop.gd")
const OUT := "native/evidence/private-proof/deck-prop"

func _initialize() -> void:
	call_deferred("_run")

func _make_texture() -> ImageTexture:
	var image := Image.create(384, 216, false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var wave := 0.5 + 0.5 * sin(float(x) * 0.025 + float(y) * 0.012)
			var band := float(y) / float(image.get_height())
			image.set_pixel(x, y, Color(0.055 + 0.16 * wave, 0.12 + 0.38 * (1.0 - band), 0.18 + 0.40 * band, 1.0))
	for y in range(22, 190, 28):
		for x in range(24, 360, 24):
			for yy in range(y, min(y + 4, 216)):
				for xx in range(x, min(x + 14, 384)):
					image.set_pixel(xx, yy, Color("d9bd82" if (x / 24) % 3 == 0 else "84d2c8"))
	return ImageTexture.create_from_image(image)

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.name = "Deck prop proof viewport"
	viewport.size = Vector2i(1200, 720)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var kit := Kit.new()
	viewport.add_child(kit)
	kit.start(false)
	kit.box(kit, Vector3(0, -0.62, 0), Vector3(10, 0.22, 10), Color("263440"), 0.32, 0.02)
	kit.lens.position = Vector3(0, 0.20, 3.25)
	kit.lens.fov = 40.0
	kit.lens.look_at(Vector3(0, 0.03, 0), Vector3.UP)
	var prop := DeckProp.new()
	kit.add_child(prop)
	prop.setup(kit, false)
	var tex := _make_texture()
	var results: Array[Dictionary] = []
	for entry in [["handheld", "A"], ["tablet", "menu"], ["phone", "menu"]]:
		prop.present(String(entry[0]), tex, String(entry[1]), 1.0, true)
		await process_frame
		await process_frame
		var projected := kit.lens.unproject_position(prop.screen_point(Vector2(0.37, 0.64)))
		var ray_origin := kit.lens.project_ray_origin(projected)
		var ray_direction := kit.lens.project_ray_normal(projected)
		var returned_uv: Vector2 = prop.hit(ray_origin, ray_direction)
		var control_local := Vector3(0.515, 0.025, 0.060) if entry[0] == "handheld" else Vector3(0.505, -0.180, 0.054) if entry[0] == "tablet" else Vector3(0.171, 0.095, 0.048)
		var control_pixel := kit.lens.unproject_position(prop.to_global(control_local))
		var control_origin := kit.lens.project_ray_origin(control_pixel)
		var control_ray := kit.lens.project_ray_normal(control_pixel)
		var picked := prop.press(control_origin, control_ray)
		var image: Image = viewport.get_texture().get_image()
		var path := OUT.path_join(String(entry[0]) + ".png")
		image.save_png(path)
		results.append({"kind": entry[0], "screen_uv": [returned_uv.x, returned_uv.y], "picked": picked, "path": path})
	var report := FileAccess.open(OUT.path_join("receipt.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"schema":"deck-prop-proof/1", "results":results}, "  ") + "\n")
	quit()
