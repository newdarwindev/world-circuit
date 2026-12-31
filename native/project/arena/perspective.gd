extends Node3D
## Perspective Break, staged as a walkable fold through the floating archive.
## The source board remains authoritative for every platform, bridge, gate and
## traveller cue; scenery supplies depth around those projected coordinates.

var kit
var reduced := false
var plane_depth := 14.0
var board_width := 12.0
var board_height := 5.0
var haze: ShaderMaterial
var platform_pool: Array[Dictionary] = []
var bridge_pool: Array[Dictionary] = []
var gate_pool: Array[Dictionary] = []
var light_motes: Array[MeshInstance3D] = []
var mote_origins: Array[Vector3] = []
var platform_mats: Dictionary = {}
var bridge_mats: Dictionary = {}

const ASPECT := 1200.0 / 500.0

func setup(host: Node, low: bool) -> void:
	kit = host
	reduced = low or bool(kit.reduced)
	if get_parent() == null:
		host.add_child(self)
	board_width = _visible_width() * 0.88 * tan(deg_to_rad(29.0)*.5)/tan(deg_to_rad(kit.lens.fov)*.5)
	board_height = board_width / ASPECT
	kit.lens.projection = Camera3D.PROJECTION_PERSPECTIVE
	kit.lens.fov = 29.0
	kit.lens.near = 0.06
	kit.lens.far = 64.0
	kit.lens.position = Vector3(0.0, 5.8, 21.0)
	kit.lens.look_at(Vector3(0.0, 0.2, 0.0), Vector3.UP)
	kit.sky(Color("#131429"), Color("#44345f"), Color("#101426"))
	kit.light(self, Vector3(-5.2, 5.6, -3.0), Color("#efadff"), 5.230769230769231, 14.0)
	kit.light(self, Vector3(5.1, 3.4, 1.0), Color("#75e7ff"), 3.3846153846153846, 11.0)
	kit.light(self, Vector3(0.0, 7.2, -8.0), Color("#ffcd86"), 4.0, 13.0)
	platform_mats = {
		"past": kit.mat(Color("#6e76a9"), 0.48, 0.34),
		"active": kit.mat(Color("#f4c782"), 0.35, 0.72),
		"future": kit.mat(Color("#96a5d5"), 0.42, 0.26),
		"shadow": kit.mat(Color("#252744"), 0.32, 0.06),
		"edge": kit.mat(Color("#ffe2a2"), 0.48, 0.95),
	}
	bridge_mats = {
		"align": kit.mat(Color("#d5a5ff"), 0.38, 0.72),
		"solid": kit.mat(Color("#75f4d5"), 0.32, 2.1),
		"grace": kit.mat(Color("#ffbd7d"), 0.24, 1.0),
		"dim": kit.mat(Color("#5f689a"), 0.25, 0.18),
	}
	_build_archive(low)
	_build_haze()
	_build_pools(12 if not low else 10, 2)
	_build_gate()
	_build_motes(12 if not low else 5)

