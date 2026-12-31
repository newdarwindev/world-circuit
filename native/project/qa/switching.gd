extends "res://qa/playback.gd"
## Exercise actual screen-space pointer routing through the two compositor
## transforms, including the physical screen or the moving filmed display.
var shots:=[]
var max_error:=0.
var samples:=0

func on_screen(id: String, uv:=Vector2(.5,.5)) -> Vector2:
	var inset: Vector2=stage.board.device_uv(id,uv)
	match stage.view_mode:
		"cinema": return stage.cinema.position_on_screen(inset)
		"screen","split": return stage.screen_rect.position+stage.screen_rect.size*inset
		_: return stage.device.position_on_screen(stage.program,inset)

func use_tool(id:String)->bool:
	var bounds:Rect2=stage.board.tool_rect(id)
	if not bounds.has_area():return false
	var uv:Vector2=bounds.get_center()/stage.board.size
	var where:Vector2
	match stage.view_mode:
		"cinema":where=stage.cinema.position_on_screen(uv)
		"screen","split":where=stage.screen_rect.position+stage.screen_rect.size*uv
		_:where=stage.device.position_on_screen(stage.program,uv)
	var routed:Vector2=stage.project_canvas(where)
	if routed.distance_to(uv)>.001 or stage.board.control(routed)!=id:return false
	send_mouse(where)
	send_mouse(where,MOUSE_BUTTON_LEFT,false)
	await settle(9)
	return true

func tap(id: String, uv:=Vector2(.5,.5)) -> void:
	var target:=on_screen(id,uv)
	if id==stage.board.primary:
		var readback: Vector2=stage.project_pointer(target)
		max_error=maxf(max_error,readback.distance_to(uv))
		samples+=1
	send_mouse(target)
	send_mouse(target,MOUSE_BUTTON_LEFT,false)
	await settle(12)

func picture(file: String) -> void:
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image.save_png(out_dir.path_join(file+".png"))!=OK: report.failures.append("readback "+file)
	shots.append({"path":file+".png","primary":stage.board.primary,"source":stage.board.family,"view":stage.view_mode,"artist":stage.artist})

func signal_change(a: Image,b: Image,bounds: Rect2) -> Dictionary:
	var delta:=0.
	var amount:=0
	var strong:=0
	for y in range(int(bounds.position.y)+2,int(bounds.end.y)-2,2):
		for x in range(int(bounds.position.x)+2,int(bounds.end.x)-2,2):
			var diff:=absf(a.get_pixel(x,y).get_luminance()-b.get_pixel(x,y).get_luminance())
			delta+=diff
			amount+=1
			if diff>.045: strong+=1
	return {"mean_abs":delta/maxi(amount,1),"samples":amount,"changed":strong}

