extends Node3D

const BOARD_W := 480.0
const BOARD_H := 202.0
const WORLD_W := 10.56
const WORLD_H := 5.0
const SLOT_COUNT := 40
const BOOK_SHADER: Shader = preload("res://arena/portal_book.gdshader")
const ACTIONS := ["idle", "run", "dash", "jump", "stretch", "reach", "celebrate", "wave", "stagger", "bow", "throw", "catch", "block", "crouch"]
const PALETTE := [
	Color("111a38"), Color("65ddc2"), Color("f08474"), Color("ffd07a"), Color("66d8f0"),
	Color("e889ce"), Color("a99afa"), Color("fff0d0"), Color("eb4f72"), Color("90e287")
]

var kit
var low_detail := false
var active_variant := "frogfall-main"
var active_phase := "ready"
var sky_variant := ""
var have_actor := false
var last_actor := Vector2(-1000.0, -1000.0)
var slots: Array[Dictionary] = []
var style_mats: Array[ShaderMaterial] = []
var box_mesh: BoxMesh
var gem_mesh: SphereMesh
var ring_mesh: TorusMesh
var pedestal_mesh: CylinderMesh
var star_mesh: ArrayMesh

func setup(host: Node, low: bool) -> void:
	kit = host
	low_detail = low
	kit.sky(Color("090f29"), Color("242b56"), Color("11152c"))
	kit.lens.position = Vector3(0.0, 4.40, 11.6)
	kit.lens.look_at(Vector3(0.0, 2.50, -0.35), Vector3.UP)
	kit.lens.fov = 35.0
	kit.lens.near = 0.08
	kit.lens.far = 70.0

	box_mesh = BoxMesh.new()
	box_mesh.size = Vector3.ONE
	gem_mesh = SphereMesh.new()
	gem_mesh.radius = 0.5
	gem_mesh.height = 1.0
	gem_mesh.radial_segments = 24 if not low else 16
	gem_mesh.rings = 14 if not low else 9
	ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 0.34
	ring_mesh.outer_radius = 0.5
	ring_mesh.rings = 24 if not low else 14
	ring_mesh.ring_segments = 8 if not low else 6
	pedestal_mesh = CylinderMesh.new()
	pedestal_mesh.top_radius = 0.44
	pedestal_mesh.bottom_radius = 0.5
	pedestal_mesh.height = 1.0
	pedestal_mesh.radial_segments = 20 if not low else 12
	star_mesh = _make_star()
	_make_style_materials()
	_build_library(host)
	_build_slots(host)

func _make_style_materials() -> void:
	var shader: Shader = BOOK_SHADER
	for i in range(PALETTE.size()):
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("base_color", PALETTE[i])
		material.set_shader_parameter("edge_color", PALETTE[(i + 3) % PALETTE.size()])
		material.set_shader_parameter("glow", 0.12 if i in [1, 3, 4, 6, 9] else 0.025)
		style_mats.append(material)

