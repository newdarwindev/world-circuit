extends "res://app/deck.gd"
## Native front of house. There is only one game process. The preview player
## and navigator cannot start a round, change an unlock or submit a score.
const Atlas = preload("res://circuit/atlas.gd")
const Display = preload("res://circuit/dais.gd")
const Film = preload("res://app/projection.gd")
const PAPER := Color("fff4dc")
const DIM := Color("bcc4dd")
const GILT := Color("f2bd74")
const RULE := Color("dba260aa")
const CHARCOAL := Color("111523")
const OUTLINE := Color("726465")
const BLUE := Color("272639")
const EDGE_HOVER := Color("ffdfac")
const GHOST := Color("fff7d51c")
var booth: SubViewport
var dais: Display
var movie: Film
var sky: ColorRect
var sky_fx: ShaderMaterial
var active := false
var built := false
var selected := 0
var playing := true
var reduced := false
var preview: Texture2D
var mood := Color.WHITE
var contact := ""
var over_figure := false
var hover_age := 0.
var skip_wheel := 0
var last_drag := 0
var size_cache := Vector2.ZERO
var viewport_box := Rect2()
var preview_box := Rect2()
var figures := Rect2()
var preferences: ConfigFile
var prompt := ""
var route_return := false
var updated := false
var active_clock := 0.
var spotlight := ""
var book_hint := false
var stored_badges: Array = []
var badge_text := ""
var last_press := ""
var stamped := false
var pad_down := false

func _ready() -> void:
	super()
	hide()
	set_process(false)

func construct() -> void:
	if built: return
	built=true
	booth=SubViewport.new()
	dais=Display.new()
	movie=Film.new()
	if host.request_table and (host.reel or "--native-highlights" in OS.get_cmdline_user_args()):movie.booth=host.tabletop
	sky=ColorRect.new()
	sky_fx=ShaderMaterial.new()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sky.show_behind_parent=true
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky_fx.shader=Shader.new()
	sky_fx.shader.code=FileAccess.get_file_as_string("res://circuit/twilight.gdshader")
	sky.material=sky_fx
	add_child(movie)
	booth.size=Vector2i(32,32)
	booth.world_3d=World3D.new()
	booth.transparent_bg=true
	booth.render_target_update_mode=SubViewport.UPDATE_DISABLED
	booth.gui_disable_input=true
	booth.msaa_3d=Viewport.MSAA_2X if host.lite else Viewport.MSAA_4X
	add_child(booth)
	booth.add_child(dais)
	dais.build(host.lite)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func enter(slot: int = -1) -> void:
	construct()
	if slot>=0: selected=posmod(slot,8)
	active=true
	if host.request_table and host.reel:movie.booth=host.tabletop
	active_clock=0.
	contact=""
	dais.active=true
	dais.reduced=reduced
	dais.held=false
	stamped=false
	prompt=""
	preview=null
	playing=not reduced
	show()
	set_process(true)
	mood=Atlas.color(selected)
	relayout()
	choose(selected,true)
	queue_redraw()

func close() -> void:
	if not active: return
	active=false
	set_process(false)
	hide()
	dais.active=false
	dais.held=false
	booth.render_target_update_mode=SubViewport.UPDATE_DISABLED
	booth.size=Vector2i(32,32)
	movie.clear()
	preview=null
	areas.clear()
	over=""
	over_figure=false
	pad_down=false
	last_press=""
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func choose(next: int, jump := false) -> void:
	next = posmod(next,8)
	if next==selected and not jump: return
	selected=next
	dais.choose(selected,jump)
	contact=""
	prompt=""
	stamped=false
	preview=null
	if not movie.cue(4,host.artist,Atlas.id(selected)): prompt="Film unavailable"
	if reduced or jump:
		mood=Atlas.color(selected)
	booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.get_window().title="World Circuit   ·   "+Atlas.title(selected)
	queue_redraw()

func relayout() -> void:
	if size.x<10. or size.y<10.: return
	size_cache=size
	factor=minf(size.x/1376.,size.y/784.)
	view=size/factor
	var center := Vector2((view.x-1376.)*.5+372.,view.y*.486)
	var base := minf(695.,view.y-110.)
	viewport_box=Rect2(center-Vector2.ONE*(base*.5),Vector2.ONE*base)
	figures=viewport_box.grow(-49.)
	var target := clampi(ceili(base*factor*1.15),360,712 if host.lite else 1440)
	if booth.size!=Vector2i(target,target):
		booth.size=Vector2i(target,target)
		booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	sky_fx.set_shader_parameter("center",center/view)
	sky_fx.set_shader_parameter("metric",view/base)
	sky_fx.set_shader_parameter("tint",mood)
	queue_redraw()

