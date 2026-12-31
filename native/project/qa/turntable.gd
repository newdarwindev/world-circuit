extends SceneTree
## Actual GPU renders for owner silhouette review. Each sheet is a raster of
## independent camera angles and native detail distances, never a rotated still.
const Production = preload("res://app/production.gd")
const Catalog = preload("res://app/catalog.gd")
const Lights = preload("res://app/lights.gd")
const Faces = preload("res://app/motion.gd")
const SIZE := Vector2i(392,392)
const VIEWS := 8
var folder := ""
var stage := Node3D.new()
var unit: Production
var lens := Camera3D.new()
var lighting := Lights.new()
var fill := DirectionalLight3D.new()
var failures := []
var results := []
var summary := {"schema":"wc-silhouette-angles/1","kind":"recorded geometry evidence only"}
var args := OS.get_cmdline_user_args()

func _initialize() -> void:
	run.call_deferred()

func opt(id: String,fallback: String) -> String:
	var i:=args.find(id)
	return args[i+1] if i>=0 and i+1<args.size() else fallback

func run() -> void:
	folder=opt("--out","")
	if not folder.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	root.add_child(stage)
	stage.add_child(lighting)
	lighting.setup(false)
	lighting.environment.background_color=Color("353b50")
	lighting.environment.ambient_light_energy=.58
	lens.add_child(fill)
	fill.light_color=Color("ffeace")
	fill.light_energy=.91
	fill.rotation_degrees=Vector3(-23.,-25.,0.)
	fill.light_specular=.42
	fill.shadow_enabled=false
	stage.add_child(lens)
	lens.current=true
	lens.near=.05
	lens.far=22.
	# Lights are visual instances. The isolation mask must include them.
	for light in [lighting.sunlight,lighting.key,lighting.rim,lighting.screen,lighting.practical,fill]:
		light.layers=4
	lens.cull_mask=4
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	if root.size!=SIZE: root.size=SIZE
	for j in 6: await RenderingServer.frame_post_draw
	var actors:=Catalog.ARTISTS.duplicate()
	if opt("--subset",""): actors=Array(opt("--subset","").split(","))
	for who in actors:
		if unit:
			unit.hide()
			unit.queue_free()
		unit=Production.new()
		unit.detail_level=clampi(int(opt("--lod","0")),0,2)
		stage.add_child(unit)
		if not unit.populate(who):
			failures.append("load "+who)
			continue
		lighting.relight(who)
		lighting.screen.light_energy=.015
		lighting.environment.ambient_light_energy=.68
		lighting.environment.ambient_light_color=Color("e3e1f8")
		unit.stage_set.hide()
		unit.pose(.58)
		unit.lids.evaluate(.58)
		await take_views(who)
	summary["angles_degrees"]=[0,45,90,135,180,225,270,315]
	summary["frames_per_sheet"]=16
	summary["sampling"]="Rows 1–2 use 2.34 m vertical coverage, rows 3–4 use 1.22 m. Orthographic. Identical pose."
	summary["identity_signoff"]="UNKNOWN"
	summary["front_landmarks"]="UNKNOWN"
	summary["renderer"]=RenderingServer.get_current_rendering_method()
	summary["gpu"]=RenderingServer.get_video_adapter_name()
	summary["engine"]=Engine.get_version_info().string
	summary["errors"]=failures
	summary["entries"]=results
	var f:=FileAccess.open(folder.path_join("turntable.json"),FileAccess.WRITE)
	f.store_line(JSON.stringify(summary,"\t"))
	f.close()
	print("TURNTABLE ",results.size()," errors ",failures)
	quit(0 if failures.is_empty() and actors.size()==results.size() else 1)

func take_views(who: String) -> void:
	var sheet: Image=null
	var views:=0
	var digests:={}
	var out:=folder.path_join(who+".jpg")
	for scale in 2:
		for j in VIEWS:
			var angle:=j*TAU/VIEWS
			var target:=Vector3(-.64,1.02 if not scale else 1.395,0.)
			lens.size=2.34 if not scale else 1.22
			lens.position=target+Vector3(sin(angle)*4.65,.43,cos(angle)*4.65)
			lens.look_at(target)
			for wait in (6 if j==0 else 3): await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			if not image or image.is_empty():
				failures.append("missing pixels "+who)
				return
			image.convert(Image.FORMAT_RGB8)
			var wh:=image.get_size()
			if not sheet: sheet=Image.create(wh.x*4,wh.y*4,false,Image.FORMAT_RGB8)
			var pos:=Vector2i(j%4,j/4+2*scale)*wh
			sheet.blit_rect(image,Rect2i(Vector2i.ZERO,wh),pos)
			var data:=HashingContext.new()
			data.start(HashingContext.HASH_SHA256)
			data.update(image.get_data())
			digests[data.finish().hex_encode()]=true
			views+=1
	if digests.size()!=16: failures.append("repeated view "+who)
	if sheet.save_jpg(out,.946)!=OK: failures.append("write "+who)
	var entry:={"actor":who,"detail":unit.detail_level,"rendered":views,"distinct":digests.size(),
		"sheet":out.get_file(),"sheet_size":[sheet.get_width(),sheet.get_height()],
		"sha256":FileAccess.get_sha256(out),"actor_sha256":FileAccess.get_sha256(unit.stats.cast_file)}
	results.append(entry)
	print("CAMERA_REVIEW ",who," ",entry.distinct)