func _build_library(host: Node) -> void:
	var ink: Color = Color("10142c")
	var midnight: Color = Color("1b2450")
	var plum: Color = Color("452c63")
	var brass: Color = Color("d2a85f")
	var glass: Color = Color("66e4d4")

	# A floating, layered book-island anchors the miniature world below the route.
	kit.box(host, Vector3(0.0, -0.45, -0.42), Vector3(11.9, 0.54, 4.25), ink, 0.28, 0.0, 0.16)
	kit.box(host, Vector3(0.0, -0.16, -0.40), Vector3(11.5, 0.20, 4.02), plum, 0.34, 0.0, 0.12)
	kit.box(host, Vector3(0.0, -0.035, -0.22), Vector3(10.95, 0.09, 3.28), midnight, 0.3, 0.0, 0.045)
	kit.box(host, Vector3(0.0, -0.012, 1.18), Vector3(10.4, 0.035, 0.08), brass, 0.72, 0.08, 0.018)

	# A deep moon window and its concentric brass and sea-glass moldings.
	var outer: MeshInstance3D = kit.hoop(host, Vector3(0.0, 2.80, -2.55), 3.63, 0.105, brass, 0.74, 0.12)
	outer.rotation.x = PI * 0.5
	var middle: MeshInstance3D = kit.hoop(host, Vector3(0.0, 2.80, -2.48), 3.48, 0.045, glass, 0.28, 0.66)
	middle.rotation.x = PI * 0.5
	var inner: MeshInstance3D = kit.hoop(host, Vector3(0.0, 2.80, -2.42), 2.50, 0.032, brass, 0.82, 0.08)
	inner.rotation.x = PI * 0.5
	kit.orb(host, Vector3(0.0, 4.48, -2.65), Vector3(1.08, 1.08, 0.30), Color("dce9ff"), 0.08, 0.32)
	kit.orb(host, Vector3(0.0, 4.48, -2.46), Vector3(0.76, 0.76, 0.23), Color("fff2c8"), 0.04, 0.68)
	# A freestanding catalogue portal gives the library a tabbed, architectural silhouette.
	for side in [-1.0, 1.0]:
		kit.post(host, Vector3(side * 4.72, 2.75, -3.16), 0.075, 5.14, glass, 0.24, 0.52)
	kit.box(host, Vector3(0.0, 5.34, -3.16), Vector3(9.58, 0.22, 0.25), brass, 0.72, 0.05, 0.045)
	for i in range(3):
		var tab_x: float = (float(i) - 1.0) * 0.42
		kit.orb(host, Vector3(tab_x, 5.35, -2.96), Vector3(0.14, 0.14, 0.12), PALETTE[i + 4], 0.30, 0.72)
	kit.signboard(host, Vector3(0.0, 5.12, -2.18), "THE MOON LIBRARY", 0.34, Color("ffe6b2"))

	# Four fluted columns and shelves keep book silhouettes around the flight path.
	for side in [-1.0, 1.0]:
		for lane in [-1.0, 1.0]:
			var x: float = side * (5.26 if lane < 0.0 else 6.08)
			var z: float = -1.52 if lane < 0.0 else -2.08
			kit.post(host, Vector3(x, 2.45, z), 0.105, 4.75, brass, 0.72, 0.06)
			kit.orb(host, Vector3(x, 4.90, z), Vector3(0.27, 0.27, 0.27), Color("ffd990"), 0.2, 0.45)
		kit.bar(host, Vector3(side * 4.83, 4.54, -2.02), Vector3(side * 6.36, 4.54, -2.02), 0.12, brass, 0.65, 0.06)
		kit.box(host, Vector3(side * 5.58, 4.18, -1.95), Vector3(1.74, 0.18, 0.68), midnight, 0.22)
		kit.box(host, Vector3(side * 5.58, 2.88, -1.92), Vector3(1.74, 0.16, 0.68), brass, 0.62, 0.04)
		for book_i in range(3):
			var bx: float = side * (5.02 + 0.42 * book_i)
			kit.box(host, Vector3(bx, 3.39, -1.69), Vector3(0.16, 0.76 + 0.12 * (book_i % 2), 0.40), PALETTE[(book_i + 5) % PALETTE.size()], 0.25, 0.0, 0.035)

	# Suspended folios and crystal leaves create depth between the shelves and steps.
	for i in range(3 if low_detail else 4):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (3.85 + float(i % 3) * 0.58)
		var y := 2.26 + float(i % 3) * 0.82
		var z := -1.28 - float(i % 2) * 0.24
		var folio: MeshInstance3D = kit.box(host, Vector3(x, y, z), Vector3(0.62, 0.055, 0.40), PALETTE[(i + 3) % PALETTE.size()], 0.18, 0.02, 0.025)
		folio.rotation = Vector3(0.18 * side, 0.10 * float(i % 2), side * 0.23)
	for i in range(3 if low_detail else 5):
		var x := (float(i) - 2.0) * 1.16
		var y := 5.45 + sin(float(i) * 1.7) * 0.17
		kit.orb(host, Vector3(x, y, -2.76 - float(i % 2) * 0.25), Vector3(0.055, 0.055, 0.055), Color("c8d7ff"), 0.0, 1.1)

	kit.light(host, Vector3(-4.3, 3.2, 0.85), Color("5de2d5"), 2.2, 5.7)
	kit.light(host, Vector3(4.15, 3.85, -0.40), Color("ffb879"), 2.4, 5.8)
	kit.light(host, Vector3(0.0, 4.90, -1.55), Color("c5aaff"), 1.7, 6.0)

func _build_slots(host: Node) -> void:
	for _i in range(SLOT_COUNT):
		var root := Node3D.new()
		var body := MeshInstance3D.new()
		body.mesh = box_mesh
		root.add_child(body)
		var detail := MeshInstance3D.new()
		detail.mesh = box_mesh
		root.add_child(detail)
		var glint := MeshInstance3D.new()
		glint.mesh = ring_mesh
		root.add_child(glint)
		host.add_child(root)
		root.hide()
		slots.append({"root": root, "body": body, "detail": detail, "glint": glint})

