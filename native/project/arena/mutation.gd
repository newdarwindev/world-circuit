extends Node3D
## A perspective clockwork workshop built only from the authoritative board readout.

const PORTAL_SHADER: Shader = preload("res://arena/mutation_portal.gdshader")
const WORLD_HEIGHT := 6.25
const BOARD_Z := 0.0
const PALETTE := [
	Color("#171a33"), Color("#61e8ca"), Color("#fa8c62"), Color("#ffce69"), Color("#8de5ff"),
	Color("#e781bd"), Color("#9c8be8"), Color("#f5ecd4"), Color("#ef5668"), Color("#a8d879")
]
const ROOM_NAMES := {
	"parcel-pinball": "Parcel Pinball",
	"lantern-relay": "Lantern Relay",
	"bridge-parade": "Bridge Parade",
	"stack-garden": "Stack Garden"
}
const OBJECTIVES := {
	"parcel-pinball": "Launch six parcels into gates with matching shapes.",
	"lantern-relay": "Light all five matching lamps before their glow fades.",
	"bridge-parade": "Cross four star lanes; striped steps jump farther.",
	"stack-garden": "Fill all four planters to their marked height."
}
const CONTROLS := {
	"parcel-pinball": "Left/Right aim · Space or Launch · P pause · R retry",
	"lantern-relay": "Left/Right move · Space or Light · P pause · R retry",
	"bridge-parade": "Left/Right choose lane · Space or Step · P pause · R retry",
	"stack-garden": "Left/Right nudge crane · Space or Drop · P pause · R retry"
}

var kit
var low_quality := false
var board_size := Vector2(800.0, 500.0)
var active_variant := ""
var item_pool: Array[Dictionary] = []
var actor_nodes: Dictionary = {}
var prior_positions: Dictionary = {}
var scene_root := Node3D.new()
var gears: Array[Node3D] = []
var owl_fallbacks: Dictionary = {}
var launcher: Node3D

func setup(host:Node, low:bool)->void:
	kit = host
	low_quality = low
	add_child(scene_root)
	kit.sky(Color("#121830"), Color("#6e3f56"), Color("#1c2630"))
	kit.lens.position = Vector3(0.30, 1.05, 11.45)
	kit.lens.fov = 39.0
	kit.lens.near = 0.06
	kit.lens.far = 90.0
	kit.lens.look_at(Vector3(0.0, -0.02, 0.0), Vector3.UP)
	_build_workshop()
	_build_clockwork()
	_build_lamps()
	_build_launcher()

func _scale_for_board()->float:
	return WORLD_HEIGHT / maxf(1.0, board_size.y)

func _point(x:float, y:float, depth:float = BOARD_Z)->Vector3:
	var k := _scale_for_board()
	return Vector3((x - board_size.x * 0.5) * k, (board_size.y * 0.5 - y) * k, depth)

func _extent(width:float, height:float, depth:float)->Vector3:
	var k := _scale_for_board()
	return Vector3(maxf(0.008, width * k), maxf(0.008, height * k), maxf(0.025, depth))

func _color(style:int)->Color:
	return PALETTE[clampi(style, 0, PALETTE.size() - 1)]

func _box(parent:Node, p:Vector3, d:Vector3, color:Color, metal:=0.0, glow:=0.0, bevel:=0.035)->MeshInstance3D:
	var node:MeshInstance3D = kit.box(parent, p, d, color, metal, glow, bevel)
	return node

func _orb(parent:Node, p:Vector3, d:Vector3, color:Color, metal:=0.0, glow:=0.0)->MeshInstance3D:
	var node:MeshInstance3D = kit.orb(parent, p, d, color, metal, glow)
	return node

func _bar(parent:Node, a:Vector3, b:Vector3, radius:float, color:Color, metal:=0.0, glow:=0.0)->MeshInstance3D:
	var node:MeshInstance3D = kit.bar(parent, a, b, radius, color, metal, glow)
	return node

