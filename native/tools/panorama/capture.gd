extends SceneTree
## Offline fixed-eye clean plates. No character, live UI, furniture layers,
## animation clocks, camera tracking or staged objects are instantiated.
const Catalog = preload("res://app/catalog.gd")
const Production = preload("res://app/production.gd")
const Lights = preload("res://app/lights.gd")
const Grid = preload("../../tests/panorama/grid.gd")
const EYE:=Vector3(0,1.39,2.716)
const FACE_SIZE:=2048
const GUARD:=2.
const SIDES:={"north":Vector3.FORWARD,"east":Vector3.RIGHT,"south":Vector3.BACK,"west":Vector3.LEFT,"top":Vector3.UP,"bottom":Vector3.DOWN}
var face:=SubViewport.new()
var sheet:=SubViewport.new()
var combine:=ShaderMaterial.new()
var lens:=Camera3D.new()
var args:=OS.get_cmdline_user_args()
var target:=""
var source:=""
var room:Node3D
var job:={}
var jobs:=[]
var shader_path:=""
var issues:=[]

func arg(key:String,fallback:="")->String:
	var i:=args.find(key)
	return args[i+1] if i>=0 and i+1<args.size() else fallback

func _initialize()->void: start.call_deferred()

func start()->void:
	target=arg("--out")
	source=arg("--rooms")
	if not target.is_absolute_path() or DisplayServer.get_name()=="headless":
		quit(2);return
	DirAccess.make_dir_recursive_absolute(target)
	face.gui_disable_input=true
	face.render_target_update_mode=SubViewport.UPDATE_DISABLED
	face.world_3d=World3D.new()
	face.size=Vector2i(FACE_SIZE,FACE_SIZE)
	face.msaa_3d=Viewport.MSAA_4X
	face.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	face.use_taa=false
	root.add_child(face)
	face.add_child(lens)
	lens.position=EYE
	lens.near=.04
	lens.far=75.
	lens.current=true
	var scale_factor:float=(FACE_SIZE-2.*GUARD)/FACE_SIZE
	lens.fov=rad_to_deg(2.*atan(1./scale_factor))
	sheet.size=Vector2i(4096,2048)
	sheet.gui_disable_input=true
	sheet.disable_3d=true
	sheet.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(sheet)
	shader_path=get_script().resource_path.get_base_dir().path_join("latlong.gdshader")
	if arg("--shader")!="": shader_path=arg("--shader")
	shader_path=shader_path.simplify_path()
	if not FileAccess.file_exists(shader_path):
		push_error("Missing projection shader at "+shader_path)
		quit(3);return
	combine.shader=Shader.new()
	combine.shader.code=FileAccess.get_file_as_string(shader_path)
	combine.set_shader_parameter("scale",scale_factor)
	var panel:=ColorRect.new()
	panel.material=combine
	panel.size=sheet.size
	sheet.add_child(panel)
	var actors:=arg("--actors",",".join(Catalog.ARTISTS)).split(",")
	for who in actors:
		if not (who in Catalog.ARTISTS or who=="grid"):issues.append("unknown name");break
		if not prepare(who):issues.append("setup failure for "+who);break
		await compose(who)
		jobs.append(job)
		room.queue_free()
		await process_frame
		await process_frame
		if issues:break
	var report:={"schema":"wc-clean-sky/1","engine":Engine.get_version_info().string,
		"adapter":RenderingServer.get_video_adapter_name(),"projection":"equirectangular",
		"eye":[EYE.x,EYE.y,EYE.z],"forward":"-Z","east":"+X","up":"+Y","yaw":0,
		"size":[4096,2048],"cube_face_px":FACE_SIZE,"axis_order":SIDES.keys(),"guard_px":GUARD,
		"fov_degrees":lens.fov,"shader":FileAccess.get_sha256(shader_path),"captures":jobs,"issues":issues}
	var output:=FileAccess.open(target.path_join("camera.json"),FileAccess.WRITE)
	if not output:quit(2);return
	output.store_string(JSON.stringify(report,"\t")+"\n")
	output.close()
	print("SKY_DONE ",jobs.size()," ",issues)
	quit(0 if not issues and jobs.size()==actors.size() else 1)

