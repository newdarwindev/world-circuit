extends RefCounted
## One captured pointer on a game-owned browser surface. Nothing is forwarded
## unless the projected surface is visible and the seat can operate it.
var mouse_down:=false
var finger:=-1
var station:=-1
var last:=Vector2(-1,-1)
var origin:=Vector2.ZERO
var scrolling:=false
var horizontal:=false
var initial_pan:=0.
var last_hover:=-1000
var last_pointer:=Vector2(-1,-1)
var page_height:=576.
var source_rect:=Rect2()
var active_view:=""

func cancel(room)->void:
	if mouse_down and room.browser.online and last.x>=0:room.browser.pointer("up",last)
	mouse_down=false
	finger=-1
	station=-1
	scrolling=false
	source_rect=Rect2()
	active_view=""

func frame(room)->void:
	if mouse_down or finger>=0:
		if not room.browser.online or room.panel!=active_view or source_rect!=room.hud.direct or room.focus_seat!=station:
			cancel(room)

func uv_for(room,p:Vector2)->Vector2:
	if not room.browser.online or room.hud.hit(p)!="" or room.private_active():return Vector2(-1,-1)
	return room.hud.browser_at(p)

func wheel(room,uv:Vector2,distance:int)->bool:
	if uv.x<0 or not distance or not room.browser.online:return false
	if not room._allowed("work-input",room.focus_seat,"scroll"):return false
	return room.browser.send({"op":"wheel","u":uv.x,"v":uv.y,"dy":clampi(distance,-576,576)})

func begin(room,ev,uv:Vector2,who:int)->void:
	if mouse_down or finger>=0:return
	if not room._allowed("work-input",who,"desk"):return
	room.focus_seat=who
	station=who
	active_view=room.panel
	source_rect=room.hud.direct
	room.direct_focus=true
	origin=ev.position
	last=uv
	if ev is InputEventScreenTouch:
		finger=ev.index
		scrolling=false
		horizontal=false
		initial_pan=room.hud.pan_fraction
	else:
		mouse_down=room.browser.pointer("down",uv)

func release(room,ev)->void:
	if ev is InputEventScreenTouch:
		if finger<0 or finger!=ev.index:return
		var point:=uv_for(room,ev.position)
		if not ev.canceled and not scrolling and point.x>=0 and ev.position.distance_to(origin)<15.:
			if room._allowed("work-input",station,"touch"):room.browser.pointer("click",point)
		cancel(room)
	elif mouse_down:
		var uv:=uv_for(room,ev.position)
		if uv.x>=0:last=uv
		cancel(room)

func drag(room,ev:InputEventScreenDrag)->void:
	if finger<0 or finger!=ev.index:return
	var uv:=uv_for(room,ev.position)
	if uv.x<0:
		scrolling=true
		return
	if not scrolling and ev.position.distance_to(origin)<11.:return
	if not scrolling:
		horizontal=absf(ev.position.x-origin.x)>absf(ev.position.y-origin.y) and room.hud.source_uv.size.x<.99
	scrolling=true
	if horizontal:
		var step:float=(ev.position.x-origin.x)/source_rect.size.x*room.hud.source_uv.size.x
		room.hud.pan_fraction=clampf(initial_pan-step/maxf(.02,.984375-room.hud.source_uv.size.x),0.,1.)
		return
	var dy:=roundi((last.y-uv.y)*page_height)
	if abs(dy)<2:return
	if wheel(room,last,dy):last=uv

func hover(room,pos:Vector2)->void:
	if finger>=0 or not room.browser.online:return
	var uv:=uv_for(room,pos)
	if uv.x<0:return
	if mouse_down:
		if uv.distance_to(last)<.002:return
		if room.browser.pointer("move",uv):last=uv
		return
	var now:=Time.get_ticks_msec()
	if now-last_hover<48 or uv.distance_to(last_pointer)<.002:return
	if room.browser.input_seq-room.browser.ack>3:return
	if room.coop==2 and room.focus_seat==1:return
	if room.browser.pointer("move",uv):
		last_pointer=uv
		last_hover=now

func key(room,event:InputEventKey)->void:
	var k:int=event.keycode
	var codes:={KEY_TAB:"Shift+Tab" if event.shift_pressed else "Tab",KEY_SPACE:"Space",KEY_ENTER:"Enter",KEY_KP_ENTER:"Enter",
		KEY_LEFT:"ArrowLeft",KEY_RIGHT:"ArrowRight",KEY_UP:"ArrowUp",KEY_DOWN:"ArrowDown",
		KEY_PAGEUP:"PageUp",KEY_PAGEDOWN:"PageDown",KEY_HOME:"Home",KEY_END:"End"}
	var code:String=codes.get(k,"")
	if k>=KEY_A and k<=KEY_Z:code="Key"+String.chr(k)
	if k>=KEY_0 and k<=KEY_9:code="Digit"+String.chr(k)
	if code and room._allowed("work-input",room.focus_seat,"keyboard"):room.browser.send({"op":"key","key":code})
