extends "res://qa/arcade_on_set.gd"
## Two virtual pads and synthetic touches. Read authoritative paddle
## coordinates from the unchanged Windowball simulation after input.
var live
var game
var input

func board()->Dictionary:
	return game.scene_frame().get("board",{})

func paddles()->Vector2:
	var values:=[]
	for row in board().get("items",[]):
		if row[0]=="paddle":values.append(float(row[2]))
	return Vector2(values[0],values[1]) if values.size()==2 else Vector2(-1,-1)

func touch(index:int,pos:Vector2,is_down:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.device=0
	event.pressed=is_down
	event.position=pos
	root.push_input(event,true)
	await frame(2)

func deck_button(code:String)->Vector2:
	for cap in room.deck.controls:
		if cap.code!=code:continue
		var uv:Vector2=room.lens.unproject_position(room.deck.to_global(cap.position))/Vector2(room.program.size)
		return room.hud.main_view.position+room.hud.main_view.size*uv
	return Vector2(-1,-1)

func layout()->void:
	live=room.screens.arcade
	game=live.game
	input=room.circuit_input
	await tap("menu")
	await tap("screen-room")
	for _i in 5:await tap("film-mode")
	await tap("film-arcade")
	if not check("original Windowball ready",await wait_until(func():return live.ready_for_input() and board().get("variant","")=="classic-cpu" and game.received>5,15800)):return
	await settle(.28)
	await tap("lens")
	var glass:Rect2=room.hud.glass
	await click(glass.position+glass.size*Vector2(464./1200.,194./720.))
	await key(KEY_DOWN,true)
	await key(KEY_DOWN,false)
	await key(KEY_ENTER,true)
	await key(KEY_ENTER,false)
	await settle(.48)
	await snap("01-select")
	if not check("two players selected in original browser",await wait_until(func():return board().get("variant","")=="classic-two",3200),{"mode":board().get("variant","")}):return
	await click(glass.get_center())
	await key(KEY_SPACE,true)
	await key(KEY_SPACE,false)
	if not check("real two-player match",await wait_until(func():return board().get("phase","")=="play",3700),{"phase":board().get("phase","")}):return
	await tap("lens")
	await tap("film-native")
	if not check("active 3D game",await wait_until(func():return live.tabletop.active and not room.magnify,2800)):return
	await settle(.35)
	await snap("02-court")
	var pressed:=deck_button("up")
	var ray:Dictionary=input.locate(room,pressed)
	if not check("hit the raised D-pad",ray.get("key","")=="up",{"ray":str(ray)}):return
	var y0:=paddles()
	await touch(0,pressed,true)
	var shifted:=await wait_until(func():return paddles().x>=0 and paddles().x<y0.x-26.,1200)
	check("touch moved Cat only",shifted and game.down.has("KeyW") and room.deck.active_code=="up" and room.deck.active_hold and absf(paddles().y-y0.y)<2.,{"start":str(y0),"after":str(paddles())})
	await touch(1,deck_button("A"),true)
	check("second touch keeps the first held",game.down.has("KeyW") and game.down.has("KeyD") and not room.s.blocked() and input.contact.size()==2)
	await touch(1,Vector2(0,0),false)
	check("first touch unaffected",game.down.has("KeyW") and not game.down.has("KeyD"))
	await touch(0,Vector2(0,0),false)
	check("release outside clears all",game.down.is_empty() and input.contact.is_empty() and not room.holding)
	await tap("settings")
	await tap("co-op")
	await tap("duet")
	await tap("set-control")
	await tap("set-control")
	await snap("03-seats")
	await tap("back")
	if not check("dual operators",await wait_until(func():return live.ready_for_input() and room.coop==1 and room.split and room.control_mode==2,4400),{"controls":room.control_mode,"seats":room.coop}):return
	await tap("film-input")
	var before:=paddles()
	await button(10,JOY_BUTTON_DPAD_DOWN,true)
	await button(11,JOY_BUTTON_DPAD_UP,true)
	var moved:=await wait_until(func():return paddles().x>before.x+40. and paddles().y>=0. and paddles().y<before.y-40.,1400)
	check("simultaneous opposite motion",moved and game.down.has("KeyS") and game.down.has("ArrowUp"),{"from":str(before),"to":str(paddles()),"keys":game.down.keys()})
	await key(KEY_S,true)
	await button(10,JOY_BUTTON_DPAD_DOWN,false)
	check("pad release retains keyboard",game.down.has("KeyS") and game.down.has("ArrowUp"))
	await key(KEY_S,false)
	check("only Owl remains",not game.down.has("KeyS") and game.down.has("ArrowUp"))
	await button(11,JOY_BUTTON_DPAD_UP,false)
	await button(12,JOY_BUTTON_DPAD_DOWN,true)
	check("third controller ignored",game.down.is_empty())
	await snap("04-play")
	await button(10,JOY_BUTTON_START,true)
	var paused:=await wait_until(func():return game.last.get("paused",false),2800)
	check("controller pauses game, not room",paused and room.screens.manual_hold and not room.s.paused and game.down.is_empty())
	await button(10,JOY_BUTTON_START,false)
	await button(11,JOY_BUTTON_START,true)
	await button(11,JOY_BUTTON_START,false)
	check("partner resumes same match",await wait_until(func():return live.ready_for_input() and board().get("variant","")=="classic-two",3800))
	await tap("film-input")
	await button(10,JOY_BUTTON_DPAD_DOWN,true)
	check("seat A held before disconnect",game.down.has("KeyS"))
	room._pad_connection(10,false)
	check("disconnect releases game",await wait_until(func():return room.screens.paused and game.last.get("paused",false) and not input.focused and game.down.is_empty(),3200))
	check("replacement claims only free seat",room._pad(17)==0 and room._pad(11)==1 and room._pad(18)<0)
	await button(17,JOY_BUTTON_START,true)
	await button(17,JOY_BUTTON_START,false)
	check("resume after replacement",await wait_until(func():return live.ready_for_input() and not room.screens.paused,2800))
	await tap("film-input")
	await button(17,JOY_BUTTON_DPAD_UP,true)
	check("replacement still controls Cat",game.down.has("KeyW") and not game.down.has("ArrowUp"))
	await button(17,JOY_BUTTON_DPAD_UP,false)
	room._pad_connection(11,false)
	room._pad_connection(17,false)
	check("new single pad uses primary",room._pad(32)==0)
	room._pad_connection(32,false)
	check("one-pad reconnect stays primary",room._pad(33)==0 and room.input_device.size()==1)
	await tap("screen-room")
	await tap("film-stop")
	check("inputs cleared on close",game.down.is_empty() and game.pid<0 and not input.focused and input.held.is_empty() and input.contact.is_empty())
