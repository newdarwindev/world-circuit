extends SceneTree
## Silent synthetic writing takes. Measure the fitted cast, pen mesh and deck
## in world units without recording a viewport or advancing a real meeting.

const Kit = preload("res://arena/kit.gd")
const Ensemble = preload("res://floor/ensemble.gd")
const Acting = preload("res://floor/line_acting.gd")
const Tablet = preload("res://floor/deck_prop.gd")
const Scribe = preload("res://floor/scribe.gd")
const Session = preload("res://floor/session.gd")
const CAST := ["ganesha", "eagle"]

var ensemble: Ensemble
var tablet: Tablet
var pen: Scribe
var failures: Array[String] = []
var results: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok and label not in failures:
		failures.append(label)

func sample(p: float, quiet: bool, start: float = 0.) -> void:
	var t: float = start + Session.DURATION.write * p
	ensemble.line_pose(0, Acting.frame(Acting.NOTES, p), p, quiet)
	ensemble.perform(CAST, 0, 0, "write", p, t, tablet, true)
	pen.ink(ensemble.actors[0], tablet, t, p)
	ensemble.trunks[0].refresh()

func glass_clearance() -> float:
	var skin = ensemble.trunks[0]
	var relative: Transform3D = tablet.global_transform.affine_inverse() * skin.global_transform
	var closest := INF
	for vertex in skin.vertices:
		var at: Vector3 = relative * vertex
		if absf(at.x) <= tablet.screen_width * .5 and absf(at.y) <= tablet.screen_height * .5:
			closest = minf(closest, at.z - tablet.glass_instance.position.z)
	return closest

func take(lite: bool, quiet: bool, fps: int = 60) -> void:
	pen.reset()
	var duration: float = Session.DURATION.write
	var steps := ceili(fps * duration)
	var previous := Vector3.ZERO
	var last_joints := PackedVector3Array()
	var max_joint_step := 0.
	var initial_axis := Vector3.ZERO
	var max_tilt := 0.
	var previous_uv := Vector2.ZERO
	var previous_count := 0
	var previous_amount := 0.
	var flying := false
	var lifts := 0
	var contacts := 0
	var peak_pressure := 0.
	var peak_lift := 0.
	var max_step := 0.
	var max_nib_error := 0.
	var clearance := INF
	for frame in steps + 1:
		var p := minf(1., frame / (fps * duration))
		sample(p, quiet, 6. if quiet else 0.)
		var nib := pen.nib.to_global(Vector3.DOWN * (pen.nib.mesh.height * .5))
		var on_glass := tablet.screen_point(pen.canvas.tip_uv())
		var gap := (nib - on_glass).dot(tablet.global_basis.z)
		check(pen.stylus.visible and pen.tip_error < .0001, "trunk reaches commanded point")
		check(pen.stroke_count >= previous_count and pen.last_amount >= previous_amount, "monotone ink")
		check(pen.pressure >= 0. and pen.pressure <= 1., "pressure range")
		var skin = ensemble.trunks[0]
		var joints: PackedVector3Array = skin.global_transform * skin.previous
		if frame > 0:
			max_step = maxf(max_step, previous.distance_to(nib))
			for k in joints.size():
				max_joint_step = maxf(max_joint_step, joints[k].distance_to(last_joints[k]))
			max_tilt = maxf(max_tilt, initial_axis.angle_to(pen.stylus.global_basis.z))
		else:
			initial_axis = pen.stylus.global_basis.z
		last_joints = joints
		if pen.contact:
			var normal := tablet.global_basis.z
			var uv := tablet.hit(nib + normal * .1, -normal)
			check(uv.distance_to(pen.canvas.tip_uv()) < .0002, "deck resolves nib to ink UV")
			contacts += 1
			max_nib_error = maxf(max_nib_error, nib.distance_to(on_glass))
			peak_pressure = maxf(peak_pressure, pen.pressure)
		else:
			check(gap >= -.0001 and pen.pressure == 0., "lift clears glass without pressure")
			if flying:
				check(pen.canvas.tip_uv() == previous_uv and pen.last_amount == previous_amount, "ink stationary in air")
			else:
				lifts += 1
			peak_lift = maxf(peak_lift, gap)
		clearance = minf(clearance, glass_clearance())
		previous = nib
		previous_uv = pen.canvas.tip_uv()
		previous_count = pen.stroke_count
		previous_amount = pen.last_amount
		flying = not pen.contact
	check(lifts == 4 and contacts > .75 * steps, "four deliberate moves between marks")
	if quiet:
		check(peak_lift > .007 and peak_lift < .012 and max_tilt < .002, "reduced lift and steady grip")
	else:
		check(peak_lift > .02 and max_tilt > .06, "visible lift and grip tilt")
	check(peak_pressure > .9 and pen.pressure == 0., "press and release")
	check(max_step * fps < .72 and max_joint_step * fps < .90, "continuous pen and trunk travel")
	check(max_nib_error < .0001 and is_finite(clearance) and clearance > 0., "ink registration and skin clearance")
	check(pen.contact and pen.stroke_count == 6 and pen.last_amount == 1., "complete A, arrow and B")
	results.append({"lite":lite, "quiet":quiet, "fps":fps, "frames":steps + 1, "contact_frames":contacts,
		"lifts":lifts, "max_lift_mm":1000. * peak_lift, "max_step_mm":1000. * max_step,
		"max_joint_step_mm":1000. * max_joint_step, "max_tilt_degrees":rad_to_deg(max_tilt),
		"max_nib_error_mm":1000. * max_nib_error, "min_trunk_clearance_mm":1000. * clearance})

