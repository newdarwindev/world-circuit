extends Node3D

const BOARD_WIDTH := 8.0
const BOARD_DEPTH := 4.35
const BOARD_Y := 0.045
const PALETTE: Array[Color] = [
	Color("172544"), Color("55d8bc"), Color("e9785b"), Color("efb84b"),
	Color("55c9df"), Color("d969a1"), Color("8871d8"), Color("ffe8bc"),
	Color("e54f54"), Color("69cf83")
]
const ACTORS := ["fox", "cat", "beetle", "owl", "lion", "bear", "tiger", "frog", "wolf", "otter", "eagle", "leopard", "panda", "bat"]
const STATION_NAMES := ["ART STUDIO", "LIBRARY", "CAFÉ", "STAGE"]
const STATION_COLORS: Array[Color] = [Color("f08a70"), Color("57d7bd"), Color("f0bd52"), Color("9881e6")]

var kit
var reduced := false
var current_variant := "pipeline-main"
var source_size := Vector2(800, 395)
var box_mesh: Mesh
var sphere_mesh: SphereMesh
var ring_mesh: TorusMesh
var parts: Array[MeshInstance3D] = []
var part_materials: Array[StandardMaterial3D] = []
var stage_nodes: Array[Node3D] = []
var actor_slots := 0


