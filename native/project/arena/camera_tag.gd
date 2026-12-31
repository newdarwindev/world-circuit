extends Node3D
## A spatial library chase built from the observed Camera Tag board.
## The board remains authoritative: actors, targets, blockers, and Owl's
## lens are positioned from its items on every presentation update.

const BOARD_SIZE := Vector2(960.0, 552.0)
const BOARD_SCALE := 0.014
const MAX_RAY := 760.0

var kit
var reduced := false
var root: Node3D
var sight: MeshInstance3D
var sight_material: ShaderMaterial
var lens_rig: Node3D
var flag_rig: Node3D
var anchor_rigs: Array[Node3D] = []
var goal_nodes: Array[Node3D] = []
var blockers: Array[Rect2] = []
var last_lion := Vector2(-10000.0, -10000.0)
var last_owl := Vector2(-10000.0, -10000.0)
var camera_anchor := Vector2(480.0, 516.0)
var lion_anchor := Vector2(480.0, 276.0)
var view_center := Vector3.ZERO
var camera_ready := false

func setup(host: Node, low: bool) -> void:
	kit = host
	reduced = low
	kit.sky(Color("101629"), Color("30394f"), Color("151923"))
	root = Node3D.new()
	root.name = "Camera Tag · Lantern Library"
	add_child(root)
	_build_room()
	_build_lens()
	_build_flag()
	_build_anchors()
	_build_sightline()

func _p(x: float, y: float, lift: float = 0.0) -> Vector3:
	return Vector3((x - BOARD_SIZE.x * 0.5) * BOARD_SCALE, lift, (y - BOARD_SIZE.y * 0.5) * BOARD_SCALE)

func _box(parent: Node, label: String, p: Vector3, size: Vector3, color: Color, metal: float = 0.0, glow: float = 0.0) -> MeshInstance3D:
	var item: MeshInstance3D = kit.box(parent, p, size, color, metal, glow)
	item.name = label
	return item