func _make_star() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := PackedVector3Array()
	for i in range(10):
		var angle := -PI * 0.5 + float(i) * PI / 5.0
		var radius := 0.52 if i % 2 == 0 else 0.23
		outline.append(Vector3(cos(angle) * radius, sin(angle) * radius, 0.0))
	for i in range(10):
		var next := (i + 1) % 10
		var front_i := Vector3(outline[i].x, outline[i].y, 0.16)
		var front_next := Vector3(outline[next].x, outline[next].y, 0.16)
		var back_i := Vector3(outline[i].x, outline[i].y, -0.16)
		var back_next := Vector3(outline[next].x, outline[next].y, -0.16)
		surface.add_vertex(Vector3(0.0, 0.0, 0.16))
		surface.add_vertex(front_i)
		surface.add_vertex(front_next)
		surface.add_vertex(Vector3(0.0, 0.0, -0.16))
		surface.add_vertex(back_next)
		surface.add_vertex(back_i)
		surface.add_vertex(front_i)
		surface.add_vertex(back_i)
		surface.add_vertex(front_next)
		surface.add_vertex(front_next)
		surface.add_vertex(back_i)
		surface.add_vertex(back_next)
	surface.generate_normals()
	return surface.commit()

func _world_at(px: float, py: float) -> Vector3:
	return Vector3((px / BOARD_W - 0.5) * WORLD_W, (1.0 - py / BOARD_H) * WORLD_H, 0.0)

func _material(style: int) -> ShaderMaterial:
	return style_mats[clampi(style, 0, style_mats.size() - 1)]

func _mesh_for(kind: String) -> Mesh:
	if kind in ["star", "token", "gem", "light", "comet", "heart", "coin"]: return star_mesh if kind == "star" else gem_mesh
	if kind in ["ring", "portal", "hoop", "target"]: return ring_mesh
	if kind in ["pedestal", "post", "light-rail"]: return pedestal_mesh
	return box_mesh

func _place_item(slot: Dictionary, row: Array, time: float) -> void:
	var kind := str(row[0])
	if kind == "floor":
		slot.root.hide()
		return
	var px := float(row[1])
	var py := float(row[2])
	var width := maxf(float(row[3]), 2.0)
	var height := maxf(float(row[4]), 2.0)
	var angle := deg_to_rad(float(row[5]))
	var style := int(row[6])
	var layer := int(row[7])
	var root: Node3D = slot.root
	var body: MeshInstance3D = slot.body
	var detail: MeshInstance3D = slot.detail
	var glint: MeshInstance3D = slot.glint
	var position := _world_at(px, py)
	root.position = position
	root.rotation = Vector3(0.0, 0.0, -angle)
	var sx := maxf(width * WORLD_W / BOARD_W, 0.065)
	var sy := maxf(height * WORLD_H / BOARD_H, 0.065)
	var depth := 0.30
	if kind == "platform": depth = 0.88
	elif kind in ["tile", "crate", "pedestal"]: depth = 0.58
	elif kind in ["beam", "arrow", "track"]: depth = 0.12
	elif kind in ["star", "token", "gem", "light", "comet"]: depth = maxf(sy, 0.22)
	body.mesh = _mesh_for(kind)
	body.material_override = _material(style)
	body.scale = Vector3(sx, sy, depth)
	body.rotation = Vector3.ZERO
	if kind in ["ring", "portal", "hoop"]:
		body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		body.scale = Vector3(sx, sx, depth)
	if kind == "platform":
		detail.visible = true
		detail.mesh = box_mesh
		detail.material_override = _material(3 if style != 3 else 7)
		detail.scale = Vector3(sx * 0.90, maxf(sy * 0.20, 0.06), depth * 0.86)
		detail.position = Vector3(0.0, sy * 0.58, 0.0)
		detail.rotation = Vector3.ZERO
		glint.visible = false
	elif kind == "arrow":
		detail.visible = true
		detail.mesh = box_mesh
		detail.material_override = _material(style)
		detail.scale = Vector3(maxf(sx * 0.32, 0.11), maxf(sx * 0.32, 0.11), depth * 1.5)
		detail.position = Vector3(sx * 0.38, 0.0, 0.0)
		detail.rotation = Vector3(0.0, 0.0, PI * 0.25)
		glint.visible = false
	elif kind in ["gem", "token", "light", "comet", "ring", "portal", "target"]:
		detail.visible = false
		glint.visible = true
		glint.mesh = ring_mesh
		glint.material_override = _material(3 if style != 3 else 4)
		glint.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		glint.scale = Vector3(maxf(sx * 1.48, 0.24), maxf(sx * 1.48, 0.24), 0.12)
		glint.position = Vector3.ZERO
		if not kit.reduced:
			root.rotation.y = time * 0.58 + px * 0.013
	else:
		detail.visible = false
		glint.visible = false
	if kind == "beam" or kind == "arrow":
		body.material_override = _material(style)
	if kind == "track":
		body.material_override = _material(0)
	root.show()