func setup(host: Node, low: bool) -> void:
	kit = host
	reduced = low
	kit.sky(Color("26355c"), Color("edaa78"), Color("263044"))
	kit.lens.fov = 34.0
	kit.lens.near = 0.06
	kit.lens.far = 80.0
	kit.lens.position = Vector3(0.0, 7.0, 8.8)
	kit.lens.look_at(Vector3(0.0, 0.28, -0.12), Vector3.UP)
	kit.lens.current = true
	
	var cream: Color = Color("f7dfb0")
	
	# A broad, open cutaway worktable keeps the full input plane visible.
	var plinth: MeshInstance3D = kit.box(self, Vector3(0, -0.26, 0), Vector3(8.65, 0.46, 4.98), Color("15213c"), 0.36, 0.0, 0.09)
	plinth.name = "Enamel workshop plinth"
	kit.box(self, Vector3(0, -0.016, 0), Vector3(8.22, 0.075, 4.58), Color("815238"), 0.15, 0.0, 0.045)
	kit.box(self, Vector3(0, 0.025, 0), Vector3(8.02, 0.035, 4.38), Color("243553"), 0.18, 0.0, 0.025)
	for side in [-1.0, 1.0]:
		kit.box(self, Vector3(side * 4.22, 0.11, 0), Vector3(0.075, 0.20, 4.58), Color("dba959"), 0.65, 0.0, 0.02)
		kit.box(self, Vector3(0, 0.11, side * 2.30), Vector3(8.50, 0.20, 0.075), Color("dba959"), 0.65, 0.0, 0.02)
		if not low:
			for z in [-2.14, 2.14]:
				kit.orb(self, Vector3(side * 4.20, 0.235, z), Vector3(0.075, 0.075, 0.075), Color("fff0c7"), 0.5, 0.08)

	# Deep, timber-framed room shell with four visibly distinct workshop bays.
	kit.box(self, Vector3(0, 1.42, -2.40), Vector3(8.45, 2.95, 0.20), Color("1b2745"), 0.12, 0.0, 0.045)
	kit.box(self, Vector3(0, 2.98, -2.31), Vector3(8.55, 0.19, 0.39), Color("5f3b35"), 0.20, 0.0, 0.035)
	kit.box(self, Vector3(0, 2.88, -2.07), Vector3(8.12, 0.07, 0.10), Color("e2af59"), 0.7, 0.0, 0.025)
	for x in [-4.02, 4.02]:
		kit.box(self, Vector3(x, 1.44, -2.16), Vector3(0.16, 2.88, 0.38), Color("9b6145"), 0.24, 0.0, 0.035)
		kit.box(self, Vector3(x, 1.45, -1.95), Vector3(0.045, 2.72, 0.07), Color("f0c56e"), 0.72, 0.0, 0.018)
	
	var bay_centers := [-3.12, -1.04, 1.04, 3.12]
	for i in 4:
		var x: float = bay_centers[i]
		var color: Color = STATION_COLORS[i]
		kit.box(self, Vector3(x, 1.60, -2.235), Vector3(1.78, 2.40, 0.10), color.darkened(0.48), 0.18, 0.0, 0.04)
		if not low: kit.box(self, Vector3(x, 1.53, -2.164), Vector3(1.54, 2.11, 0.055), Color("263757"), 0.12, 0.0, 0.025)
		for s in [-1.0, 1.0]:
			kit.box(self, Vector3(x + s * 0.83, 1.19, -1.89), Vector3(0.12, 2.32, 0.20), color, 0.32, 0.0, 0.035)
			if not low: kit.box(self, Vector3(x + s * 0.83, 2.29, -1.77), Vector3(0.19, 0.12, 0.28), Color("f5d58c"), 0.52, 0.0, 0.025)
		kit.box(self, Vector3(x, 2.43, -1.92), Vector3(1.57, 0.12, 0.22), Color("e8ad52"), 0.68, 0.0, 0.025)
		kit.signboard(self, Vector3(x, 2.37, -1.775), STATION_NAMES[i], 0.23, Color("fff0c9"))
		# Each bay gets a real 3D tool silhouette rather than a flat icon.
		if not low: match i:
			0:
				kit.bar(self, Vector3(x - 0.43, 0.27, -1.57), Vector3(x - 0.25, 1.00, -1.57), 0.035, cream)
				kit.bar(self, Vector3(x + 0.43, 0.27, -1.57), Vector3(x + 0.25, 1.00, -1.57), 0.035, cream)
				kit.box(self, Vector3(x, 0.79, -1.57), Vector3(0.55, 0.52, 0.10), Color("42729b"), 0.24, 0.04, 0.035)
				kit.orb(self, Vector3(x, 0.84, -1.495), Vector3(0.20, 0.20, 0.08), Color("f3c769"), 0.12, 0.03)
			1:
				kit.box(self, Vector3(x, 0.79, -1.56), Vector3(1.20, 1.02, 0.30), Color("563c4a"), 0.18, 0.0, 0.035)
				for book in 5:
					var book_color: Color = [Color("e8ba68"), Color("5ab9a7"), Color("da7868"), Color("8c7bd2"), Color("75a5ca")][book]
					kit.box(self, Vector3(x - 0.42 + book * 0.21, 0.91, -1.385), Vector3(0.15, 0.45 + float(book % 2) * 0.12, 0.07), book_color, 0.10, 0.0, 0.012)
			2:
				kit.box(self, Vector3(x, 0.52, -1.57), Vector3(1.35, 0.86, 0.42), Color("9b6145"), 0.13, 0.0, 0.035)
				for cup_x in [-0.37, 0.10, 0.45]:
					kit.orb(self, Vector3(x + cup_x, 1.015, -1.39), Vector3(0.23, 0.25, 0.23), Color("f5e5c3"), 0.08)
					kit.hoop(self, Vector3(x + cup_x + 0.11, 1.015, -1.39), 0.075, 0.014, Color("f5e5c3"), 0.0)
			3:
				kit.box(self, Vector3(x, 0.59, -1.58), Vector3(1.35, 0.98, 0.42), Color("343251"), 0.21, 0.0, 0.045)
				kit.box(self, Vector3(x, 1.12, -1.35), Vector3(1.08, 0.10, 0.20), Color("e2aa58"), 0.62, 0.02, 0.025)
				for spot in [-0.33, 0.0, 0.33]:
					kit.orb(self, Vector3(x + spot, 1.24, -1.32), Vector3(0.12, 0.12, 0.12), Color("f4d889"), 0.2, 0.16)
		if not low: kit.box(self, Vector3(x, 0.42, -1.98), Vector3(1.60, 0.11, 0.68), color.darkened(0.24), 0.22, 0.0, 0.035)
		kit.box(self, Vector3(x, 0.51, -1.98), Vector3(1.52, 0.065, 0.60), color, 0.18, 0.015, 0.025)
		if not low:
			for leg_x in [-0.65, 0.65]:
				for leg_z in [-0.22, 0.22]:
					kit.box(self, Vector3(x + leg_x, 0.22, -1.98 + leg_z), Vector3(0.09, 0.40, 0.09), Color("81513b"), 0.12, 0.0, 0.018)

	# Tactile front control shelf occupies the same lower board band as the
	# original game buttons; pick() still maps the whole board plane exactly.
	kit.box(self, Vector3(0, 0.14, 1.89), Vector3(7.35, 0.24, 0.50), Color("182441"), 0.42, 0.0, 0.05)
	kit.box(self, Vector3(0, 0.275, 1.89), Vector3(7.12, 0.065, 0.41), Color("394361"), 0.28, 0.0, 0.025)
	var control_x := [-2.72, -0.92, 0.92, 2.72]
	for i in 4:
		var x: float = control_x[i]
		var control_color: Color = [Color("5bd8be"), Color("e89a66"), Color("efc05b"), Color("9f8be4")][i]
		kit.box(self, Vector3(x, 0.34, 1.87), Vector3(1.36, 0.10, 0.30), Color("10192e"), 0.56, 0.0, 0.035)
		kit.orb(self, Vector3(x, 0.405, 1.87), Vector3(0.29, 0.15, 0.25), control_color, 0.24, 0.16)
		if not low: kit.box(self, Vector3(x, 0.49, 1.87), Vector3(0.68, 0.025, 0.035), Color("ffe5a3"), 0.55, 0.22, 0.008)
	
	# Suspended rafters and three practical colored lamps frame the active tabletop.
	if not low:
		for x in [-3.45, -1.15, 1.15, 3.45]:
			kit.bar(self, Vector3(x, 2.95, -2.0), Vector3(x, 3.52, -0.48), 0.045, Color("81513b"), 0.18)
		kit.bar(self, Vector3(-4.0, 3.45, -0.48), Vector3(4.0, 3.45, -0.48), 0.07, Color("e1b25d"), 0.63)
		kit.bar(self, Vector3(-4.0, 3.45, -0.48), Vector3(-3.3, 3.45, 1.92), 0.06, Color("704838"), 0.22)
		kit.bar(self, Vector3(4.0, 3.45, -0.48), Vector3(3.3, 3.45, 1.92), 0.06, Color("704838"), 0.22)
	kit.signboard(self, Vector3(0, 3.12, -0.31), "THE WORKSHOP  ·  FOUR ROOMS, ONE CREW", 0.28, Color("ffe7b3"))
	for x in [-2.9, 0.0, 2.9] if not low else [0.0]:
		var shade_color: Color = Color("69e2c5") if x < -1.0 else Color("f7c26d") if x < 1.0 else Color("bd9af0")
		kit.post(self, Vector3(x, 3.03, -0.29), 0.035, 0.56, Color("d8aa5e"), 0.55)
		kit.orb(self, Vector3(x, 2.72, -0.29), Vector3(0.34, 0.16, 0.30), shade_color, 0.08, 0.55)
	kit.light(self, Vector3(-2.9, 3.25, -0.1), Color("71e6c7"), 2.0, 5.5)
	kit.light(self, Vector3(0.0, 3.35, -0.1), Color("ffca75"), 2.35, 6.2)
	kit.light(self, Vector3(2.9, 3.22, -0.1), Color("b898f1"), 1.65, 5.0)
	
	var limit := 48 if low else 150
	var box_template: MeshInstance3D = kit.box(self, Vector3(0, -6, 0), Vector3.ONE, Color("ffffff"), 0.0, 0.0, 0.025)
	box_mesh = box_template.mesh
	box_template.hide()
	sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = 0.5
	sphere_mesh.height = 1.0
	sphere_mesh.radial_segments = 16 if low else 24
	sphere_mesh.rings = 8 if low else 12
	ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 0.40
	ring_mesh.outer_radius = 0.50
	ring_mesh.rings = 24 if low else 40
	ring_mesh.ring_segments = 6 if low else 8
	for i in limit:
		var part := MeshInstance3D.new()
		part.mesh = box_mesh
		part.material_override = kit.mat(PALETTE[i % PALETTE.size()], 0.16)
		part.position = Vector3(0, -7, 0)
		part.visible = false
		add_child(part)
		parts.append(part)
	

