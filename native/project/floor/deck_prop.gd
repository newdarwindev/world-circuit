extends Node3D
## Physical Stean controller, shared-note tablet, and mail phone.
## The host supplies the live texture and cue; this module owns geometry only.

const SCREEN_Z := 0.045
const INVALID_UV := Vector2(-1.0, -1.0)
const VALID_KINDS := ["handheld", "tablet", "phone"]

var kit
var low_detail := false
var device_kind := ""
var device_root: Node3D
var screen_width := 0.0
var screen_height := 0.0
var screen_center := Vector2.ZERO
var screen_material: StandardMaterial3D
var glass_material: ShaderMaterial
var glass_instance: MeshInstance3D
var controls: Array[Dictionary] = []
var grip_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var active_code := ""
var cue_time := -1000.0
var active_hold := false

func setup(host: Node, low: bool) -> void:
	kit = host
	low_detail = low or bool(kit.reduced)
	hide()

func present(kind: String, screen: Texture2D, code: String, t: float, hold: bool) -> void:
	if kind not in VALID_KINDS:
		visible = false
		return
	if device_kind != kind:
		_build_device(kind)
	visible = true
	if screen_material:
		screen_material.albedo_texture = screen
		screen_material.albedo_color = Color.WHITE if screen else Color("070c14")
	var normalized := _normal_code(code)
	if normalized != active_code:
		active_code = normalized
		cue_time = t
	active_hold = hold
	if normalized.is_empty() and not hold:
		active_code = ""
		active_hold = false
	if glass_material:
		glass_material.set_shader_parameter("clock", t if not low_detail else 0.0)
	_update_controls(t)

func _normal_code(value: String) -> String:
	var code := value.strip_edges()
	if code in ["A", "B", "X", "Y", "L", "R"]:
		return code
	return code.to_lower()

func _build_device(kind: String) -> void:
	if device_root:
		device_root.queue_free()
	device_root = Node3D.new()
	device_root.name = "Stean handheld" if kind == "handheld" else "Shared notes tablet" if kind == "tablet" else "Fleet Mail phone"
	add_child(device_root)
	device_kind = kind
	controls.clear()
	screen_material = null
	glass_material = null
	glass_instance = null
	match kind:
		"handheld": _build_handheld()
		"tablet": _build_tablet()
		"phone": _build_phone()
	active_code = ""
	active_hold = false
	cue_time = -1000.0

func _box(parent: Node, name: String, at: Vector3, size: Vector3, color: Color, metal: float = 0.0, glow: float = 0.0, bevel: float = 0.025) -> MeshInstance3D:
	var piece: MeshInstance3D = kit.box(parent, at, size, color, metal, glow, bevel)
	piece.name = name
	return piece

