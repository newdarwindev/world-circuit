extends SceneTree

var report := {"schema":"wc-native-navigation-smoke/1","target":"Studio native project","engine":"Godot 4.5.1 headless","evidence":[],"failures":[]}
var stage: Node
var deck: Control

func _initialize() -> void:
	call_deferred("run")

func check(name: String, ok: bool, details := {}) -> void:
	report.evidence.append({"check":name,"ok":ok,"details":details})
	if not ok: report.failures.append(name)

func state() -> Dictionary:
	return {"view":stage.view_mode,"artist":stage.artist,"camera":stage.camera_id,
		"paused":stage.paused,"frame":roundi(stage.clock*24.0),"popup":deck.expanded,
		"scrub":stage.scrub,"grab":stage.grab,"clean":deck.clean,
		"feed":stage.feed_id,"gaming":stage.gaming,"size":get_root().size}

func key(code: Key, pressed := true) -> void:
	var e := InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=pressed
	Input.parse_input_event(e)

func mouse(button: MouseButton, pos: Vector2, pressed := true) -> void:
	var e := InputEventMouseButton.new();e.button_index=button;e.position=pos;e.global_position=pos;e.pressed=pressed
	Input.parse_input_event(e)

func click_area(id: String) -> bool:
	var rect: Rect2=deck.areas.get(id,Rect2())
	if not rect.has_area(): return false
	var point=rect.get_center()*deck.factor
	if deck.action(point)!=id: return false
	mouse(MOUSE_BUTTON_LEFT,point);mouse(MOUSE_BUTTON_LEFT,point,false)
	return true

func settle() -> void:
	for i in 2: await process_frame

