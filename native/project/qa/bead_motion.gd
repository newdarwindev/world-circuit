extends SceneTree
## Exercise the studio's real count, wrist bones, cord endpoints and close camera.
const Studio = preload("res://floor/studio.gd")
const COUNT := 27
const FRAMES := 56
const EPS := .0001

var studio := Studio.new()
var session := studio.s
var failures: Array[String] = []
var previous := PackedVector3Array()
var min_gap := INF
var max_gap := 0.
var max_jump := 0.
var max_joint_error := 0.
var max_cord_error := 0.
var min_table_clearance := INF
var min_pull := INF
var max_reset := 0.
var samples := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok and reason not in failures:
		failures.append(reason)

func tick(dt: float) -> Vector3:
	session.advance(dt)
	studio.update_set(dt)
	var cast := studio.ensemble
	var grip := cast.grip_metrics()
	check(grip.samples == 2, "missing wrist")
	check(cast.speaker == -1 and session.spoken.is_empty() and session.score == 0, "speech or points")
	max_joint_error = maxf(max_joint_error,grip.max_error)
	var points := PackedVector3Array()
	var view := Rect2(Vector2.ZERO,Vector2(studio.program.size)).grow(-32.)
	for bead in cast._mala:
		var point := bead.global_position
		points.append(point)
		check(view.has_point(studio.lens.unproject_position(point)), "outside close shot")
	for i in COUNT:
		var j := (i+1)%COUNT
		var bead := cast._mala[i]
		var cord := cast._silk[i]
		check(bead.visible and cord.visible, "missing bead or silk")
		var radius := bead.global_basis.x.length()*.5
		var gap := points[i].distance_to(points[j])-radius-cast._mala[j].global_basis.x.length()*.5
		min_gap = minf(min_gap,gap)
		max_gap = maxf(max_gap,gap)
		min_table_clearance = minf(min_table_clearance,points[i].y-radius-1.)
		max_cord_error = maxf(max_cord_error,points[i].distance_to(cord.to_global(Vector3.DOWN*.5)))
		max_cord_error = maxf(max_cord_error,points[j].distance_to(cord.to_global(Vector3.UP*.5)))
		if previous.size():
			max_jump = maxf(max_jump,points[i].distance_to(previous[i]))
	previous = points
	samples += 1
	for hand in grip.hands:
		if hand.side == "r":
			return hand.point
	return Vector3.ZERO

func compare(start: PackedVector3Array, steps: int) -> void:
	for i in COUNT:
		max_reset = maxf(max_reset,previous[i].distance_to(start[posmod(i-steps,COUNT)]))

func sight_lines(palms: Dictionary, first: int) -> void:
	# Ganesha's hands are rigid attachments. Let the skeleton update them,
	# then check the camera rays to the counting side in each palm's space.
	await process_frame
	for part in palms:
		var eye: Vector3 = part.to_local(studio.lens.global_position)
		for slot in 6:
			var bead: Vector3 = part.to_local(previous[(first+slot)%COUNT])
			check(not palms[part].intersect_segment(eye,bead),"hidden bead "+str(slot))

func circle(seat: int) -> void:
	session.setup("stage")
	session.cast = ["ganesha","eagle","lion","bear"]
	session.owner = seat
	check(session.handle("bead-open"), "open")
	session.shot = 1
	studio.cut_now = true
	previous = PackedVector3Array()
	tick(0.)
	var initial := previous
	var palms := {}
	if seat == 0:
		for part in studio.ensemble.actors[0].unit.puppet.find_children("*Hand_?","MeshInstance3D",true,false):
			palms[part] = part.mesh.generate_triangle_mesh()
		check(palms.size() >= 2,"missing hand geometry")

	for step in COUNT:
		check(session.handle("bead-next") and not session.handle("bead-next"),"step rejected or accepted twice")
		var wrist := tick(0.)
		if seat == 0:
			await sight_lines(palms,step)
		# A different bead reaches the stationary left hand at each step.
		var incoming := (step+1)%COUNT
		var distance := previous[incoming].distance_to(initial[0])
		for frame in range(1,FRAMES+1):
			var hand := tick(session.act_duration/FRAMES)
			var remaining := previous[incoming].distance_to(initial[0])
			check(remaining <= distance+EPS,"backward slip")
			distance = remaining
			if frame == FRAMES/2:
				check(distance > EPS and distance < .03,"bead missed pull")
				min_pull = minf(min_pull,wrist.distance_to(hand))
				if seat == 0:
					await sight_lines(palms,incoming)
				if step == 0:
					var frozen := previous
					check(session.handle("pause"),"pause")
					tick(.1)
					compare(frozen,0)
					check(session.handle("resume"),"resume")
		tick(.01)
		check(session.flags.get("bead_count") == step+1,"wrong count")
		compare(initial,step+1)
	check(not session.handle("bead-next") and session.handle("bead-again"),"wrap")
	tick(0.)
	compare(initial,0)
	check(session.handle("bead-end"),"leave")
	studio.update_set(0.)
	for i in COUNT:
		check(not studio.ensemble._mala[i].visible and not studio.ensemble._silk[i].visible,"strand left on set")

	automatic(initial)

func automatic(initial: PackedVector3Array) -> void:
	# The automatic gesture crosses the same five slots before releasing.
	check(session.handle("beads"),"automatic gesture")
	var dt := session.act_duration/(5*FRAMES)
	previous = PackedVector3Array()
	tick(0.)
	for beat in 5:
		for frame in (FRAMES-1 if beat == 4 else FRAMES):
			tick(dt)
		compare(initial,beat+1)
	session.advance(2.*dt)

func run() -> void:
	root.add_child(studio)
	var low := "--low" in OS.get_cmdline_user_args()
	studio.build_set(low)
	await process_frame
	if studio.ensemble._mala.size() == COUNT and studio.ensemble._silk.size() == COUNT:
		for seat in 2:
			await circle(seat)
	else:
		failures.append("incomplete strand")
	check(min_gap > 0.,"overlapping beads")
	check(max_gap < .02,"loose beads")
	check(max_cord_error < EPS,"detached silk")
	check(max_jump < .008,"step discontinuity")
	check(max_reset < EPS,"step or restart mismatch")
	check(min_table_clearance > 0.,"table collision")
	check(max_joint_error < .045 and min_pull > .035,"grip or pull")
	print("BEAD MOTION ",JSON.stringify({"failures":failures,"samples":samples,"low":low,"units":"m","min_gap":min_gap,
		"max_gap":max_gap,"max_jump":max_jump,"wrist_error":max_joint_error,"silk_error":max_cord_error,
		"clearance":min_table_clearance,"min_pull":min_pull,"max_reset":max_reset}))
	studio.close_set()
	studio.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