func prepare(who:String)->bool:
	job={"id":who,"cube":[]}
	room=Node3D.new()
	face.add_child(room)
	if who=="grid":
		var env:=Environment.new()
		env.background_mode=Environment.BG_COLOR
		env.background_color=Color.BLACK
		env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
		face.world_3d.environment=env
		var marks:=Grid.new()
		room.add_child(marks)
		marks.position=EYE
		marks.build()
		return true
	var file:=source.path_join(who+".glb")
	if not file.is_absolute_path() or not FileAccess.file_exists(file):return false
	var assets:=Production.new()
	room.add_child(assets)
	# The empty production skips populate(), so own the unused face helper here.
	assets.add_child(assets.lids)
	var shell:=assets.import_glb(file,1,"architecture")
	if not shell:return false
	room.add_child(shell)
	if shell.find_children("*","AnimationPlayer",true,false) or shell.find_children("*","Skeleton3D",true,false):
		issues.append("animated geometry "+who);return false
	job.shell=FileAccess.get_sha256(file)
	job.stats=assets.stats
	var lights:=Lights.new()
	room.add_child(lights)
	lights.setup(false)
	lights.relight(who)
	var env:=lights.environment
	# View-dependent effects would change at cube boundaries.
	env.glow_enabled=false
	env.ssao_enabled=false
	env.adjustment_saturation=1.02
	env.ambient_light_energy=.54
	env.background_color=Color.MAGENTA
	lights.sunlight.light_energy*=1.34
	lights.rim.light_energy=.48
	lights.key.light_energy=1.18
	lights.screen.light_energy=0.
	var fill:=lights.point(Vector3(.86,2.40,2.60),Color("ffd199"),1.4,5.)
	fill.light_size=.48
	fill.light_specular=.1
	var bounce:=lights.point(Vector3(-1.25,1.75,1.),Color("f38742"),.83,4.8)
	bounce.light_specular=.08
	job.exposure=env.tonemap_exposure
	return true

func compose(who:String)->void:
	for key in SIDES:
		var direction:Vector3=SIDES[key]
		var up:=Vector3.UP if direction.y==0 else Vector3.BACK*direction.y
		lens.look_at(EYE+direction,up)
		for n in (8 if key=="north" else 3):
			face.render_target_update_mode=SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		var result:=face.get_texture().get_image()
		if not result or result.get_size()!=face.size:
			issues.append(who+" face "+key)
			return
		result.convert(Image.FORMAT_RGB8)
		var image:=ImageTexture.create_from_image(result)
		combine.set_shader_parameter(key,image)
		var context:=HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(result.get_data())
		var row:={"face":key,"rgb8_sha256":context.finish().hex_encode()}
		if "--faces" in args:
			var location:=target.path_join(who+"-"+key+".png")
			if result.save_png(location)!=OK:issues.append("face export "+key)
		job.cube.append(row)
	for attempt in 3:
		sheet.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	var panorama:=sheet.get_texture().get_image()
	if not panorama or panorama.get_size()!=sheet.size:issues.append("missing sheet");return
	panorama.convert(Image.FORMAT_RGB8)
	var dest:=target.path_join(who+".png")
	if panorama.save_png(dest)!=OK:issues.append("write "+who);return
	job.png=FileAccess.get_sha256(dest)
	if who!="grid":
		var encoded:=target.path_join(who+".jpg")
		if panorama.save_jpg(encoded,.962)!=OK:issues.append("JPEG "+who);return
		job.jpg=FileAccess.get_sha256(encoded)
	print("PANORAMA ",who," ",job.png)
