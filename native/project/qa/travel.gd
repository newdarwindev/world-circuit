extends "res://qa/meeting_lab.gd"
## Mouse-driven transition gate for the meeting, route map and shared arcade.
func run() -> void:
	if not args.has("--travel") or not args.has("--out") or DisplayServer.get_name()=="headless":quit(2);return
	out=args[args.find("--out")+1]
	DirAccess.make_dir_recursive_absolute(out)
	room=Stage.instantiate()
	root.add_child(room)
	current_scene=room
	await frame(10)
	await route()
	var result:={"schema":"wc-travel/1","checks":evidence,"errors":failures}
	FileAccess.open(out.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("TRAVEL "+str(evidence.size())+" checks ",failures)
	if current_scene:current_scene.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures or evidence.size()<11 else 0)

func tap_map(overlay,id:String) -> bool:
	await frame(4)
	if not overlay.areas.has(id):return check("missing "+id,false)
	var point:Vector2=overlay.areas[id].get_center()*overlay.factor
	await click(point)
	return true

func capture(name:String) -> void:
	await frame(4)
	if root.get_texture().get_image().save_png(out.path_join(name+".png"))!=OK:failures.append("capture")

func route() -> void:
	await tap("menu")
	await tap("open-circuit")
	if not check("Arcade wing opened",await wait_until(func():return current_scene and current_scene.name=="WorldCircuit",10000)):return
	var arcade=current_scene
	if not check("world map",arcade.ready_for_stage and arcade.from_meeting and arcade.circuit.active):return
	if not await tap_map(arcade.circuit,"choose-3"):return
	await frame(42)
	check("Camera Tag selected",arcade.circuit.selected==3 and arcade.circuit.dais.world_index==3)
	await capture("01-route")
	if not await tap_map(arcade.circuit,"play"):return
	var ok:=await wait_until(func():return arcade.gaming and arcade.game.received>=8 and arcade.game.last.get("mode","")=="camera-tag",14000)
	if not check("Camera Tag frames",ok,{"frames":arcade.game.received,"active":arcade.gaming,"mode":arcade.game.last.get("mode","")}):return
	await settle(.45)
	await capture("02-arcade")
	if not arcade.tabletop.active:
		var field:Rect2=arcade.screen_rect
		await click(field.position+field.size*Vector2(.5,374./720.))
		await settle(.45)
		var wheel:=InputEventMouseButton.new()
		wheel.position=field.position+field.size*Vector2(.75,.66)
		wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed=true
		root.push_input(wheel,true)
		await settle(.44)
		await click(field.position+field.size*Vector2(1002./1200.,688./720.))
	var running:=await wait_until(func():return arcade.tabletop.active and arcade.tabletop.casting and arcade.tabletop.count>12,8300)
	if not check("live physical board",running,{"phase":arcade.game.scene_frame().get("board",{}).get("phase",""),"snapshots":arcade.tabletop.count,"model":arcade.tabletop.mode}):return
	await settle(.4)
	await capture("02-board")
	var first:int=arcade.tabletop.count
	var key:=InputEventKey.new()
	key.keycode=KEY_D
	key.physical_keycode=KEY_D
	key.pressed=true
	root.push_input(key,true)
	await settle(.34)
	key.pressed=false
	root.push_input(key,true)
	await settle(.16)
	check("simulation advancing",arcade.tabletop.active and arcade.tabletop.count>first and arcade.tabletop.kit.active.size()==2)
	await capture("02-race")
	var pid:int=arcade.game.pid
	if not await tap_map(arcade.deck,"leave"):return
	var left:=await wait_until(func():return not arcade.gaming and arcade.circuit.active and arcade.game.pid<0,6500)
	if not check("back to stop",left and arcade.circuit.selected==3):return
	check("session closed",pid>0 and not OS.is_process_running(pid))
	if not await tap_map(arcade.circuit,"studio"):return
	if not check("back to meeting",await wait_until(func():return current_scene and current_scene.name=="MeetingStudio")):return
	room=current_scene
	await frame(15)
	check("reopened scene browser",room.running and room.panel=="menu" and Engine.get_meta("wc_stop",-1)==3)
	check("no relaunch of showcase or observer on return",not room.demo and not room.gallery and not room.ledger.file_dir.is_empty() and not Engine.has_meta("wc_back_from_arcade"))
	await snap("03-return")
	await tap("open-circuit")
	if not await wait_until(func():return current_scene and current_scene.name=="WorldCircuit"):failures.append("second trip");return
	check("remembers stop",current_scene.circuit.active and current_scene.circuit.selected==3)