func play(view: Dictionary, shot: Dictionary, t: float, dt: float) -> void:
	if kit == null:
		return
	reduced = bool(kit.reduced)
	kit.time_step(0.0 if reduced else t)
	if haze:
		haze.set_shader_parameter("motion", 0.0 if reduced else 1.0)
	var dims: Variant = view.get("size", [1200, 500])
	if not dims is Array or dims.size() != 2 or dims[0] <= 0 or dims[1] <= 0:
		_hide_play()
		return
	var w := float(dims[0])
	var h := float(dims[1])
	var items: Variant = view.get("items", [])
	if not items is Array:
		_hide_play()
		return
	var platform_index := 0
	var bridge_index := 0
	var gate_index := 0
	var platform_rows: Array[Dictionary] = []
	var owl_rows: Array[Array] = []
	for raw in items:
		if not raw is Array or raw.size() < 8 or not raw[0] is String:
			continue
		var row: Array = raw
		var kind: String = row[0]
		if kind == "platform" and platform_index < platform_pool.size():
			var sx: float = float(row[3]) / 178.0
			var sy := float(row[4]) / 44.0
			var anchor := _at_pixel(float(row[1]), float(row[2]), w, h)
			var slot: Dictionary = platform_pool[platform_index]
			var root: Node3D = slot.root
			root.global_transform = Transform3D(_screen_basis(), anchor)
			root.scale = Vector3(sx, 1.0, maxf(0.8, sy))
			root.visible = true
			var style := int(row[6])
			var shade := "past" if style == 1 else "active" if style == 3 else "future"
			(slot.deck as MeshInstance3D).material_override = platform_mats["active"] if style == 3 else platform_mats[shade]
			if slot.edge is MeshInstance3D:
				(slot.edge as MeshInstance3D).material_override = platform_mats["edge"] if style == 3 else platform_mats[shade]
			(slot.under as MeshInstance3D).material_override = platform_mats["shadow"]
			platform_rows.append({"x": float(row[1]), "y": float(row[2]), "w": float(row[3]), "h": float(row[4]), "anchor": anchor})
			platform_index += 1
		elif kind == "bridge" and bridge_index < bridge_pool.size():
			var angle := deg_to_rad(float(row[5]))
			var half := float(row[3]) * 0.5
			var off := Vector2(cos(angle), sin(angle)) * half
			var p0 := _at_pixel(float(row[1]) - off.x, float(row[2]) - off.y, w, h)
			var p1 := _at_pixel(float(row[1]) + off.x, float(row[2]) + off.y, w, h)
			var style := int(row[6])
			var shade := "solid" if style == 1 else "grace" if style == 2 else "align" if style == 3 else "dim"
			_set_bridge(bridge_pool[bridge_index], p0, p1, shade, float(row[4]) / 14.0)
			bridge_index += 1
		elif kind == "gate":
			if gate_index < gate_pool.size():
				_set_gate(gate_pool[gate_index], _at_pixel(float(row[1]), float(row[2]), w, h),
					float(row[3]) / 86.0, float(row[4]) / 100.0, int(row[6]), t)
				gate_index += 1
		elif kind == "owl":
			owl_rows.append(row)
	for i in range(platform_index, platform_pool.size()):
		(platform_pool[i].root as Node3D).hide()
	for i in range(bridge_index, bridge_pool.size()):
		(bridge_pool[i].root as Node3D).hide()
	for i in range(gate_index, gate_pool.size()):
		(gate_pool[i].root as Node3D).hide()
	for i in range(owl_rows.size()):
		var row: Array = owl_rows[i]
		var px := float(row[1]); var py := float(row[2]); var pw := float(row[3]); var ph := float(row[4])
		var feet := _at_pixel(px, py + ph * 0.5, w, h)
		var next: Vector3 = feet + kit.lens.global_transform.basis.x
		var nearest := INF
		for platform in platform_rows:
			var delta := absf(float(platform.x) - px)
			if delta < nearest:
				nearest = delta
				next = platform.anchor
		var facing: Vector3 = next - feet
		if facing.length_squared() < 0.0001:
			facing = kit.lens.global_transform.basis.x
		var action := _actor_action(shot, view)
		var scale_factor := maxf(0.62, ph / 85.0)
		kit.actor("perspective-owl-%d" % i, "owl", feet, facing, 0.78 * scale_factor, action, 0.0 if reduced else t, 1.0)
	_update_motes(t, dt, view.get("phase", "play"))
	kit.finish()

func pick(uv: Vector2, force: bool) -> Vector2:
	if kit == null or not uv.is_finite():
		return Vector2(-1, -1)
	var viewport_size: Vector2 = kit.lens.get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector2(-1, -1)
	var ray_origin: Vector3 = kit.lens.project_ray_origin(uv * viewport_size)
	var ray: Vector3 = kit.lens.project_ray_normal(uv * viewport_size)
	var normal: Vector3 = -kit.lens.global_transform.basis.z.normalized()
	var center := _plane_center()
	var denominator: float = ray.dot(normal)
	if absf(denominator) < 0.00001:
		return Vector2(-1, -1)
	var distance: float = (center - ray_origin).dot(normal) / denominator
	if distance <= 0.0:
		return Vector2(-1, -1)
	var hit: Vector3 = ray_origin + ray * distance
	var delta: Vector3 = hit - center
	var right: Vector3 = kit.lens.global_transform.basis.x.normalized()
	var up: Vector3 = kit.lens.global_transform.basis.y.normalized()
	var board_uv := Vector2(0.5 + delta.dot(right) / board_width, 0.5 - delta.dot(up) / board_height)
	if force:
		return board_uv.clamp(Vector2.ZERO, Vector2.ONE)
	if board_uv.x < 0.0 or board_uv.x > 1.0 or board_uv.y < 0.0 or board_uv.y > 1.0:
		return Vector2(-1, -1)
	return board_uv

