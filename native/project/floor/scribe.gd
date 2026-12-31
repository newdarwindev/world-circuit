extends Node3D
## Ganesha's private writing take: a live tablet viewport and trunk-led stylus.

const InkCanvas = preload("res://floor/scribe_canvas.gd")
const TABLET_AT := Vector3(-1.12, 1.20, 1.33)
const TABLET_ROT := Vector3(-1.10, 0.0, 0.0)
const STYLUS_LENGTH := 0.185
const NIB_LENGTH := .025
const CONTACT_TOLERANCE := .001
const LIFT_HEIGHT := .026
const QUIET_LIFT_HEIGHT := .009
const TRUNK_KEYS := ["trunk_01", "trunk_02", "trunk_03", "trunk_04", "trunk_05", "trunk_06", "trunk_07"]

var kit: Node
var low_detail := false
var viewport: SubViewport
var canvas: InkCanvas
var stylus: Node3D
var nib: MeshInstance3D
var trunk: Array[int] = []
var _last_rig: Skeleton3D
var tip_error := INF
var stroke_count := 0
var last_amount := 0.0
var _last_tablet: Node3D
var contact := false
var pressure := 0.0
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
	pressure = 0.0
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
	contact = false
	pressure = 0.0
	tip_error = INF
	if not stylus or not canvas or not viewport:
		return
	if not is_instance_valid(actor) or not is_instance_valid(tablet) or not is_finite(amount):
		stylus.visible = false
		return
	_last_tablet = tablet
	var pose := canvas.sample(amount)

	# The shared prop is presented in world units: the glass lies on the table.
	tablet.position = TABLET_AT
	tablet.rotation = TABLET_ROT
	var screen: Texture2D = viewport.get_texture()
	if tablet.has_method("present"):
		tablet.call("present", "tablet", screen, "A -> B", t, pose.progress >= .999)
	elif tablet.has_method("project"):
		tablet.call("project", screen, Vector2(viewport.size))

	# The ensemble receives the studio's reduced-motion setting for this line.
	# Keep the timing and shorten the lift while holding the pen angle steady.
	var ensemble := actor.get_parent()
	var quiet: bool = kit and "reduced" in kit and kit.reduced
	if ensemble and "quiet_line" in ensemble:
		quiet = quiet or ensemble.quiet_line
	var normal := tablet.global_basis.z.normalized()
	var lift := (QUIET_LIFT_HEIGHT if quiet else LIFT_HEIGHT) * pose.lift
	target_point = _screen_point(tablet, pose.uv) + normal * lift
	var axis := Vector3(-.24, .77, .60)
	if not quiet:
		axis.x -= (pose.uv.x - .5) * .22
		axis.z += pose.lift * .08 - pose.pressure * .045
	var reach_point := target_point + (tablet.global_basis * axis).normalized() * STYLUS_LENGTH
	if not reach_point.is_finite() or not _solve_trunk(actor, reach_point):
		stylus.visible = false
		return

	actor.rig.force_update_all_bone_transforms()
	var trunk_tip: Vector3 = actor.rig.to_global(actor.rig.get_bone_global_pose(trunk[-1]).origin)
	stylus.global_position = trunk_tip
	stylus.look_at(target_point, Vector3.FORWARD)
	tip_point = nib.to_global(Vector3.DOWN * (.5 * NIB_LENGTH))
	tip_error = tip_point.distance_to(target_point)
	stylus.visible = true
	if not is_finite(tip_error) or tip_error > CONTACT_TOLERANCE:
		return
	# A failed reach leaves the previous ink intact. During flight the pose
	# contains just the completed marks, including on a direct seek.
	contact = pose.lift == 0.
	pressure = pose.pressure
	canvas.commit_pose(pose)
	last_amount = canvas.progress
	stroke_count = canvas.completed_strokes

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
	# The narrow end of the mesh is the point measured by the contact solve.
	var center := Vector3(0, 0, .5 * NIB_LENGTH - STYLUS_LENGTH)
	nib = _cylinder(stylus, .0054, .0008, NIB_LENGTH, center, nib_mat)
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

func _solve_trunk(actor: Node3D, world_target: Vector3) -> bool:
	if not "rig" in actor or not "aim" in actor or not actor.rig or not actor.aim:
		return false
	if actor.rig != _last_rig:
		trunk.clear()
		_last_rig = actor.rig
	if trunk.is_empty():
		for key in TRUNK_KEYS:
			if actor.aim.bones.has(key):
				trunk.append(int(actor.aim.bones[key]))
	if trunk.size() != TRUNK_KEYS.size():
		return false
	var target: Vector3 = actor.rig.to_local(world_target)
	# Preserve the sculpt's segment lengths. Lead the first link out between
	# the tusks, then bow the chain above the slate. An unconstrained downward
	# bend puts the last links through the glass even when the nib is on target.
	var points := PackedVector3Array()
	var spans := PackedFloat32Array()
	var total := 0.0
	for bone in trunk:
		var pt: Vector3 = actor.rig.get_bone_global_pose(bone).origin
		if not points.is_empty():
			var distance := points[-1].distance_to(pt)
			if not is_finite(distance) or distance < .0001:
				return false
			spans.append(distance)
			if spans.size() > 1:
				total += distance
		points.append(pt)
	var origin := points[0] + Vector3(.15, -.39, .95).normalized() * spans[0]
	var chord := target - origin
	var radius := sqrt(maxf(0., total * total - chord.length_squared())) * .42
	var pole := Vector3(1., .86, .45).slide(chord.normalized()).normalized()
	var walked := 0.0
	for i in range(1, spans.size()):
		walked += spans[i]
		var f := walked / total
		points[i + 1] = origin + chord * f + pole * radius * sin(PI * f)

	# Rebuild the same arc on a seek, then alternate backward and forward
	# passes with the first segment pinned between the tusks.
	points[1] = origin
	for iteration in 15:
		points[-1] = target
		for i in range(spans.size() - 1, 0, -1):
			points[i] = points[i + 1] + (points[i] - points[i + 1]).normalized() * spans[i]
		points[1] = origin
		for i in range(1, spans.size()):
			points[i + 1] = points[i] + (points[i + 1] - points[i]).normalized() * spans[i]
		if points[-1].distance_squared_to(target) < 1e-10:
			break
	for i in spans.size():
		actor.aim.aim_joint(trunk[i], trunk[i + 1], points[i + 1])
	return true
