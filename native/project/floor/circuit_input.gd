extends RefCounted
## Only normalized game inputs go to the offscreen arcade. A transfer
## clears all held controls before the next seat receives the prop.
const INVALID:=Vector2(-1,-1)
const Pad:=preload("res://floor/game_pads.gd")
const SHELL:={"A":JOY_BUTTON_A,"B":JOY_BUTTON_B,"X":JOY_BUTTON_X,"Y":JOY_BUTTON_Y,
	"up":JOY_BUTTON_DPAD_UP,"down":JOY_BUTTON_DPAD_DOWN,"left":JOY_BUTTON_DPAD_LEFT,
	"right":JOY_BUTTON_DPAD_RIGHT,"R":JOY_BUTTON_RIGHT_SHOULDER}
var controllers:=[Pad.new(),Pad.new(),Pad.new()]
var contact:={}
var flash_until:=0
# The joystick and a keyboard can hold the same action. Only the last key
# release goes to the game. A pass always clears every device at once.
var held:={}
var focused:=false
var seat:=-1
var pointer:=-2
var previous:=INVALID
var captured:=""
var owner:=-1
var allowed_moves:=0

func clear(room)->void:
	if room.screens.arcade.active and (focused or pointer!=-2 or held):room.screens.arcade.release_inputs()
	focused=false
	pointer=-2
	previous=INVALID
	captured=""
	seat=-1
	owner=-1
	held.clear()
	contact.clear()
	room.holding=false
	room.pulse=""
	flash_until=0
	for controller in controllers:controller.clear()

func available(room)->bool:
	return room.screens.opened and room.screens.kind=="arcade" and not room.private_active() and not room.s.replaying and room.panel.is_empty() and not room.s.paused and not room.screens.paused and not room.s.blocked() and room.screens.arcade.ready_for_input()

func frame(room)->void:
	if flash_until>0 and contact.is_empty() and Time.get_ticks_msec()>=flash_until:
		room.pulse=""
		room.holding=false
		flash_until=0
	if focused and (not available(room) or room.s.owner!=owner or room.focus_seat!=seat):clear(room)

func place(room,who:int)->bool:
	if not available(room) or not room._allowed("work-input",who,"arcade"):return false
	if focused and seat!=who:clear(room)
	seat=who
	owner=room.s.owner
	focused=true
	room.focus_seat=who
	return true

func locate(room,point:Vector2)->Dictionary:
	var ui=room.hud
	if ui.hit(point)!="":return {}
	if room.magnify:
		var glass:Rect2=ui.glass
		if not glass.has_point(point) or not room.screens.arcade.picture():return {}
		return {"surface":"lens","uv":(point-glass.position)/glass.size,"second":false}
	var second:bool=ui.second_view.has_point(point)
	var area:Rect2=ui.second_view if second else ui.main_view
	if not area.has_point(point):return {}
	var hit:Dictionary=room.world_click((point-area.position)/area.size,second)
	var surface:String=hit.get("where","")
	if surface=="button" and room.screens.picture(false):
		return {"surface":"button","key":hit.key,"second":second}
	if surface not in ["wall","deck"] or not room.screens.picture(surface=="wall"):return {}
	var uv:Vector2=hit.uv
	if surface=="wall":uv=room.screens.arcade_wall_uv(uv)
	return {"surface":surface,"uv":uv,"second":second}

func direct(room,who:int,uv:Vector2)->bool:
	if not valid(uv) or not place(room,who):return false
	return room.screens.arcade.pointer("click",uv)

func valid(point:Vector2)->bool:
	return point.is_finite() and point.x>=0. and point.y>=0. and point.x<=1. and point.y<=1.

func pick_seat(room,hit:Dictionary)->int:
	if room.coop!=1:return 0
	if room.split and hit.surface!="lens":return 1 if hit.second else 0
	return room.s.owner if room.control_mode==0 else room.operator_seat

func edge(game,device:int,code:int,down:bool)->void:
	var owners:Dictionary=held.get(code,{})
	if down:
		if owners.is_empty() and not game.key(code,true):return
		owners[device]=true
		held[code]=owners
	elif owners.has(device):
		owners.erase(device)
		if owners.is_empty():
			game.key(code,false)
			held.erase(code)

func route_pad(room,device:int,event:InputEvent,participant:int)->void:
	var game=room.screens.arcade
	var profile:String=game.mode
	if profile=="zoo-shift":
		var variant:String=game.game.scene_frame().get("board",{}).get("variant","")
		if variant in ["raid-main","signal-main","duel-main"]:profile="zoo-shift/"+variant.trim_suffix("-main")
	if profile=="director-cut" and participant==1:profile="director-partner"
	for stroke in controllers[device].route(event,profile,participant):
		edge(game,device,stroke.code,stroke.pressed)
	if event is InputEventJoypadButton and event.pressed and SHELL.values().has(event.button_index):
		room.pulse=SHELL.find_key(event.button_index)
		flash_until=Time.get_ticks_msec()+230

