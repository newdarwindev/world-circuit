extends Node3D
## Ganesha's private writing take: a live tablet viewport and trunk-led stylus.

const InkCanvas = preload("res://floor/scribe_canvas.gd")
const TABLET_AT := Vector3(-1.12, 1.20, 1.33)
const TABLET_ROT := Vector3(-1.10, 0.0, 0.0)
const STYLUS_LENGTH := 0.185
const CONTACT_TOLERANCE := 0.035
const TRUNK_KEYS := ["trunk_01", "trunk_02", "trunk_03", "trunk_04", "trunk_05", "trunk_06", "trunk_07"]

var kit: Node
var low_detail := false
var viewport: SubViewport
var canvas: Control
var stylus: Node3D
var trunk: Array[int] = []
var _last_rig: Skeleton3D
var tip_error := INF
var stroke_count := 0
var last_amount := 0.0
var _last_tablet: Node3D
var contact := false
var target_point := Vector3.ZERO
var tip_point := Vector3.ZERO

func setup(host: Node, low: bool) -> void:
	kit = host
	low_detail = low
	_make_screen()
	_make_stylus()
	reset()

func reset() -> void:
	last_amount = 0.0
	stroke_count = 0
	tip_error = INF
	contact = false
	target_point = Vector3.ZERO
	tip_point = Vector3.ZERO
	if canvas:
		canvas.set_progress(0.0)
	if stylus:
		stylus.visible = false
	trunk.clear()
	_last_rig = null
	if is_instance_valid(_last_tablet) and _last_tablet.has_method("present"):
		_last_tablet.call("present", "tablet", viewport.get_texture(), "", 0.0, false)
	_last_tablet = null

func ink(actor: Node3D, tablet: Node3D, t: float, amount: float) -> void:
	if not actor or not tablet or not canvas or not viewport:
		return
	_last_tablet = tablet
	var requested := clampf(amount, 0.0, 1.0)

	# The shared prop is presented in world units: the glass lies on the table.
	tablet.position = TABLET_AT
	tablet.rotation = TABLET_ROT
	var screen: Texture2D = viewport.get_texture()
	if tablet.has_method("present"):
		tablet.call("present", "tablet", screen, "A -> B", t, last_amount >= .999)
	elif tablet.has_method("project"):
		tablet.call("project", screen, Vector2(viewport.size))

	# Solve toward the requested point, then publish the stroke only if the nib
	# actually reaches the display. A failed solve remains visible in tip_error.
	canvas.set_progress(requested)
	var uv: Vector2 = canvas.tip_uv()
	var contact := _screen_point(tablet, uv)
	var normal := tablet.global_transform.basis.z.normalized()
	if normal.length_squared() < .0001:
		normal = Vector3.UP
	var pen_axis := (normal + Vector3(-.32,0,-1.15)).normalized()
	var reach_point := contact + pen_axis * STYLUS_LENGTH
	_solve_trunk(actor, reach_point)
	var tip_id: int = trunk.back() if not trunk.is_empty() else -1
	if tip_id >= 0 and stylus:
		actor.rig.force_update_all_bone_transforms()
		var trunk_tip: Vector3 = actor.rig.to_global(actor.rig.get_bone_global_pose(tip_id).origin)
		stylus.global_position = trunk_tip
		stylus.look_at(contact, Vector3.FORWARD)
		var nib: Vector3 = stylus.to_global(Vector3(0, 0, -STYLUS_LENGTH))
		tip_point = nib
		target_point = contact
		tip_error = nib.distance_to(contact)
		self.contact = tip_error <= CONTACT_TOLERANCE
		stylus.visible = true
	else:
		tip_error = INF
		self.contact = false
		stylus.visible = false
	last_amount = requested if self.contact else 0.0
	if not self.contact:
		canvas.set_progress(0.0)
	stroke_count = int(canvas.get("completed_strokes"))

func _make_screen() -> void:
	viewport = SubViewport.new()
	viewport.name = "Scribe tablet live ink"
	viewport.size = Vector2i(1280,720) if not low_detail else Vector2i(640,360)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	canvas = InkCanvas.new()
	canvas.name = "Call notes and live writing"
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(canvas)