func _process(delta: float) -> void:
	if not active: return
	if size_cache!=size: relayout()
	active_clock+=delta
	dais.animate(delta)
	if reduced and not dais.held and dais.change>=1. and active_clock>.18:
		if booth.render_target_update_mode==SubViewport.UPDATE_ALWAYS:
			booth.render_target_update_mode=SubViewport.UPDATE_ONCE
	elif booth.render_target_update_mode!=SubViewport.UPDATE_ALWAYS:
		booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	if not reduced:
		sky_fx.set_shader_parameter("phase",dais.time)
		mood=mood.lerp(Atlas.color(selected),1.-exp(-delta*4.8))
	sky_fx.set_shader_parameter("tint",mood)
	var pic := movie.current(not playing)
	if pic: preview=pic
	if not reduced or not stamped or dais.held or playing:
		queue_redraw()
		stamped=preview!=null and active_clock>.35

func update_badges(summary: Dictionary) -> void:
	var confirmed: Variant=summary.get("earned")
	if not confirmed is Array: return
	stored_badges=[]
	for i in Catalog.MODES.size():
		for entry in confirmed:
			if entry is String and entry.ends_with(" · earned") and entry.get_slice(" · ",0).replace("'","’") in [Atlas.title(i), "Floor Is Lava — World Anarchy" if i==4 else ""]:
				stored_badges.append(i)
				break
	badge_text=str(summary.get("count",""))
	if active: queue_redraw()

func action(p: Vector2) -> String:
	if not active or factor<=0.: return ""
	var point:=p/factor
	for id in areas:
		if areas[id].has_point(point): return id
	if figures.has_point(point): return "rotate"
	return ""

func command(id: String) -> void:
	match id:
		"prev","next": choose(selected+(-1 if id=="prev" else 1))
		"play": host.launch_stop(Atlas.id(selected))
		"hub": host.launch_stop("hub")
		"studio":
			if host.from_meeting:host.meeting_room()
			else:host.leave_circuit()
		"cast":
			host.leave_circuit()
			host.handle_action("cast")
		"film":
			playing=not playing
			movie.paused=not playing and movie.live
		"reset":
			dais.twist=0.
			dais.lean=0.
			dais.drag_velocity=0.
			booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		"motion":
			reduced=not reduced
			dais.reduced=reduced
			dais.drag_velocity=0.
			playing=not reduced
			mood=Atlas.color(selected)
			booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		_:
			if id.begins_with("choose-"): choose(int(id.trim_prefix("choose-")))
	queue_redraw()

func press_at(pos: Vector2, down: bool, double_click := false) -> void:
	if down:
		contact=action(pos)
		if contact=="rotate":
			if double_click: command("reset")
			dais.held=true
			dais.drag_velocity=0.
			last_drag=Time.get_ticks_msec()
		elif not contact.is_empty():
			command(contact)
	else:
		dais.held=false
		contact=""
		if Time.get_ticks_msec()-last_drag>100: dais.drag_velocity=0.
	queue_redraw()

func move_at(pos: Vector2, relative: Vector2) -> void:
	if dais.held:
		var at:=Time.get_ticks_msec()
		dais.turn(relative/factor,(at-last_drag)*.001)
		last_drag=at
		booth.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		queue_redraw()
	var item:=action(pos)
	if item==over: return
	over=item
	var shape:=Input.CURSOR_ARROW
	if not item.is_empty(): shape=Input.CURSOR_DRAG if item=="rotate" else Input.CURSOR_POINTING_HAND
	Input.set_default_cursor_shape(shape)
	queue_redraw()

