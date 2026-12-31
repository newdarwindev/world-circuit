extends "res://qa/playback.gd"
## Real bridge and engine. A live host with no board is recorded, never a pass.
func tap_px(x:float,y:float)->void:
	click_uv(Vector2(x/1200.,y/720.))
	await settle(19)

func down_scroll()->void:
	var at:Vector2=stage.screen_rect.position+stage.screen_rect.size*Vector2(.75,.66)
	send_mouse(at,MOUSE_BUTTON_WHEEL_DOWN)
	await settle(17)

func start_live(mode:String)->bool:
	# Same 1200 x 720 virtual surface regardless of window dimensions.
	match mode:
		"portal-arcade":
			await tap_px(415,617)
		"zoo-shift":
			await tap_px(189,666)
			root.get_texture().get_image().save_png(out_dir.path_join("pipeline-intro.png"))
			await tap_px(600,539)
		"game-mutation":
			await tap_px(572,693)
		"camera-tag":
			await tap_px(600,374)
			await down_scroll()
			await tap_px(1002,688)
		"world-anarchy":
			await tap_px(583,351)
			await press_release(KEY_RIGHT)
		"windowball":
			await tap_px(600,360)
			await press_release(KEY_SPACE)
		"perspective-break":
			# Center of the visible two-seat control in the 1200 × 720
			# browser fixture. The space above the solo control is a gap.
			await tap_px(470,606)
		"director-cut":
			await tap_px(968,542)
	var ready:=await wait_for(func():
		return stage.game.scene_frame().get("board",{}).get("phase","") in ["watch","play"],438)
	return ready

func run()->void:
	report.schema="wc-playfield/1"
	var study:="--study" in OS.get_cmdline_user_args()
	report["live"]=not study
	report["resolution"]=Array([root.size.x,root.size.y])
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(12)
	var names:=args_value("--subset","camera-tag,windowball,perspective-break,world-anarchy,director-cut,portal-arcade,zoo-shift,game-mutation")
	for who in names.split(","):
		stage.request_table=false
		stage.tabletop.fitted=true
		stage.play_game(who)
		var signal_seen:=await wait_for(func():return stage.game.last.get("mode","")==who and stage.game.scene_frame().get("mode","")==who and stage.game.pixels!=null,540)
		await settle(24)
		root.get_texture().get_image().save_png(out_dir.path_join(who+"-source.png"))
		if not study:
			var started:bool=await start_live(who)
			root.get_texture().get_image().save_png(out_dir.path_join(who+"-started.png"))
			check(who+" started",started)
		var current:Dictionary=stage.game.scene_frame()
		var identifier:int=stage.game.pid
		var entry:={"mode":who,"native":false,"scene":current,"visible":signal_seen}
		report.modes.append(entry)
		check(who+" live feed",signal_seen)
		stage.request_table=false
		if not current.has("board"):
			check(who+" valid geometry",false)
			print("NO ACTIVE BOARD ",who)
			continue
		if not study and current.board.phase not in ["watch","play"]:
			print("ROUND DID NOT START ",who)
			continue
		await press_release(KEY_F2)
		var ready:=await wait_for(func():return stage.tabletop.active and stage.device.active==stage.tabletop.get_texture(),160)
		check(who+" actual projection",ready)
		if ready:
			await settle(14)
			entry.native=true
			entry.batches=stage.tabletop.count
			entry.busts=stage.tabletop.kit.active.size() if stage.tabletop.kit else 2
			for lens in ["controls","angled","plan"]:
				if lens!="controls":await press_release(KEY_F3)
				await settle(10)
				check(who+" "+lens+" selected",stage.tabletop.fitted==(lens=="controls") and (lens=="controls" or stage.tabletop.slope==(lens=="angled")))
				check(who+" "+lens+" present",stage.tabletop.active and stage.tabletop.mode==who and stage.tabletop.source_frame==stage.game.pixels)
				if not stage.tabletop.active:break
				var img:Image=stage.tabletop.get_texture().get_image()
				img.save_png(out_dir.path_join(who+"-"+lens+".png"))
				root.get_texture().get_image().save_png(out_dir.path_join(who+"-"+lens+"-view.png"))
				var error:=0.
				var tests:=0
				for y in 7:
					for x in 11:
						var p:=Vector2((x+.5)/11.,(y+.5)/7.)
						var uv:Vector2=stage.tabletop.screen_at(p)
						var actual:Vector2=stage.project_pointer(stage.screen_rect.position+stage.screen_rect.size*uv,true)
						var expected:Vector2=(stage.tabletop.aperture.position+stage.tabletop.aperture.size*p).clamp(Vector2.ZERO,Vector2(1200,720))
						error=maxf(error,expected.distance_to(actual*Vector2(1200,720)))
						tests+=1
				check(who+" "+lens+" inverse",error<.05 and tests==77,{"max_px":error,"samples":tests})
			await press_release(KEY_F3)
			await press_release(KEY_F2)
			await settle(8)
			check(who+" controls",not stage.tabletop.active and stage.game.pid==identifier and stage.device.active==stage.game.pixels)
			print("TABLE ",who," objects ",entry.batches," heads ",entry.busts)
		stage.tabletop.slope=true
		stage.request_table=false
	stage.stop_game()
	await settle(6)
	report["passed"]=report.failures.is_empty()
	var file:=FileAccess.open(out_dir.path_join("tables.json"),FileAccess.WRITE)
	file.store_line(JSON.stringify(report,"  "))
	file.close()
	print("PLINTH_TRIAL ",report.modes.size()," ",report.failures)
	quit(0 if report.passed else 1)