func _world_x(x: float) -> float:
	return (x / source_size.x - 0.5) * BOARD_WIDTH


func _world_z(y: float) -> float:
	return (y / source_size.y - 0.5) * BOARD_DEPTH


func _color(style: int) -> Color:
	return PALETTE[posmod(style, PALETTE.size())]


func _is_actor(kind: String) -> bool:
	return kind in ACTORS


func _actor_action(phase: String, kinds: Array, t: float) -> String:
	if phase == "finish": return "celebrate"
	if phase == "paused": return "idle"
	if "parcel" in kinds: return "reach"
	if "arrow" in kinds or "track" in kinds or "bridge" in kinds: return "run"
	if "gate" in kinds or "target" in kinds: return "reach"
	return "idle"


func _show_piece(index: int, row: Array, width: float, height: float, phase: String, t: float) -> bool:
	if row.size() != 8 or not row[0] is String: return false
	var kind: String = row[0]
	var x: float = float(row[1])
	var y: float = float(row[2])
	var item_width: float = maxf(0.015, float(row[3]) / width * BOARD_WIDTH)
	var item_depth: float = maxf(0.015, float(row[4]) / height * BOARD_DEPTH)
	var angle: float = float(row[5])
	var style: int = int(row[6])
	var layer: int = int(row[7])
	var point := Vector3(_world_x(x), BOARD_Y, _world_z(y))
	if _is_actor(kind):
		var direction := Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle)))
		var action := _actor_action(phase, [kind], t)
		kit.actor("zoo_performer_" + str(index), kind, point, direction, clampf(item_depth * 1.42, 0.93, 1.45), action, 0.0 if reduced else t, 0.72)
		return true
	if index >= parts.size(): return false
	var part := parts[index]
	var palette := _color(style)
	var height3d := 0.14
	var center_y := BOARD_Y + 0.08
	var mesh: Mesh = box_mesh
	if kind == "floor":
		height3d = 0.12
		center_y = -0.015
		palette = Color("2a3854")
	elif kind in ["building", "wall"]:
		height3d = 0.34
		center_y = BOARD_Y + 0.17
		palette = palette.darkened(0.11)
	elif kind in ["desk", "pedestal"]:
		height3d = 0.34
		center_y = BOARD_Y + 0.20
	elif kind in ["crate", "box", "block", "chair"]:
		height3d = minf(0.46, maxf(0.18, item_depth * 0.70))
		center_y = BOARD_Y + height3d * 0.50
	elif kind in ["platform", "bridge", "track", "tile", "grid", "target", "goal"]:
		height3d = 0.12
		center_y = BOARD_Y + 0.075
	elif kind in ["ring", "hoop", "portal"]:
		mesh = ring_mesh
		height3d = maxf(0.10, minf(item_depth, item_width) * 0.16)
		center_y = BOARD_Y + height3d
	elif kind in ["ball", "token", "coin", "gem", "star", "light", "sun", "moon", "eye", "paw", "heart", "shield", "pickup"]:
		mesh = sphere_mesh
		height3d = maxf(0.16, minf(0.58, maxf(item_width, item_depth) * 0.72))
		center_y = BOARD_Y + height3d * 0.62 + float(layer) * 0.045
	elif kind in ["arrow", "beam", "ray", "trail", "rail", "line"]:
		height3d = 0.045
		center_y = BOARD_Y + 0.075 + float(layer) * 0.035
		item_depth = maxf(0.035, item_depth)
	part.mesh = mesh
	part.material_override = kit.mat(palette, 0.20 if kind in ["ring", "hoop", "portal", "gem", "coin"] else 0.08, 0.12 if kind in ["light", "target", "goal"] else 0.0)
	part.position = Vector3(point.x, center_y, point.z)
	part.scale = Vector3(item_width, height3d, item_depth)
	part.rotation = Vector3.ZERO
	if mesh == ring_mesh:
		part.rotation.x = PI * 0.5
		part.rotation.z = deg_to_rad(angle)
	else:
		part.rotation.y = -deg_to_rad(angle)
	part.visible = true
	return true