func at(uv: Vector2) -> Vector3:
	if kit == null or not uv.is_finite():
		return Vector3.INF
	var center := _plane_center()
	var right: Vector3 = kit.lens.global_transform.basis.x.normalized()
	var up: Vector3 = kit.lens.global_transform.basis.y.normalized()
	return center + right * ((uv.x - 0.5) * board_width) + up * ((0.5 - uv.y) * board_height)

func captions() -> Array:
	return ["Perspective Break · The Floating Archive",
		"Align gold marks, hold SOLID, then cross four steps.",
		"A/D,←/→ turn; W/↑ hold; S/↓ ready; P pause; R retry; H hints; V split."]

func _visible_width() -> float:
	var viewport: Vector2 = kit.lens.get_viewport().get_visible_rect().size
	var aspect: float = viewport.x / maxf(viewport.y, 1.0)
	return 2.0 * plane_depth * tan(deg_to_rad(kit.lens.fov) * 0.5) * aspect

func _plane_center() -> Vector3:
	return kit.lens.global_position - kit.lens.global_transform.basis.z.normalized() * plane_depth

func _screen_basis() -> Basis:
	var lens_basis: Basis = kit.lens.global_transform.basis
	return Basis(lens_basis.x.normalized(), -lens_basis.z.normalized(), lens_basis.y.normalized()).orthonormalized()

func _at_pixel(x: float, y: float, w: float, h: float) -> Vector3:
	return at(Vector2(x / w, y / h))

func _build_archive(low: bool) -> void:
	var ink := Color("#15162d")
	var stone := Color("#292b50")
	var pale := Color("#756597")
	var gold := Color("#f4c982")
	var mint := Color("#81e8d7")
	var rear := Vector3(0.0, -0.1, -7.0)
	kit.box(self, rear + Vector3(0, 0, -0.9), Vector3(30, 20, 0.35), ink, 0.12, 0.08, 0.08)
	kit.box(self, Vector3(0, -5.4, -3.8), Vector3(34, 0.75, 18), Color("#191a38"), 0.28, 0.12, 0.12)
	# Tower shelves and their floating, jewel-toned book spines frame the play lane.
	for side in [-1.0, 1.0]:
		var sx: float = float(side) * 8.4
		kit.box(self, Vector3(sx, 1.0, -6.0), Vector3(4.1, 12.5, 0.75), stone, 0.25, 0.12, 0.12)
		for level in range(4 if low else 6):
			var shelf_y := -3.9 + level * 1.85
			kit.box(self, Vector3(sx, shelf_y, -5.35), Vector3(4.25, 0.13, 1.0), pale, 0.24, 0.17, 0.035)
			if not low:
				for book in range(4):
					var bw := 0.34 + float((book + level) % 3) * 0.10
					var bx: float = sx - 1.35 + float(book) * 0.9
					var bh := 0.72 + float((book * 3 + level) % 4) * 0.22
					var hue: Color = [Color("#8264bb"), Color("#cd8a72"), Color("#57b5ab"), Color("#e5bc79")][(book + level) % 4]
					kit.box(self, Vector3(bx, shelf_y + 0.12 + bh * 0.5, -5.68), Vector3(bw, bh, 0.22), hue, 0.12, 0.12, 0.035)
	# Tall nested arches, a central moon-window and lifted gallery wings create depth.
	for ring_index in range(3):
		var ring: MeshInstance3D = kit.hoop(self, Vector3(0, 1.55 + ring_index * 0.2, -8.0 - ring_index * 0.55),
			5.6 - ring_index * 0.62, 0.12 if ring_index == 0 else 0.065,
			gold if ring_index == 0 else pale, 0.28, 0.35 if ring_index == 0 else 0.12)
		ring.rotation.x = PI * 0.5
		ring.scale.z = 1.32
	for side in [-1.0, 1.0]:
		var x: float = float(side) * 5.55
		kit.bar(self, Vector3(x, -4.4, -4.5), Vector3(x, 6.8, -7.0), 0.22, pale, 0.35, 0.18)
		kit.bar(self, Vector3(x, 6.8, -7.0), Vector3(0, 8.5, -8.0), 0.18, gold, 0.38, 0.4)
		for balcony in range(2):
			var y := -2.8 + balcony * 2.35
			var z := -3.7 - balcony * 0.65
			kit.box(self, Vector3(x * 0.73, y, z), Vector3(4.2, 0.24, 2.1), stone, 0.32, 0.24, 0.12)
			kit.box(self, Vector3(x * 0.73, y + 0.19, z + 0.08), Vector3(3.9, 0.12, 1.9), pale, 0.42, 0.33, 0.04)
		# Long chains of warm lanterns hang at different depths for parallax.
		for lamp in range(3 if low else 5):
			var lx: float = float(side) * (3.1 + float(lamp) * 1.08)
			var ly := 5.2 - float((lamp + 1) % 3) * 0.74
			var lz := -4.3 - float(lamp % 2) * 1.1
			if not low:
				kit.bar(self, Vector3(lx, ly + 0.75, lz), Vector3(lx, ly, lz), 0.025, gold, 0.2, 0.2)
			kit.orb(self, Vector3(lx, ly - 0.10, lz), Vector3(0.23, 0.32, 0.23), gold, 0.15, 1.5)
	# A floating reading stair sits in front of the wall, well behind the live route.
	for step in range(5):
		var x := -4.2 + step * 2.1
		var y := -3.8 + step * 0.68
		var z := -2.4 - step * 0.56
		kit.box(self, Vector3(x, y, z), Vector3(1.9, 0.24, 1.15), Color("#383450"), 0.34, 0.18, 0.06)
		if not low:
			kit.box(self, Vector3(x, y + 0.17, z), Vector3(1.72, 0.08, 1.0), Color("#d0a67e"), 0.42, 0.42, 0.025)
	# Small lens glyphs anchor the distant room without covering route cues.
	for j in range(6 if low else 17):
		var x := -10.2 + float((j * 37) % 204) * 0.1
		var y := 1.1 + float((j * 23) % 110) * 0.055
		var z := -9.2 + float(j % 3) * 0.55
		kit.orb(self, Vector3(x, y, z), Vector3(0.07, 0.07, 0.07), mint, 0.1, 1.3)

