extends SceneTree

const OverlayPanel := preload("res://app/panel.gd")
const SOURCES := ["mock-card", "studio-browser", "camera-two", "recorded-r1"]
const RATIOS := {
	"landscape-16x9": Vector2i(160, 90),
	"landscape-4x3": Vector2i(120, 90),
	"portrait-9x16": Vector2i(90, 160),
}
const OPACITIES := [0.0, 0.5, 1.0]
const STATES := ["current", "recorded", "stale", "disconnected"]
const TOLERANCE := 1.0 / 255.0
var failures: Array[String] = []
var report := {"schema": "wc-overlay-qa/2", "fixture": "synthetic-linear-alpha-r2", "cases": [], "matrix_rows": [], "crop_samples": [], "gpu_patches": [], "revocation": {}, "failures": [], "success": false}
var destination := ""
var canvas: Control
var background: ColorRect
var preview_panel: TextureRect
var output_panel: TextureRect
var source_texture: ImageTexture

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--qa"):
		failures.append("Missing required --qa flag")
	destination = option(args, "--out")
	if destination.is_empty() or not destination.is_absolute_path():
		print("OVERLAY_QA_ERROR --out must be an absolute directory")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	root.size = Vector2i(512, 320)
	root.title = "Overlay QA · synthetic sources"
	canvas = Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(canvas)
	background = ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.18, 0.36, 0.64, 1.0)
	canvas.add_child(background)
	var image := Image.create(160, 90, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.82, 0.43, 0.17, 1.0))
	source_texture = ImageTexture.create_from_image(image)
	preview_panel = OverlayPanel.new()
	output_panel = OverlayPanel.new()
	canvas.add_child(preview_panel)
	canvas.add_child(output_panel)
	preview_panel.set_grants(true, false)
	output_panel.set_grants(false, true)
	await process_frame
	logic_matrix()
	await crop_matrix()
	independent_grants()
	lifecycle_cases()
	await gpu_readback()
	await revocation_readback()
	report["godot"] = Engine.get_version_info().string
	report["renderer"] = RenderingServer.get_current_rendering_method()
	report["adapter"] = RenderingServer.get_video_adapter_name()
	report["window"] = [root.size.x, root.size.y]
	report["failures"] = failures.duplicate()
	report["success"] = failures.is_empty()
	var path := destination.path_join("overlay-qa.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_failure("Cannot write report: " + path)
	else:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	print("OVERLAY_QA_RAW ", JSON.stringify(report["gpu_patches"]))
	print("OVERLAY_QA_RESULT cases=", report["cases"].size(), " gpu_patches=", report["gpu_patches"].size(), " failures=", failures.size(), " renderer=", report["renderer"], " adapter=", report["adapter"])
	if not failures.is_empty():
		for error in failures:
			print("OVERLAY_QA_FAIL ", error)
	quit(0 if failures.is_empty() else 1)

func option(args: Array, key: String) -> String:
	var i := args.find(key)
	return str(args[i + 1]) if i >= 0 and i + 1 < args.size() else ""

func push_failure(message: String) -> void:
	failures.append(message)

func check(condition: bool, message: String) -> void:
	if not condition:
		push_failure(message)

func near(a: float, b: float, tolerance: float, message: String) -> void:
	if absf(a - b) > tolerance:
		push_failure("%s actual=%.7f expected=%.7f tol=%.7f" % [message, a, b, tolerance])

func logic_matrix() -> void:
	var failures_before := failures.size()
	var count := 0
	for source_id in SOURCES:
		for ratio_name in RATIOS:
			var dims: Vector2i = RATIOS[ratio_name]
			var texture := texture_for(dims, Color(0.82, 0.43, 0.17, 1.0))
			for opacity in OPACITIES:
				for state_name in STATES:
					var row_start := failures.size()
					var panel: TextureRect = preview_panel
					panel.set_grants(true, false)
					var frozen: bool = state_name == "recorded"
					var age: float = 5.0001 if state_name == "stale" else 99.0 if frozen else 0.0
					var connected: bool = state_name != "disconnected"
					var fit := "cover" if (ratio_name == "landscape-4x3" or ratio_name == "portrait-9x16") else "contain"
					panel.show_source(source_id, texture, Rect2(Vector2.ZERO, Vector2(512, 320)), Rect2(0.1, 0.1, 0.8, 0.8), opacity, "preview", fit, frozen, age, connected)
					var expected_state: String = state_name
					if opacity <= 0.0 and state_name in ["current", "recorded"]: expected_state = "off"
					var expected_on: bool = opacity > 0.0 and state_name in ["current", "recorded"]
					check(panel.visible == expected_on, "%s %s %s opacity %.2f visibility" % [source_id, ratio_name, state_name, opacity])
					check(panel.state == expected_state, "%s %s expected state=%s actual=%s" % [source_id, ratio_name, expected_state, panel.state])
					if expected_on:
						check(panel.texture == texture, "%s %s %s texture bound" % [source_id, ratio_name, state_name])
						near(panel.alpha, opacity, 0.000001, "%s %s %s opacity" % [source_id, ratio_name, state_name])
					else:
						check(panel.texture == null, "%s %s %s hidden state clears texture" % [source_id, ratio_name, state_name])
					var geometry: Dictionary = panel.mapped(Rect2(Vector2.ZERO, Vector2(512,320)), Rect2(0.1,0.1,0.8,0.8), Vector2(dims), fit)
					var box: Rect2 = geometry.content
					var actual_crop: Rect2 = panel.crop
					check(Rect2(Vector2.ZERO, Vector2(512,320)).encloses(box), "%s %s %s crop bounds" % [source_id, ratio_name, state_name])
					check(Rect2(Vector2.ZERO, Vector2.ONE).encloses(geometry.crop), "%s %s %s source crop bounds" % [source_id, ratio_name, state_name])
					if expected_on:
						near(actual_crop.position.x, geometry.crop.position.x, 0.000001, "%s %s %s crop x" % [source_id, ratio_name, state_name])
						near(actual_crop.position.y, geometry.crop.position.y, 0.000001, "%s %s %s crop y" % [source_id, ratio_name, state_name])
						near(actual_crop.size.x, geometry.crop.size.x, 0.000001, "%s %s %s crop width" % [source_id, ratio_name, state_name])
						near(actual_crop.size.y, geometry.crop.size.y, 0.000001, "%s %s %s crop height" % [source_id, ratio_name, state_name])
					var actual_content: Rect2 = panel.region
					report["matrix_rows"].append({"source_id":source_id, "aspect":ratio_name, "dimensions":[dims.x,dims.y], "opacity":opacity, "state":state_name, "scope":"preview", "expected_state":expected_state, "actual_state":panel.state, "visible":panel.visible, "texture_bound":panel.texture != null, "alpha":panel.alpha, "content_rect":[actual_content.position.x,actual_content.position.y,actual_content.size.x,actual_content.size.y], "crop_rect":[actual_crop.position.x,actual_crop.position.y,actual_crop.size.x,actual_crop.size.y], "pass":failures.size()==row_start})
					count += 1
			preview_panel.stop("off")
			output_panel.stop("off")
	check(count == SOURCES.size() * RATIOS.size() * OPACITIES.size() * STATES.size(), "full source/aspect/opacity/state matrix executed")
	report["cases"].append({"name": "source_aspect_opacity_state_matrix", "source_ids": SOURCES, "aspect_ratios": RATIOS.keys(), "opacities": OPACITIES, "states": STATES, "scope": "preview", "checks": count, "expected_checks": 144, "result": "pass" if failures.size() == failures_before else "fail"})

func crop_matrix() -> void:
	var failures_before := failures.size()
	var count := 0
	var program := Rect2(Vector2(13, 9), Vector2(486, 302))
	var normalized := Rect2(0.1, 0.1, 0.8, 0.8)
	for ratio_name in RATIOS:
		var dims: Vector2i = RATIOS[ratio_name]
		var texture := texture_for(dims, Color(0.82, 0.43, 0.17, 1.0))
		for fit in ["contain", "cover"]:
			var params: Dictionary = preview_panel.mapped(program, normalized, Vector2(dims), fit)
			var box := Rect2(program.position + program.size * normalized.position, program.size * normalized.size)
			var content: Rect2 = params.content
			var edge_epsilon := 0.0001
			check(content.position.x >= box.position.x - edge_epsilon and content.position.y >= box.position.y - edge_epsilon and content.end.x <= box.end.x + edge_epsilon and content.end.y <= box.end.y + edge_epsilon, "%s %s content inside normalized bounds" % [ratio_name, fit])
			check(Rect2(Vector2.ZERO, Vector2.ONE).encloses(params.crop), "%s %s crop inside source" % [ratio_name, fit])
			if fit == "contain":
				near(params.crop.position.x, 0.0, 0.000001, ratio_name + " contain crop x")
				near(params.crop.position.y, 0.0, 0.000001, ratio_name + " contain crop y")
				near(params.crop.size.x, 1.0, 0.000001, ratio_name + " contain crop width")
				near(params.crop.size.y, 1.0, 0.000001, ratio_name + " contain crop height")
			preview_panel.set_grants(true, false)
			preview_panel.show_source("mock-card", texture, program, normalized, 0.75, "preview", fit)
			var offsets := [Vector2.ZERO, Vector2(preview_panel.size.x - 1.0, 0.0), Vector2(0.0, preview_panel.size.y - 1.0), preview_panel.size - Vector2.ONE]
			for sample_index in offsets.size():
				var offset: Vector2 = offsets[sample_index]
				var uv: Vector2 = preview_panel.sample_uv(preview_panel.position + offset)
				var expected_uv: Vector2 = params.crop.position + (offset / preview_panel.size) * params.crop.size
				var source_error := Vector2(absf(uv.x - expected_uv.x) * dims.x, absf(uv.y - expected_uv.y) * dims.y)
				check(source_error.x <= 1.0 and source_error.y <= 1.0, "%s %s crop sample %d error %.6f, %.6f source pixels" % [ratio_name, fit, sample_index, source_error.x, source_error.y])
				report["crop_samples"].append({"aspect":ratio_name,"fit":fit,"corner_index":sample_index,"sample_uv":[uv.x,uv.y],"expected_uv":[expected_uv.x,expected_uv.y],"error_source_pixels":[source_error.x,source_error.y],"tolerance_px":1.0,"pass":source_error.x<=1.0 and source_error.y<=1.0})
			count += 1
	preview_panel.stop("off")
	check(count == RATIOS.size() * 2, "crop tested for all aspect ratios and fit modes")
	report["cases"].append({"name": "crop_precision", "aspect_ratios": RATIOS.keys(), "fit_modes": ["contain", "cover"], "checks": count * 4, "samples_per_case": 4, "max_sample_error_source_pixels": 1.0, "result": "pass" if failures.size() == failures_before else "fail"})

func independent_grants() -> void:
	var failures_before := failures.size()
	preview_panel.set_grants(true, false)
	output_panel.set_grants(true, false)
	preview_panel.show_source("mock-card", source_texture, Rect2(Vector2.ZERO, Vector2(160, 100)), Rect2(0, 0, 1, 1), 0.75, "preview")
	output_panel.show_source("mock-card", source_texture, Rect2(Vector2.ZERO, Vector2(160, 100)), Rect2(0, 0, 1, 1), 0.75, "output")
	check(preview_panel.visible, "preview grant shows preview")
	check(not output_panel.visible and output_panel.texture == null, "output remains hidden without output grant")
	output_panel.set_grants(true, true)
	output_panel.show_source("camera-two", source_texture, Rect2(Vector2.ZERO, Vector2(160, 100)), Rect2(0, 0, 1, 1), 0.5, "output")
	check(output_panel.visible, "separate output grant shows output")
	preview_panel.set_grants(false, true)
	check(not preview_panel.visible and preview_panel.texture == null, "preview revoked after showing clears texture")
	check(output_panel.visible and output_panel.texture != null, "preview revocation leaves output independent")
	output_panel.set_grants(true, false)
	check(not output_panel.visible and output_panel.texture == null, "output revoked after showing clears texture")
	report["cases"].append({"name": "independent_preview_output_and_revoke", "preview_revoke_clears": not preview_panel.visible and preview_panel.texture == null, "output_revoke_clears": not output_panel.visible and output_panel.texture == null, "result": "pass" if failures.size() == failures_before else "fail"})

func lifecycle_cases() -> void:
	var failures_before := failures.size()
	var program := Rect2(Vector2.ZERO, Vector2(160, 100))
	var normalized := Rect2(0, 0, 1, 1)
	preview_panel.set_grants(true, true)
	preview_panel.show_source("studio-browser", source_texture, program, normalized, 0.5, "preview", "contain", false, 5.0, true)
	check(preview_panel.visible and preview_panel.state == "current", "age 5.0 remains current")
	preview_panel.show_source("studio-browser", source_texture, program, normalized, 0.5, "preview", "contain", false, 5.0001, true)
	check(not preview_panel.visible and preview_panel.state == "stale" and preview_panel.texture == null, "age above 5 becomes stale and clears texture")
	preview_panel.show_source("recorded-r1", source_texture, program, normalized, 0.5, "preview", "contain", true, 99.0, true)
	check(preview_panel.visible and preview_panel.state == "recorded", "frozen recording remains distinct and does not expire")
	preview_panel.show_source("camera-two", source_texture, program, normalized, 0.5, "preview", "contain", false, 0.0, false)
	check(not preview_panel.visible and preview_panel.state == "disconnected" and preview_panel.texture == null, "explicit disconnect hides and clears source")
	preview_panel.show_source("not-allowlisted", source_texture, program, normalized, 0.5, "preview")
	check(not preview_panel.visible and preview_panel.texture == null, "unknown source cannot bind texture")
	preview_panel.stop("off")
	report["cases"].append({"name": "age_expiry_recorded_disconnect_and_unknown", "threshold_seconds": 5.0, "result": "pass" if failures.size() == failures_before else "fail"})

func gpu_readback() -> void:
	preview_panel.stop("off")
	output_panel.stop("off")
	background.color = Color(0.18, 0.36, 0.64, 1.0)
	var straight_source := Color(0.82, 0.43, 0.17, 1.0)
	var premul_source := Color(straight_source.r * 0.5, straight_source.g * 0.5, straight_source.b * 0.5, 0.5)
	var premul_texture := texture_for(Vector2i(160, 90), premul_source)
	var transparent_texture := texture_for(Vector2i(160, 90), Color(0.0, 0.0, 0.0, 0.0))
	var patches := [
		{"name": "opacity_0", "value": 0.0, "texture": source_texture, "straight": straight_source, "source_alpha": 1.0, "premul": false},
		{"name": "opacity_50", "value": 0.5, "texture": source_texture, "straight": straight_source, "source_alpha": 1.0, "premul": false},
		{"name": "opacity_75", "value": 0.75, "texture": source_texture, "straight": straight_source, "source_alpha": 1.0, "premul": false},
		{"name": "opacity_100", "value": 1.0, "texture": source_texture, "straight": straight_source, "source_alpha": 1.0, "premul": false},
		{"name": "premultiplied_alpha_50", "value": 1.0, "texture": premul_texture, "straight": straight_source, "source_alpha": 0.5, "premul": true},
		{"name": "transparent_source_alpha_0", "value": 1.0, "texture": transparent_texture, "straight": straight_source, "source_alpha": 0.0, "premul": false},
	]
	for i in patches.size():
		var x := float(i % 3) / 3.0
		var y := float(i / 3) / 2.0
		var normalized := Rect2(x, y, 1.0 / 3.0, 0.5)
		var p := OverlayPanel.new()
		canvas.add_child(p)
		p.set_grants(true, false)
		p.show_source("mock-card", patches[i]["texture"], Rect2(Vector2.ZERO, Vector2(512, 320)), normalized, patches[i]["value"], "preview", "contain", false, 0.0, true, patches[i]["premul"])
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	var sx := float(pixels.get_width()) / float(root.size.x)
	var sy := float(pixels.get_height()) / float(root.size.y)
	var bg := Color(0.18, 0.36, 0.64, 1.0)
	for i in patches.size():
		var point := Vector2i(int(((float(i % 3) + 0.5) * 512.0 / 3.0) * sx), int(((float(i / 3) + 0.5) * 160.0) * sy))
		var actual := pixels.get_pixelv(point)
		var a: float = patches[i]["value"] * patches[i]["source_alpha"]
		var src: Color = patches[i]["straight"]
		var expected := Color(
			linear_to_srgb(srgb_to_linear(src.r) * a + srgb_to_linear(bg.r) * (1.0 - a)),
			linear_to_srgb(srgb_to_linear(src.g) * a + srgb_to_linear(bg.g) * (1.0 - a)),
			linear_to_srgb(srgb_to_linear(src.b) * a + srgb_to_linear(bg.b) * (1.0 - a)), 1.0)
		var delta := Vector3(absf(actual.r - expected.r), absf(actual.g - expected.g), absf(actual.b - expected.b))
		var ok := delta.x <= TOLERANCE and delta.y <= TOLERANCE and delta.z <= TOLERANCE and absf(actual.a - 1.0) <= TOLERANCE
		var row := {"name": patches[i]["name"], "opacity": patches[i]["value"], "source_alpha": patches[i]["source_alpha"], "premultiplied": patches[i]["premul"], "effective_alpha": a, "pixel": [point.x, point.y], "expected_display_srgb": [expected.r, expected.g, expected.b, expected.a], "raw_readback": [actual.r, actual.g, actual.b, actual.a], "absolute_error": [delta.x, delta.y, delta.z], "tolerance": TOLERANCE, "pass": ok}
		report["gpu_patches"].append(row)
		print("OVERLAY_QA_PATCH ", JSON.stringify(row))
		check(ok, "GPU readback %s exceeds 1/255 tolerance" % patches[i]["name"])
	pixels.save_png(destination.path_join("gpu-patches.png"))

func revocation_readback() -> void:
	for child in canvas.get_children():
		if child is OverlayPanel and child != preview_panel and child != output_panel:
			child.queue_free()
	preview_panel.stop("off")
	output_panel.stop("off")
	var source := texture_for(Vector2i(160,90), Color(0.96,0.08,0.72,1.0))
	var checks: Array = []
	for purpose in ["preview", "output"]:
		var panel: TextureRect = preview_panel if purpose == "preview" else output_panel
		var source_id := "studio-browser" if purpose == "preview" else "camera-two"
		panel.stop("off")
		panel.z_index = 100
		background.color = Color(0.18, 0.36, 0.64, 1.0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var baseline := root.get_texture().get_image()
		panel.set_grants(purpose == "preview", purpose == "output")
		panel.show_source(source_id, source, Rect2(Vector2.ZERO, Vector2(root.size)), Rect2(0,0,1,1), 1.0, purpose, "cover")
		await RenderingServer.frame_post_draw
		var shown := root.get_texture().get_image()
		var center := Vector2i(root.size.x/2, root.size.y/2)
		var before: Color = shown.get_pixelv(center)
		var base_center: Color = baseline.get_pixelv(center)
		var visible_delta := maxf(maxf(absf(before.r-base_center.r),absf(before.g-base_center.g)),absf(before.b-base_center.b))
		# Revoke after a rendered source frame; the subsequent viewport readback
		# must match the same synthetic background at every pixel.
		panel.set_grants(false, false)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var revoked := root.get_texture().get_image()
		var changed := 0
		for y in revoked.get_height():
			for x in revoked.get_width():
				var a := revoked.get_pixel(x,y)
				var b := baseline.get_pixel(x,y)
				var delta := maxf(maxf(absf(a.r-b.r),absf(a.g-b.g)),maxf(absf(a.b-b.b),absf(a.a-b.a)))
				if delta > TOLERANCE: changed += 1
		var after: Color = revoked.get_pixelv(center)
		var detached: bool = panel.texture == null
		var hidden: bool = not panel.visible
		var pass_revocation := visible_delta > 0.25 and changed == 0 and hidden and detached
		check(visible_delta > 0.25, "%s revocation source was visibly rendered before revoke" % purpose)
		check(changed == 0, "%s revoked pixels remain after next frame; changed=%d" % [purpose, changed])
		check(hidden and detached, "%s revoked panel did not detach" % purpose)
		checks.append({"scope":purpose, "source_id":source_id, "sequence":["grant", "source-frame-readback", "revoke", "next-frame-readback"], "pixel_tolerance":TOLERANCE, "center_before_srgb":[before.r,before.g,before.b,before.a], "center_background_srgb":[base_center.r,base_center.g,base_center.b,base_center.a], "center_after_srgb":[after.r,after.g,after.b,after.a], "source_visible_delta":visible_delta, "changed_pixels_after_revoke":changed, "total_pixels":revoked.get_width()*revoked.get_height(), "texture_detached":detached, "hidden_after_revoke":hidden, "pass":pass_revocation})
		baseline.save_png(destination.path_join("revocation-%s-background.png" % purpose))
		shown.save_png(destination.path_join("revocation-%s-before.png" % purpose))
		revoked.save_png(destination.path_join("revocation-%s-after.png" % purpose))
	report["revocation"] = {"checks":checks, "expected_scopes":["preview", "output"], "changed_pixels_max":0, "pass":checks.size()==2 and checks[0].pass and checks[1].pass}

func srgb_to_linear(value: float) -> float:
	return value / 12.92 if value <= 0.04045 else pow((value + 0.055) / 1.055, 2.4)

func linear_to_srgb(value: float) -> float:
	return 12.92 * value if value <= 0.0031308 else 1.055 * pow(maxf(0.0, value), 1.0 / 2.4) - 0.055

func texture_for(dims: Vector2i, color: Color) -> ImageTexture:
	var image := Image.create(dims.x, dims.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
