extends "res://qa/switching.gd"
## Select real surfaces. Sizes can change without changing the input mapping.
func sample_output(tag:String)->int:
	await settle(10)
	var viewport:SubViewport=stage.alternate
	var frame:Image=viewport.get_texture().get_image()
	frame.resize(240,135)
	var size:Vector2i=viewport.size
	var prior=stage.clock
	await settle(24)
	var next:Image=viewport.get_texture().get_image()
	next.resize(240,135)
	var d:=signal_change(frame,next,Rect2(0,0,240,135))
	d["size"]=[size.x,size.y]
	check(tag+"_moving",size.y*16==size.x*9 and stage.clock!=prior and d.changed>16 and viewport.render_target_update_mode==SubViewport.UPDATE_ALWAYS,d)
	return size.x

func run()->void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path():quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(12)
	var open:=await click_area("source")
	if open:open=await click_area("camera_feed")
	check("real_monitor",open and stage.feed_id==1 and stage.device.active==stage.alternate.get_texture())
	var room:=await sample_output("room")
	var center:=Vector2(.36,.47)
	var screen:Vector2=stage.device.position_on_screen(stage.program,center)
	check("projection",stage.project_pointer(screen).distance_to(center)<.003)
	await picture("room")
	await click_area("screen")
	var big:=await sample_output("screen")
	check("enlarged",big>room and stage.camera_two.environment==null)
	await picture("screen")
	await press_release(KEY_F9)
	var main:=await sample_output("primary")
	var panel:=on_screen("camera",center)
	check("mix_input",stage.board.primary=="camera" and stage.project_pointer(panel).distance_to(center)<.003)
	await tap("desk")
	var small:=await sample_output("monitor")
	check("subpanel",small<main and small<=640 and stage.camera_two.environment!=null and stage.board.pictures.camera==stage.alternate.get_texture())
	await picture("monitor")
	await tap("camera")
	var again:=await sample_output("return")
	check("full_again",again==main and stage.board.primary=="camera")
	await press_release(KEY_F9)
	await click_area("source")
	await click_area("desk")
	check("unused_camera_disabled",stage.feed_id==0 and not stage.board.enabled and stage.alternate.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	var test:=preload("res://app/relay.gd").new()
	var repeated:=[]
	for w in [700.,757.,752.,757.,752.,757.,752.,757.,752.]:
		repeated.append(test.choose(w,false,false))
	check("stable_band",repeated.count(816)==repeated.size(),{"widths":repeated})
	check("detail_cap",test.choose(2300.,true,true)==816 and test.choose(2300.,false,true)==1920)
	report.schema="wc-camera-relay/1"
	report.images=shots
	report.passed=report.failures.is_empty()
	var output:=FileAccess.open(out_dir.path_join("relay.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t")+"\n")
	output.close()
	print("RELAY ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