func play(view: Dictionary, shot: Dictionary, t: float, dt: float) -> void:
	for part in parts: part.visible = false
	var size_value: Variant = view.get("size", [])
	var items: Variant = view.get("items", [])
	if not size_value is Array or size_value.size() != 2 or not items is Array:
		for part in parts: part.visible = false
		kit.finish()
		return
	if float(size_value[0]) <= 0.0 or float(size_value[1]) <= 0.0:
		for part in parts: part.visible = false
		kit.finish()
		return
	source_size = Vector2(float(size_value[0]), float(size_value[1]))
	current_variant = str(view.get("variant", "pipeline-main"))
	var phase: String = str(view.get("phase", "play"))
	var live_items: int = mini(items.size(), parts.size())
	var kinds: Array = []
	for row in items:
		if row is Array and row.size() == 8 and row[0] is String: kinds.append(row[0])
	kit.time_step(0.0 if reduced else t)
	actor_slots = 0
	var actor_kinds: Array = []
	for row_index in live_items:
		if not items[row_index] is Array: continue
		var row: Array = items[row_index]
		if row.size() == 8 and row[0] is String and _is_actor(row[0]):
			actor_kinds.append(row[0])
			var point := Vector3(_world_x(float(row[1])), BOARD_Y, _world_z(float(row[2])))
			var angle := deg_to_rad(float(row[5]))
			var direction := Vector3(cos(angle), 0.0, sin(angle))
			kit.actor("zoo_performer_" + str(actor_slots), row[0], point, direction, clampf(float(row[4]) / source_size.y * BOARD_DEPTH * 1.42, 0.93, 1.45), _actor_action(phase, kinds, t), 0.0 if reduced else t, 0.72)
			actor_slots += 1
		else:
			_show_piece(row_index, row, source_size.x, source_size.y, phase, t)
	if current_variant == "pipeline-main":
		var present: Dictionary = {}
		for slug in actor_kinds: present[slug] = true
		var crew := ["owl", "bear", "fox"]
		var crew_x := [-2.72, 0.0, 2.72]
		for i in crew.size():
			if present.has(crew[i]): continue
			var feet := Vector3(crew_x[i], BOARD_Y, 1.44)
			kit.actor("zoo_waiting_" + crew[i], crew[i], feet, Vector3(0.0, 0.0, -1.0), 0.78, "idle" if reduced else "wave", 0.0 if reduced else t, 0.45)
	for i in range(live_items, parts.size()):
		parts[i].visible = false
	kit.finish()
	