func _build_room() -> void:
	# A deep walnut raft and brass-edged parquet create a real, traversable room.
	_box(root, "Walnut foundation", Vector3(0, -0.34, 0), Vector3(14.9, 0.58, 9.9), Color("211c24"), 0.12)
	_box(root, "Inlaid playing floor", Vector3(0, -0.045, 0), Vector3(14.15, 0.10, 9.12), Color("4b382f"), 0.08)
	if not reduced:
		for i in 8:
			var x := -6.13 + float(i) * 1.75
			_box(root, "Parquet seam %02d" % i, Vector3(x, 0.012, 0), Vector3(0.018, 0.009, 8.94), Color("9c7248"), 0.52)
		for i in 6:
			var z := -3.70 + float(i) * 1.48
			_box(root, "Parquet cross seam %02d" % i, Vector3(0, 0.014, z), Vector3(13.75, 0.009, 0.018), Color("a27a50"), 0.48)
	_box(root, "Court runner · ink teal", Vector3(0.05, 0.026, 0.35), Vector3(8.2, 0.055, 5.75), Color("1f4043"), 0.03)
	if not reduced:
		_box(root, "Runner's gold welt", Vector3(0.05, 0.058, 0.35), Vector3(8.02, 0.018, 5.57), Color("c49a59"), 0.7)
		_box(root, "Runner's inset", Vector3(0.05, 0.073, 0.35), Vector3(7.88, 0.012, 5.43), Color("24484a"), 0.04)
	# The far end is a recessed observatory window; layered returns make depth legible.
	_box(root, "Window recess shadow", Vector3(0, 2.65, -4.46), Vector3(7.05, 4.78, 0.40), Color("111929"), 0.10)
	_box(root, "Night glass", Vector3(0, 2.76, -4.235), Vector3(6.10, 3.58, 0.06), Color("24435a"), 0.34, 0.12)
	_box(root, "Window lower reveal", Vector3(0, 0.96, -4.06), Vector3(6.68, 0.25, 0.48), Color("705238"), 0.62)
	_box(root, "Window upper reveal", Vector3(0, 4.56, -4.06), Vector3(6.68, 0.27, 0.48), Color("705238"), 0.62)
	for side in [-1.0, 1.0]:
		_box(root, "Window carved jamb", Vector3(side * 3.28, 2.76, -4.06), Vector3(0.28, 3.86, 0.48), Color("825d3a"), 0.60)
		_box(root, "Window gilt inner bead", Vector3(side * 3.08, 2.76, -4.01), Vector3(0.055, 3.55, 0.12), Color("d4ad67"), 0.76, 0.12)
	if not reduced:
		for i in 4:
			var x := -2.25 + float(i) * 1.50
			_box(root, "Window mullion", Vector3(x, 2.76, -4.04), Vector3(0.075, 3.55, 0.22), Color("9c774b"), 0.72)
		_box(root, "Moonlit horizon", Vector3(0, 1.75, -4.18), Vector3(6.00, 0.035, 0.02), Color("9ed4d7"), 0.10, 0.45)
		kit.orb(root, Vector3(2.14, 3.76, -4.15), Vector3(0.42, 0.42, 0.08), Color("f5d99b"), 0.04, 0.75)
	# Side galleries and cornices enclose the scene without obscuring play.
	_box(root, "Left gallery wall", Vector3(-7.12, 2.20, 0), Vector3(0.30, 4.45, 9.35), Color("282432"), 0.12)
	_box(root, "Right gallery wall", Vector3(7.12, 2.20, 0), Vector3(0.30, 4.45, 9.35), Color("282432"), 0.12)
	if not reduced:
		_box(root, "Left brass skirting", Vector3(-6.92, 0.22, 0), Vector3(0.08, 0.24, 9.05), Color("bd9253"), 0.72)
		_box(root, "Right brass skirting", Vector3(6.92, 0.22, 0), Vector3(0.08, 0.24, 9.05), Color("bd9253"), 0.72)
	# The source shelf footprints become actual bookcases and occluders.
	for shelf_x in [223.0, 737.0]:
		var p := _p(shelf_x, 196.0, 0.0)
		var side := -1.0 if shelf_x < 480.0 else 1.0
		_box(root, "Bookcase plinth", Vector3(p.x, 0.16, p.z), Vector3(2.324, 0.30, 0.896), Color("5a3a2b"), 0.20)
		_box(root, "Bookcase back", Vector3(p.x, 1.26, p.z - 0.388), Vector3(2.324, 2.18, 0.12), Color("352a2d"), 0.10)
		for y in [0.48, 1.08, 1.68, 2.28]:
			_box(root, "Bookcase shelf", Vector3(p.x, y, p.z), Vector3(2.324, 0.10, 0.896), Color("805937"), 0.48)
		for post_x in [-1.16, 1.16]:
			_box(root, "Bookcase stile", Vector3(p.x + post_x, 1.28, p.z), Vector3(0.14, 2.36, 0.896), Color("704a31"), 0.26)
		var volume_count := 7 if reduced else 13
		for n in volume_count:
			var bx := p.x - 1.03 + float(n) * (0.30 if reduced else 0.16)
			var height := 0.28 + float((n * 7 + int(shelf_x)) % 5) * 0.065
			var palette := [Color("9c5d48"), Color("d0a45c"), Color("3c7371"), Color("526389"), Color("a77870")]
			_box(root, "Leatherbound volume", Vector3(bx, 0.58 + height * 0.5, p.z + 0.06), Vector3(0.12, height, 0.48), palette[n % palette.size()], 0.12)
		if not reduced:
			# Small brass reading lamps warm each alcove.
			kit.post(root, Vector3(p.x + side * 0.80, 2.51, p.z + 0.18), 0.10, 0.10, Color("e8bc71"), 0.70, 0.60)
	# Source desk and two crates are modeled at the exact board footprints.
	var desk := _p(421.0, 300.5)
	_box(root, "Reading desk · leather top", Vector3(desk.x, 0.78, desk.z), Vector3(1.60, 0.17, 0.91), Color("765037"), 0.28)
	_box(root, "Desk writing inset", Vector3(desk.x, 0.875, desk.z), Vector3(1.18, 0.025, 0.57), Color("315557"), 0.06)
	for dx in [-0.68, 0.68]:
		for dz in [-0.35, 0.35]:
			_box(root, "Carved desk leg", Vector3(desk.x + dx, 0.40, desk.z + dz), Vector3(0.12, 0.76, 0.12), Color("62412e"), 0.20)
	_box(root, "Desk drawer", Vector3(desk.x, 0.58, desk.z - 0.32), Vector3(1.10, 0.20, 0.12), Color("996943"), 0.32)
	kit.orb(root, Vector3(desk.x + 0.34, 0.91, desk.z - 0.06), Vector3(0.12, 0.045, 0.09), Color("efcf88"), 0.42, 0.08)
	if not reduced:
		var atlas := _box(root, "Open atlas · ivory leaves", Vector3(desk.x - 0.31, 0.935, desk.z + 0.10), Vector3(0.48, 0.035, 0.34), Color("e3d4b4"), 0.02)
		atlas.rotation.y = -0.16
		var atlas_spine := _box(root, "Atlas gilt spine", Vector3(desk.x - 0.31, 0.957, desk.z + 0.10), Vector3(0.028, 0.008, 0.34), Color("b98b4e"), 0.54)
		atlas_spine.rotation.y = -0.16
		kit.orb(root, Vector3(desk.x - 0.55, 1.14, desk.z - 0.16), Vector3(0.30, 0.30, 0.30), Color("4e787b"), 0.34, 0.06)
		var globe_meridian: MeshInstance3D = kit.hoop(root, Vector3(desk.x - 0.55, 1.14, desk.z - 0.16), 0.17, 0.012, Color("d2ae68"), 0.68)
		globe_meridian.rotation.x = 0.40
	_build_crate(_p(609.0, 381.0), Vector2(110.0, 68.0), "Oak transit chest")
	_build_crate(_p(203.0, 397.0), Vector2(132.0, 64.0), "Mapmaker's case")
	var partition := _p(820.5, 375.5)
	_box(root, "Map cabinet screen · source wall", Vector3(partition.x, 0.78, partition.z), Vector3(0.94, 1.52, 1.39), Color("3e3030"), 0.22)
	_box(root, "Cabinet face", Vector3(partition.x, 0.82, partition.z + 0.715), Vector3(0.76, 1.22, 0.045), Color("735139"), 0.24)
	if not reduced:
		for y in [0.34, 0.70, 1.06, 1.42]:
			_box(root, "Cabinet brass rule", Vector3(partition.x, y, partition.z + 0.745), Vector3(0.70, 0.025, 0.035), Color("c7a465"), 0.72)
	# Three practicals create warm pools and a cool lens rim.
	kit.light(root, Vector3(-5.4, 4.0, -2.8), Color("f4c98e"), 2.8461538461538463, 7.4)
	kit.light(root, Vector3(5.2, 3.8, -2.5), Color("9ec4fa"), 2.3076923076923075, 7.0)
	kit.light(root, Vector3(0.0, 4.6, 3.9), Color("ffe0ae"), 1.7692307692307692, 6.2)
	if not reduced:
		for x in [-4.6, 4.6]:
			var pendant := Node3D.new()
			pendant.name = "Brass pendant lantern"
			pendant.position = Vector3(x, 4.10, 0.15)
			root.add_child(pendant)
			kit.bar(pendant, Vector3.ZERO, Vector3(0, 0.48, 0), 0.018, Color("806142"), 0.62)
			kit.hoop(pendant, Vector3(0, -0.03, 0), 0.30, 0.025, Color("c7a061"), 0.68, 0.44)
			kit.orb(pendant, Vector3(0, -0.04, 0), Vector3(0.30, 0.20, 0.30), Color("f3d59b"), 0.12, 1.05)
	kit.signboard(root, Vector3(0, 4.48, -3.83), "LANTERN LIBRARY  ·  CAMERA TAG", 0.34, Color("e7c789"))