func input_from_stage(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_UP: command("prev")
			KEY_RIGHT, KEY_DOWN: command("next")
			KEY_TAB: command("prev" if event.shift_pressed else "next")
			KEY_ESCAPE, KEY_R: command("studio")
			KEY_F, KEY_SPACE: command("film")
			KEY_M: command("motion")
			KEY_G: command("hub")
			KEY_C: command("cast")
			KEY_HOME: command("reset")
			KEY_ENTER, KEY_KP_ENTER: command("play")
			_:
				if event.keycode>=KEY_1 and event.keycode<=KEY_8: choose(event.keycode-KEY_1)
	elif event is InputEventMouseMotion: move_at(event.position,event.relative)
	elif event is InputEventMouseButton:
		var b: int=event.button_index
		if b==MOUSE_BUTTON_LEFT: press_at(event.position,event.pressed,event.double_click)
		elif event.pressed and b in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			var current:=Time.get_ticks_msec()
			if current>skip_wheel:
				command("prev" if b==MOUSE_BUTTON_WHEEL_UP else "next")
				skip_wheel=current+260
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER: command("prev")
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER: command("next")
			JOY_BUTTON_A: command("play")
			JOY_BUTTON_B: command("studio")
			JOY_BUTTON_X: command("film")
	elif event is InputEventScreenTouch: press_at(event.position,event.pressed,event.double_tap)
	elif event is InputEventScreenDrag: move_at(event.position,event.relative)

func star(x: float,y: float,s: float,tone: Color) -> void:
	var p:=Vector2(x,y)
	var v:=PackedVector2Array()
	for i in 8:
		v.append(p+Vector2.UP.rotated(i*TAU/8.)*s*(1.0 if i%2==0 else .252))
	draw_colored_polygon(v,tone)

func hud_button(id: String, word: String, r: Rect2, main := false, font_size := 16) -> void:
	areas[id]=r
	var raised:=over==id
	var gold:=EDGE_HOVER if raised else GILT
	var tint:=Color("423649") if raised else Color("1a1c31e7")
	plate(r.grow(1.2),gold if raised or main else Color("62596a"),r.size.y*.5)
	plate(r,gold if main else tint,r.size.y*.5)
	label(word,r.position.x,r.get_center().y,font_size,CHARCOAL if main else PAPER,1,r.size.x,true)

func paragraph(text: String, x: float, y: float, w: float, px: int, color: Color) -> void:
	var current:=""
	var leading:=roundf(px*1.34)
	for word in text.split(" "):
		var next:=word if current=="" else current+" "+word
		if normal.get_string_size(next,0,-1,px).x>w:
			label(current,x,y,px,color)
			y+=leading
			current=word
		else: current=next
	if current: label(current,x,y,px,color)

func header(l: float, r: float) -> void:
	var landmark:=Vector2(l+27.,48.)
	for j in 2:
		draw_arc(landmark,24+j*3.5,-.65+(j*PI),2.06+(j*PI),70,Color("c2935a"),1.3,true)
	star(landmark.x+21.,landmark.y-17.,6.,GOLD)
	mark(landmark.x,landmark.y)
	label("World Circuit",l+70.,48.,32,PAPER,0,-1,true)
	var right:=r
	hud_button("studio","Meeting room" if host.from_meeting else "Visit studio",Rect2(right-138.,28.,138.,40.))
	hud_button("hub","Game hub",Rect2(right-270.,28.,119.,40.))
	hud_button("motion","Motion off" if reduced else "Motion on",Rect2(right-407.,28.,124.,40.))
	if badge_text.is_empty() and host.from_meeting and host.studio_results>0:
		label("%d studio takes"%host.studio_results,right-602.,48.,16,GOLD,2,176.,true)
	if not badge_text.is_empty():
		label(badge_text,right-607.,48.,16,GOLD,2,176.,true)
	draw_line(Vector2(l,91.),Vector2(r,91.),Color("efd09845"),1.,true)

func draw_rose(c: Vector2, r: float) -> void:
	var alpha:=Color("f9d59b5b")
	var faint:=Color("fff3ce35")
	for k in [-1.,1.]:
		for i in 2:
			var a:=.52+(PI if k<0 else 0.)
			draw_arc(c,r+7*i,a,a+2.13,144,alpha if not i else faint,1.,true)
	for i in 120:
		var v:=Vector2.UP.rotated(i*TAU/120.)
		var long_mark:=i%10==0
		draw_line(c+v*(r-5.),c+v*(r-(16. if long_mark else 8.)),alpha if long_mark else faint,1.5 if long_mark else 1.,true)
	for j in 4:
		var p:=c+Vector2.UP.rotated(j*PI*.5+.56)*r
		star(p.x,p.y,6.5,GILT)
		draw_circle(p,11.,alpha,false,1.,true)
	for side in [-1,1]:
		var id:="prev" if side<0 else "next"
		var at:=c+Vector2(side*(r+42.),0.)
		areas[id]=Rect2(at-Vector2.ONE*26.,Vector2.ONE*52.)
		draw_circle(at,22.,Color("51425a") if over==id else Color("151527cc"))
		draw_circle(at,22.,GOLD if over==id else Color("ddbd8d88"),false,1.2,true)
		draw_polyline(PackedVector2Array([at+Vector2(-3.*side,-7.),at+Vector2(4.*side,0.),at+Vector2(-3.*side,7.)]),PAPER,2.,true)

func panel_at(x: float,y: float,w: float,h: float) -> void:
	var accent:=Atlas.color(selected)
	var note_line: String="STOP %02d     /     %s     /     %s"%[selected+1,Atlas.REGIONS[selected].to_upper(),Atlas.SEATS[selected].to_upper()]
	draw_circle(Vector2(x+5.,y+5.),4.,accent)
	label(note_line,x+23.,y+5.,14,accent,0,w-22.,true)
	var title:=Atlas.title(selected)
	label(title,x-2.,y+54.,54,PAPER,0,w+4.,true)
	paragraph(Atlas.BLURBS[selected],x,y+108.,w,20,DIM)
	var v:=Vector2(16.,9.)*minf((h-242.)/9.,w/16.)
	var frame:=Rect2(Vector2(x,y+161.+(h-242.-v.y)*.5).round(),v.round())
	preview_box=frame
	plate(frame.grow(8.),Color("0f101f"),14)
	plate(frame.grow(6.),GOLD if over=="film" else Color("947354"),11)
	plate(frame.grow(4.),Color("252137"),9)
	areas["film"]=frame.grow(7.)
	if preview and movie.id==Atlas.id(selected): draw_texture_rect(preview,frame,false)
	else:
		plate(frame,CHARCOAL)
		label(prompt if prompt else "Opening preview…",x,frame.get_center().y,18,MUTED,1,frame.size.x,true)
	var base:=frame.end.y-17.
	plate(Rect2(x+10.,base-18.,159.,27.),Color("12111def"),6.)
	draw_circle(Vector2(x+25.,base-5.),3.4,accent)
	label("3D from recording" if movie.stage_preview else "Recorded preview",x+36.,base-5.,13,PAPER,0,-1,true)
	var control:=Vector2(frame.end.x-25.,base-7.)
	draw_circle(control,16.,Color("141424ee"))
	if playing:
		for k in [-1.,1.]:
			draw_rect(Rect2(control+Vector2(k*3.45-1.55,-6.),Vector2(3.1,12.)),PAPER)
	else:
		draw_colored_polygon(PackedVector2Array([control+Vector2(-4.5,-7.),control+Vector2(6.,0.),control+Vector2(-4.5,7.)]),PAPER)
	hud_button("play","Play "+title,Rect2(x,y+h-57.,w-181.,52.),true,20)
	hud_button("cast",host.artist.capitalize()+"   ·   Cast",Rect2(x+w-163.,y+h-57.,162.,52.),false,17)
	label(Atlas.ACTIONS[selected],x,y+h+21.,15,DIM,0,w)

func route(l: float,r: float, y: float) -> void:
	var step: float=(r-l)/8.
	draw_line(Vector2(l+step*.5,y),Vector2(r-step*.5,y),Color("e7ac6999"),1.4,true)
	for i in 8:
		var x:=l+step*(i+.5)
		var key:="choose-"+str(i)
		var here:=selected==i
		var lit:=over==key or here
		var tone:=Atlas.color(i)
		var won:=i in stored_badges
		areas[key]=Rect2(l+i*step+2.,y-29.,step-4.,79.)
		draw_circle(Vector2(x,y),23. if lit else 17.,Color("101222"))
		if here:
			draw_circle(Vector2(x,y),23.,tone,false,1.1,true)
			draw_circle(Vector2(x,y),18.,tone)
		else:
			draw_circle(Vector2(x,y),16. if lit else 14.,tone if lit or won else Color("9a836f"),false,1.4,true)
		if won: star(x,y,10.,CHARCOAL if here else GOLD)
		else: label("%02d"%(i+1),x-19.,y,14 if lit else 12,CHARCOAL if here else tone if lit else DIM,1,38,true)
		label(Atlas.LABELS[i],x-step*.5,y+38.,17 if lit else 16,tone if lit else Color("c5c2d3"),1,step,lit)

func _draw() -> void:
	if not active: return
	areas.clear()
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	var l:=(view.x-1376.)*.50+52.
	var r:=view.x-l
	var ceiling:=100.
	var floor_y:=view.y-109.
	var center:=viewport_box.get_center()
	var radius:=minf(viewport_box.size.x*.373,(floor_y-ceiling-33.)*.5)
	draw_rose(center,radius)
	draw_texture_rect(booth.get_texture(),viewport_box,false)
	if not dais.missed.is_empty():
		plate(Rect2(center-Vector2(119,17),Vector2(238,34)),CHARCOAL,12)
		label("Model unavailable",center.x-115.,center.y,18,GOLD,1,230.,true)
	var detail: String=Atlas.COURTS[selected]+"   ·   Drag to turn"
	var cap:=minf(floor_y-8.,center.y+radius+15.)
	var hint:=bold.get_string_size(detail,0,-1,15).x+48.
	plate(Rect2(center.x-hint*.5,cap-15.,hint,30.),Color("131526d7"),14)
	label(detail,center.x-hint*.5,cap,15,GOLD if over=="rotate" else DIM,1,hint,true)
	header(l,r)
	var real_h:=minf(628.,floor_y-ceiling-39.)
	var top:=ceiling+9.+maxf(0.,(floor_y-ceiling-39.-real_h)*.5)
	panel_at(r-522.,top,522.,real_h)
	route(l,r,view.y-67.)
