extends SceneTree

const Kit = preload("res://arena/kit.gd")
const Ensemble = preload("res://floor/ensemble.gd")
const Deck = preload("res://floor/deck_prop.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var low_detail := "--low" in OS.get_cmdline_user_args()
	var host: Node3D = Kit.new()
	root.add_child(host)
	host.start(low_detail)
	var ensemble: Node3D = Ensemble.new()
	host.add_child(ensemble)
	ensemble.setup(host, low_detail)
	var prop: Node3D = Deck.new()
	host.add_child(prop)
	prop.setup(host, low_detail)
	prop.present("handheld", null, "", 0.0, false)
	await process_frame
	if ensemble.actors.size() != 2 or ensemble.actors[0] == null or ensemble.actors[1] == null:
		push_error("Lion/Eagle rigs did not prepare")
		quit(1)
		return
	var max_error := 0.0
	var max_handover_error := 0.0
	var max_show_error := 0.0
	var max_write_error := 0.0
	var contacts := {"hand-over":0, "show-screen":0, "write":0}
	var saw_stylus := false
	for frame in 120:
		var action := "hand-over" if frame < 42 else "show-screen" if frame < 60 else "read" if frame < 76 else "write" if frame < 90 else "wave" if frame < 104 else "bow" if frame < 114 else "beads"
		prop.present("tablet" if action == "write" else "handheld", null, "", float(frame) / 30.0, false)
		var progress := float(frame % 42) / 41.0
		var owner := 0 if frame < 42 else 1
		var active := owner
		var holding := action in ["hand-over", "show-screen", "read"]
		ensemble.perform(["lion", "eagle"], owner, active, action, progress, float(frame) / 30.0, prop, holding)
		await process_frame
		var metrics: Dictionary = ensemble.grip_metrics()
		if contacts.has(action) and int(metrics.samples)>0:
			contacts[action]+=1
		max_error = maxf(max_error, float(metrics.get("max_error", 0.0)))
		if action == "hand-over":
			max_handover_error = maxf(max_handover_error, float(metrics.get("max_error", 0.0)))
		elif action == "show-screen":
			max_show_error = maxf(max_show_error, float(metrics.get("max_error", 0.0)))
		elif action == "write":
			max_write_error = maxf(max_write_error, float(metrics.get("max_error", 0.0)))
			saw_stylus = saw_stylus or ensemble._stylus.visible

	print("Contact frames ", contacts)
	if contacts["hand-over"] < 36 or contacts["show-screen"] < 15 or contacts.write < 12 or max_handover_error > 0.045 or max_show_error > 0.045 or max_write_error > 0.045 or not saw_stylus:
		push_error("Grip error or stylus check failed: handover=%.3f show=%.3f write=%.3f stylus=%s" % [max_handover_error, max_show_error, max_write_error, str(saw_stylus)])
		quit(1)
		return
	var visible_beads := 0
	for bead in ensemble._mala:
		if bead.visible:
			visible_beads += 1
	if visible_beads != 27:
		push_error("Mala did not present all 27 beads")
		quit(1)
		return
	print("ensemble smoke: low=%s frames=120 actors=%d handover=%.3fm show=%.3fm write=%.3fm max=%.3fm beads=%d" % [str(low_detail), ensemble.actors.size(), max_handover_error, max_show_error, max_write_error, max_error, visible_beads])
	quit(0)
