extends SceneTree
const Stage = preload("res://app/stage.gd")
const Catalog = preload("res://app/catalog.gd")
var stage := Stage.new()
var report := {"schema":"wc-studio-survey/1","sets":[],"errors":[]}
var dest := ""

func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	dest = stage.option("--out")
	if not dest.is_absolute_path():
		print("Provide an absolute --out directory")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	root.add_child(stage)
	stage.testing = true
	stage.paused = true
	await process_frame
	var actors := Catalog.ARTISTS.duplicate()
	if "--subset" in stage.args: actors = Array(stage.option("--subset").split(","))
	var list := Array(stage.option("--views","room,cinema").split(","))
	for actor in actors:
		var begin := Time.get_ticks_usec()
		if not stage.select_artist(actor):
			report.errors.append("Missing "+actor)
			continue
		var row := {"artist":actor,"scene":stage.unit.stats.duplicate(true),"load_ms":(Time.get_ticks_usec()-begin)*0.001,"shots":[]}
		for view in list:
			await shot(row,actor,view)
		report.sets.append(row)
		print("SURVEY ",actor," ",row.shots.size()," shots")
	report.godot = Engine.get_version_info().string
	report.renderer = RenderingServer.get_current_rendering_method()
	report.gpu = RenderingServer.get_video_adapter_name()
	report.resolution = [root.size.x,root.size.y]
	var out := FileAccess.open(dest.path_join("survey.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(report,"\t"))
	out.close()
	print("SURVEY_DONE ", report.sets.size()," ",report.errors)
	quit(0 if report.errors.is_empty() else 1)

func shot(row: Dictionary, actor: String, view: String) -> void:
	var sample := int(stage.option("--sample","80"))
	stage.paused = true
	if view=="closed": sample=stage.unit.lids.centers[0]
	if view=="open": sample=stage.unit.lids.centers[0]-5
	if view.begins_with("wrap"): sample=posmod(int(view.trim_prefix("wrap")),192)
	stage.clock = sample/24.0
	stage.expression = view if view in ["neutral","focus","delight","concern"] else ""
	stage.intensity = 1.
	stage.select_source(1 if view == "feed" else 0)
	stage.change_view(view if view in ["room","cinema","director","screen","split"] else "room")
	stage.camera_id = {"face":"C","orbit":"D","device":"B"}.get(view,"A")
	if view in ["open","closed","neutral","focus","delight","concern"] or view.begins_with("wrap"): stage.camera_id="C"
	stage.update_take()
	for i in 9: await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	var path := actor+"-"+view+".png"
	if picture.save_png(dest.path_join(path)) != OK: report.errors.append("Cannot save "+path)
	var metrics := {
		"picture":path,"frame":stage.cinema.frame if view=="cinema" else sample,
		"actor_digest":stage.unit.fingerprint(), "cam":stage.camera_id,
		"draws":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"graphics_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"program_fov":stage.program.fov,"focus_m":stage.focus_m}
	if view=="cinema" and (stage.cinema.frame<=0 or not stage.cinema.projection): report.errors.append("No recorded source or mapping "+actor)
	row.shots.append(metrics)
