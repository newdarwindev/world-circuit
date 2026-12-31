extends "res://qa/switching.gd"
## Use the actual source menu, composited panel and physical device input.
## Assert visual change at the GPU readback, not only program intent.
func drag_over(first:Vector2,last:Vector2)->void:
	send_mouse(first)
	await settle(3)
	var motion:=InputEventMouseMotion.new()
	motion.position=last
	motion.global_position=last
	motion.relative=last-first
	Input.parse_input_event(motion)
	await settle(4)
	send_mouse(last,MOUSE_BUTTON_LEFT,false)
	await settle(4)

func readout()->Image:
	var image:Image=stage.lookaround.get_texture().get_image()
	image.resize(320,180,Image.INTERPOLATE_BILINEAR)
	return image

func report_view(key:String,prior:Image)->void:
	var diff:=signal_change(prior,readout(),Rect2(0,0,320,180))
	check(key,not stage.lookaround.dragging and diff.changed>350 and diff.mean_abs>.012,diff)

func run()->void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(12)
	var chosen:=await click_area("source")
	chosen=await click_area("scout") if chosen else false
	await settle(10)
	check("interactive_source",chosen and stage.view_mode=="screen" and stage.feed_id==7 and stage.lookaround!=null)
	if stage.lookaround==null:
		await complete()
		return
	await picture("entry")
	var first:=readout()
	var point:Vector2=stage.screen_rect.get_center()
	await drag_over(point,point+stage.screen_rect.size*Vector2(.29,-.05))
	report_view("screen_drag",first)
	var fov:float=stage.lookaround.field
	send_mouse(point,MOUSE_BUTTON_WHEEL_UP)
	await settle(5)
	check("wheel_zoom",is_equal_approx(stage.lookaround.field,fov-5.))
	await press_release(KEY_0)
	check("reset_pixels",signal_change(first,readout(),Rect2(0,0,320,180)).changed==0 and stage.lookaround.aim.is_zero_approx())
	await press_release(KEY_RIGHT)
	report_view("arrow",first)
	await press_release(KEY_0)
	await press_release(KEY_F9)
	await settle(8)
	check("board_uses_camera",stage.board.enabled and stage.board.primary=="camera" and stage.board.room_feed and stage.board.pictures.camera==stage.lookaround.get_texture())
	first=readout()
	await drag_over(on_screen("camera"),on_screen("camera",Vector2(.78,.52)))
	report_view("mixer_drag",first)
	await picture("mix")
	var saved:Vector2=stage.lookaround.aim
	await tap("desk")
	await press_release(KEY_RIGHT)
	check("inactive_camera_unchanged",stage.board.primary=="desk" and stage.lookaround.aim==saved)
	await tap("camera")
	await press_release(KEY_F9)
	await press_release(KEY_0)
	var room:=await click_area("room")
	await settle(7)
	first=readout()
	var a:Vector2=stage.device.position_on_screen(stage.program,Vector2(.42,.55))
	var b:Vector2=stage.device.position_on_screen(stage.program,Vector2(.73,.42))
	check("on_glass",room and stage.device.active==stage.lookaround.get_texture() and stage.project_pointer(a).distance_to(Vector2(.42,.55))<.003)
	await drag_over(a,b)
	report_view("device_drag",first)
	await picture("glass")
	await press_release(KEY_F2)
	check("unloaded",stage.lookaround==null and stage.feed_id==0 and stage.view_mode=="room" and stage.device.active==stage.surface.get_texture())
	await press_release(KEY_F2)
	stage.lookaround.view(Vector2(3.*PI,2.*PI),10.)
	await settle(4)
	check("bounds",absf(stage.lookaround.aim.x)<=PI+.00001 and stage.lookaround.aim.y<=PI*.5+.00001 and stage.lookaround.field==34.)
	report.rooms={}
	var actors:=args_value("--subset",",".join(Catalog.ARTISTS)).split(",")
	for who in actors:
		var loaded:bool=stage.select_artist(who)
		if stage.lookaround==null:
			check(who+"_image",false)
			continue
		stage.lookaround.center()
		await settle(6)
		first=readout()
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(first.get_data())
		var digest:=h.finish().hex_encode()
		check(who+"_image",loaded and stage.lookaround.artist==who and not digest in report.rooms.values() and stage.device.active==stage.lookaround.get_texture())
		report.rooms[who]=digest
		stage.lookaround.view(Vector2(PI,0),67.)
		await settle(4)
		report_view(who+"_back",first)
		if who=="cat" or who=="eagle": await picture(who+"-back")
	await press_release(KEY_F2)
	check("no_camera_left",stage.lookaround==null and not stage.board.enabled)
	await complete()

func complete()->void:
	report.schema="wc-interactive-panorama/1"
	report.images=shots
	report.lite=stage.lite
	report.passed=report.failures.is_empty()
	var output:=FileAccess.open(out_dir.path_join("scouting.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t")+"\n")
	output.close()
	print("SCOUTING ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