func _build_workshop()->void:
	var night := Color("#14162b")
	var walnut := Color("#4b2d36")
	var edge := Color("#b57950")
	var brass := Color("#e1b66d")
	_box(scene_root, Vector3(0.0, 0.0, -1.45), Vector3(12.5, 8.1, 0.42), night, 0.18, 0.02, 0.13)
	_box(scene_root, Vector3(0.0, 0.0, -1.13), Vector3(11.8, 7.45, 0.38), walnut, 0.38, 0.0, 0.12)
	_box(scene_root, Vector3(0.0, 0.0, -0.88), Vector3(11.25, 7.05, 0.32), Color("#18223a"), 0.31, 0.05, 0.10)
	_box(scene_root, Vector3(0.0, -3.82, -0.28), Vector3(13.1, 0.54, 6.2), Color("#4a2c32"), 0.12, 0.0, 0.11)
	_box(scene_root, Vector3(0.0, -3.51, 0.02), Vector3(12.65, 0.14, 4.9), Color("#bf8358"), 0.2, 0.0, 0.035)
	if low_quality:
		_box(scene_root, Vector3(0.0, 0.0, -0.48), Vector3(10.75, 6.62, 0.14), Color("#202641"), 0.24, 0.02, 0.07)
		for side in [-1.0, 1.0]:
			_box(scene_root, Vector3(side * 5.30, 0.0, 0.03), Vector3(0.18, 6.48, 0.22), Color("#a06a4e"), 0.42, 0.02, 0.05)
		for y in [-3.16, 3.16]:
			_box(scene_root, Vector3(0.0, y, 0.03), Vector3(10.48, 0.16, 0.22), Color("#a06a4e"), 0.42, 0.02, 0.05)
		return
	for side in [-1.0, 1.0]:
		var x:float = side * 5.56
		_box(scene_root, Vector3(x, 0.0, -0.48), Vector3(0.22, 6.75, 0.44), edge, 0.58, 0.01, 0.075)
		_box(scene_root, Vector3(x - side * 0.16, 0.0, -0.20), Vector3(0.055, 6.45, 0.10), brass, 0.78, 0.06, 0.018)
		_box(scene_root, Vector3(x - side * 0.30, 1.55, -1.13), Vector3(0.88, 0.16, 0.52), Color("#87503e"), 0.22, 0.0, 0.04)
		_box(scene_root, Vector3(x - side * 0.30, 0.42, -1.13), Vector3(0.88, 0.16, 0.52), Color("#87503e"), 0.22, 0.0, 0.04)
		for row in range(1):
			for book in range(3):
				var bx:float = x - side * (0.18 + book * 0.17)
				var by := 1.74 - row * 1.12
				var h := 0.38 + float((book + row) % 3) * 0.10
				var book_color:Color = [Color("#87604e"), Color("#5a577c"), Color("#3d7772"), Color("#a45a56")][(book + row * 2) % 4]
				_box(scene_root, Vector3(bx, by, -0.78), Vector3(0.105, h, 0.37), book_color, 0.18, 0.0, 0.018)
				_box(scene_root, Vector3(bx, by - h * 0.31, -0.575), Vector3(0.11, 0.018, 0.012), brass, 0.5, 0.0, 0.005)
	for beam_y in [-3.25, 3.30]:
		_box(scene_root, Vector3(0.0, beam_y, -0.32), Vector3(11.35, 0.24, 0.42), edge, 0.42, 0.0, 0.075)
		_box(scene_root, Vector3(0.0, beam_y + (0.12 if beam_y > 0.0 else -0.12), -0.095), Vector3(11.05, 0.035, 0.075), brass, 0.84, 0.04, 0.012)
	for x in [-4.75, -3.90, 3.90, 4.75]:
		var nail:MeshInstance3D = _orb(scene_root, Vector3(x, 3.30, 0.03), Vector3(0.075, 0.075, 0.052), Color("#ffe0a4"), 0.84, 0.08)
		nail.rotation.z = 0.3 if x > 0.0 else -0.3
	# The board face is a fixed piece of the instrument, not an alternate image.
	_box(scene_root, Vector3(0.0, 0.0, -0.48), Vector3(10.75, 6.62, 0.14), Color("#202641"), 0.24, 0.025, 0.085)
	for side in [-1.0, 1.0]:
		var sx:float = side * 5.30
		_box(scene_root, Vector3(sx, 0.0, 0.03), Vector3(0.20, 6.52, 0.26), Color("#754947"), 0.55, 0.025, 0.065)
		_box(scene_root, Vector3(sx - side * 0.13, 0.0, 0.18), Vector3(0.044, 6.20, 0.06), brass, 0.85, 0.08, 0.014)
	for y in [-3.16, 3.16]:
		_box(scene_root, Vector3(0.0, y, 0.03), Vector3(10.48, 0.18, 0.26), Color("#754947"), 0.55, 0.025, 0.065)
		_box(scene_root, Vector3(0.0, y - signf(y) * 0.13, 0.18), Vector3(10.30, 0.044, 0.06), brass, 0.85, 0.08, 0.014)
	# Small unlettered brass inlays evoke a ruled playfield without inventing UI.
	for i in range(1, 8):
		var gx := -4.85 + i * 1.385
		_box(scene_root, Vector3(gx, -0.12, -0.085), Vector3(0.014, 4.90, 0.012), Color("#827a9e"), 0.48, 0.015, 0.004)
	for i in range(1, 6):
		var gy := -2.62 + i * 0.875
		_box(scene_root, Vector3(0.0, gy, -0.085), Vector3(9.65, 0.014, 0.012), Color("#827a9e"), 0.48, 0.015, 0.004)