func _build_haze() -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(32.0, 18.0)
	plane.mesh = mesh
	plane.rotation.x = PI * 0.5
	plane.position = Vector3(0.0, 1.5, -10.0)
	haze = ShaderMaterial.new()
	haze.shader = preload("res://arena/perspective_haze.gdshader")
	haze.set_shader_parameter("motion", 0.0 if reduced else 1.0)
	plane.material_override = haze
	add_child(plane)

func _build_pools(platform_count: int, bridge_count: int) -> void:
	for _i in platform_count:
		var root := Node3D.new()
		add_child(root)
		var under: MeshInstance3D = kit.box(root, Vector3(0, -0.34, 0), Vector3(1.72, 0.68, 0.46), Color("#252744"), 0.28, 0.08, 0.18)
		var deck: MeshInstance3D = kit.box(root, Vector3(0, -0.09, 0), Vector3(1.60, 0.18, 0.40), Color("#e6bd83"), 0.48, 0.3, 0.05)
		var edge: MeshInstance3D = null
		if not reduced:
			edge = kit.box(root, Vector3(0, 0.025, 0), Vector3(1.53, 0.055, 0.36), Color("#ffe2a2"), 0.38, 0.6, 0.025)
		platform_pool.append({"root": root, "under": under, "deck": deck, "edge": edge})
	for _i in bridge_count:
		var root := Node3D.new()
		add_child(root)
		var core_mesh := CylinderMesh.new()
		core_mesh.height = 1.0
		core_mesh.top_radius = 0.055
		core_mesh.bottom_radius = 0.065
		core_mesh.radial_segments = 12
		var core := MeshInstance3D.new()
		core.mesh = core_mesh
		root.add_child(core)
		var rails: Array[MeshInstance3D] = []
		for side in [-1.0, 1.0]:
			var rail_mesh := CylinderMesh.new()
			rail_mesh.height = 1.0
			rail_mesh.top_radius = 0.018
			rail_mesh.bottom_radius = 0.018
			rail_mesh.radial_segments = 8
			var rail := MeshInstance3D.new()
			rail.mesh = rail_mesh
			root.add_child(rail)
			rails.append(rail)
		var marks: Array[MeshInstance3D] = []
		for _mark in 2:
			var ring: MeshInstance3D = kit.hoop(root, Vector3.ZERO, 0.085, 0.016, Color("#e5ffff"), 0.35, 1.4)
			ring.rotation.x = PI * 0.5
			marks.append(ring)
			if not reduced:
				kit.orb(root, Vector3.ZERO, Vector3(0.14, 0.14, 0.14), Color("#c7f7ff"), 0.1, 1.4)
		bridge_pool.append({"root": root, "core": core, "rails": rails, "marks": marks})