func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(12)
	var popup:=await click_area("source")
	var chosen:=await click_area("mix")
	var available:=await wait_for(func():return stage.board.enabled and stage.player.live,180)
	check("browser_camera_recording",popup and chosen and available and stage.device.active==stage.board.monitor() and stage.board.primary=="desk" and stage.board.family=="preview")
	if not available:
		await finish()
		return
	await settle(28)
	await picture("room")
	var start: Image=stage.board.monitor().get_image()
	await create_timer(2.75).timeout
	var finish_img: Image=stage.board.monitor().get_image()
	for id in ["game","camera"]:
		var diff:=signal_change(start,finish_img,stage.board.inks[id])
		check(id+"_pixels_active",diff.changed>10 and diff.mean_abs>.001,diff)
	await tap("desk",Vector2(.496,.082))
	check("physical_notebook_review_tab",stage.desk.active_tab==1,{"tab":stage.desk.active_tab})
	await tap("camera")
	check("camera_from_notebook",stage.board.primary=="camera" and not stage.gaming)
	await picture("wide-camera")
	var in_room:=await use_tool("lens")
	check("desk_lens_portrait",in_room and stage.board.primary=="camera" and stage.portrait!=null and stage.board.pictures.camera==stage.portrait.get_texture() and stage.alternate.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	if stage.portrait:
		await tap("camera",Vector2(.52,.53))
		check("guest_wave",stage.portrait.reaction>=0.0)
		await picture("desk-portrait")
	await press_release(KEY_F4)
	await settle(8)
	check("lens_panorama",stage.lookaround!=null and stage.portrait==null and stage.board.pictures.camera==stage.lookaround.get_texture() and stage.camera_input()==7)
	await press_release(KEY_F4)
	await settle(8)
	check("camera_restored",stage.camera_input()==1 and not stage.lookaround and not stage.portrait and stage.board.pictures.camera==stage.alternate.get_texture())
	var switched:=await use_tool("tape")
	var film_ready:=await wait_for(func():return stage.player.live and stage.player.kind==5 and stage.player.recorded_frame>0,180)
	check("projected_recording",switched and film_ready and stage.player.id==stage.artist and stage.board.family=="film" and stage.board.pictures.game==stage.player.get_video_texture())
	await press_release(KEY_F5)
	var restored_tape:=await wait_for(func():return stage.player.live and stage.player.kind==4 and stage.player.recorded_frame>0,180)
	check("preview_restored",restored_tape and stage.board.primary=="camera" and stage.board.family=="preview" and stage.player.id=="camera-tag")
	await press_release(KEY_F10)
	check("keyboard_cycles_primary",stage.board.primary=="game")
	await tap("desk")
	var to_film:=await click_area("cinema")
	await settle(40)
	await tap("desk",Vector2(.313,.09))
	check("tracked_notebook_tab",to_film and stage.cinema.projection and stage.desk.active_tab==0,{"frame":stage.cinema.frame})
	await picture("tracked")
	await tap("game")
	check("tracked_preview_selected",stage.board.primary=="game" and not stage.gaming)
	await tap("game")
	var loaded:=await settled_game("camera-tag")
	check("live_after_recorded",loaded and stage.board.family=="live" and stage.board.primary=="game" and stage.view_mode=="screen",status_summary())
	if not loaded:
		await finish()
		return
	await picture("live-setup")
	await tap("game",Vector2(.5,.52))
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	wheel.position=on_screen("game",Vector2(.86,.88))
	wheel.global_position=wheel.position
	wheel.pressed=true
	Input.parse_input_event(wheel)
	await settle(24)
	await tap("game",Vector2(.835,.955))
	var begun:=await wait_for(func():return stage.game.last.get("round",{}).get("status")=="playing" and stage.game.scene_frame().get("point") is Array,300)
	await settle(50)
	var initial: Variant=stage.game.scene_frame().get("point")
	var changes:=[]
	send_key(KEY_W,true)
	for k in 30:
		await settle(2)
		var p: Variant=stage.game.scene_frame().get("point")
		if p is Array and (changes.is_empty() or changes.back()!=p): changes.append(p)
	var moved: bool=initial is Array and changes.any(func(pt):return pt[1]<initial[1]-.01)
	check("play_through_nested_viewport",begun and moved and stage.game.last.get("round",{}).get("phaseSource")=="game-ui",{"state":status_summary(),"start":initial,"points":changes})
	await picture("live-input")
	await tap("camera")
	var held:=await wait_for(func():return stage.game.last.get("paused",false),240)
	send_key(KEY_W,false)
	check("switch_releases_and_pauses",held and stage.board.primary=="camera" and stage.game.down.is_empty(),status_summary())
	await picture("camera-main")
	var child:int=stage.game.pid
	var live_lens:=await use_tool("lens")
	await settle(15)
	check("same_game_during_portrait",live_lens and stage.portrait!=null and stage.board.primary=="camera" and stage.game.pid==child and child>0 and stage.game.last.get("paused",false) and stage.board.pictures.game==stage.game.pixels)
	await picture("camera-call")
	await press_release(KEY_F5)
	check("no_tape_over_game",not stage.board.tool_rect("tape").has_area() and stage.board.family=="live" and stage.game.pid==child and stage.game.last.get("paused",false) and not stage.player.stream)
	await press_release(KEY_F4)
	await settle(8)
	check("same_game_during_scout",stage.lookaround!=null and stage.portrait==null and stage.game.pid==child and stage.game.last.get("paused",false))
	await press_release(KEY_F4)
	await settle(8)
	await tap("desk")
	var before: int=stage.desk.active_tab
	await press_release(KEY_TAB)
	check("game_isolated_from_desk",stage.desk.active_tab!=before and stage.game.down.is_empty() and stage.game.last.get("paused",false))
	await tap("game")
	var restored:=await wait_for(func():return not stage.game.last.get("paused",true),180)
	check("return_resumes",restored and stage.board.primary=="game",status_summary())
	await click_area("game_pause")
	var explicit_pause:=await wait_for(func():return stage.game.last.get("paused",false),240)
	await tap("desk")
	await press_release(KEY_F9)
	await settle(45)
	check("manual_pause_preserved",explicit_pause and stage.game.last.get("paused",false) and stage.board.pictures.is_empty() and stage.board.sink.render_target_update_mode==SubViewport.UPDATE_DISABLED and stage.device.active==stage.game.pixels)
	var closed:=await end_game()
	check("no_orphaned_source",closed and not stage.board.enabled and stage.game.pixels==null)
	await click_area("cast")
	await settle(6)
	await picture("cast")
	var cast:=await click_area("cast-fox")
	await settle(15)
	if not cast or stage.artist!="fox":
		check("select_fox",false,{"actor":stage.artist})
		await finish()
		return
	await press_release(KEY_F9)
	await click_area("cinema")
	await settle(36)
	await tap("desk",Vector2(.504,.124))
	check("portrait_phone_review_tab",stage.board.tall and stage.cinema.projection and stage.desk.active_tab==1,{"orientation":stage.board.sink.size,"frame":stage.cinema.frame})
	await picture("portrait")
	await tap("camera")
	var through_phone:=await use_tool("lens")
	check("movie_phone_lens",through_phone and stage.portrait!=null and stage.board.tall and stage.board.portrait_feed and stage.cinema.projection)
	var old_camera:bool=stage.board.primary=="camera"
	await press_release(KEY_F6)
	await settle(10)
	var stopped:bool=stage.circuit.active and not stage.board.enabled and stage.board.pictures.is_empty()
	await press_release(KEY_ESCAPE)
	await settle(20)
	check("map_return_restores",old_camera and stopped and not stage.circuit.active and stage.board.enabled and stage.board.primary=="camera" and stage.device.active==stage.board.monitor())
	check("map_retains_mix_lens",stage.portrait!=null and stage.portrait.artist=="fox" and stage.board.portrait_feed and stage.board.pictures.camera==stage.portrait.get_texture())
	await press_release(KEY_F9)
	await settle(12)
	check("lens_teardown",stage.portrait==null and stage.lookaround==null and not stage.board.enabled and stage.mix_lens==-1 and stage.mix_tape==-1)
	check("nested_pointer_error",samples>=6 and max_error<.0001,{"normalized_maximum":max_error,"samples":samples})
	await finish()

func finish() -> void:
	if stage.gaming: await end_game()
	report["schema"]="wc-studio-mix/1"
	report["images"]=shots
	report["transport"]=stage.game.transport_report
	report["passed"]=report.failures.is_empty() and report.checks.size()>=18
	var file:=FileAccess.open(out_dir.path_join("mix.json"),FileAccess.WRITE)
	file.store_line(JSON.stringify(report,"\t"))
	file.close()
	print("MIX_DONE ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