func _build_gear(center:Vector3, radius:float, tooth_count:int, color:Color, reverse:bool)->Node3D:
	var rotor := Node3D.new()
	rotor.position = center
	scene_root.add_child(rotor)
	var hoop:MeshInstance3D = kit.hoop(rotor, Vector3.ZERO, radius, 0.075, color, 0.74, 0.10)
	hoop.rotation.x = PI * 0.5
	var inner:MeshInstance3D = kit.hoop(rotor, Vector3(0.0, 0.0, 0.035), radius * 0.74, 0.026, Color("#4a5368"), 0.82, 0.0)
	inner.rotation.x = PI * 0.5
	for i in range(tooth_count):
		var a := TAU * float(i) / float(tooth_count)
		var p := Vector3(cos(a) * radius * 0.90, sin(a) * radius * 0.90, 0.03)
		var tooth:MeshInstance3D = _box(rotor, p, Vector3(0.13, 0.24, 0.15), color, 0.78, 0.06, 0.025)
		tooth.rotation.z = a
		if i % 2 == 0:
			_bar(rotor, Vector3.ZERO, Vector3(cos(a) * radius * 0.68, sin(a) * radius * 0.68, 0.055), 0.033, Color("#d7a96c"), 0.78, 0.02)
	var hub:MeshInstance3D = _orb(rotor, Vector3(0.0, 0.0, 0.13), Vector3(0.25, 0.25, 0.18), Color("#e5c17a"), 0.82, 0.08)
	hub.rotation.z = 0.25
	rotor.set_meta("reverse", reverse)
	gears.append(rotor)
	return rotor

func _build_clockwork()->void:
	if low_quality:
		_build_gear(Vector3(-5.12, 0.78, -0.73), 0.48, 6, Color("#bd8154"), false)
		return
	_build_gear(Vector3(-5.12, 0.78, -0.73), 0.60, 10, Color("#bd8154"), false)
	_build_gear(Vector3(5.12, 0.78, -0.73), 0.60, 10, Color("#bd8154"), true)
	for side in [-1.0, 1.0]:
		var x:float = side * 4.88
		var y := -2.40
		_bar(scene_root, Vector3(x, y - 0.38, 0.10), Vector3(x, y + 0.38, 0.10), 0.038, Color("#c28a5b"), 0.55)
		_box(scene_root, Vector3(x, y, 0.10), Vector3(0.44, 0.12, 0.30), Color("#442c3a"), 0.62, 0.0, 0.04)
		var dial:MeshInstance3D = kit.hoop(scene_root, Vector3(x, y, 0.28), 0.20, 0.027, Color("#e2b765"), 0.76, 0.06)
		dial.rotation.x = PI * 0.5

