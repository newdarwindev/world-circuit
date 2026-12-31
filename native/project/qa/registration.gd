extends SceneTree
## Deterministic projection QA. No browser, bridge, desktop input or media is used.
const Device = preload("res://app/device.gd")
const Cinema = preload("res://app/cinema.gd")
const Switchboard = preload("res://app/switchboard.gd")
const ProjectionDeck = preload("res://app/projection.gd")
const Catalog = preload("res://app/catalog.gd")
const EPS := 0.0008
const SOURCE_SIZE := Vector2(1280, 720)
const UV_SAMPLES := [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1), Vector2(.5,.5), Vector2(.08,.17), Vector2(.73,.31), Vector2(.34,.88)]
const OUTSIDE_SAMPLES := [Vector2(-.08,.5), Vector2(1.08,.5), Vector2(.5,-.08), Vector2(.5,1.08)]
const CAMERA_PRESETS := [
	{"name":"front","offset":Vector2(0,0),"distance":2.8},
	{"name":"left_oblique","offset":Vector2(-.58,.18),"distance":3.0},
	{"name":"right_oblique","offset":Vector2(.62,.14),"distance":3.1},
	{"name":"high_oblique","offset":Vector2(.08,.52),"distance":3.2}
]

var report := {"device": {"cases": 0, "max_uv_error": 0.0, "failures": []}, "cinema": {"frames": 0, "keyframe_anchor_cases": 0, "interpolated_anchor_cases": 0, "mask_cases": 0, "max_uv_error": 0.0, "max_anchor_error_px": 0.0, "failures": []}, "switchboard": {"cases": 0, "failures": []}, "projection": {"cases": 0, "failures": []}}
var out_path := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_i := args.find("--out")
	if out_i >= 0 and out_i+1 < args.size(): out_path = args[out_i+1]
	await test_device()
	await test_cinema()
	await test_switchboard()
	await test_projection_state()
	var failed: int = report.device.failures.size()+report.cinema.failures.size()
	failed += report.switchboard.failures.size()
	failed += report.projection.failures.size()
	report["success"] = failed == 0
	report["device"]["presets"] = CAMERA_PRESETS.size()
	report["device"]["artists"] = Catalog.ARTISTS.size()
	report["device"]["source_aspects"] = ["16:9", "9:16"]
	report["device"]["viewport_orientations"] = ["landscape", "portrait"]
	report["cinema"]["artists"] = Catalog.ARTISTS.size()
	report["cinema"]["frame_count_per_artist"] = 192
	var serialized := JSON.stringify(report, "\t")
	print("REGISTRATION_QA ", serialized)
	if not out_path.is_empty():
		if not out_path.is_absolute_path():
			push_error("--out must be an absolute path")
			quit(2)
			return
		DirAccess.make_dir_recursive_absolute(out_path)
		var f := FileAccess.open(out_path.path_join("registration.json"), FileAccess.WRITE)
		if f == null:
			push_error("could not write registration.json")
			quit(2)
			return
		f.store_string(serialized+"\n")
		f.close()
	quit(0 if failed == 0 else 1)

func test_device() -> void:
	var cam := Camera3D.new()
	cam.fov = 48.0
	cam.current = true
	root.add_child(cam)
	var image := Image.create(1280,720,false,Image.FORMAT_RGBA8)
	image.fill(Color("32567a"))
	var landscape_texture := ImageTexture.create_from_image(image)
	var portrait_image := Image.create(540,940,false,Image.FORMAT_RGBA8)
	portrait_image.fill(Color("6382a1"))
	var portrait_texture := ImageTexture.create_from_image(portrait_image)
	var viewports := [Vector2i(1272,832), Vector2i(540,940)]
	var sources := [{"size":Vector2(1280,720),"texture":landscape_texture},{"size":Vector2(540,940),"texture":portrait_texture}]
	for size in viewports:
		root.size = size
		await process_frame
		for artist in Catalog.ARTISTS:
			var device = Device.new()
			root.add_child(device)
			device.build(artist, landscape_texture)
			await process_frame
			for source in sources:
				var ratio: Vector2 = source.size
				device.project(source.texture, ratio)
				for preset in CAMERA_PRESETS:
					place_camera(cam, device, preset)
					await process_frame
					for uv in UV_SAMPLES:
						var screen: Vector2 = device.position_on_screen(cam, uv)
						var edge: bool = uv.x == 0.0 or uv.x == 1.0 or uv.y == 0.0 or uv.y == 1.0
						var got: Vector2 = device.hit(cam, screen, edge)
						var error := got.distance_to(uv)
						report.device.max_uv_error = maxf(report.device.max_uv_error, error)
						report.device.cases += 1
						if got == Device.INVALID or error > EPS:
							fail(report.device, "device round-trip artist=%s viewport=%s source=%s preset=%s uv=%s got=%s err=%f" % [artist, size, ratio, preset.name, uv, got, error])
					for uv in OUTSIDE_SAMPLES:
						var screen: Vector2 = device.position_on_screen(cam, uv)
						var got: Vector2 = device.hit(cam, screen)
						report.device.cases += 1
						if got != Device.INVALID:
							fail(report.device, "device outside accepted artist=%s viewport=%s source=%s preset=%s uv=%s got=%s" % [artist, size, ratio, preset.name, uv, got])
			device.queue_free()
			await process_frame
	cam.queue_free()
	await process_frame

