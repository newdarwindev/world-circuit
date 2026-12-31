extends "res://qa/playback.gd"
## Inventory real models and decoded preview films. Exercises only the
## game's own input stream and writes no progression during the tour.
var hall
var places := []
var take_screens := true

func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(10)
	if not stage.ready_for_stage: quit(2); return
	hall=stage.circuit
	if not hall.active: await press_release(KEY_F6)
	await settle(10)
	check("circuit_selected",hall.active and not stage.gaming and not stage.deck.visible,{})
	for i in 8:
		var id: String="choose-"+str(i)
		var yes:=await select_stop(id)
		await settle(5)
		var arrived:=await wait_for(func(): return hall.dais.world_index==i and hall.dais.change>=1.0 and hall.preview and hall.movie.recorded_frame>0,170)
		await settle(6)
		var start: int=hall.movie.recorded_frame
		var lead: Node3D=hall.dais.gears.screws[0][0] if hall.dais.rigged else null
		var before: Transform3D=lead.transform if lead else Transform3D()
		await settle(10)
		var playing: bool=hall.movie.recorded_frame!=start
		var turns: bool=lead!=null and not lead.transform.is_equal_approx(before)
		var record := {"moving":turns,"mechanism":str(lead.name) if lead else "", "index":i,"mode":MODES[i],"film":hall.movie.id,"playing":playing,"triangles":hall.dais.loaded,"dimensions":root.size,"sample":hall.movie.recorded_frame}
		var valid: bool=turns and yes and arrived and hall.dais.world and hall.dais.loaded>0 and playing and hall.movie.id==MODES[i] and hall.preview.get_size()==Vector2(1280,720)
		check("mounted_"+MODES[i],valid,record)
		places.append(record)
		await capture("place-"+str(i+1)+".png")
	var check_pause:=await select_stop("film")
	await settle(8)
	var still: int=hall.movie.recorded_frame
	await settle(21)
	check("freeze_preview",check_pause and not hall.playing and still==hall.movie.recorded_frame,{"hold":still})
	var motion:=await select_stop("motion")
	await settle(7)
	var old: float=hall.dais.time
	await settle(8)
	check("reduced_motion",motion and hall.reduced and old==hall.dais.time,{})
	var pt: Vector2=hall.viewport_box.get_center()*hall.factor
	send_mouse(pt)
	await settle(2)
	var ev:=InputEventMouseMotion.new()
	ev.relative=Vector2(99,18)
	ev.position=pt+ev.relative
	Input.parse_input_event(ev)
	await settle(2)
	send_mouse(ev.position,MOUSE_BUTTON_LEFT,false)
	await settle(5)
	check("drag_model",not hall.dais.held and hall.dais.twist>.25 and hall.dais.lean>.01,{"twist":hall.dais.twist})
	await capture("rotate.png")
	await press_release(KEY_HOME)
	check("home_resets",is_zero_approx(hall.dais.twist) and is_zero_approx(hall.dais.lean))
	await press_release(KEY_1)
	await settle(5)
	await press_release(KEY_LEFT)
	check("keyboard_wrap",hall.selected==7 and hall.dais.world_index==7)
	await press_release(KEY_RIGHT)
	check("right_returns",hall.selected==0 and hall.dais.world_index==0)
	await press_release(KEY_ESCAPE)
	await settle(5)
	check("media_released",stage.deck.visible and not hall.active and hall.movie.stream==null and hall.preview==null and not stage.gaming and hall.booth.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	var opened:=await click_area("circuit")
	check("logo_reenters",opened and hall.active)
	await press_release(KEY_M)
	if "--start-game" in OS.get_cmdline_user_args():
		await press_release(KEY_4)
		await settle(35)
		var launch:=await select_stop("play")
		var ok:=await settled_game("camera-tag")
		check("shared_session",launch and ok and stage.gaming and not hall.active and stage.view_mode=="split" and hall.movie.stream==null,status_summary())
		if ok: await capture("live.png")
		var closed:=await end_game()
		await settle(12)
		check("back_to_stop",closed and hall.active and hall.selected==3 and hall.dais.world_index==3 and hall.movie.id=="camera-tag" and not stage.gaming,{})
	else: check("no_bridge_started",stage.game.pid<0 and not stage.gaming)
	report.places=places
	report.release_engine=Engine.get_version_info().string
	report.success=report.failures.is_empty()
	var file:=FileAccess.open(out_dir.path_join("map.json"),FileAccess.WRITE)
	file.store_line(JSON.stringify(report,"\t"))
	file.close()
	print("MAP_DONE ",report.checks.size()," ",report.failures)
	quit(0 if report.success else 1)

func select_stop(id: String) -> bool:
	await settle(2)
	if not hall.active or not hall.areas.has(id): return false
	var at: Vector2=hall.areas[id].get_center()*hall.factor
	if hall.action(at)!=id: return false
	send_mouse(at)
	send_mouse(at,MOUSE_BUTTON_LEFT,false)
	await settle(3)
	return true

func capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(out_dir.path_join(name))!=OK: report.failures.append("capture "+name)