func _build_lamps()->void:
	var warm:OmniLight3D = kit.light(scene_root, Vector3(0.0, 2.7, 2.5), Color("#ffd19a"), 2.3, 8.2)
	warm.shadow_enabled = false
	if low_quality:
		return
	var mint:OmniLight3D = kit.light(scene_root, Vector3(-4.15, 1.6, 1.8), Color("#73e8d1"), 1.15, 5.8)
	mint.shadow_enabled = false
	var rose:OmniLight3D = kit.light(scene_root, Vector3(4.15, 1.6, 1.8), Color("#e98db3"), 0.88, 5.6)
	rose.shadow_enabled = false
	for side in [-1.0, 1.0]:
		var x:float = side * 4.62
		_bar(scene_root, Vector3(x, 2.85, -0.65), Vector3(x, 2.35, -0.65), 0.026, Color("#bc8656"), 0.66)
		var bulb:MeshInstance3D = _orb(scene_root, Vector3(x, 2.28, -0.61), Vector3(0.24, 0.32, 0.24), Color("#ffd99b"), 0.12, 1.0)
		bulb.rotation.z = 0.16 * side

func _build_launcher()->void:
	launcher = Node3D.new()
	launcher.name = "ParcelSpringLauncher"
	scene_root.add_child(launcher)
	var x := 0.0
	for i in range(7):
		if low_quality and i > 2:continue
		var y := -1.38 - i * 0.115
		var coil:MeshInstance3D = kit.hoop(launcher, Vector3(x, y, 0.60), 0.105, 0.017, Color("#f1c877"), 0.86, 0.13)
		coil.rotation.z = float(i) * 0.11
	_bar(launcher, Vector3(x - 0.11, -1.38, 0.55), Vector3(x - 0.11, -2.08, 0.55), 0.016, Color("#b77b51"), 0.74)
	_bar(launcher, Vector3(x + 0.11, -1.38, 0.55), Vector3(x + 0.11, -2.08, 0.55), 0.016, Color("#b77b51"), 0.74)
	_box(launcher, Vector3(x, -2.12, 0.61), Vector3(0.42, 0.13, 0.19), Color("#30223a"), 0.72, 0.04, 0.035)
	var cap:MeshInstance3D = _orb(launcher, Vector3(x, -1.34, 0.61), Vector3(0.16, 0.13, 0.12), Color("#ffe1a0"), 0.62, 0.18)
	cap.rotation.z = 0.2

func _clear_items()->void:
	for entry in item_pool:
		var node:Node3D = entry.get("root")
		if is_instance_valid(node):node.queue_free()
	item_pool.clear()
	prior_positions.clear()
	active_variant = ""

