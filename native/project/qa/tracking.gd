extends "res://qa/playback.gd"
## Actual Split view on a live hosted Windowball round. The keyboard and
## panel stay on the normal Studio input path. No score injection.
var frames := []
var unique := {}
var first_seen := -1
var highest_error := 0.0
var first_play_tick := 0
var path_seen := false

func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(12)
	if not stage.ready_for_stage:
		quit(2)
		return
	var launched := await start_from_arcade("windowball")
	check("live_windowball",launched,status_summary())
	if not launched:
		await end_game()
		finish_tracking()
		return
	await press_release(KEY_F7)
	await settle(15)
	var board = stage.host_view.model
	check("projection_ready", stage.view_mode=="split" and board.visible and board.mode=="windowball",status_summary())
	await picture("ready.png")
	var midpoint: Vector2=stage.screen_rect.get_center()
	send_mouse(midpoint)
	send_mouse(midpoint,MOUSE_BUTTON_LEFT,false)
	await settle(12)
	await press_release(KEY_SPACE)
	var started := await wait_for(func(): return stage.game.last.get("round",{}).get("status")=="playing",350)
	check("start_via_court_space",started,status_summary())
	if started:
		await monitor()
	await end_game()
	await settle(3)
	check("texture_released",not board.visible and board.texture==null and not stage.host_view.active,{})
	finish_tracking()

func picture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var pic := root.get_texture().get_image()
	pic.save_png(out_dir.path_join(filename))

func monitor() -> void:
	var board=stage.host_view.model
	var start:=Time.get_ticks_msec()
	var snap := false
	var distinct:=0
	var span_min:=1.
	var span_max:=0.
	var orbit_min:=100.
	var orbit_max:=-100.
	var previous:=-1
	var end_after := 132000 if "--terminal" in OS.get_cmdline_user_args() else 6900
	while Time.get_ticks_msec()-start<end_after:
		await RenderingServer.frame_post_draw
		var s: Dictionary=stage.acting.observation
		if stage.game.last.get("round",{}).get("status")=="complete": break
		if s.get("mode","")!="windowball" or not s.get("point") is Array or s.tick!=board.latest: continue
		if int(s.tick)==previous: continue
		previous=int(s.tick)
		var observed:=Vector2(float(s.point[0]),float(s.point[1]))
		var orb: Vector3=board.orb.position
		var placed:=Vector2(orb.x/4.2+.50,orb.z/1.81+.50)
		highest_error = maxf(highest_error,placed.distance_to(observed))
		span_min=minf(span_min,observed.x)
		span_max=maxf(span_max,observed.x)
		orbit_min=minf(orbit_min,stage.acting.tracking.x)
		orbit_max=maxf(orbit_max,stage.acting.tracking.x)
		unique[str(observed)]=true
		if frames.size()<365 or previous%10==0:
			frames.append([previous,observed.x,observed.y,placed.x,placed.y,
				stage.acting.tracking.x,stage.acting.tracking.y,s.readout])
		if not snap and unique.size()>20 and observed.x>.45:
			snap=true
			await picture("active.png")
			print("LIVE_ORB ",frames.size()," points")
	check("mapped_ball_retains_coordinates",unique.size()>15 and highest_error<.00001 and span_max-span_min>.35,
		{"unique_points":unique.size(),"span_x":[span_min,span_max],"maximum_normalized_error":highest_error})
	check("tracking_offset_changes",orbit_max-orbit_min>1.6,{"horizontal_degrees":[orbit_min,orbit_max]})
	check("view_image_saved",snap,{})
	if "--terminal" in OS.get_cmdline_user_args():
		var ended: bool=stage.game.last.get("round",{}).get("status")=="complete"
		await settle(24)
		check("natural_terminal",ended,status_summary())
		if ended: await picture("terminal.png")

func finish_tracking() -> void:
	report["schema"]="wc-studio-tracking/1"
	report["engine"]=Engine.get_version_info().string
	report["elapsed_ms"]=Time.get_ticks_msec()
	report["renderer"]=RenderingServer.get_current_rendering_method()
	report["pixels"]=[root.size.x,root.size.y]
	report["measurements"]=["tick","reported_x","reported_y","model_x","model_y","gaze_x_degrees","gaze_y_degrees","readout"]
	report["points"]=frames
	report["passed"]=report.failures.is_empty()
	var file=FileAccess.open(out_dir.path_join("tracking.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("TRACKING_DONE ",unique.size()," ",highest_error," ",report.failures)
	quit(0 if report.passed else 1)