func _rubber(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://floor/deck_prop_grip.gdshader")
	material.set_shader_parameter("rubber_color", color)
	material.set_shader_parameter("clock", 0.0)
	return material

func _surface_material(color: Color, metal: float, roughness: float, glow: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = roughness
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material

func _build_handheld() -> void:
	screen_width = 0.80
	screen_height = 0.45
	screen_center = Vector2(0.0, 0.115)
	grip_points = [Vector3(-0.515, -0.090, -0.018), Vector3(0.515, -0.090, -0.018)]
	_box(device_root, "Graphite magnesium chassis", Vector3(0, 0, 0), Vector3(1.25, 0.78, 0.08), Color("222a39"), 0.50, 0.0, 0.105)
	_box(device_root, "Front gunmetal plate", Vector3(0, 0.015, 0.034), Vector3(1.20, 0.72, 0.012), Color("333e4e"), 0.62, 0.0, 0.08)
	for side in [-1.0, 1.0]:
		var grip: MeshInstance3D = kit.orb(device_root, Vector3(side * 0.515, -0.090, -0.018), Vector3(0.27, 0.55, 0.11), Color("25303d"))
		grip.name = "Soft stippled palm grip"
		grip.material_override = _rubber(Color("26333d"))
		_box(device_root, "Copper grip seam", Vector3(side * 0.602, -0.090, 0.032), Vector3(0.009, 0.39, 0.012), Color("b98453"), 0.72, 0.07, 0.004)
	# Raised bezel leaves a clean, high contrast 16:9 display aperture.
	_add_screen_well(screen_center, screen_width, screen_height, Color("101720"), Color("607283"))
	# The shoulder keys sit beyond the upper corners of the live display.
	_add_button("L", "Left shoulder", Vector3(-0.472, 0.352, 0.057), Color("d19b5b"), 0.046)
	_add_button("R", "Right shoulder", Vector3(0.472, 0.352, 0.057), Color("d19b5b"), 0.046)
	# A four-way sculpted pad and four glass enamel action keys.
	var dpad := Vector2(-0.515, 0.115)
	_add_button("up", "Direction up", Vector3(dpad.x, dpad.y + 0.085, 0.060), Color("344a5d"), 0.044)
	_add_button("down", "Direction down", Vector3(dpad.x, dpad.y - 0.085, 0.060), Color("344a5d"), 0.044)
	_add_button("left", "Direction left", Vector3(dpad.x - 0.085, dpad.y, 0.060), Color("344a5d"), 0.044)
	_add_button("right", "Direction right", Vector3(dpad.x + 0.085, dpad.y, 0.060), Color("344a5d"), 0.044)
	var face := [
		["Y", Vector3(0.515, 0.205, 0.060), Color("d3a75d")],
		["B", Vector3(0.605, 0.115, 0.060), Color("df7467")],
		["A", Vector3(0.515, 0.025, 0.060), Color("62c4ae")],
		["X", Vector3(0.425, 0.115, 0.060), Color("9279bd")],
	]
	for entry in face:
		_add_button(String(entry[0]), "Enamel action key " + String(entry[0]), entry[1], entry[2], 0.043)
	_add_stick(Vector2(-0.335, -0.270), Color("4f6972"))
	_add_stick(Vector2(0.335, -0.270), Color("78678a"))
	_add_button("menu", "Menu key", Vector3(0, -0.300, 0.060), Color("b58a55"), 0.034)
	var vents: Array[Vector3] = []
	for i in 9:
		vents.append(Vector3(-0.13 + float(i) * 0.032, 0.363, 0.044))
	_add_speaker_dots(vents, 0.0065)

func _build_tablet() -> void:
	screen_width = 0.96
	screen_height = 0.54
	screen_center = Vector2.ZERO
	grip_points = [Vector3(-0.493, -0.025, -0.005), Vector3(0.493, -0.025, -0.005)]
	_box(device_root, "Slate alloy shared-notes tablet", Vector3.ZERO, Vector3(1.04, 0.62, 0.08), Color("29303c"), 0.66, 0.0, 0.055)
	_box(device_root, "Warm copper perimeter", Vector3(0, 0, 0.028), Vector3(1.018, 0.598, 0.012), Color("9c704a"), 0.78, 0.04, 0.052)
	_box(device_root, "Soft-touch dark face", Vector3(0, 0, 0.036), Vector3(1.004, 0.586, 0.010), Color("171d28"), 0.36, 0.0, 0.048)
	_add_screen_well(Vector2.ZERO, screen_width, screen_height, Color("101720"), Color("718092"))
	# The note slate's edge keys remain visible beside the bright display.
	_add_button("L", "Left edge key", Vector3(-0.505, 0.105, 0.054), Color("a8bdc4"), 0.022)
	_add_button("R", "Right edge key", Vector3(0.505, 0.105, 0.054), Color("d4a969"), 0.022)
	_add_button("menu", "Power and page key", Vector3(0.505, -0.180, 0.054), Color("5ec7b4"), 0.023)
	var holes: Array[Vector3] = []
	for i in 7:
		var y := -0.236 + float(i) * 0.078
		holes.append(Vector3(-0.503, y, 0.045))
		holes.append(Vector3(0.503, y, 0.045))
	_add_speaker_dots(holes, 0.006)
	var camera_lens: MeshInstance3D = kit.orb(device_root, Vector3(0, 0.290, 0.049), Vector3(0.026, 0.026, 0.012), Color("121923"), 0.54)
	camera_lens.name = "Front camera lens"
	# A slim fold-out rear foot gives the tablet a believable service stance.
	var foot: MeshInstance3D = kit.box(device_root, Vector3(0, -0.333, -0.035), Vector3(0.48, 0.022, 0.19), Color("4b535d"), 0.68)
	foot.name = "Fold-out tablet stand"

func _build_phone() -> void:
	screen_width = 0.30
	screen_height = 0.533333
	screen_center = Vector2(0.0, -0.006)
	# Nest the wrist behind the lower rim to clear the narrow display.
	grip_points = [Vector3(-.215, -.195, -.074), Vector3(.215, -.195, -.074)]
	_box(device_root, "Forged mail-phone frame", Vector3.ZERO, Vector3(0.354, 0.604, 0.08), Color("282d3b"), 0.72, 0.0, 0.038)
	_box(device_root, "Midnight glass surround", Vector3(0, 0, 0.034), Vector3(0.342, 0.592, 0.010), Color("111925"), 0.38, 0.0, 0.032)
	_box(device_root, "Bezel copper hairline", Vector3(0, 0, 0.041), Vector3(0.332, 0.582, 0.004), Color("a88359"), 0.80, 0.04, 0.028)
	_add_screen_well(screen_center, screen_width, screen_height, Color("0c1420"), Color("7e8d9b"))
	_add_button("up", "Volume up", Vector3(-0.171, 0.135, 0.048), Color("89c5c1"), 0.017)
	_add_button("down", "Volume down", Vector3(-0.171, 0.065, 0.048), Color("89c5c1"), 0.017)
	_add_button("menu", "Mail phone side key", Vector3(0.171, 0.095, 0.048), Color("d7ad70"), 0.018)
	var earpiece: Array[Vector3] = []
	for i in 7:
		earpiece.append(Vector3(-0.033 + float(i) * 0.011, 0.286, 0.047))
	_add_speaker_dots(earpiece, 0.0034)
	var camera_lens: MeshInstance3D = kit.orb(device_root, Vector3(0.071, 0.286, 0.048), Vector3(0.018, 0.018, 0.009), Color("151b25"), 0.58)
	camera_lens.name = "Front camera eye"
	# Fine antenna seams sit on both shoulders of the portrait shell.
	for x in [-0.166, 0.166]:
		_box(device_root, "Antenna seam", Vector3(x, -0.230, 0.006), Vector3(0.004, 0.050, 0.015), Color("c2965d"), 0.75, 0.03, 0.002)

func _add_screen_well(center: Vector2, width: float, height: float, face: Color, trim: Color) -> void:
	var well: MeshInstance3D = kit.box(device_root, Vector3(center.x, center.y, 0.031), Vector3(width + 0.035, height + 0.035, 0.008), face, 0.38, 0.0, 0.022)
	well.name = "Recessed display well"
	var edge_color := trim
	for side in [-1.0, 1.0]:
		var x: float = center.x + float(side) * (width * 0.5 + 0.009)
		_box(device_root, "Display side fillet", Vector3(x, center.y, 0.041), Vector3(0.012, height + 0.027, 0.005), edge_color, 0.68, 0.03, 0.004)
	for side in [-1.0, 1.0]:
		var y: float = center.y + float(side) * (height * 0.5 + 0.009)
		_box(device_root, "Display end fillet", Vector3(center.x, y, 0.041), Vector3(width + 0.027, 0.012, 0.005), edge_color, 0.68, 0.03, 0.004)
	_add_display()

func _add_display() -> void:
	var screen_mesh := QuadMesh.new()
	screen_mesh.size = Vector2(screen_width, screen_height)
	var screen_node := MeshInstance3D.new()
	screen_node.name = "Live fitted display"
	screen_node.mesh = screen_mesh
	screen_node.position = Vector3(screen_center.x, screen_center.y, SCREEN_Z)
	screen_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen_material = StandardMaterial3D.new()
	screen_material.resource_name = "Fitted live device display"
	screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	screen_material.albedo_color = Color("070c14")
	screen_material.emission_enabled = true
	screen_material.emission = Color.WHITE
	screen_material.emission_energy_multiplier = 0.08
	screen_node.material_override = screen_material
	device_root.add_child(screen_node)
	var glass_mesh := QuadMesh.new()
	glass_mesh.size = Vector2(screen_width, screen_height)
	glass_instance = MeshInstance3D.new()
	glass_instance.name = "Low-gloss screen glass"
	glass_instance.mesh = glass_mesh
	glass_instance.position = Vector3(screen_center.x, screen_center.y, SCREEN_Z + 0.0007)
	glass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass_material = ShaderMaterial.new()
	glass_material.shader = preload("res://floor/deck_prop_glass.gdshader")
	glass_instance.material_override = glass_material
	device_root.add_child(glass_instance)

func _add_button(code: String, name: String, at: Vector3, color: Color, radius: float) -> void:
	var body: MeshInstance3D = kit.orb(device_root, at, Vector3(radius * 2.0, radius * 2.0, radius * 0.9), color, 0.26, 0.12)
	body.name = name
	var ring: MeshInstance3D = kit.hoop(device_root, Vector3(at.x, at.y, at.z - 0.005), radius * 1.20, maxf(0.005, radius * 0.16), Color("93a5b2"), 0.72, 0.08)
	ring.name = name + " · machined collar"
	ring.rotation.x = PI * 0.5
	var pulse: MeshInstance3D = kit.hoop(device_root, Vector3(at.x, at.y, at.z - 0.008), radius * 1.48, maxf(0.004, radius * 0.11), color, 0.35, 0.0)
	pulse.name = name + " · response ring"
	pulse.rotation.x = PI * 0.5
	var pulse_material := _surface_material(color, 0.12, 0.28, 0.0)
	pulse.material_override = pulse_material
	controls.append({"code": code, "node": body, "ring": pulse, "material": pulse_material, "position": at, "scale": body.scale, "radius": radius * 0.94})

func _add_stick(center: Vector2, color: Color) -> void:
	var base: MeshInstance3D = kit.hoop(device_root, Vector3(center.x, center.y, 0.046), 0.082, 0.012, Color("788b98"), 0.70, 0.05)
	base.name = "Thumbstick knurled socket"
	base.rotation.x = PI * 0.5
	var stem: MeshInstance3D = kit.post(device_root, Vector3(center.x, center.y, 0.078), 0.030, 0.058, Color("505c67"), 0.62)
	stem.name = "Thumbstick stem"
	stem.rotation.x = PI * 0.5
	var cap: MeshInstance3D = kit.orb(device_root, Vector3(center.x, center.y, 0.108), Vector3(0.115, 0.115, 0.045), color, 0.26, 0.06)
	cap.name = "Textured thumb pad"
	cap.material_override = _rubber(color)
	var edge: MeshInstance3D = kit.hoop(device_root, Vector3(center.x, center.y, 0.125), 0.052, 0.006, Color("aab3ba"), 0.62)
	edge.name = "Thumb pad rim"
	edge.rotation.x = PI * 0.5

func _add_speaker_dots(points: Array[Vector3], radius: float) -> void:
	if points.is_empty():
		return
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.5
	dot_mesh.height = 1.0
	dot_mesh.radial_segments = 8 if low_detail else 12
	dot_mesh.rings = 4 if low_detail else 6
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = dot_mesh
	multi.instance_count = points.size()
	var dot_size := Vector3(radius * 2.0, radius * 2.0, radius * 0.65)
	for i in points.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(dot_size), points[i]))
	var speaker := MultiMeshInstance3D.new()
	speaker.name = "Perforated speaker grille"
	speaker.multimesh = multi
	speaker.material_override = kit.mat(Color("0b111a"), 0.36, 0.0)
	speaker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	device_root.add_child(speaker)