func _item_root(kind:String, row:Array, slot:int)->Dictionary:
	var root := Node3D.new()
	root.name = "MutationItem_%03d" % slot
	scene_root.add_child(root)
	var parts:Array[MeshInstance3D] = []
	var d := _extent(float(row[3]), float(row[4]), 0.24)
	var style := int(row[6])
	var color := _color(style)
	if kind in ["floor", "wall"]:
		var back:MeshInstance3D = _box(root, Vector3.ZERO, Vector3(d.x, d.y, 0.20), color.darkened(0.25), 0.25, 0.02, 0.07)
		parts.append(back)
	elif kind == "gate":
		var housing:MeshInstance3D = _box(root, Vector3(0.0, 0.0, -0.015), Vector3(d.x * 0.90, d.y * 0.94, 0.34), Color("#25203c"), 0.62, 0.02, 0.11)
		parts.append(housing)
		var backing:MeshInstance3D = _box(root, Vector3(0.0, 0.0, 0.165), Vector3(d.x * 0.70, d.y * 0.72, 0.10), color.darkened(0.56), 0.28, 0.04, 0.07)
		parts.append(backing)
		var ring:MeshInstance3D = kit.hoop(root, Vector3(0.0, 0.0, 0.27), minf(d.x, d.y) * 0.345, 0.075, color, 0.74, 0.7)
		ring.rotation.x = PI * 0.5
		parts.append(ring)
		var portal := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(minf(d.x, d.y) * 0.62, minf(d.x, d.y) * 0.62)
		portal.mesh = quad
		portal.position.z = 0.235
		var surface := ShaderMaterial.new()
		surface.shader = PORTAL_SHADER
		surface.set_shader_parameter("accent", color)
		surface.set_shader_parameter("clock_seconds", 0.0)
		portal.material_override = surface
		portal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(portal)
		parts.append(portal)
		var bolt:MeshInstance3D = _orb(root, Vector3(0.0, d.y * 0.39, 0.33), Vector3(0.10, 0.10, 0.065), Color("#f7e3bc"), 0.82, 0.12)
		parts.append(bolt)
	elif kind == "parcel":
		var body:MeshInstance3D = _box(root, Vector3(0.0, 0.0, 0.04), Vector3(d.x * 0.78, d.y * 0.76, 0.33), color, 0.35, 0.14, 0.075)
		parts.append(body)
		parts.append(_box(root, Vector3(0.0, 0.0, 0.225), Vector3(d.x * 0.34, d.y * 0.84, 0.045), Color("#fff0cd"), 0.28, 0.10, 0.018))
		parts.append(_box(root, Vector3(0.0, 0.0, 0.228), Vector3(d.x * 0.85, d.y * 0.22, 0.047), Color("#fff0cd"), 0.28, 0.10, 0.018))
		var seal:MeshInstance3D = _orb(root, Vector3(0.0, 0.0, 0.27), Vector3(d.x * 0.24, d.x * 0.24, 0.09), color.lightened(0.25), 0.28, 0.25)
		parts.append(seal)
	elif kind in ["owl", "runner", "friend", "player"]:
		parts.append_array(_make_owl(root, d.y))
	elif kind in ["gem", "star", "target", "coin", "token", "heart"]:
		var gem:MeshInstance3D = _orb(root, Vector3(0.0, 0.0, 0.12), Vector3(minf(d.x, d.y) * 0.62, minf(d.x, d.y) * 0.62, 0.18), color, 0.38, 0.62)
		parts.append(gem)
		var halo:MeshInstance3D = kit.hoop(root, Vector3(0.0, 0.0, 0.08), minf(d.x, d.y) * 0.44, 0.024, color.lightened(0.18), 0.55, 0.28)
		halo.rotation.x = PI * 0.5
		parts.append(halo)
	elif kind == "flag":
		var pole:MeshInstance3D = kit.post(root, Vector3(-d.x * 0.34, 0.0, 0.04), 0.028, d.y * 0.94, Color("#e6bd74"), 0.72, 0.04)
		parts.append(pole)
		parts.append(_box(root, Vector3(d.x * 0.12, d.y * 0.18, 0.05), Vector3(d.x * 0.66, d.y * 0.36, 0.09), color, 0.28, 0.16, 0.035))
	else:
		var depth := 0.16
		if kind == "lava":depth = 0.20
		if kind == "shadow":depth = 0.035
		var body:MeshInstance3D = _box(root, Vector3(0.0, 0.0, 0.04), Vector3(d.x, d.y, depth), color, 0.42 if kind in ["platform", "pedestal", "rail", "block", "bridge"] else 0.12, 0.38 if kind == "lava" else 0.06, 0.045)
		parts.append(body)
		if kind in ["platform", "pedestal", "block"]:
			var inlay:MeshInstance3D = _box(root, Vector3(0.0, 0.0, depth * 0.55), Vector3(d.x * 0.82, d.y * 0.70, 0.035), color.lightened(0.18), 0.48, 0.08, 0.025)
			parts.append(inlay)
	return {"root":root, "kind":kind, "parts":parts, "base":d, "style":style}