func place_camera(cam: Camera3D, device: Node3D, preset: Dictionary) -> void:
	var panel: MeshInstance3D = device.get("panel")
	var center: Vector3 = panel.global_position
	var basis: Basis = panel.global_transform.basis.orthonormalized()
	var distance: float = preset.distance
	var offset: Vector2 = preset.offset
	var pos: Vector3 = center + basis.z*distance + basis.x*offset.x + basis.y*offset.y
	cam.global_position = pos
	cam.look_at(center, basis.y)
	cam.force_update_transform()

func test_cinema() -> void:
	var cinema = Cinema.new()
	root.add_child(cinema)
	await process_frame
	var image := Image.create(1280,720,false,Image.FORMAT_RGBA8)
	image.fill(Color("739ac2"))
	cinema.feed = ImageTexture.create_from_image(image)
	cinema.film.position = Vector2(37,29)
	cinema.film.size = Vector2(900,506.25)
	cinema.keep_aspect = false
	var viewport_sizes := [Vector2i(1272,832), Vector2i(540,940)]
	for viewport_size in viewport_sizes:
		root.size = viewport_size
		await process_frame
		for artist in Catalog.ARTISTS:
			if not cinema.library.has(artist):
				fail(report.cinema, "missing lens registration for " + artist)
				continue
			cinema.record = cinema.library[artist]
			for frame in 192:
				cinema.frame = frame
				cinema.update_registration()
				report.cinema.frames += 1
				if not cinema.projection:
					fail(report.cinema, "projection unavailable artist=%s frame=%d viewport=%s" % [artist, frame, viewport_size])
					continue
				for uv in UV_SAMPLES:
					var screen := cinema.position_on_screen(uv)
					var edge: bool = uv.x == 0.0 or uv.x == 1.0 or uv.y == 0.0 or uv.y == 1.0
					var got: Vector2 = cinema.hit(screen, edge)
					var error := got.distance_to(uv)
					report.cinema.max_uv_error = maxf(report.cinema.max_uv_error, error)
					if got == Cinema.NONE or error > EPS:
						fail(report.cinema, "cinema round-trip artist=%s frame=%d viewport=%s uv=%s got=%s err=%f" % [artist, frame, viewport_size, uv, got, error])
				# Reconstruct expected corner positions directly from authored corners.
				# Interpolation is computed here independently of update_registration.
				var corners := expected_corners_at(cinema.record, frame)
				if corners.size() == 4:
					var is_authored: bool = authored_keyframe(cinema.record, frame) != null
					for i in 4:
						var expected := Vector2(float(corners[i][0])/1280.0, float(corners[i][1])/720.0)
						var got_screen := cinema.position_on_screen([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN][i])
						var expected_screen: Vector2 = cinema.film.position + cinema.film.size*expected
						var err := got_screen.distance_to(expected_screen)
						report.cinema.max_anchor_error_px = maxf(report.cinema.max_anchor_error_px, err)
						report.cinema.interpolated_anchor_cases += 1
						if is_authored: report.cinema.keyframe_anchor_cases += 1
						if err > 0.85:
							fail(report.cinema, "authored/interpolated anchor mismatch artist=%s frame=%d corner=%d got=%s expected=%s err=%f" % [artist, frame, i, got_screen, expected_screen, err])
				for poly in cinema.polygons:
					if poly.size() < 3: continue
					var interior := polygon_interior_sample(poly)
					if interior == Vector2.INF:
						fail(report.cinema, "occlusion triangulation failed artist=%s frame=%d" % [artist, frame])
						continue
					var screen: Vector2 = cinema.film.position + cinema.film.size*interior
					var got_mask := cinema.hit(screen)
					report.cinema.mask_cases += 1
					if got_mask != Cinema.NONE:
						fail(report.cinema, "occlusion interior accepted artist=%s frame=%d point=%s got=%s" % [artist, frame, interior, got_mask])
	# These checks use authored registration data, not independent visual
	# annotations or a new camera calibration.
	cinema.queue_free()
	await process_frame

