extends "res://qa/meeting_lab.gd"
## Measured PB-01 board coordinates. Never drive a DOM operation from this QA.
func pixel(x:float,y:float)->Vector2:
	return room.hud.direct.position+room.hud.direct.size*Vector2(x/1024.,y/576.)

func doc()->Dictionary:
	return room.paper.get("viewport",{})

func roll(where:Vector2,down:bool)->void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	ev.factor=2.
	ev.position=where
	ev.pressed=true
	root.push_input(ev,true)
	await frame(3)

func key(code:Key)->void:
	for pressed in [true,false]:
		var k:=InputEventKey.new()
		k.keycode=code
		k.pressed=pressed
		root.push_input(k,true)
	await frame(3)

func touch(press:bool,p:Vector2)->void:
	var e:=InputEventScreenTouch.new()
	e.pressed=press
	e.index=3
	e.position=p
	root.push_input(e,true)
	await frame(2)

func swipe(a:Vector2,b:Vector2)->void:
	await touch(true,a)
	for i in range(1,6):
		var d:=InputEventScreenDrag.new()
		d.index=3
		d.position=a.lerp(b,i/5.)
		d.relative=(b-a)/5.
		root.push_input(d,true)
		await frame(3)
	await touch(false,b)

func layout()->void:
	await tap("menu")
	await tap("workspace")
	if not check("browser loaded",await wait_until(func():return room.browser.received>0 and room.seat.last_confirmed==0 and not doc().is_empty(),15500),doc()):return
	await settle(.65)
	await snap("01-fit")
	check("complete original page",doc().documentHeight<=doc().height+1,doc())
	var incoming:int=room.browser.input_seq
	await roll(Vector2(4,6),true)
	check("margin cannot scroll",room.browser.input_seq==incoming)
	await click(pixel(128,421))
	check("original inside iframe started",await wait_until(func():return room.paper.get("mode")=="Playing" and room.direct_focus,4100),{"mode":room.paper.get("mode"),"geometry":doc()})
	await key(KEY_SPACE)
	check("space paused the player",await wait_until(func():return room.paper.get("mode")=="Paused",3300) and not room.s.paused,{"mode":room.paper.get("mode")})
	var at:int=room.seat.latest
	await key(KEY_RIGHT)
	check("arrow advanced a cue",await wait_until(func():return room.seat.latest>at,3200),{"at":room.seat.latest})
	await key(KEY_F2)
	check("F2 released input",not room.direct_focus)
	await tap("seat-zoom")
	if not check("reading view expanded",await wait_until(func():return room.browser.last.get("layout")=="focus" and doc().get("documentHeight",0)>doc().get("height",0),3300),doc()):return
	await snap("02-close")
	var rev:int=room.paper.view_revision
	await roll(pixel(470,352),true)
	check("wheel reaches original controls",await wait_until(func():return doc().get("top",0)>120,3200) and room.paper.view_revision==rev,doc())
	await snap("03-wheel")
	await tap("seat-up")
	check("scroll up",await wait_until(func():return doc().get("top",0)==0,3300),doc())
	root.size=Vector2i(480,876)
	await frame(15)
	await swipe(pixel(342,510),pixel(342,185))
	check("compact single-finger scroll",await wait_until(func():return doc().get("top",0)>122,3200) and room.paper.view_revision==rev,doc())
	check("readable source scale",room.hud.direct.size.x/(1024.*room.hud.source_uv.size.x)>.9,{"source":str(room.hud.source_uv),"rect":str(room.hud.direct)})
	await snap("04-compact")
	await swipe(pixel(838,320),pixel(123,320))
	check("horizontal pan keeps scroll and revision",room.hud.pan_fraction>.18 and doc().get("top",0)>122 and room.paper.view_revision==rev)
	await tap("pan-right")
	await snap("04b-compact-notes")
	await tap("seat-zoom")
	check("fitted page restored",await wait_until(func():return room.browser.last.get("layout")=="full" and doc().get("top",1)==0 and doc().height>=doc().documentHeight-1,3600),doc())
	var original:Vector2=pixel(128,421)
	await touch(true,original)
	await touch(false,original)
	check("compact tap reaches primary",await wait_until(func():return room.paper.get("mode")=="Playing",3200) and not room.desk_input.mouse_down and room.desk_input.finger<0,doc())
	await snap("05-compact-fit")
	await tap("back")
	check("desk focus cleared",not room.direct_focus and not room.panel)
