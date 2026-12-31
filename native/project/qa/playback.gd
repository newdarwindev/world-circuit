extends SceneTree

const StageScript = preload("res://app/stage.gd")
const Catalog = preload("res://app/catalog.gd")
const MODES := ["portal-arcade","zoo-shift","game-mutation","camera-tag","world-anarchy","windowball","perspective-break","director-cut"]
var stage: Node
var out_dir := ""
var report := {"schema":"wc-studio-playback-qa/1","checks":[],"failures":[],"modes":[],"interaction":[]}

func _initialize() -> void:
	run.call_deferred()

func check(name: String, passed: bool, evidence: Dictionary = {}) -> void:
	report.checks.append({"name":name,"passed":passed,"evidence":evidence})
	if not passed: report.failures.append(name)

func args_value(label: String, fallback := "") -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(label)
	return args[at+1] if at>=0 and at+1<args.size() else fallback

func settle(frames := 2) -> void:
	for i in frames: await process_frame

func send_key(code: Key, down := true) -> void:
	var e := InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=down
	Input.parse_input_event(e)

func send_mouse(pos: Vector2, button := MOUSE_BUTTON_LEFT, down := true) -> void:
	var e := InputEventMouseButton.new();e.button_index=button;e.position=pos;e.global_position=pos;e.pressed=down
	Input.parse_input_event(e)

func click_area(id: String) -> bool:
	await settle(2)
	var rect: Rect2=stage.deck.areas.get(id,Rect2())
	if not rect.has_area(): return false
	var pos: Vector2=rect.get_center()*stage.deck.factor
	if stage.deck.action(pos)!=id: return false
	send_mouse(pos);send_mouse(pos,MOUSE_BUTTON_LEFT,false)
	await settle()
	return true

func click_uv(uv: Vector2) -> void:
	var p: Vector2=stage.screen_rect.position+stage.screen_rect.size*uv
	send_mouse(p);send_mouse(p,MOUSE_BUTTON_LEFT,false)

func wait_for(predicate: Callable, limit_frames := 1800) -> bool:
	for i in limit_frames:
		await process_frame
		if predicate.call(): return true
	return false

func status_summary() -> Dictionary:
	var value: Dictionary=stage.game.last
	return {"mode":value.get("mode"),"ready":value.get("ready",false),"frame":value.get("frame",-1),
		"paused":value.get("paused",false),"round":value.get("round",{}),"progress":value.get("progress",""),
		"focusId":value.get("focusId"),"lastCommand":value.get("lastCommand"),"offline":value.get("offline",false),
		"scene_frame":stage.game.scene_frame(),"received":stage.game.received,"writes":stage.game.writes,"pid_running":stage.game.pid>0 and OS.is_process_running(stage.game.pid)}

func texture_evidence(label: String, filename: String) -> Dictionary:
	if not stage.game.pixels: return {"available":false}
	var img: Image=stage.game.pixels.get_image()
	var result=img.save_png(out_dir.path_join(filename))
	var samples=[]
	for uv in [Vector2(.1,.1),Vector2(.5,.5),Vector2(.9,.5),Vector2(.5,.9)]:
		samples.append(img.get_pixelv(Vector2i(uv*Vector2(img.get_width()-1,img.get_height()-1))).to_html())
	var hashing=HashingContext.new();hashing.start(HashingContext.HASH_SHA256);hashing.update(img.get_data())
	var texture_hash=hashing.finish().hex_encode()
	return {"available":true,"label":label,"size":[img.get_width(),img.get_height()],"samples":samples,
		"pixel_sha256":texture_hash,"saved":result==OK,"path":filename}

func measurable_picture() -> bool:
	if not stage.game.pixels: return false
	var img: Image = stage.game.pixels.get_image()
	if img.get_size()!=Vector2i(1200,720): return false
	# Exclude the shell bar. A fading background is not a drawn game.
	var bright := 0
	var dark := 0
	var occupied := {}
	for y in range(86,696,8):
		for x in range(48,1152,8):
			var pixel := img.get_pixel(x,y)
			if pixel.get_luminance()>.55:
				bright+=1
				occupied[Vector2i(x/240,y/180)]=true
			if pixel.get_luminance()<.3: dark+=1
	return bright>=30 and dark>=85 and occupied.size()>=3

func settled_game(mode: String) -> bool:
	if not await wait_for(func(): return stage.game.last.get("mode","")==mode and stage.game.scene_frame().get("mode","")==mode and stage.game.pixels!=null,900): return false
	var frame: int=stage.game.received
	for k in 75:
		await settle(6)
		if k>=4 and stage.game.received>=frame+2 and stage.game.scene_frame().get("mode","")==mode and measurable_picture():
			return true
	return false