func _build_crate(p: Vector3, source_size: Vector2, label: String) -> void:
	var size := Vector3(source_size.x * BOARD_SCALE, 0.74, source_size.y * BOARD_SCALE)
	_box(root, label + " · body", Vector3(p.x, 0.40, p.z), size, Color("845b38"), 0.16)
	if not reduced:
		for side in [-1.0, 1.0]:
			_box(root, label + " · brass strap", Vector3(p.x + side * size.x * 0.28, 0.41, p.z + size.z * 0.51), Vector3(0.055, 0.76, 0.04), Color("caa566"), 0.72)
	_box(root, label + " · lid", Vector3(p.x, 0.79, p.z), Vector3(size.x + 0.04, 0.10, size.z + 0.04), Color("a27042"), 0.20)

func _build_lens() -> void:
	lens_rig = Node3D.new()
	lens_rig.name = "Owl's mobile film lens"
	root.add_child(lens_rig)
	kit.post(lens_rig, Vector3(0, 0.40, 0), 0.055, 0.78, Color("536077"), 0.78)
	kit.post(lens_rig, Vector3(0, 0.82, 0), 0.26, 0.12, Color("aa7548"), 0.66)
	_box(lens_rig, "Camera body", Vector3(0, 1.18, 0), Vector3(0.68, 0.38, 0.44), Color("2e3b51"), 0.82)
	kit.orb(lens_rig, Vector3(0, 1.20, -0.25), Vector3(0.25, 0.25, 0.12), Color("71d8e2"), 0.54, 0.8)
	var lens_ring: MeshInstance3D = kit.hoop(lens_rig, Vector3(0, 1.20, -0.32), 0.18, 0.025, Color("d7b86d"), 0.76, 0.48)
	lens_ring.rotation.x = PI * 0.5
	for dx in [-0.30, 0.30]:
		kit.bar(lens_rig, Vector3(dx, 0.75, 0), Vector3(dx * 0.62, 0.05, 0.12), 0.035, Color("67738a"), 0.78)