func _make_owl(root:Node3D, height:float)->Array[MeshInstance3D]:
	var result:Array[MeshInstance3D] = []
	result.append(_orb(root, Vector3(0.0, height * 0.43, 0.06), Vector3(height * 0.70, height * 0.68, height * 0.46), Color("#74513f"), 0.08, 0.0))
	result.append(_orb(root, Vector3(0.0, height * 0.37, 0.31), Vector3(height * 0.51, height * 0.45, height * 0.16), Color("#f1dfb9"), 0.02, 0.0))
	result.append(_orb(root, Vector3(0.0, height * 0.78, 0.08), Vector3(height * 0.83, height * 0.58, height * 0.51), Color("#80563f"), 0.06, 0.0))
	for side in [-1.0, 1.0]:
		result.append(_orb(root, Vector3(side * height * 0.31, height * 1.00, 0.055), Vector3(height * 0.19, height * 0.25, height * 0.18), Color("#8a5e43"), 0.05, 0.0))
		result.append(_orb(root, Vector3(side * height * 0.18, height * 0.81, height * 0.31), Vector3(height * 0.25, height * 0.25, height * 0.14), Color("#fff1cc"), 0.02, 0.0))
		result.append(_orb(root, Vector3(side * height * 0.18, height * 0.81, height * 0.39), Vector3(height * 0.115, height * 0.145, height * 0.075), Color("#18162c"), 0.03, 0.03))
		result.append(_orb(root, Vector3(side * height * 0.32, height * 0.42, height * 0.22), Vector3(height * 0.22, height * 0.43, height * 0.16), Color("#624431"), 0.04, 0.0))
	result.append(_box(root, Vector3(0.0, height * 0.70, height * 0.42), Vector3(height * 0.12, height * 0.16, height * 0.12), Color("#e8a547"), 0.08, 0.01, 0.025))
	for side in [-1.0, 1.0]:
		result.append(_orb(root, Vector3(side * height * 0.15, height * 0.05, height * 0.25), Vector3(height * 0.22, height * 0.10, height * 0.24), Color("#e9ad54"), 0.12, 0.0))
	return result

func _sync_variant(view:Dictionary)->void:
	var incoming:String = str(view.get("variant", ""))
	if incoming == active_variant:return
	_clear_items()
	active_variant = incoming
	var rows:Array = view.get("items", [])
	for i in range(rows.size()):
		var row:Variant = rows[i]
		if not row is Array or row.size() != 8:continue
		item_pool.append(_item_root(str(row[0]), row, i))

func _update_item(entry:Dictionary, row:Array, slot:int, t:float)->void:
	var root:Node3D = entry.get("root")
	if not is_instance_valid(root):return
	var kind:String = str(row[0])
	var width := float(row[3])
	var height := float(row[4])
	var layer := int(row[7])
	var depth := -0.22 + float(layer) * 0.19
	var target := _point(float(row[1]), float(row[2]), depth)
	root.position = target
	root.rotation = Vector3(0.0, 0.0, deg_to_rad(float(row[5])))
	var base:Vector3 = entry.get("base", Vector3.ONE)
	var now := _extent(width, height, base.z)
	root.scale = Vector3(now.x / maxf(base.x, 0.0001), now.y / maxf(base.y, 0.0001), 1.0)
	root.visible = true
	var style := clampi(int(row[6]), 0, PALETTE.size() - 1)
	if style != int(entry.get("style", -1)):
		var color := _color(style)
		var parts:Array = entry.get("parts", [])
		for part_index in range(parts.size()):
			var part:Variant = parts[part_index]
			if not is_instance_valid(part):continue
			if kind == "gate" and part_index == 2:
				part.material_override = kit.mat(color, 0.74, 0.70)
			elif kind == "gate" and part_index == 3:
				var portal_material:ShaderMaterial = part.material_override
				portal_material.set_shader_parameter("accent", color)
			elif kind == "parcel" and part_index == 0:
				part.material_override = kit.mat(color, 0.35, 0.14)
			elif kind not in ["owl", "runner", "friend", "player"]:
				part.material_override = kit.mat(color, 0.35, 0.03)
		entry["style"] = style
	if kind in ["owl", "runner", "friend", "player"]:
		var slot_name := "mutation-owl-%03d" % slot
		if kit.has_method("actor"):
			var feet := _point(float(row[1]), float(row[2]) + height * 0.5, depth)
			var actor:Variant = kit.call("actor", slot_name, "owl", feet, Vector3(0.0, 0.0, 1.0), maxf(0.8, height * _scale_for_board()), "idle", t, 0.78)
			if actor is Node3D:
				actor_nodes[slot_name] = actor
				actor.visible = true
				root.visible = false
		else:
			root.scale = Vector3.ONE
		if root.get_child_count() > 0:
			root.get_child(0).visible = true
	if kind == "parcel":
		var previous:Vector2 = prior_positions.get(slot, Vector2(float(row[1]), float(row[2])))
		var current := Vector2(float(row[1]), float(row[2]))
		var delta := current - previous
		if delta.length_squared() > 0.04:
			root.rotation.z = atan2(-delta.y, delta.x) * 0.10
		prior_positions[slot] = current
	if kind == "gate":
		for child in root.get_children():
			if child is MeshInstance3D and child.mesh is QuadMesh:
				var material:ShaderMaterial = child.material_override
				material.set_shader_parameter("clock_seconds", 0.0 if kit.reduced else t)
				child.rotation.z = 0.0 if kit.reduced else 0.025 * sin(t * 1.6 + slot)
	if kind == "lava" and root.get_child_count() > 0:
		var body:Node3D = root.get_child(0)
		body.position.z = 0.04 + 0.015 * (0.0 if kit.reduced else sin(t * 1.2))

