extends "res://qa/switching.gd"
## Ordinary Godot input on the projected screen, then a nested game.
var room
var worst:=0.
var mapped:=0
func at(uv:Vector2) -> Vector2:
	if stage.board.enabled: return on_screen("desk",uv)
	if stage.view_mode=="room": return stage.device.position_on_screen(stage.program,uv)
	if stage.view_mode=="cinema": return stage.cinema.position_on_screen(uv)
	return stage.screen_rect.position+stage.screen_rect.size*uv

func push(rect:Rect2,wait:=7) -> void:
	if not rect.has_area():
		report.failures.append("Control was not drawn")
		return
	var uv:Vector2=rect.get_center()/stage.desk.view_size
	var point:=at(uv)
	worst=maxf(worst,stage.project_pointer(point).distance_to(uv))
	mapped+=1
	send_mouse(point)
	send_mouse(point,MOUSE_BUTTON_LEFT,false)
	await settle(wait)

func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	room=stage.call_page
	await settle(15)
	await push(stage.desk.cast_link(),16)
	check("bear_device_link",room.opened and room.names==["wolf","fox"] and stage.device.active==stage.surface.get_texture() and not stage.gaming,{"guests":room.names.duplicate()})
	if not room.opened: await finish();return
	var left=room.guests[0]
	var right=room.guests[1]
	check("independent_scenes",left.world_3d!=right.world_3d and left.get_texture()!=right.get_texture() and left.world_3d!=stage.get_world_3d())
	await picture("bear-call")
	var first:Image=stage.surface.get_texture().get_image()
	await create_timer(.75).timeout
	var second:Image=stage.surface.get_texture().get_image()
	for i in 2:
		var stats:=signal_change(first,second,room.stages[i])
		check("rendered_guest_"+str(i+1),stats.changed>90 and stats.mean_abs>.001,stats)
	await push(room.stages[1])
	check("right_only",room.selected==1 and right.reaction>0 and left.reaction<0)
	var expand:=await click_area("screen")
	await settle(13)
	check("expanded",expand and stage.view_mode=="screen")
	await picture("two-guests")
	await push(room.choices.swap0,13)
	check("replace_left",not is_instance_valid(left) and room.guests[1]==right and room.names[0]!="wolf" and room.names[0]!="fox" and room.names[0]!="bear")
	var current:String=room.names[0]
	await press_release(KEY_TAB)
	await press_release(KEY_RIGHT)
	check("keyboard_change_right",room.selected==1 and room.names[0]==current and room.names[1]!="fox" and not is_instance_valid(right))
	await press_release(KEY_SPACE)
	check("wave_by_key",room.guests[1].reaction>=0.)
	await push(room.choices.game)
	var loaded:=await settled_game("zoo-shift")
	check("call_to_arcade",loaded and stage.gaming and room.opened and stage.board.primary=="game" and stage.board.pictures.desk==stage.surface.get_texture(),status_summary())
	if not loaded: await finish();return
	await picture("zoo-mixed")
	await tap("desk")
	await settle(10)
	check("switch_to_guests",stage.board.primary=="desk" and room.opened and room.playing)
	await picture("guests-mixed")
	await push(room.choices.game)
	check("return_to_match",stage.board.primary=="game" and stage.game.last.get("mode","")=="zoo-shift")
	var stopped:=await end_game()
	check("guests_remain",stopped and room.opened and not stage.gaming and stage.feed_id==0)
	await press_release(KEY_F9)
	var now=room.guests.duplicate()
	await push(room.choices.leave)
	check("unload_guests",not room.opened and not is_instance_valid(now[0]) and not is_instance_valid(now[1]) and not stage.board.enabled and stage.desk.active_tab==0)
	stage.select_artist("panda")
	await settle(12)
	await press_release(KEY_V)
	await settle(8)
	check("two_on_phone",room.opened and room.condensed and room.names==["bear","ganesha"])
	await click_area("screen")
	await settle(6)
	await picture("phone")
	if room.opened:
		await push(room.stages[0])
		check("tap_phone_seat",room.guests[0].reaction>0 and room.guests[1].reaction<0.)
		await push(room.choices.leave)
		check("close_phone",not room.opened)
	check("projected_mapping",worst<.001 and mapped>=8,{"max_uv":worst,"samples":mapped})
	await finish()

func finish() -> void:
	if stage.gaming: await end_game()
	report["schema"]="wc-guest-ui/1"
	report["images"]=shots
	report["passed"]=report.failures.is_empty() and report.checks.size()==18
	var file:=FileAccess.open(out_dir.path_join("guests.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("GUESTS ",report.passed," ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