func at(uv: Vector2) -> Vector3:
	if not uv.is_finite(): return Vector3.INF
	return Vector3((uv.x - 0.5) * BOARD_WIDTH, BOARD_Y, (uv.y - 0.5) * BOARD_DEPTH)


func pick(uv: Vector2, force: bool) -> Vector2:
	if not uv.is_finite(): return Vector2(-1.0, -1.0)
	if not force and not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv): return Vector2(-1.0, -1.0)
	var hit: Vector3 = kit.intersect_y(uv, BOARD_Y)
	if not hit.is_finite(): return Vector2(-1.0, -1.0)
	var result := Vector2(hit.x / BOARD_WIDTH + 0.5, hit.z / BOARD_DEPTH + 0.5)
	if not force and not Rect2(Vector2.ZERO, Vector2.ONE).has_point(result): return Vector2(-1.0, -1.0)
	return result.clamp(Vector2.ZERO, Vector2.ONE)


func captions() -> Array:
	match current_variant:
		"raid-main": return ["Desk Raid", "Gather parts at both desks, then fit together.", "Owl Q/W/A/S + F; Bear U/I/J/K + L; P pauses."]
		"signal-main": return ["Signal Jam", "Read the signal, then confirm each matching room.", "Space switches view; 1–4 choose a room; P pauses."]
		"duel-main": return ["Deadline Duel", "Load the named desk, then stamp inside the gate.", "Fox 1–4 + Space; Bear Q/W/A/S + L; P pauses."]
		_: return ["Hot Potato Pipeline", "Carry each hot parcel to its marked workshop room.", "Arrows/WASD steer; 1–3 switch crew; Space handoff; Shift power."]