func _make_stylus() -> void:
	stylus = Node3D.new()
	stylus.name = "Copperbound stylus held at trunk tip"
	add_child(stylus)
	var lacquer := _material(Color("183e56"),.43,.24)
	var warm := _material(Color("c27945"),.78,.21)
	var graphite := _material(Color("29313a"),.69,.26)
	var nib_mat := _material(Color("5d7380"),.86,.19)
	_cylinder(stylus,0.0064,0.0064,.154,Vector3(0,0,-.084),lacquer)
	_cylinder(stylus,0.0072,0.0072,.018,Vector3(0,0,.014),graphite)
	_cylinder(stylus,0.0075,0.0075,.008,Vector3(0,0,-.040),warm)
	_cylinder(stylus,0.0070,0.0070,.007,Vector3(0,0,-.123),warm)
	_cylinder(stylus,0.0054,.0008,.027,Vector3(0,0,-.174),nib_mat)
	var jewel := MeshInstance3D.new()
	var bead := SphereMesh.new()
	bead.radius = .006
	bead.height = .012
	jewel.mesh = bead
	jewel.position = Vector3(0,0,.028)
	jewel.material_override = warm
	stylus.add_child(jewel)

func _material(color: Color, metal: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = roughness
	return material

func _cylinder(parent: Node3D, upper_radius: float, lower_radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = upper_radius
	mesh.bottom_radius = lower_radius
	mesh.height = height
	mesh.radial_segments = 20 if not low_detail else 12
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.rotation.x = PI * .5
	item.position = at
	item.material_override = material
	parent.add_child(item)
	return item

func _screen_point(tablet: Node3D, uv: Vector2) -> Vector3:
	if tablet.has_method("screen_point"):
		var point: Variant = tablet.call("screen_point", uv)
		if point is Vector3:
			return point
	# The private proof plate and the shared tablet use the same landscape surface.
	return tablet.global_transform * Vector3((uv.x-.5)*.96,(.5-uv.y)*.54,.006)

func _solve_trunk(actor: Node3D, world_target: Vector3) -> void:
	if not is_instance_valid(actor) or not "rig" in actor or not "aim" in actor or not actor.rig or not actor.aim:
		return
	if actor.rig != _last_rig:
		trunk.clear()
		_last_rig = actor.rig
	if trunk.is_empty():
		for key in TRUNK_KEYS:
			if actor.aim.bones.has(key):
				trunk.append(int(actor.aim.bones[key]))
	if trunk.size() < 2:
		return
	var target: Vector3 = actor.rig.to_local(world_target)
	# Fit the trunk along a continuous arc in the vertical plane. Backward
	# and forward passes preserve the sculpt's individual segment lengths.
	# A known bend direction avoids folding the tip into the head on a seek.
	var points := PackedVector3Array()
	var spans := PackedFloat32Array()
	var total := 0.0
	for bone in trunk:
		var pt: Vector3 = actor.rig.get_bone_global_pose(bone).origin
		if not points.is_empty():
			var distance := points[-1].distance_to(pt)
			spans.append(distance)
			total += distance
		points.append(pt)
	var origin := points[0]
	var chord := target-origin
	var radius := sqrt(maxf(0.0,total*total-chord.length_squared()))*.42
	var pole := Vector3(-.27,-1.,-.25).slide(chord.normalized()).normalized()
	var walked := 0.0
	for i in spans.size():
		walked += spans[i]
		var f := walked/total
		points[i+1] = origin+chord*f+pole*radius*sin(PI*f)
	for iteration in 15:
		points[-1] = target
		for i in range(spans.size()-1,-1,-1):
			points[i] = points[i+1]+(points[i]-points[i+1]).normalized()*spans[i]
		points[0] = origin
		for i in spans.size():
			points[i+1] = points[i]+(points[i+1]-points[i]).normalized()*spans[i]
		if points[-1].distance_squared_to(target)<.0000001:break
	for i in spans.size():
		actor.aim.aim_joint(trunk[i],trunk[i+1],points[i+1])