func run() -> void:
	var packed := load("res://app/stage.tscn") as PackedScene
	stage = packed.instantiate();root.add_child(stage);deck=stage.deck
	await settle()
	check("stage_ready",stage.ready_for_stage,{"state":state()})
	if not stage.ready_for_stage:
		finish();return

	var initial_artist: String = stage.artist
	key(KEY_SPACE);await settle()
	check("space_pauses",stage.paused,{"state":state()})
	var before := roundi(stage.clock*24.0)
	key(KEY_BRACKETRIGHT);await settle()
	check("step_forward_pauses_and_advances",stage.paused and roundi(stage.clock*24.0)==posmod(before+1,192),{"before":before,"state":state()})
	key(KEY_BRACKETLEFT);await settle()
	check("step_back_restores_frame",roundi(stage.clock*24.0)==before,{"state":state()})

	key(KEY_C);await settle()
	check("camera_cycle",stage.camera_id=="B",{"state":state()})
	key(KEY_D);await settle()
	check("director_view",stage.view_mode=="director",{"state":state()})
	key(KEY_ENTER);await settle()
	check("enter_enlarges_screen",stage.view_mode=="screen" and stage.screen_rect.size.x>0,{"screen_rect":stage.screen_rect,"state":state()})
	var uv: Vector2=stage.project_pointer(stage.screen_rect.get_center())
	check("screen_pointer_maps_center",uv.x>=0 and absf(uv.x-.5)<.03 and absf(uv.y-.5)<.03,{"uv":uv,"screen_rect":stage.screen_rect})
	key(KEY_ESCAPE);await settle()
	check("escape_restores_previous_view",stage.view_mode=="director",{"state":state()})

	key(KEY_G);await settle()
	check("arcade_popup_opens",deck.expanded=="arcade",{"state":state(),"areas":deck.areas.keys()})
	# Click the rendered popup close control using its current hit rectangle.
	var close_rect: Rect2=deck.areas.get("dismiss",Rect2())
	var close_action=click_area("dismiss");await settle()
	check("popup_close_hit_target",close_action and deck.expanded.is_empty(),{"close_rect":close_rect,"factor":deck.factor,"state":state()})
	key(KEY_F1);await settle()
	var help_open=deck.expanded=="help";var help_dismiss=click_area("dismiss");await settle()
	check("help_popup_open_and_dismiss",help_open and help_dismiss and deck.expanded.is_empty(),{"state":state()})
	var source_open=click_area("source");await settle()
	var source_popup=deck.expanded=="source";var source_dismiss=click_area("dismiss");await settle()
	check("source_popup_open_and_dismiss",source_open and source_popup and source_dismiss and deck.expanded.is_empty(),{"state":state()})
	var cast_open=click_area("cast");await settle()
	var cast_popup=deck.expanded=="cast";var cast_dismiss=click_area("dismiss");await settle()
	check("cast_popup_open_and_dismiss",cast_open and cast_popup and cast_dismiss and deck.expanded.is_empty(),{"state":state()})

	# Headless Window reports its min-size viewport but does not resize all
	# CanvasLayer controls automatically. Fit the control to that viewport first.
	deck.size=Vector2(824,534);deck.queue_redraw();await settle()
	# The visible timeline hit rectangle must match the scrub control and settle
	deck.measure()
	check("headless_layout_metrics",true,{"window":get_root().size,"viewport":stage.get_viewport().size,"deck_size":deck.size,"deck_view":deck.view,"factor":deck.factor,"timeline":deck.markers})
	# on the final display frame before releasing capture.
	var timeline: Rect2=deck.markers
	if timeline.has_area():
		var scrub_start_point=Vector2(timeline.position.x+timeline.size.x*.20,timeline.get_center().y)*deck.factor
		mouse(MOUSE_BUTTON_LEFT,scrub_start_point);await settle()
		var scrub_started=stage.scrub and stage.paused
		var move=InputEventMouseMotion.new();move.position=Vector2(timeline.end.x-1,timeline.get_center().y)*deck.factor;move.global_position=move.position;Input.parse_input_event(move);await settle()
		var scrub_end=roundi(stage.clock*24.0)
		mouse(MOUSE_BUTTON_LEFT,move.position,false);await settle()
		check("timeline_scrub_capture_and_release",scrub_started and scrub_end>=188 and not stage.scrub,
			{"timeline":timeline,"window":get_root().size,"viewport":stage.get_viewport().size,"deck_size":deck.size,"deck_view":deck.view,"factor":deck.factor,"scrub_started":scrub_started,"scrub_end_frame":scrub_end,"state":state()})
	else:
		check("timeline_scrub_capture_and_release",false,{"reason":"deck draw did not publish timeline hit geometry"})

	key(KEY_H);await settle()
	check("hide_controls",deck.clean,{"state":state()})
	key(KEY_ESCAPE);await settle()
	check("escape_restores_controls",not deck.clean,{"state":state()})

	key(KEY_RIGHT);await settle()
	check("right_visits_next_room",stage.artist!=initial_artist,{"initial":initial_artist,"state":state()})
	key(KEY_LEFT);await settle()
	check("left_returns_previous_room",stage.artist==initial_artist,{"state":state()})
	key(KEY_R);await settle()
	mouse(MOUSE_BUTTON_LEFT,Vector2(20,120));await settle()
	var orbit_started=stage.grab
	var drag=InputEventMouseMotion.new();drag.position=Vector2(42,135);drag.global_position=drag.position;drag.relative=Vector2(22,15);Input.parse_input_event(drag);await settle()
	var orbit_moved=stage.orbit.length()>0
	mouse(MOUSE_BUTTON_LEFT,Vector2(42,135),false);await settle()
	check("room_mouse_orbit_capture_and_release",orbit_started and orbit_moved and not stage.grab,{"state":state(),"orbit":stage.orbit})

	# Verify responsive transport math at two sizes without starting the game bridge.
	deck.size=Vector2(1440,900);deck.measure();var desktop=deck.content()
	deck.size=Vector2(824,534);deck.measure();var compact=deck.content()
	check("desktop_and_compact_content_geometry",desktop.size.y>compact.size.y and compact.size.x>0 and compact.size.y>0,
		{"desktop":desktop,"compact":compact,"desktop_factor":1.2857,"compact_factor":deck.factor,"viewport":get_root().size})

	# Direct synthetic focus notification is the only headless-safe focus-loss proof.
	stage.grab=true;stage.scrub=true;stage._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("focus_loss_clears_pointer_modes",not stage.grab and not stage.scrub,{"state":state(),"scope":"synthetic notification; OS focus not available headless"})
	check("no_game_bridge_started",not stage.gaming and stage.game.received==0,{"state":state(),"received":stage.game.received})
	finish()

func finish() -> void:
	report["passed"] = report.failures.is_empty()
	report["count"] = report.evidence.size()
	var args=OS.get_cmdline_user_args()
	var path=args[0] if not args.is_empty() else "user://navigation-run.json"
	report["output"]=path.get_file()
	var f=FileAccess.open(path,FileAccess.WRITE)
	if f:f.store_string(JSON.stringify(report,"  "));f.close()
	print("WC_NAV_REPORT ",JSON.stringify(report))
	quit(0 if report.passed else 1)