func _update_controls(t: float) -> void:
	for control in controls:
		var match := String(control.code) == active_code
		var pressed := match and (active_hold or t - cue_time <= 0.24)
		var node: MeshInstance3D = control.node
		var ring: MeshInstance3D = control.ring
		var position: Vector3 = control.position
		node.position.z = position.z - (0.010 if pressed else 0.0)
		var base_scale: Vector3 = control.scale
		node.scale = base_scale * (0.91 if pressed else 1.0)
		ring.scale = Vector3.ONE * (1.18 if pressed else 1.0)
		var material: StandardMaterial3D = control.material
		material.emission_enabled = pressed
		material.emission = material.albedo_color
		material.emission_energy_multiplier = 0.85 if pressed else 0.0

func grip(side: int) -> Vector3:
	if side < 0 or side > 1:
		return Vector3.INF
	return grip_points[side]

func screen_point(uv: Vector2) -> Vector3:
	if device_kind.is_empty() or not uv.is_finite():
		return Vector3.INF
	var local := Vector3(screen_center.x + (uv.x - 0.5) * screen_width,
		screen_center.y + (0.5 - uv.y) * screen_height, SCREEN_Z + 0.0007)
	return to_global(local)

func hit(origin: Vector3, ray: Vector3) -> Vector2:
	if device_kind.is_empty() or not origin.is_finite() or not ray.is_finite():
		return INVALID_UV
	var local_origin := to_local(origin)
	var local_ray := global_transform.basis.inverse() * ray
	if local_ray.z >= -0.000001:
		return INVALID_UV
	var distance := (SCREEN_Z + 0.0007 - local_origin.z) / local_ray.z
	if distance <= 0.0:
		return INVALID_UV
	var point := local_origin + local_ray * distance
	var uv := Vector2((point.x - screen_center.x) / screen_width + 0.5,
		0.5 - (point.y - screen_center.y) / screen_height)
	return uv if Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv) else INVALID_UV

func _ray_sphere(origin: Vector3, ray: Vector3, center: Vector3, radius: float) -> float:
	var a := ray.dot(ray)
	if a < 0.000001:
		return INF
	var offset := origin - center
	var b := 2.0 * offset.dot(ray)
	var c := offset.dot(offset) - radius * radius
	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0:
		return INF
	var distance := (-b - sqrt(discriminant)) / (2.0 * a)
	if distance <= 0.0:
		distance = (-b + sqrt(discriminant)) / (2.0 * a)
	return distance if distance > 0.0 else INF

func press(origin: Vector3, ray: Vector3) -> String:
	if device_kind.is_empty() or not origin.is_finite() or not ray.is_finite():
		return ""
	var local_origin := to_local(origin)
	var local_ray := global_transform.basis.inverse() * ray
	if local_ray.z >= -0.000001:
		return ""
	var closest := INF
	var selected := ""
	for control in controls:
		var distance := _ray_sphere(local_origin, local_ray, control.position, float(control.radius))
		if distance < closest:
			closest = distance
			selected = String(control.code)
	return selected