func start_from_arcade(mode: String) -> bool:
	if stage.gaming: return false
	if not await click_area("arcade"): return false
	if stage.deck.expanded!="arcade": return false
	if not await click_area("play-"+mode): return false
	return await settled_game(mode)

func end_game() -> bool:
	if not stage.gaming: return true
	var before=stage.game.pid
	var hit=await click_area("leave")
	if not hit: return false
	return await wait_for(func(): return not stage.gaming and stage.game.pid<0 and (before<0 or not OS.is_process_running(before)),240)

func press_release(code: Key) -> void:
	send_key(code,true);await settle(2);send_key(code,false);await settle(2)

func run_preview_handoff() -> Dictionary:
	var result={"steps":[]}
	var opened=await click_area("source")
	var preview=await click_area("highlight") if opened else false
	await settle(10)
	result.steps.append({"source_popup":opened,"highlight_selected":preview,"feed_id":stage.feed_id,"spot":stage.spot,
		"preview_id":stage.player.id,"preview_ready":stage.player.live,"preview_ended":stage.player.ended})
	var device_point: Vector2=stage.device.position_on_screen(stage.program,Vector2(.5,.5))
	var mapped: Vector2=stage.device.hit(stage.program,device_point)
	result.steps.append({"projected_panel_center":device_point,"roundtrip_uv":mapped})
	send_mouse(device_point);send_mouse(device_point,MOUSE_BUTTON_LEFT,false)
	var opened_game=await settled_game("camera-tag")
	result.steps.append({"clicked_room_panel":true,"game_opened":opened_game,"view":stage.view_mode,"status":status_summary()})
	if stage.game.pixels:
		result["texture"]=texture_evidence("camera-tag after preview click","camera-tag-setup.png")
	return result

func camera_tag_input() -> Dictionary:
	var result={"before":status_summary()}
	var texture_before=texture_evidence("Camera Tag before input","camera-tag-before-input.png")
	result["texture_before"]=texture_before
	# The play surface is the UI image inside Screen mode; ordinary input is
	# transformed by stage.project_pointer and forwarded as bridge pointer ops.
	click_uv(Vector2(.50,.52));await settle(18)
	result["after_canvas_click"]=status_summary()
	result["texture_after_click"]=texture_evidence("Camera Tag after canvas click","camera-tag-after-click.png")
	var wheel=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.position=stage.screen_rect.position+stage.screen_rect.size*Vector2(.86,.88);wheel.global_position=wheel.position;wheel.pressed=true;Input.parse_input_event(wheel)
	await settle(12)
	result["after_scroll"]=status_summary()
	result["texture_after_scroll"]=texture_evidence("Camera Tag after scrolling setup","camera-tag-after-scroll.png")
	click_uv(Vector2(.835,.955));await settle(210)
	result["after_start_chase_click"]=status_summary()
	result["texture_after_start_chase"]=texture_evidence("Camera Tag after Start chase","camera-tag-started.png")
	var before_progress=str(stage.game.last.get("progress",""))
	var before_round: Dictionary=stage.game.last.get("round",{})
	# Observe a change in game-space runner coordinates. A moving timer,
	# a new video frame or a change of the word "Ready" cannot satisfy this.
	var initial: Variant = stage.game.scene_frame().get("point")
	var moves := []
	send_key(KEY_W,true)
	for i in 25:
		await settle(2)
		var point: Variant = stage.game.scene_frame().get("point")
		if point is Array and (moves.is_empty() or point!=moves.back()): moves.append(point)
	send_key(KEY_W,false)
	await settle(12)
	result["initial_position"] = initial
	result["sampled_positions"] = moves
	result["moved_up"] = initial is Array and moves.any(func(point): return point[1]<initial[1]-.008)
	result["after_runner_key"] = status_summary()
	result["texture_after_key"]=texture_evidence("Camera Tag after W key","camera-tag-after-key.png")
	var after_progress=str(stage.game.last.get("progress",""))
	var after_round: Dictionary=stage.game.last.get("round",{})
	var started_round=str(before_round.get("status",""))=="playing" or str(after_round.get("status",""))=="playing"
	var started_texture=result.texture_after_scroll.get("pixel_sha256","")!=result.texture_after_start_chase.get("pixel_sha256","")
	var changed=result["moved_up"]
	result["observable_gameplay_change"]=changed
	result["game_started"]=started_round
	result["visible_texture_changed_after_start"]=started_texture
	result["progress_changed"]=before_progress!=after_progress
	result["round_changed"]=before_round!=after_round
	# F8 toggles only the Studio view; held gameplay inputs must be released on focus loss.
	await press_release(KEY_F8);var first_view=stage.view_mode
	await press_release(KEY_F8);var second_view=stage.view_mode
	result["f8_views"]=[first_view,second_view]
	var center_uv=stage.project_pointer(stage.screen_rect.get_center()) if stage.view_mode=="screen" else Vector2(-1,-1)
	result["screen_center_uv"]=center_uv
	send_key(KEY_D,true);await settle(2)
	var held_before=stage.game.down.has("KeyD")
	stage._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);await settle(3)
	var held_after=stage.game.down.has("KeyD")
	result["focus_release"]={"held_before":held_before,"held_after":held_after,"writes":stage.game.writes,"lastCommand":stage.game.last.get("lastCommand")}
	return result