func button(room,code:String,who:int,finger:int,pressed:bool)->bool:
	if pressed:
		if not place(room,who):return false
		if code=="menu":return room.command("film-hold",who)
		if code=="L":return room.command("film-native",who)
		if not SHELL.has(code):return false
		contact[finger]=code
		room.holding=true
		if contact.values().count(code)>1:return true
	else:
		if not contact.has(finger):return false
		code=contact[finger]
		contact.erase(finger)
		room.holding=not contact.is_empty()
		if contact.values().has(code):return true
	var event:=InputEventJoypadButton.new()
	event.button_index=SHELL[code]
	event.pressed=pressed
	route_pad(room,2,event,who if room.coop==1 and room.control_mode==2 else 0)
	return true

func press_button(room,code:String,who:int)->bool:
	if not button(room,code,who,-4,true):return false
	if contact.has(-4):button(room,code,who,-4,false)
	return true

func handle(room,event:InputEvent)->bool:
	if room.screens.manual_hold and not room.screens.scene_hold and room.panel.is_empty() and not room.s.paused and not room.s.blocked() and (event is InputEventMouseButton or event is InputEventScreenTouch):
		var menu:=locate(room,event.position)
		if not menu.is_empty() and menu.has("uv"):
			if event.device==InputEvent.DEVICE_ID_EMULATION or not event.pressed:return true
			if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT:return true
			if valid(menu.uv) and room._allowed("work-input",pick_seat(room,menu),"arcade"):
				room.screens.arcade.pause_menu(menu.uv)
			return true
	if room.screens.manual_hold and room.panel.is_empty() and not room.s.paused and not room.s.blocked() and event is InputEventJoypadButton and event.button_index==Pad.PAUSE_BUTTON:
		if event.pressed:
			var pad:int=room._pad(event.device)
			if room._allowed("work-input",pad,"arcade"):room.command("film-hold",pad)
		return true
	if not available(room):
		if focused:clear(room)
		return false
	var game=room.screens.arcade
	if event is InputEventKey and focused:
		var code:int=event.keycode if event.keycode!=0 else event.physical_keycode
		if code==KEY_F2 or code==KEY_ESCAPE:
			if event.pressed and not event.echo:clear(room)
			return true
		if code in [KEY_F1,KEY_F12]:return false
		if not event.echo and (not event.pressed or (not event.meta_pressed and not event.alt_pressed)):edge(game,-1,code,event.pressed)
		return true
	if focused and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		var pad:int=room._pad(event.device)
		if pad<0 or pad>1:return true
		var together:bool=room.coop==1 and room.control_mode==2
		if pad!=seat and not together:return true
		if event is InputEventJoypadButton and event.button_index in [Pad.FOCUS_EXIT_BUTTON,Pad.PAUSE_BUTTON]:
			if event.pressed:
				if event.button_index==Pad.PAUSE_BUTTON:room.command("film-hold",pad)
				else:clear(room)
			return true
		route_pad(room,pad,event,pad if together else 0)
		return true
	if not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):return false
	if event.device==InputEvent.DEVICE_ID_EMULATION:return true
	var finger:int=event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else -1
	var moving:bool=event is InputEventMouseMotion or event is InputEventScreenDrag
	var release:bool=not moving and not event.pressed
	if contact.has(finger):
		if release:button(room,"",seat,finger,false)
		return true
	var hit:=locate(room,event.position)
	if pointer!=finger and hit.get("surface","")=="button":
		if moving or release:return true
		if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT:return true
		if room.aim_mode==2:return false
		button(room,hit.key,pick_seat(room,hit),finger,true)
		return true
	if pointer!=-2 and pointer!=finger:return true
	if pointer!=-2:
		if release:
			game.pointer("up",previous)
			pointer=-2
			captured=""
		elif not hit.is_empty() and hit.surface==captured and valid(hit.uv):
			game.pointer("move",hit.uv)
			previous=hit.uv
		return true
	if hit.is_empty():return false
	if release:return true
	var who:=pick_seat(room,hit)
	if not valid(hit.uv):return true
	if moving:
		if focused and who==seat and Time.get_ticks_msec()>=allowed_moves:
			game.pointer("move",hit.uv)
			allowed_moves=Time.get_ticks_msec()+25
		return true
	if room.aim_mode==1 and not room.magnify and hit.surface=="deck":
		room.command("lens",who)
		return true
	if room.aim_mode==2 and not room.magnify:return false
	if not place(room,who):return true
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			game.pointer("move",hit.uv)
			game.scroll(roundi(maxf(.2,event.factor)*120.)*(-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1))
			return true
		if event.button_index!=MOUSE_BUTTON_LEFT:return true
	if game.pointer("down",hit.uv):
		previous=hit.uv
		captured=hit.surface
		pointer=finger
	return true