func _build_flag() -> void:
	flag_rig = Node3D.new()
	flag_rig.name = "Source finish flag"
	root.add_child(flag_rig)
	kit.post(flag_rig, Vector3(0, 0.84, 0), 0.045, 1.68, Color("d7bb80"), 0.62)
	_box(flag_rig, "Gold pennant", Vector3(0.31, 1.38, 0), Vector3(0.63, 0.39, 0.055), Color("e9b85d"), 0.34, 0.38)
	kit.orb(flag_rig, Vector3(0, 1.71, 0), Vector3.ONE * 0.12, Color("f2d28a"), 0.58, 0.34)

func _build_anchors() -> void:
	for index in 2:
		var anchor := Node3D.new()
		anchor.name = "Source camera mount %02d" % index
		root.add_child(anchor)
		_box(anchor, "Anchor brass foot", Vector3(0, 0.08, 0), Vector3(0.52, 0.16, 0.52), Color("785b3d"), 0.66)
		kit.post(anchor, Vector3(0, 0.55, 0), 0.052, 0.82, Color("59667b"), 0.82)
		_box(anchor, "Anchor camera body", Vector3(0, 1.02, 0), Vector3(0.48, 0.28, 0.34), Color("33435c"), 0.78)
		if not reduced:
			kit.orb(anchor, Vector3(0, 1.02, -0.20), Vector3(0.18, 0.18, 0.10), Color("7ad5df"), 0.58, 0.6)
			var rim: MeshInstance3D = kit.hoop(anchor, Vector3(0, 1.02, -0.25), 0.12, 0.016, Color("d4b26a"), 0.74)
			rim.rotation.x = PI * 0.5
		anchor_rigs.append(anchor)

func _update_anchors(items: Array) -> void:
	var index := 0
	for row in items:
		if not row is Array or row.size() != 8 or row[0] != "camera" or int(row[7]) != 1:
			continue
		if index >= anchor_rigs.size():
			break
		var anchor := anchor_rigs[index]
		anchor.visible = true
		anchor.position = _p(float(row[1]), float(row[2]))
		anchor.rotation.y = deg_to_rad(-float(row[5]) - 90.0)
		index += 1
	for i in range(index, anchor_rigs.size()):
		anchor_rigs[i].hide()

func _build_sightline() -> void:
	sight = MeshInstance3D.new()
	sight.name = "Occluded camera sightline"
	sight_material = ShaderMaterial.new()
	sight_material.shader = preload("res://arena/camera_tag_sightline.gdshader")
	sight_material.set_shader_parameter("beam_color", Color("83e5eb", 0.55))
	sight.material_override = sight_material
	sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sight)