func test_switchboard() -> void:
	var board = Switchboard.new()
	board.prepare(root)
	await process_frame
	var landscape := ImageTexture.create_from_image(Image.create(1280,720,false,Image.FORMAT_RGBA8))
	var portrait := ImageTexture.create_from_image(Image.create(540,940,false,Image.FORMAT_RGBA8))
	var square := ImageTexture.create_from_image(Image.create(720,720,false,Image.FORMAT_RGBA8))
	for tall in [false, true]:
		board.start("desk", tall)
		board.update(landscape, portrait, square, "owl", "live", "camera-tag", false)
		await process_frame
		for key in ["game", "desk", "camera"]:
			board.swap(key)
			for local in [Vector2(.08,.12), Vector2(.5,.5), Vector2(.92,.86)]:
				var screen: Vector2 = board.device_uv(key, local)
				var selected: String = board.choose(screen)
				var got: Vector2 = board.local_uv(screen)
				var error := got.distance_to(local)
				report.switchboard.cases += 1
				if selected != key or error > EPS:
					fail(report.switchboard, "switchboard mapping tall=%s key=%s local=%s got=%s selected=%s" % [tall, key, local, got, selected])
			var outside := board.device_uv(key, Vector2(-.2,.5))
			report.switchboard.cases += 1
			if board.local_uv(outside) != Switchboard.INVALID:
				fail(report.switchboard, "switchboard letterbox accepted tall=%s key=%s screen=%s" % [tall, key, outside])
		board.stop()
		if board.enabled or not board.frames.is_empty() or not board.inks.is_empty():
			fail(report.switchboard, "switchboard stop retained mapping tall=" + str(tall))
	board.queue_free()
	await process_frame

func test_projection_state() -> void:
	var deck = ProjectionDeck.new()
	root.add_child(deck)
	await process_frame
	report["projection"]["cases"] += 1
	if deck.current(false) != null or deck.stream != null:
		fail(report["projection"], "empty projection unexpectedly exposes a texture")
	report["projection"]["cases"] += 1
	if deck.cue(4, "owl", "not-a-mode") or deck.stream != null or deck.id != "":
		fail(report["projection"], "unknown mode accepted by local projection deck")
	deck.live = true
	deck.ended = true
	deck.failed = true
	deck.kind = 4
	deck.recorded_frame = 77
	deck.clear()
	report["projection"]["cases"] += 1
	if deck.live or deck.ended or deck.failed or deck.kind != 0 or deck.recorded_frame != 0:
		fail(report["projection"], "projection clear did not reset transient state")
	deck.queue_free()

func authored_keyframe(record: Dictionary, frame: int) -> Variant:
	for key in record.get("keyframes", []):
		if int(key.get("frame", -1)) == frame: return key
	return null

func expected_corners_at(record: Dictionary, frame: int) -> Array:
	var keys: Array = record.get("keyframes", [])
	if keys.is_empty(): return []
	var left: Dictionary = keys[0]
	var right: Dictionary = keys.back()
	for value in keys:
		var key: Dictionary = value
		if int(key.get("frame", 0)) <= frame: left = key
		if int(key.get("frame", 0)) > frame:
			right = key
			break
	var a: Array = left.get("corners", [])
	var b: Array = right.get("corners", [])
	if a.size() != 4 or b.size() != 4: return []
	var span := int(right.get("frame", 0))-int(left.get("frame", 0))
	var weight := 0.0 if span <= 0 else clampf(float(frame-int(left.get("frame", 0)))/span,0.0,1.0)
	var out: Array = []
	for i in 4: out.append([lerpf(float(a[i][0]),float(b[i][0]),weight),lerpf(float(a[i][1]),float(b[i][1]),weight)])
	return out

func polygon_interior_sample(poly: PackedVector2Array) -> Vector2:
	var bounds := Rect2(poly[0], Vector2.ZERO)
	for p in poly: bounds = bounds.expand(p)
	for y in range(1, 20):
		for x in range(1, 20):
			var p := bounds.position + bounds.size*Vector2(float(x)/20.0, float(y)/20.0)
			if Geometry2D.is_point_in_polygon(p, poly): return p
	return Vector2.INF

func fail(section: Dictionary, message: String) -> void:
	if section.failures.size() < 60: section.failures.append(message)