func play(view: Dictionary, shot: Dictionary, t: float, dt: float) -> void:
	if view.is_empty():
		for slot in slots: slot.root.hide()
		have_actor = false
		return
	active_variant = str(view.get("variant", "frogfall-main"))
	active_phase = str(view.get("phase", "ready"))
	var palette_top := Color("090f29")
	var palette_horizon := Color("242b56")
	var palette_ground := Color("11152c")
	if active_variant.begins_with("last-light"):
		palette_top = Color("110d2b"); palette_horizon = Color("4a3157"); palette_ground = Color("15132b")
	elif active_variant.begins_with("quiet-circuit"):
		palette_top = Color("081d2b"); palette_horizon = Color("1e4860"); palette_ground = Color("102033")
	elif active_variant.begins_with("twin-comets"):
		palette_top = Color("15102e"); palette_horizon = Color("44336e"); palette_ground = Color("12142c")
	if sky_variant != active_variant:
		kit.sky(palette_top, palette_horizon, palette_ground)
		sky_variant = active_variant

	for slot in slots: slot.root.hide()
	var rows: Array = view.get("items", [])
	var slot_index := 0
	var frog_row: Array = []
	for row_value in rows:
		if not row_value is Array or row_value.size() < 8: continue
		var row: Array = row_value
		if str(row[0]) == "frog":
			frog_row = row
			continue
		if slot_index >= slots.size(): break
		_place_item(slots[slot_index], row, t if not kit.reduced else 0.0)
		slot_index += 1
	if frog_row.size() >= 8:
		var px := float(frog_row[1])
		var py := float(frog_row[2])
		var foot := _world_at(px, py + float(frog_row[4]) * 0.5)
		var current := Vector2(px, py)
		var action := str(shot.get("pose", "idle"))
		if action not in ACTIONS: action = "idle"
		if have_actor and current.distance_to(last_actor) > 0.65:
			action = "jump"
		var facing := Vector3(1.0, 0.0, 0.0)
		if have_actor and current.x < last_actor.x: facing = Vector3(-1.0, 0.0, 0.0)
		var actor_node: Node3D = kit.actor("portal-frog", "frog", foot, facing, 1.42, action, t, 1.0)
		if actor_node:
			actor_node.position.z = 0.0
		last_actor = current
		have_actor = true
	else:
		have_actor = false

func pick(uv: Vector2, force: bool) -> Vector2:
	var point: Vector3 = kit.intersect_z(uv, 0.0)
	if point == Vector3.INF:
		return Vector2(-1.0, -1.0)
	var result := Vector2(point.x / WORLD_W + 0.5, 1.0 - point.y / WORLD_H)
	if force:
		return result.clamp(Vector2.ZERO, Vector2.ONE)
	return result if Rect2(Vector2.ZERO, Vector2.ONE).has_point(result) else Vector2(-1.0, -1.0)

func at(uv: Vector2) -> Vector3:
	return Vector3((uv.x - 0.5) * WORLD_W, (1.0 - uv.y) * WORLD_H, 0.0)

func captions() -> Array:
	if active_variant.begins_with("last-light"):
		return ["Last Light · Moon Library", "Light the three lanterns in order.", "Press 1, 2, or 3 in sequence."]
	if active_variant.begins_with("quiet-circuit"):
		return ["Quiet Circuit · Moon Library", "Join IN to OUT in six tile turns.", "Arrows select; Space rotates; Z reverses; U undoes."]
	if active_variant.begins_with("twin-comets"):
		return ["Twin Comets · Moon Library", "Guide both comets to matching targets.", "Arrows steer; X swaps rings; Space locks a match."]
	return ["Frogfall · Moon Library", "Hop across five floating pads for three stars.", "Arrow keys aim; Space hops."]