func _blocker_rects(items: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for row in items:
		if not row is Array or row.size() < 8 or String(row[0]) not in ["shelf", "desk", "crate", "wall"]:
			continue
		out.append(Rect2(Vector2(float(row[1]) - float(row[3]) * 0.5, float(row[2]) - float(row[4]) * 0.5), Vector2(float(row[3]), float(row[4]))))
	return out

func _ray_box(origin: Vector2, direction: Vector2, rect: Rect2) -> float:
	var near := 0.0
	var far := MAX_RAY
	for axis in 2:
		var o := origin[axis]
		var d := direction[axis]
		var low := rect.position[axis]
		var high := rect.position[axis] + rect.size[axis]
		if absf(d) < 0.00001:
			if o < low or o > high:
				return MAX_RAY
		else:
			var a := (low - o) / d
			var b := (high - o) / d
			if a > b:
				var swap := a
				a = b
				b = swap
			near = maxf(near, a)
			far = minf(far, b)
			if near > far:
				return MAX_RAY
	return maxf(near, 0.04) if near < MAX_RAY and far > 0.0 else MAX_RAY

func _beam_mesh(origin: Vector2, angle_degrees: float, t: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var samples := 8 if not reduced else 6
	var origin_world := _p(origin.x, origin.y, 1.24)
	for i in samples:
		var a0 := deg_to_rad(angle_degrees - 20.0 + 40.0 * float(i) / float(samples))
		var a1 := deg_to_rad(angle_degrees - 20.0 + 40.0 * float(i + 1) / float(samples))
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var reach0 := MAX_RAY
		var reach1 := MAX_RAY
		for blocker in blockers:
			reach0 = minf(reach0, _ray_box(origin, d0, blocker))
			reach1 = minf(reach1, _ray_box(origin, d1, blocker))
		var p0 := _p(origin.x + d0.x * reach0, origin.y + d0.y * reach0, 0.095)
		var p1 := _p(origin.x + d1.x * reach1, origin.y + d1.y * reach1, 0.095)
		st.set_color(Color(0.45, 0.88, 0.92, 0.36))
		st.add_vertex(origin_world)
		st.add_vertex(p0)
		st.add_vertex(p1)
	var mesh := st.commit()
	sight.mesh = mesh
	sight_material.set_shader_parameter("clock", t)

func _first(items: Array, kind: String, layer: int = -1) -> Array:
	for row in items:
		if row is Array and row.size() == 8 and row[0] == kind and (layer < 0 or int(row[7]) == layer):
			return row
	return []

func _add_goals(items: Array, t: float) -> void:
	var desired_count := 4 if reduced else 6
	while goal_nodes.size() < desired_count:
		var frame := Node3D.new()
		frame.name = "Gate arch %02d" % goal_nodes.size()
		root.add_child(frame)
		kit.post(frame, Vector3(-0.47, 0.66, 0), 0.065, 1.32, Color("d5ae68"), 0.64, 0.12)
		kit.post(frame, Vector3(0.47, 0.66, 0), 0.065, 1.32, Color("d5ae68"), 0.64, 0.12)
		_box(frame, "Gate lintel", Vector3(0, 1.32, 0), Vector3(1.02, 0.13, 0.14), Color("d5ae68"), 0.72, 0.12)
		var halo: Node3D = kit.hoop(frame, Vector3(0, 0.70, 0.02), 0.58, 0.035, Color("f4c873"), 0.54, 0.72)
		frame.set_meta("halo", halo)
		goal_nodes.append(frame)
	var found := 0
	for row in items:
		if not row is Array or row.size() != 8 or row[0] != "gate":
			continue
		if found >= goal_nodes.size():
			break
		var frame := goal_nodes[found]
		frame.visible = true
		frame.position = _p(float(row[1]), float(row[2]))
		var active := int(row[6]) == 3
		var pulse := 1.0 + (0.09 * (0.5 + 0.5 * sin(t * 4.2))) if active and not reduced else (1.0 if active else 0.94)
		frame.scale = Vector3.ONE * pulse
		var halo: Node3D = frame.get_meta("halo")
		halo.rotation = Vector3(PI * 0.5, t * 0.8 if not reduced else 0.0, 0)
		found += 1
	for i in range(found, goal_nodes.size()):
		goal_nodes[i].hide()

func _facing(degrees: float) -> Vector3:
	var angle := deg_to_rad(degrees)
	return Vector3(cos(angle), 0, sin(angle)).normalized()

func _action(shot: Dictionary, moving: bool) -> String:
	var pose := String(shot.get("pose", ""))
	if pose in ["reach", "wave", "celebrate", "stagger", "dash", "jump"]:
		return pose
	return "run" if moving else ("bow" if pose == "bow" else "idle")

func play(view: Dictionary, shot: Dictionary, t: float, dt: float) -> void:
	reduced = bool(kit.reduced)
	var items: Array = view.get("items", [])
	if items.is_empty():
		return
	blockers = _blocker_rects(items)
	var lion := _first(items, "lion", 2)
	var owl := _first(items, "owl", 2)
	var camera := _first(items, "camera", 2)
	if lion.size() != 8 or owl.size() != 8 or camera.size() != 8:
		return
	var lion_point := Vector2(float(lion[1]), float(lion[2]))
	var owl_point := Vector2(float(camera[1]), float(camera[2]))
	var lion_feet := _p(lion_point.x, lion_point.y + float(lion[4]) * 0.5, 0.0)
	var owl_feet := _p(owl_point.x, owl_point.y + float(owl[4]) * 0.5, 0.0)
	var lion_moving := last_lion.x > -9999.0 and lion_point.distance_to(last_lion) > 0.18
	var owl_moving := last_owl.x > -9999.0 and owl_point.distance_to(last_owl) > 0.18
	var owl_angle := float(camera[5])
	var lion_facing := Vector3(0, 0, -1)
	if lion_moving:
		lion_facing = Vector3(lion_point.x - last_lion.x, 0, lion_point.y - last_lion.y).normalized()
	kit.actor("camera-tag-lion", "lion", lion_feet, lion_facing, float(lion[4]) * BOARD_SCALE, _action(shot, lion_moving), t, 1.0)
	kit.actor("camera-tag-owl", "owl", owl_feet, _facing(owl_angle), float(owl[4]) * BOARD_SCALE, "reach" if owl_moving else "idle", t, 0.96)
	last_lion = lion_point
	last_owl = owl_point
	lion_anchor = lion_point
	camera_anchor = owl_point
	_add_goals(items, t)
	_update_anchors(items)
	var flag := _first(items, "flag")
	if flag.size() == 8:
		flag_rig.visible = true
		flag_rig.position = _p(float(flag[1]), float(flag[2]))
	else:
		flag_rig.hide()
	lens_rig.position = _p(owl_point.x, owl_point.y, 0.0)
	lens_rig.rotation.y = deg_to_rad(-owl_angle - 90.0)
	_beam_mesh(owl_point, owl_angle, t)
	# A gentle moving two-shot keeps pursuit readable while retaining the room.
	var separation := lion_feet.distance_to(owl_feet)
	var target := (lion_feet + owl_feet) * 0.5
	var desired := Vector3(target.x * 0.18, 7.4 + separation * 0.05, 10.8 + separation * 0.05)
	var focus := Vector3(target.x * 0.55, 0.45, target.z * 0.45)
	var blend := 1.0 - exp(-maxf(dt, 0.0) * 2.7) if camera_ready and dt > 0.0 else 1.0
	kit.lens.position = kit.lens.position.lerp(desired, blend)
	kit.lens.look_at(focus, Vector3.UP)
	kit.lens.fov = clampf(43.0 + separation * 0.35, 43.0, 50.0)
	camera_ready = true

func at(uv: Vector2) -> Vector3:
	return _p(uv.x * BOARD_SIZE.x, uv.y * BOARD_SIZE.y)

func pick(uv: Vector2, force: bool) -> Vector2:
	var bad := Vector2(-1, -1)
	if not uv.is_finite() or kit.lens == null:
		return bad
	if not force and not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
		return bad
	var pixel := uv * Vector2(kit.lens.get_viewport().size)
	var origin: Vector3 = kit.lens.project_ray_origin(pixel)
	var ray: Vector3 = kit.lens.project_ray_normal(pixel)
	if absf(ray.y) < 0.00001:
		return bad
	var world_hit: Vector3 = origin + ray * ((0.0 - origin.y) / ray.y)
	var local_hit := to_local(world_hit)
	var board_uv := Vector2(local_hit.x / (BOARD_SIZE.x * BOARD_SCALE) + 0.5, local_hit.z / (BOARD_SIZE.y * BOARD_SCALE) + 0.5)
	if not force and not Rect2(Vector2.ZERO, Vector2.ONE).has_point(board_uv):
		return bad
	return board_uv.clamp(Vector2.ZERO, Vector2.ONE)

func captions() -> Array:
	return ["Camera Tag · Lantern Library", "Dodge Owl's beam; cross the gates and reach the flag.", "Lion: WASD/arrows + Space · Owl: J/L aim, K switch lens."]
