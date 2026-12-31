extends "res://qa/switching.gd"
## A landscape stream on 3D glass leaves two non-interactive areas.
func band(stage_uv:Vector2) -> Vector2:
	var d=stage.device
	return stage.program.unproject_position(d.holder.to_global(Vector3(
		(stage_uv.x-.5)*d.extent.x,(.5-stage_uv.y)*d.extent.y,.0006)))

func inspect_frame(source:String,active:bool)->void:
	var frame=stage.program_frame
	var tag:String=stage.artist+" "+source
	check(tag+" / plane",frame and frame.plane.visible==active)
	if not frame or not active:return
	var buffer:Image=frame.viewport.get_texture().get_image()
	var transparent:=buffer.get_pixel(270,470).a<.01
	var edges:=buffer.get_pixel(270,222).a>.99 and buffer.get_pixel(270,724).a>.99
	var ignored:bool=stage.project_pointer(band(Vector2(.5,.12))).x<0. and stage.project_pointer(band(Vector2(.5,.9))).x<0.
	var target:Vector2=stage.device.position_on_screen(stage.program,Vector2(.37,.62))
	var restored:Vector2=stage.project_pointer(target)
	check(tag+" / picture",transparent and edges and frame.canvas.source==source,{"center_alpha":buffer.get_pixel(270,470).a})
	check(tag+" / rays",ignored and restored.distance_to(Vector2(.37,.62))<.0001,{"ignored":ignored,"uv":str(restored)})

func run()->void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path():quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	await settle(8)
	for who in ["frog","panda","otter","fox"]:
		stage.select_source(0)
		stage.select_artist(who)
		stage.change_view("room")
		stage.camera_id="A"
		await settle(12)
		inspect_frame("Browser",false)
		var source:String={"frog":"Live camera","panda":"R1 film","otter":"Preview","fox":"Portrait"}[who]
		stage.select_source({"frog":1,"panda":5,"otter":4,"fox":6}[who])
		if who in ["otter","panda"]:
			await wait_for(func():return stage.player.live,160)
		await settle(10)
		inspect_frame(source,true)
		await picture(who+"-program")
		if who=="otter":
			var screen:Vector2=stage.device.position_on_screen(stage.program,Vector2(.47,.56))
			send_mouse(screen)
			send_mouse(screen,MOUSE_BUTTON_LEFT,false)
			var ok:=await settled_game("game-mutation")
			check("launch_from_picture",ok, status_summary())
			if not ok: break
			if stage.view_mode=="screen":await press_release(KEY_F8)
			await settle(10)
			inspect_frame("Game",true)
			check("verified_game_on_phone",stage.view_mode=="room" and stage.device.active==stage.game.pixels and stage.game.received>1 and stage.program_frame.canvas.title=="Game Mutation")
			await picture("otter-game")
			await end_game()
	stage.select_artist("owl")
	await settle(6)
	check("released_with_phone",stage.program_frame==null and not stage.gaming)
	report.schema="wc-projected-phone/1"
	report.images=shots
	report.passed=report.failures.is_empty()
	var out:=FileAccess.open(out_dir.path_join("phones.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(report,"\t")+"\n")
	out.close()
	print("PHONES ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