func _hide_actors()->void:
	for value in actor_nodes.values():
		if is_instance_valid(value) and value is Node3D:value.visible = false

func play(view:Dictionary, shot:Dictionary, t:float, dt:float)->void:
	if view.is_empty() or dt < 0.0:
		scene_root.visible = false
		_hide_actors()
		return
	if str(shot.get("mode", "game-mutation")) != "game-mutation":
		scene_root.visible = false
		_hide_actors()
		return
	var size_data:Variant = view.get("size", [800, 500])
	if not size_data is Array or size_data.size() != 2 or str(view.get("variant", "")) not in ROOM_NAMES:
		scene_root.visible = false
		_hide_actors()
		return
	scene_root.visible = true
	board_size = Vector2(float(size_data[0]), float(size_data[1]))
	if board_size.x <= 0.0 or board_size.y <= 0.0 or rows_invalid(view):
		scene_root.visible = false
		_hide_actors()
		return
	_sync_variant(view)
	launcher.visible = active_variant == "parcel-pinball"
	_hide_actors()
	var rows:Array = view.get("items", [])
	for i in range(item_pool.size(), mini(rows.size(), 150)):
		var row:Variant = rows[i]
		if row is Array and row.size() == 8:item_pool.append(_item_root(str(row[0]), row, i))
	var used := mini(rows.size(), item_pool.size())
	for i in range(used):
		var row:Variant = rows[i]
		if not row is Array or row.size() != 8:continue
		_update_item(item_pool[i], row, i, t)
	for i in range(used, item_pool.size()):
		var root:Node3D = item_pool[i].get("root")
		if is_instance_valid(root):root.visible = false
	for i in range(gears.size()):
		gears[i].rotation.z = 0.0 if kit.reduced else t * (0.19 if i % 2 == 0 else -0.19)

func rows_invalid(view:Dictionary)->bool:
	var rows:Variant = view.get("items", [])
	return not rows is Array or rows.size() > 150
	
func at(uv:Vector2)->Vector3:
	var k := _scale_for_board()
	return Vector3((uv.x - 0.5) * board_size.x * k, (0.5 - uv.y) * board_size.y * k, BOARD_Z)

func pick(uv:Vector2, force:bool)->Vector2:
	var invalid := Vector2(-1.0, -1.0)
	if not uv.is_finite():return invalid
	var hit:Vector3 = kit.intersect_z(uv, BOARD_Z)
	if not hit.is_finite():return uv.clamp(Vector2.ZERO, Vector2.ONE) if force else invalid
	var k := _scale_for_board()
	var mapped := Vector2(hit.x / maxf(board_size.x * k, 0.0001) + 0.5, 0.5 - hit.y / maxf(board_size.y * k, 0.0001))
	if force:return mapped.clamp(Vector2.ZERO, Vector2.ONE)
	return mapped if Rect2(Vector2.ZERO, Vector2.ONE).has_point(mapped) else invalid

func captions()->Array:
	var key := active_variant if ROOM_NAMES.has(active_variant) else "parcel-pinball"
	return [ROOM_NAMES[key], OBJECTIVES[key], CONTROLS[key]]