func seek_and_miss() -> void:
	for p in [.25, .61, .18, .417, .578, .91]:
		sample(p, false)
		var tip := pen.tip_point
		var mark := pen.canvas.tip_uv()
		var strokes := pen.stroke_count
		var contact := pen.contact
		if p == .25 or p == .61:
			check(strokes == (2 if p == .25 else 4), "marks follow spoken beats")
		sample(1., false)
		sample(p, false)
		check(mark == pen.canvas.tip_uv() and strokes == pen.stroke_count and contact == pen.contact
				and tip.distance_to(pen.tip_point) < .0001, "repeatable seek")
	var before := pen.canvas.tip_uv()
	var amount := pen.last_amount
	var actor: Node3D = ensemble.actors[0]
	actor.position.x += 3.
	pen.ink(actor, tablet, 6., .98)
	check(not pen.contact and pen.tip_error > .1 and pen.pressure == 0., "unreachable target rejected")
	check(pen.last_amount == amount and pen.canvas.tip_uv() == before, "failed reach preserves prior ink")
	pen.ink(ensemble.actors[1], tablet, 6., .98)
	check(not pen.contact and not pen.stylus.visible and pen.last_amount == amount, "reject stale trunk")
	sample(.91, false)
	check(pen.contact and pen.canvas.tip_uv() == before, "recover after missed reach")
	pen.reset()
	check(not pen.contact and not pen.stylus.visible and pen.canvas.progress == 0. and pen.stroke_count == 0, "reset")

func run() -> void:
	for lite in [true, false]:
		var kit := Kit.new()
		root.add_child(kit)
		kit.start(lite)
		ensemble = Ensemble.new()
		tablet = Tablet.new()
		pen = Scribe.new()
		for node in [ensemble, tablet, pen]:
			kit.add_child(node)
			node.setup(kit, lite)
		tablet.present("tablet", pen.viewport.get_texture(), "", 0., false)
		ensemble.perform(CAST, 0, 0, "write", 0., 0., tablet, true)
		if not ensemble.trunks[0]:
			failures.append("missing Ganesha trunk")
			kit.free()
			break
		sample(.417, false)
		await process_frame
		check(pen.canvas.size == Vector2(pen.viewport.size)
				and tablet.screen_material.albedo_texture == pen.viewport.get_texture(), "live ink fills tablet")
		take(lite, false)
		take(lite, true)
		take(lite, false, 8)
		seek_and_miss()
		kit.free()
	print("INK_REGISTRATION ", JSON.stringify({"takes":results, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
