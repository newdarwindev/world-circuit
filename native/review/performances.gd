extends SceneTree
## Render the artist performances directly with the frozen Studio runtime.
## Offscreen Godot viewports only. No desktop pixels or player saves.
const Stage=preload("res://app/stage.gd")
const Catalog=preload("res://app/catalog.gd")
const Portrait=preload("res://portrait/booth.gd")
const FRAMES:=192
const RATE:=24.0
const SIZE:=Vector2i(1920,1080)
var stage:=Stage.new()
var failed:=""
var root_dir:=""
var proof:=false

func _initialize()->void:
	begin.call_deferred()

func begin()->void:
	root_dir=stage.option("--out")
	var kind:=stage.option("--performance","room")
	if not root_dir.is_absolute_path() or DisplayServer.get_name()=="headless" or "--qa" not in stage.args or not kind in ["room","portrait"]:
		print("Provide --qa, an empty --out folder, and --performance room or portrait.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(root_dir)!=OK or not DirAccess.get_files_at(root_dir).is_empty() or not DirAccess.get_directories_at(root_dir).is_empty():
		print("Use a new folder")
		quit(3)
		return
	proof="--proof-frames" in stage.args
	root.add_child(stage)
	stage.set_process(false)
	stage.set_process_input(false)
	stage.deck.clean=true
	stage.deck.hide()
	stage.paused=false
	await process_frame
	if root.size!=SIZE: print("Bad resolution ",root.size);quit(2);return
	var artists:=stage.option("--roster",",".join(Catalog.ARTISTS)).split(",")
	var rows:=[]
	for name in artists:
		if name not in Catalog.ARTISTS:
			failed="Unknown artist"
			break
		if kind=="portrait" and not Portrait.supported(name):continue
		var row:=await capture(name,kind)
		if not failed.is_empty():break
		rows.append(row)
		print("REVIEW_CAPTURE ",name," ",row.count," poses ",row.distinct_pose_count)
	var result:={"schema":"studio-performances/1","kind":kind,"engine":Engine.get_version_info().string,
		"test_only":proof,"width":SIZE.x,"height":SIZE.y,"fps":RATE,"artist_count":rows.size(),
		"rendering_method":RenderingServer.get_current_rendering_method(),"source":"Godot Studio", "prior_readback":stage.option("--prior")!="",
		"failure":failed,"clips":rows}
	var file:=FileAccess.open(root_dir.path_join("captures.json"),FileAccess.WRITE)
	if not file: quit(2);return
	file.store_line(JSON.stringify(result,"\t"))
	file.close()
	print("REVIEW_END ",kind," ",rows.size()," ",failed)
	quit(0 if failed.is_empty() and rows.size() else 1)

func pose(k:int,kind:String)->void:
	# Use an integer sample with a tiny subframe offset for floor-to-frame mapping.
	stage.clock=(k+.0001)/RATE
	var t:=k/191.0
	if kind=="portrait":
		stage.portrait.interest=Vector2(.19*sin(t*TAU*2.),-.074*cos(t*TAU*3.))
		stage.portrait.reaction=stage.clock-2.72
		stage.portrait.lens.fov=stage.portrait.frame_fov+.32*pow(sin(t*PI),2.)
		stage.portrait.lens.look_at(Vector3(0.,stage.portrait.frame_aim,.025))
	else:
		# New A/C/A review cut. Preserve the release's separate A/B/A fixture.
		stage.camera_id="C" if k>=72 and k<120 else "A"
		stage.orbit=Vector2.ZERO
		if k<72:
			stage.orbit=Vector2(lerpf(-.067,0.,smoothstep(0.,71.,k)),.042*(1.-smoothstep(0.,71.,k)))
		elif k<120:
			stage.orbit.x=lerpf(-.058,.047,smoothstep(72.,119.,k))
		else:
			stage.orbit=Vector2(lerpf(0.,-.067,smoothstep(120.,191.,k)),.042*smoothstep(120.,191.,k))
		if stage.artist in ["wolf","eagle"]:
			stage.orbit.x-=.205
		var delight:=smoothstep(121.,134.,k)*(1.-smoothstep(158.,180.,k))
		stage.expression="delight" if k>=121 else ""
		stage.intensity=delight if k>=121 else 1.
	stage.update_take()
	if kind=="room":
		# Centre the face and retain ear tips in the 16:9 review frame.
		# Only this output camera moves. The release cameras remain unchanged.
		if stage.camera_id=="C":
			var aim_y:float={"ganesha":1.414,"beetle":1.521,"panda":1.46,"owl":1.458}.get(stage.artist,1.433)
			stage.program.look_at(Vector3(-.64,aim_y,.145))
			stage.program.fov*=1.215 if stage.artist=="beetle" else 1.125
		elif stage.artist=="ganesha":
			stage.program.fov*=1.082
		else:
			stage.program.fov*=1.025

func capture(name:String,kind:String)->Dictionary:
	var path:=root_dir.path_join(name)
	if DirAccess.make_dir_recursive_absolute(path)!=OK:failed="Cannot create directory";return {}
	stage.select_source(0)
	stage.change_view("room")
	stage.camera_id="A"
	stage.orbit=Vector2.ZERO
	stage.expression=""
	stage.pose=""
	stage.intensity=1.
	if stage.artist!=name and not stage.select_artist(name):
		failed="Could not load "+name
		return {}
	stage.deck.hide()
	if kind=="portrait":
		stage.select_source(6)
		if not stage.portrait:failed="Portrait failed for "+name;return {}
		stage.change_view("screen")
	else:
		# A live secondary camera signals the performer's response without a game title.
		stage.select_source(1)
	for i in 12:
		pose(0,kind)
		await RenderingServer.frame_post_draw
	var unit=stage.portrait.unit if kind=="portrait" else stage.unit
	var info:={"artist":name,"kind":kind,"rig":FileAccess.get_sha256(unit.stats.cast_file),
		"source":"portrait" if kind=="portrait" else "secondary-camera","count":0,"frames":[]}
	var unique:={}
	for k in FRAMES:
		if proof and not k in [0,48,71,72,92,119,120,149,191]:continue
		pose(k,kind)
		await RenderingServer.frame_post_draw
		if root.size!=SIZE or stage.gaming or stage.deck.visible or (kind=="room" and stage.feed_id!=1):
			failed="Unexpected source or layout at "+str(k)
			break
		var image:=root.get_texture().get_image()
		var measurements:={}
		if kind=="room":
			var prev:=stage.option("--prior")
			if prev!="":
				image=Image.load_from_file(prev.path_join(name).path_join("%03d.jpg"%k))
				if not image or image.is_empty():failed="No prior frame";break
			measurements=panel_readback(image,true)
			var needs_signal:bool=stage.camera_id=="A" or measurements.seen>=32
			if k in [0,71,72,119,120,191] or (needs_signal and not measurements.signal):
				var from_camera:=stage.alternate.get_texture().get_image()
				measurements["camera"]=panel_readback(from_camera,false)
				if not measurements.camera.signal:
					failed="No signal from Camera 2 in "+name+" at "+str(k)
				if needs_signal and not measurements.signal:
					image.save_png(path.path_join("missing-panel.png"))
					from_camera.save_png(path.path_join("camera-two.png"))
					failed="Unlit room projection "+name+" at "+str(k)+" "+JSON.stringify(measurements)
				if not failed.is_empty():break
		var dest:=path.path_join("%03d.jpg"%k)
		if image.get_size()!=SIZE or image.save_jpg(dest,.974)!=OK:
			failed="Bad frame "+name+" "+str(k)
			break
		var mark:String=unit.fingerprint()
		unique[mark]=true
		var camera=stage.portrait.lens if kind=="portrait" else stage.program
		var motion=stage.portrait.performer if kind=="portrait" else stage.acting
		info.frames.append({"i":k,"sha256":FileAccess.get_sha256(dest),
			"pose_hash":mark,"monitor":measurements,"camera":"P" if kind=="portrait" else stage.camera_id,
			"pose":motion.pose_name,"expression":motion.expression,"weight":motion.weight,
			"transform":str(camera.global_transform),"vertical_fov":camera.fov})
		info.count+=1
	info.distinct_pose_count=unique.size()
	if unique.size()<int(info.count*.75):
		failed="Not enough motion in "+name+" "+str(unique.size())
	return info

# Measure the physical screen in the rendered room. A moving host can mask
# a dead screen in a global contrast or whole-frame checksum test.
func panel_readback(image:Image,projected:bool)->Dictionary:
	var seen:=0
	var dark:=0
	var peak:=0.
	var low:=1.
	var sum:=0.
	for row in 13:
		for col in 21:
			var uv:=Vector2(.09+.82*(col+.5)/21.,.10+.8*(row+.5)/13.)
			var pixel:Vector2=stage.device.position_on_screen(stage.program,uv) if projected else uv*Vector2(image.get_size())
			if not Rect2(Vector2.ONE,Vector2(image.get_size())-Vector2.ONE*2.).has_point(pixel): continue
			var c:=image.get_pixelv(Vector2i(pixel))
			var v:=.2126*c.r+.7152*c.g+.0722*c.b
			if v<=.035:dark+=1
			seen+=1
			sum+=v
			peak=maxf(peak,v)
			low=minf(low,v)
	var visible_detail:=seen>=32 and peak-low>.06 and dark<seen*.97
	return {"seen":seen,"dark":dark,"mean":sum/maxi(seen,1),"range":peak-low,"signal":visible_detail}
