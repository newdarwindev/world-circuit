extends "res://qa/switching.gd"
## Pointer and keyboard checks for the active, isolated 3D rig.
func panel_pixels()->Image:
	var image:=root.get_texture().get_image()
	image.resize(460,282,Image.INTERPOLATE_BILINEAR)
	return image

func readback(prior:Image)->Dictionary:
	return signal_change(prior,panel_pixels(),Rect2(142,34,176,214))

func run()->void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(15)
	var first:int=stage.unit.get_instance_id()
	var from_cast:=await click_area("cast")
	var opened:=await click_area("gallery") if from_cast else false
	await settle(8)
	check("open_same_3d_rig",opened and stage.view_mode=="gallery" and stage.unit.get_instance_id()==first and stage.program.cull_mask==12 and stage.exhibit.visible)
	if not opened or not stage.exhibit:
		await complete()
		return
	stage.paused=true
	var previous:=panel_pixels()
	var clicked:=await click_area("statue-side")
	var d:=readback(previous)
	check("profile",clicked and is_equal_approx(stage.exhibit.yaw,PI*.5) and d.changed>850,d)
	var start:Vector2=stage.deck.content().get_center()
	send_mouse(start)
	await settle(3)
	var e:=InputEventMouseMotion.new()
	e.position=start+Vector2(85,32)
	e.global_position=e.position
	e.relative=e.position-start
	Input.parse_input_event(e)
	await settle(4)
	send_mouse(e.position,MOUSE_BUTTON_LEFT,false)
	await settle(4)
	check("drag",not stage.exhibit.spin_held and absf(stage.exhibit.yaw-PI*.5)>.4)
	await press_release(KEY_0)
	await press_release(KEY_UP)
	check("zoom_key",stage.exhibit.zoom>0. and is_zero_approx(stage.exhibit.yaw))
	await click_area("statue-close")
	await click_area("statue-neutral")
	previous=panel_pixels()
	await click_area("statue-delight")
	d=readback(previous)
	check("change_expression",stage.acting.expression=="delight" and d.changed>8,d)
	await click_area("statue-point")
	check("change_pose",stage.acting.pose_name=="point")
	await picture("gesture")
	await click_area("statue-home")
	check("clear_overrides",stage.exhibit.mood=="" and stage.exhibit.gesture=="" and stage.exhibit.zoom==0.)
	await click_area("statue-spin")
	await press_release(KEY_SPACE)
	await settle(16)
	check("turn",stage.exhibit.turning and absf(stage.exhibit.yaw)>.007)
	await press_release(KEY_SPACE)
	var held:float=stage.exhibit.yaw
	await settle(6)
	check("pause",stage.paused and is_equal_approx(held,stage.exhibit.yaw))
	await click_area("statue-home")
	report.cast={}
	for who in args_value("--subset",",".join(Catalog.ARTISTS)).split(","):
		var loaded:bool=stage.select_artist(who)
		stage.clock=2.25
		stage.exhibit.handle("wide")
		stage.exhibit.handle("front")
		stage.deck.queue_redraw()
		await settle(9)
		previous=panel_pixels()
		await picture(who+"-body")
		stage.exhibit.handle("side")
		stage.deck.queue_redraw()
		await settle(5)
		d=readback(previous)
		var profile:=int(d.changed)
		if "--inspect" in OS.get_cmdline_user_args():await picture(who+"-side")
		stage.exhibit.handle("back")
		stage.deck.queue_redraw()
		await settle(5)
		d=readback(previous)
		var rear:=int(d.changed)
		if "--inspect" in OS.get_cmdline_user_args():await picture(who+"-back")
		stage.exhibit.handle("front")
		stage.exhibit.handle("close")
		stage.deck.queue_redraw()
		await settle(6)
		d=readback(previous)
		await picture(who+"-face")
		report.cast[who]={"profile":profile,"rear":rear,"zoom":d.changed,"joints":stage.unit.rig.get_bone_count()}
		check(who+"_rotates",loaded and stage.exhibit.artist==who and stage.unit.artist==who and profile>500 and rear>500 and d.changed>800,report.cast[who])
	await press_release(KEY_F3)
	check("restore_room",stage.view_mode=="room" and stage.program.cull_mask==7 and stage.program.environment==null and not stage.exhibit.visible)
	await press_release(KEY_F3)
	await press_release(KEY_ESCAPE)
	check("escape",stage.view_mode=="room" and not stage.exhibit.visible and stage.program.cull_mask==7)
	await complete()

func complete()->void:
	report.schema="wc-cast-gallery/1"
	report.images=shots
	report.passed=report.failures.is_empty()
	var output:=FileAccess.open(out_dir.path_join("gallery.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t")+"\n")
	output.close()
	print("GALLERY ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
