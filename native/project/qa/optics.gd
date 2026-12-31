extends SceneTree

const Stage = preload("res://app/stage.gd")
const Catalog = preload("res://app/catalog.gd")
const OUT_ARG := "--out"
const MARGIN := 0.05
const FOCUS_TOLERANCE_M := 0.01
const EPS := 0.00001

var stage := Stage.new()
var out_dir := ""
var rows: Array[Dictionary] = []
var failures: Array[String] = []
var checks := {"director_frames": 0, "room_views": 0, "focus": 0, "focal_length": 0, "near_clip": 0, "panel_margin": 0}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	out_dir = stage.option(OUT_ARG)
	if out_dir.is_empty() or not out_dir.is_absolute_path():
		printerr("optics: pass --out <absolute directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.add_child(stage)
	stage.testing = true
	stage.paused = true
	await process_frame
	var actors: Array = Catalog.ARTISTS.duplicate()
	var director_actor := "owl"
	var director_bad := false
	if not stage.select_artist(director_actor):
		fail("director actor failed to load: " + director_actor)
	else:
		director_bad = await check_director_take()
	for actor_value in actors:
		var actor := str(actor_value)
		if not stage.select_artist(actor):
			fail("actor failed to load: " + actor)
			continue
		for cam in ["A", "B"]:
			await check_room(actor, cam)
	var csv := FileAccess.open(out_dir.path_join("optics.csv"), FileAccess.WRITE)
	csv.store_line("suite,actor,frame,camera,camera_position_error_m,focus_error_m,focus_pixel_error,fov_actual_deg,fov_expected_deg,near_m,min_device_depth_m,margin_left,margin_top,margin_right,margin_bottom,pass,detail")
	for row in rows:
		csv.store_line(csv_escape(row))
	csv.close()
	var report := {"schema":"wc-optics-qa/1", "godot":Engine.get_version_info().string, "renderer":RenderingServer.get_current_rendering_method(), "resolution":[root.size.x,root.size.y], "thresholds":{"focus_error_m_max":FOCUS_TOLERANCE_M,"panel_margin_fraction_min":MARGIN,"near_clip_m":0.036,"focal_tolerance_deg":0.001}, "checks":checks, "failures":failures, "director_take":"owl-review-r01", "director_frames":192, "actors":actors}
	var jf := FileAccess.open(out_dir.path_join("optics.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify(report, "\t"))
	jf.close()
	print("OPTICS_RESULT ", JSON.stringify(report))
	quit(1 if not failures.is_empty() else 0)

func check_director_take() -> bool:
	stage.change_view("director")
	stage.select_source(0)
	stage.paused = true
	var any_bad := false
	for f in 192:
		stage.clock = float(f) / 24.0
		stage.update_take()
		await process_frame
		var cam := str(stage.take.cues[f].camera)
		var target: Vector3 = independent_target_for_frame(f, cam)
		var actual_focus := stage.program.global_position.distance_to(target)
		var expected_focus := expected_focus_for_frame(f, cam)
		var expected_position := independent_camera_position(f, cam, expected_focus)
		var position_error := stage.program.global_position.distance_to(expected_position)
		var focus_error := absf(actual_focus - expected_focus)
		var screen_point := stage.program.unproject_position(target)
		var pixel_error := screen_point.distance_to(Vector2(root.size) * 0.5)
		var fov_expected := expected_fov(float(stage.take.cameras[cam].mm), stage.program.get_viewport().get_visible_rect().size.y, stage.deck.content().size.y)
		var row := base_row("director", "owl", f, cam)
		row.focus_error_m = focus_error
		row.camera_position_error_m = position_error
		row.focus_pixel_error = pixel_error
		row.fov_actual_deg = stage.program.fov
		row.fov_expected_deg = fov_expected
		row.near_m = stage.program.near
		row.min_device_depth_m = minimum_device_depth(stage.program)
		row.pass = true
		row.detail = "director focus target; cue " + str(f)
		checks.director_frames += 1
		checks.focus += 1
		checks.focal_length += 1
		checks.near_clip += 1
		if focus_error > FOCUS_TOLERANCE_M:
			row.pass = false
			fail("director frame %d focus distance error %.6f m (expected %.6f, actual %.6f)" % [f, focus_error, expected_focus, actual_focus])
			any_bad = true
		if position_error > 0.001:
			row.pass = false
			fail("director frame %d camera %s position error %.6f m" % [f, cam, position_error])
			any_bad = true
		if pixel_error > 1.0:
			row.pass = false
			fail("director frame %d target not centered: %.3f px" % [f, pixel_error])
			any_bad = true
		if absf(stage.program.fov - fov_expected) > 0.001:
			row.pass = false
			fail("director frame %d camera %s focal mismatch: %.6f vs %.6f deg" % [f, cam, stage.program.fov, fov_expected])
			any_bad = true
		var depth := float(row.min_device_depth_m)
		if stage.program.near < 0.036 - EPS or depth <= stage.program.near:
			row.pass = false
			fail("director frame %d near clip: near %.4f m, nearest device corner %.6f m" % [f, stage.program.near, depth])
			any_bad = true
		if f in [0, 71, 72, 119, 120, 191]: print("OPTICS_ENDPOINT frame=%d camera=%s focus=%.6f expected=%.6f target_px=%.4f min_device_depth=%.6f" % [f, cam, actual_focus, expected_focus, pixel_error, depth])
		rows.append(row)
	return any_bad

func check_room(actor: String, cam: String) -> void:
	stage.change_view("room")
	stage.camera_id = cam
	stage.select_source(0)
	stage.clock = 80.0 / 24.0
	stage.update_take()
	await process_frame
	var row := base_row("room", actor, 80, cam)
	var expected_position := independent_room_camera_position(cam, actor)
	var position_error := stage.program.global_position.distance_to(expected_position)
	row.camera_position_error_m = position_error
	var fov_expected := expected_fov(42.0 if cam == "A" else 70.0, stage.program.get_viewport().get_visible_rect().size.y, stage.deck.content().size.y)
	row.fov_actual_deg = stage.program.fov
	row.fov_expected_deg = fov_expected
	row.near_m = stage.program.near
	row.min_device_depth_m = minimum_device_depth(stage.program)
	var margins := device_margins(stage.program)
	row.margin_left = margins.x
	row.margin_top = margins.y
	row.margin_right = margins.z
	row.margin_bottom = margins.w
	row.pass = true
	row.detail = "room camera device screen bounds; five percent inset required"
	checks.room_views += 1
	checks.focal_length += 1
	checks.near_clip += 1
	checks.panel_margin += 1
	if absf(stage.program.fov - fov_expected) > 0.001:
		row.pass = false
		fail("room %s camera %s focal mismatch: %.6f vs %.6f deg" % [actor, cam, stage.program.fov, fov_expected])
	if position_error > 0.001:
		row.pass = false
		fail("room %s camera %s position error %.6f m" % [actor, cam, position_error])
	if stage.program.near < 0.036 - EPS or float(row.min_device_depth_m) <= stage.program.near:
		row.pass = false
		fail("room %s camera %s near clip: near %.4f m, nearest panel corner %.6f m" % [actor, cam, stage.program.near, row.min_device_depth_m])
	if margins.x < MARGIN or margins.y < MARGIN or margins.z < MARGIN or margins.w < MARGIN:
		row.pass = false
		fail("room %s camera %s device margins L/T/R/B %.5f,%.5f,%.5f,%.5f (min %.2f)" % [actor, cam, margins.x, margins.y, margins.z, margins.w, MARGIN])
	rows.append(row)

func expected_focus_for_frame(f: int, cam: String) -> float:
	if cam != "B": return 2.52
	var start := 72
	var finish := 120
	while start > 0 and str(stage.take.cues[start - 1].camera) == cam: start -= 1
	while finish < 192 and str(stage.take.cues[finish].camera) == cam: finish += 1
	var t := clampf(float(f - start) / float(maxi(1, finish - start - 1)), 0.0, 1.0)
	var smooth := t * t * (3.0 - 2.0 * t)
	return lerpf(1.1, 0.85, smooth)

func independent_target_for_frame(f: int, cam: String) -> Vector3:
	if cam != "B": return Vector3(0.0, 1.189, 0.20)
	var start := 72
	var finish := 120
	while start > 0 and str(stage.take.cues[start - 1].camera) == cam: start -= 1
	while finish < 192 and str(stage.take.cues[finish].camera) == cam: finish += 1
	var t := clampf(float(f - start) / float(maxi(1, finish - start - 1)), 0.0, 1.0)
	var v := t * t * (3.0 - 2.0 * t)
	var local := Vector3((-0.215 + 0.33 * v) * stage.device.extent.x, 0.034, 0.003)
	var panel_target: Vector3 = stage.device.holder.to_global(local)
	return panel_target

func independent_camera_position(f: int, cam: String, focus: float) -> Vector3:
	if cam == "B":
		var start := 72
		var finish := 120
		while start > 0 and str(stage.take.cues[start - 1].camera) == cam: start -= 1
		while finish < 192 and str(stage.take.cues[finish].camera) == cam: finish += 1
		var t := clampf(float(f - start) / float(maxi(1, finish - start - 1)), 0.0, 1.0)
		var v := t * t * (3.0 - 2.0 * t)
		var local := Vector3((-0.215 + 0.33 * v) * stage.device.extent.x, 0.034, 0.003)
		var point: Vector3 = stage.device.holder.to_global(local)
		return point + stage.device.holder.global_basis.z * focus
	var aspect := stage.deck.content().size.aspect()
	var distance := 2.716 * maxf(1.0, 1.615 / aspect)
	return Vector3(0.035, 1.39, distance)

func independent_room_camera_position(cam: String, actor: String) -> Vector3:
	if cam == "A":
		var aspect := stage.deck.content().size.aspect()
		var distance := 2.716 * maxf(1.0, 1.615 / aspect)
		return Vector3(-0.565, 2.040, distance) if actor == "ganesha" else Vector3(0.035, 1.39, distance)
	var distance := maxf(stage.device.extent.y, stage.device.extent.x / stage.deck.content().size.aspect()) * 3.10
	return stage.device.holder.global_position + stage.device.holder.global_basis.z * distance

func expected_fov(mm: float, full_height: float, view_height: float) -> float:
	return rad_to_deg(2.0 * atan(13.65 * (full_height / view_height) / mm))

func device_corners() -> Array[Vector3]:
	var half := stage.device.extent * stage.device.image_fit * 0.5
	var result: Array[Vector3] = []
	for p in [Vector2(-half.x,-half.y), Vector2(half.x,-half.y), Vector2(half.x,half.y), Vector2(-half.x,half.y)]:
		result.append(stage.device.panel.to_global(Vector3(p.x, -p.y, 0.0)))
	return result

func minimum_device_depth(cam: Camera3D) -> float:
	var minimum := INF
	for corner in device_corners():
		minimum = minf(minimum, -cam.to_local(corner).z)
	return minimum

func device_margins(cam: Camera3D) -> Vector4:
	var rect := cam.get_viewport().get_visible_rect()
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	for corner in device_corners():
		var p := cam.unproject_position(corner)
		min_x = minf(min_x, p.x)
		min_y = minf(min_y, p.y)
		max_x = maxf(max_x, p.x)
		max_y = maxf(max_y, p.y)
	return Vector4(min_x / rect.size.x, min_y / rect.size.y, 1.0 - max_x / rect.size.x, 1.0 - max_y / rect.size.y)

func base_row(suite: String, actor: String, frame: int, cam: String) -> Dictionary:
	return {"suite":suite,"actor":actor,"frame":frame,"camera":cam,"camera_position_error_m":0.0,"focus_error_m":0.0,"focus_pixel_error":0.0,"fov_actual_deg":0.0,"fov_expected_deg":0.0,"near_m":0.0,"min_device_depth_m":0.0,"margin_left":0.0,"margin_top":0.0,"margin_right":0.0,"margin_bottom":0.0,"pass":true,"detail":""}

func csv_escape(row: Dictionary) -> String:
	var values: Array[String] = []
	for key in ["suite","actor","frame","camera","camera_position_error_m","focus_error_m","focus_pixel_error","fov_actual_deg","fov_expected_deg","near_m","min_device_depth_m","margin_left","margin_top","margin_right","margin_bottom","pass","detail"]:
		var value := str(row[key])
		if value.contains(",") or value.contains("\""):
			value = "\"" + value.replace("\"", "\"\"") + "\""
		values.append(value)
	return ",".join(values)

func fail(message: String) -> void:
	failures.append(message)
	printerr("OPTICS_FAIL ", message)
