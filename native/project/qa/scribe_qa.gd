extends SceneTree
## Private render proof for the Ganesha trunk stylus and live tablet ink.

const Kit = preload("res://arena/kit.gd")
const Runner = preload("res://arena/runner.gd")
const DeckProp = preload("res://floor/deck_prop.gd")
const Scribe = preload("res://floor/scribe.gd")

var kit: Node3D
var ganesha: Node3D
var eagle: Node3D
var tablet: Node3D
var scribe: Node3D
var report := {"schema":"wc-scribe-proof/1", "contact_tolerance_mm":35.0, "samples":[], "errors":[]}

func _initialize() -> void:
	begin.call_deferred()

func begin() -> void:
	var out := "out/scribe"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	kit = Kit.new()
	root.add_child(kit)
	kit.start(true)
	kit.lens.fov = 38.0
	kit.lens.position = Vector3(-1.1, 3.25, 3.45)
	kit.lens.look_at(Vector3(-1.1, 1.52, 1.10), Vector3.UP)
	kit.lens.far = 20.0
	ganesha = _actor("ganesha", "Ganesha · scribe", Vector3(-1.18, 0.0, 0.75), Vector3(0.20,0.0,1.0), 2.48)
	eagle = _actor("eagle", "Eagle · listener", Vector3(1.43, 0.0, 0.42), Vector3(-0.20,0.0,1.0), 2.52)
	tablet = DeckProp.new()
	tablet.setup(kit, true)
	kit.add_child(tablet)
	scribe = Scribe.new()
	kit.add_child(scribe)
	scribe.setup(kit, true)
	await process_frame
	for i in 9:
		var amount := float(i) / 8.0
		ganesha.perform(Vector3(-1.18,0.0,0.75),Vector3(0.20,0.0,1.0),2.48,"reach",float(i)*.08,.30)
		ganesha.rig.force_update_all_bone_transforms()
		scribe.ink(ganesha,tablet,float(i)*.08,amount)
		await process_frame
		var sample := {"amount":amount,"tip_error_m":scribe.tip_error,"contact":scribe.contact,"ink_progress":scribe.last_amount,"completed_strokes":scribe.stroke_count}
		report.samples.append(sample)
		print("SCRIBE ", sample)
	await process_frame
	var screenshot := ProjectSettings.globalize_path(out.path_join("scribe-closeup.png"))
	if DisplayServer.get_name() == "headless":
		report["screenshot"] = "not captured in headless mode"
	else:
		var image := get_root().get_texture().get_image()
		if image:
			image.save_png(screenshot)
			report["screenshot"] = screenshot
		else:
			report.errors.append("render backend did not provide a viewport image")
	report["final_visible_strokes"] = scribe.stroke_count
	var max_error := 0.0
	for sample in report.samples:
		max_error = maxf(max_error, float(sample.tip_error_m) * 1000.0)
	report["max_tip_error_mm"] = max_error
	if max_error > Scribe.CONTACT_TOLERANCE*1000.0: report.errors.append("contact gap in sequence")
	if not scribe.contact: report.errors.append("final nib did not contact screen")
	if scribe.tip_error > Scribe.CONTACT_TOLERANCE: report.errors.append("tip error exceeded contact tolerance")
	if scribe.stroke_count < 4: report.errors.append("tablet did not show completed ink strokes")
	scribe.reset()
	if scribe.last_amount != 0.0 or scribe.contact or scribe.stylus.visible or scribe.canvas.progress != 0.0:
		report.errors.append("reset did not clear pen, contact and canvas progress")
	report["reset_verified"] = report.errors.is_empty()
	var json_path := ProjectSettings.globalize_path(out.path_join("scribe.json"))
	var file := FileAccess.open(json_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	print("SCRIBE RESULT ", report.errors)
	quit(0 if report.errors.is_empty() else 1)

func _actor(name_id: String, node_name: String, feet: Vector3, facing: Vector3, height: float) -> Node3D:
	var actor := Runner.new()
	actor.name = node_name
	kit.add_child(actor)
	if not actor.prepare(name_id, true):
		report.errors.append("could not prepare " + name_id)
		return actor
	actor.perform(feet,facing,height,"reach",0.0,0.3)
	return actor