func run() -> void:
	out_dir=args_value("--out")
	if out_dir.is_empty() or not out_dir.is_absolute_path():
		push_error("Use -- --qa --out <absolute directory>");quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new();root.add_child(stage);stage.testing=true
	for i in 12: await process_frame
	check("stage_ready",stage.ready_for_stage,{"resolution":root.size,"engine":Engine.get_version_info().string})
	if not stage.ready_for_stage: finish();return
	stage.testing=true
	stage.change_view("room")
	var handoff: Dictionary=await run_preview_handoff()
	var click_mapping: Vector2=handoff.steps[1].roundtrip_uv
	var preview_ok=handoff.steps[0].source_popup and handoff.steps[0].highlight_selected and handoff.steps[0].feed_id==4 and handoff.steps[0].spot=="camera-tag" and handoff.steps[0].preview_id=="camera-tag" and handoff.steps[1].roundtrip_uv.distance_to(Vector2(.5,.5))<0.03 and handoff.steps[2].game_opened
	check("recorded_preview_room_click_launches_game",preview_ok,handoff)
	if not stage.gaming:
		finish();return
	var camera_interaction: Dictionary=await camera_tag_input()
	var pause_before=stage.game.last.get("paused",false)
	var pause_clicked=await click_area("game_pause")
	var pause_ok=await wait_for(func(): return stage.game.last.get("paused",false),120)
	var resume_clicked=await click_area("game_pause")
	var resumed=await wait_for(func(): return not stage.game.last.get("paused",true),120)
	check("camera_tag_pause_resume_via_studio_control",pause_clicked and pause_ok and resume_clicked and resumed,{"paused_before":pause_before,"pause_clicked":pause_clicked,"pause":pause_ok,"resume_clicked":resume_clicked,"resumed":resumed,"status":status_summary()})
	var hub_clicked=await click_area("hub")
	var hub_ok=await wait_for(func(): return stage.game.last.get("mode","")=="hub" and stage.game.last.get("ready",false),240)
	check("game_hub_route_returns_to_hub",hub_clicked and hub_ok,{"clicked":hub_clicked,"status":status_summary()})
	var leave_preview=await end_game()
	check("leave_returns_to_preview_feed",leave_preview and not stage.gaming and stage.feed_id==4,{"left":leave_preview,"feed_id":stage.feed_id,"mode":stage.feed_title()})
	# Launch each of the eight modes from the Studio arcade popup, verify the
	# bridge reports that exact mode and a live 1200x720 image, then leave cleanly.
	var mode_ok=true
	for mode in MODES:
		if stage.feed_id==4:
			if await click_area("source"): await click_area("desk")
		var started=await start_from_arcade(mode)
		var evidence={"mode":mode,"started":started,"status":status_summary()}
		if started:
			evidence["texture"]=texture_evidence(mode,"mode-"+mode+".png")
			var image_ok=stage.game.pixels.get_size()==Vector2(1200,720) and stage.game.received>=5 and stage.game.last.get("offline",false)
			evidence["texture_ok"]=image_ok
			var left=await end_game();evidence["left_cleanly"]=left
			if not image_ok or not left: mode_ok=false
		else: mode_ok=false
		report.modes.append(evidence)
	check("eight_modes_return_live_offline_textures",mode_ok and report.modes.size()==8 and report.modes.all(func(row): return row.started and row.texture_ok and row.left_cleanly),{"modes":report.modes})
	camera_interaction["reported_outcome_or_progress_change"]=camera_interaction.get("progress_changed",false) or camera_interaction.get("round_changed",false)
	check("camera_tag_input_has_observable_gameplay_response",camera_interaction.get("observable_gameplay_change",false),camera_interaction)
	check("preview_session_ended_without_leaked_game",not stage.gaming and stage.game.pid<0,{"gaming":stage.gaming,"pid":stage.game.pid})
	report.interaction.append(camera_interaction)
	finish()

func finish() -> void:
	report["engine"]=Engine.get_version_info().string
	report["resolution"]=root.size
	report["passed"]=report.failures.is_empty()
	report["total_checks"]=report.checks.size()
	var file=FileAccess.open(out_dir.path_join("playback.json"),FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report,"\t"));file.close()
	else: report.failures.append("output write failed")
	print("PLAYBACK_QA ",JSON.stringify(report))
	quit(0 if report.failures.is_empty() else 1)
