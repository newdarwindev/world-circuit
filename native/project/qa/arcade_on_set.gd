extends "res://qa/meeting_lab.gd"
## All transitions are observed inside the live local game. Frame changes or
## input counters alone do not qualify a round.
func key(code:int,down:bool) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.pressed=down
	root.push_input(ev,true)
	await frame(2)

func button(pad:int,code:int,down:bool) -> void:
	var ev:=InputEventJoypadButton.new()
	ev.button_index=code
	ev.pressed=down
	ev.device=pad
	root.push_input(ev,true)
	await frame(2)

func point(px:Vector2,secondary:=false) -> Vector2:
	var position:Vector2=room.project_deck(px/Vector2(1200,720),secondary)
	var view:Rect2=room.hud.second_view if secondary else room.hud.main_view
	return view.position+position*view.size

func layout() -> void:
	await tap("menu")
	await tap("screen-room")
	var desk=room.screens
	var control=room.circuit_input
	var live=desk.arcade
	var game=live.game
	await tap("film-mode")
	await snap("01-catalog")
	if not check("select Director",desk.mode_id()=="director-cut"):return
	await tap("film-arcade")
	var connected:=await wait_until(func():return live.ready_for_input() and game.scene_frame().get("mode","")=="director-cut" and game.received>=5,16000)
	if not check("game is ready on set",connected and game.pid>0 and game.last.get("offline",false) and live.testing,{"mode":game.last.get("mode",""),"status":desk.status(),"panel":room.panel}):return
	var first_pid:int=game.pid
	await settle(.62)
	await snap("02-intro")
	check("both outputs sample the original game",room.device_texture()==game.pixels and desk.picture(true)==game.pixels)
	var where:=point(Vector2(968,542))
	var hit:Dictionary=control.locate(room,where)
	if not check("physical ray reaches Play",hit.get("surface","")=="deck" and (hit.uv*Vector2(1200,720)-Vector2(968,542)).length()<1.5,{"hit":str(hit),"target":str(where)}):return
	var prior:String=game.scene_frame().get("board",{}).get("phase","")
	await click(where)
	var plays:=await wait_until(func():return game.scene_frame().get("board",{}).get("phase","") in ["watch","play"],5000)
	await snap("03-directing")
	if not check("click on actor device starts real round",plays and prior not in ["watch","play"] and control.focused and control.pointer==-2 and not game.dragging,{"before":prior,"after":game.scene_frame().get("board",{}).get("phase",""),"focus":control.focused}):return
	await key(KEY_LEFT,true)
	check("keyboard belongs to player",game.down.has("ArrowLeft") and not room.held_keys.has(KEY_LEFT))
	await tap("hand-over")
	var held:=await wait_until(func():return game.last.get("paused",false),1450)
	check("paused in flight and keys cleared",held and room.s.act=="hand-over" and desk.paused and game.down.is_empty() and not control.focused and not control.available(room))
	await key(KEY_LEFT,false)
	await wait_until(func():return room.s.amount()>.42,1000)
	await snap("04-taking-over")
	var landed:=await wait_until(func():return not room.s.blocked() and room.s.owner==1 and live.ready_for_input(),5300)
	if not check("receiver inherits same running browser",landed and game.pid==first_pid and room.s.handover_count==1 and game.last.mode=="director-cut" and game.scene_frame().get("board",{}).get("phase","") in ["watch","play"],{"status":desk.status(),"owner":room.s.owner,"handoffs":room.s.handover_count}):return
	await tap("film-native")
	if not check("live board reaches both surfaces",await wait_until(func():return live.tabletop.active and room.device_texture()==live.tabletop.get_texture() and desk.picture(true)==live.tabletop.get_texture()),{"status":live.status()}):return
	await settle(.35)
	await snap("05-received")
	await tap("lens")
	await settle(.2)
	await snap("06-onboard")
	var outer:Rect2=room.hud.glass
	var uv:=Vector2(.5,.5)
	var target:Vector2=live.tabletop.pick(uv)
	if not check("lens resolves board",target.x>=0 and outer.has_area(),{"uv":str(target)}):return
	await click(outer.get_center())
	check("nested pick sent at the resolved board coordinates",control.focused and control.owner==1 and not game.dragging and game.previous_target.distance_to(target)<.03,{"target":str(target),"received":str(game.previous_target)})
	await button(2,JOY_BUTTON_DPAD_LEFT,true)
	check("virtual pad reaches player",game.down.has("Digit5"))
	await button(2,JOY_BUTTON_BACK,true)
	check("back releases pad",not control.focused and game.down.is_empty())
	await button(2,JOY_BUTTON_BACK,false)
	await tap("film-hold")
	if not check("manual hold",await wait_until(func():return desk.manual_hold and game.last.get("paused",false),2600)):return
	await tap("hand-over")
	var twice:=await wait_until(func():return not room.s.blocked() and room.s.owner==0,5300)
	check("manual pause survives the return",twice and not room.magnify and room.s.handover_count==2 and desk.manual_hold and game.last.get("paused",false))
	await tap("film-hold")
	check("resumes without a new game",await wait_until(func():return live.ready_for_input() and game.pid==first_pid,3200))
	await tap("screen-room")
	await tap("film-stop")
	await settle(.3)
	check("clean return",not live.active and not desk.opened and not live.tabletop.active and game.pid<0 and game.down.is_empty() and not control.focused and not room.private_active())
	await snap("07-studio")