func _build_gate() -> void:
	for _i in 2:
		var root := Node3D.new()
		add_child(root)
		var ring: MeshInstance3D = kit.hoop(root, Vector3.ZERO, 0.36, 0.07, Color("#f8d38b"), 0.42, 1.4)
		ring.rotation.x = PI * 0.5
		ring.scale.z = 1.16
		kit.box(root, Vector3(-0.43, 0.0, 0.0), Vector3(0.10, 0.42, 1.0), Color("#5b4c76"), 0.48, 0.55, 0.05)
		kit.box(root, Vector3(0.43, 0.0, 0.0), Vector3(0.10, 0.42, 1.0), Color("#5b4c76"), 0.48, 0.55, 0.05)
		kit.orb(root, Vector3(0.0, 0.0, -0.04), Vector3(0.34, 0.10, 0.78), Color("#987ad9"), 0.18, 0.8)
		gate_pool.append({"root": root, "ring": ring})
		root.hide()

func _build_motes(count: int) -> void:
	for i in count:
		var mote: MeshInstance3D = kit.orb(self, Vector3(-8.0 + float(i % 6) * 3.2, 2.0 + float(i % 4) * 0.82, -2.1 - float(i % 3) * 1.2),
			Vector3(0.10, 0.10, 0.10), Color("#b8f6ed"), 0.08, 1.25)
		light_motes.append(mote)
		mote_origins.append(mote.position)

func _set_bridge(slot: Dictionary, a: Vector3, b: Vector3, shade: String, fullness: float) -> void:
	var root: Node3D = slot.root
	root.show()
	var delta := b - a
	var length := delta.length()
	if length < 0.01:
		root.hide()
		return
	var direction := delta / length
	var rotation := Quaternion(Vector3.UP, direction)
	var center := (a + b) * 0.5
	var core: MeshInstance3D = slot.core
	core.global_transform = Transform3D(Basis(rotation), center)
	var thickness := maxf(0.2, fullness)
	core.scale = Vector3(thickness, length, thickness)
	core.material_override = bridge_mats[shade]
	var side_axis: Vector3 = kit.lens.global_transform.basis.x.normalized() * 0.19
	var rails: Array = slot.rails
	for i in 2:
		var offset: Vector3 = side_axis if i == 0 else -side_axis
		var rail: MeshInstance3D = rails[i]
		rail.global_transform = Transform3D(Basis(rotation), center + offset)
		rail.scale = Vector3(thickness, length, thickness)
		rail.visible = shade == "solid" or shade == "grace"
		rail.material_override = bridge_mats[shade]
	var marks: Array = slot.marks
	for i in 2:
		var mark: MeshInstance3D = marks[i]
		mark.global_transform = Transform3D(_screen_basis() * Basis(Vector3.RIGHT, PI * 0.5), a if i == 0 else b)
		mark.scale = Vector3.ONE * (1.0 if shade == "solid" else 0.75)
		mark.material_override = bridge_mats[shade]
		mark.show()

func _set_gate(slot: Dictionary, position: Vector3, width_scale: float, height_scale: float, style: int, t: float) -> void:
	var root: Node3D = slot.root
	var twist := Basis(Vector3.UP, sin(t * 0.32) * 0.025) if not reduced and style == 3 else Basis.IDENTITY
	root.global_transform = Transform3D(_screen_basis() * twist, position)
	root.scale = Vector3(maxf(0.5, width_scale), maxf(0.8, width_scale), maxf(0.5, height_scale))
	var ring: MeshInstance3D = slot.ring
	ring.scale.z = 1.16 * maxf(0.5, height_scale) / maxf(0.8, width_scale)
	root.show()

func _actor_action(shot: Dictionary, view: Dictionary) -> String:
	if view.get("phase", "") == "finish":
		return "celebrate"
	match str(shot.get("pose", "")):
		"reach": return "reach"
		"mimic": return "reach"
		"present": return "wave"
		"stagger": return "stagger"
		_: return "idle"

func _update_motes(t: float, dt: float, phase: Variant) -> void:
	var active: bool = not reduced and dt > 0.0 and phase == "play"
	for i in light_motes.size():
		var mote := light_motes[i]
		if active:
			mote.position = mote_origins[i] + Vector3(0.0, sin(t * 0.7 + i * 1.9) * 0.12, 0.0)
		else:
			mote.position = mote_origins[i]

func _hide_play() -> void:
	for slot in platform_pool:
		(slot.root as Node3D).hide()
	for slot in bridge_pool:
		(slot.root as Node3D).hide()
	for slot in gate_pool:
		(slot.root as Node3D).hide()
	if kit != null:
		kit.finish()
