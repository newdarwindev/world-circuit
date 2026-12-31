extends Control
## Three local views, one projected program. The camera never sees the screen's
## layer. Nothing on the host desktop, clipboard or network is a source.
const Catalog=preload("res://app/catalog.gd")
const INVALID=Vector2(-1,-1)
const NIGHT=Color("0b1120")
const PANEL=Color("152136")
const TYPE=Color("faf4e7")
const MUTE=Color("a6b2c9")
const GOLD=Color("ffc476")
const MINT=Color("77e6cf")
var portrait_feed:=false
var room_feed:=false
const KEYS=["game","desk","camera"]
var sink:=SubViewport.new()
var enabled:=false
var primary:="desk"
var family:="preview"
var host_name:=""
var mode_label:=""
var main_frame:=Rect2()
var frames:={}
var pictures:={}
var inks:={}
var font: Font
var bold: Font
var paused:=false
var tall:=false

func prepare(stage: Node) -> void:
	sink.disable_3d=true
	sink.gui_disable_input=true
	sink.transparent_bg=false
	sink.size=Vector2i(1440,810)
	sink.render_target_update_mode=SubViewport.UPDATE_DISABLED
	stage.add_child(sink)
	sink.add_child(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font=Catalog.font_file()
	bold=Catalog.font_file(true)

func start(which: String, portrait: bool) -> void:
	enabled=true
	tall=portrait
	primary=which if which in KEYS else "desk"
	sink.size=Vector2i(810,1410) if tall else Vector2i(1440,810)
	size=Vector2(sink.size)
	sink.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	inks.clear()
	sync_layout()
	queue_redraw()

func stop() -> void:
	enabled=false
	sink.render_target_update_mode=SubViewport.UPDATE_DISABLED
	pictures.clear()
	frames.clear()
	inks.clear()
	main_frame=Rect2()
	queue_redraw()

func monitor() -> Texture2D:
	return sink.get_texture()

func update(browser: Texture2D, camera: Texture2D, game: Texture2D, artist: String, source: String, mode: String, hold: bool, portrait_view:=false, scouting:=false) -> void:
	if not enabled: return
	if pictures.get("desk")==browser and pictures.get("camera")==camera and pictures.get("game")==game and family==source and host_name==artist and mode_label==mode and hold==paused and portrait_feed==portrait_view and room_feed==scouting: return
	room_feed=scouting
	portrait_feed=portrait_view
	host_name=artist
	family=source
	mode_label=mode
	paused=hold
	pictures={"desk":browser,"camera":camera,"game":game}
	sync_layout()
	queue_redraw()

func swap(key: String) -> void:
	if key not in KEYS: return
	primary=key
	sync_layout()
	queue_redraw()

func sync_layout() -> void:
	frames.clear()
	inks.clear()
	var pane:=0
	for key in KEYS:
		if key==primary:
			frames[key]=Rect2(24,92,762,925) if tall else Rect2(26,94,1002,658)
		else:
			frames[key]=Rect2(24+pane*390,1035,372,306) if tall else Rect2(1048,94+pane*337,366,321)
			pane+=1
		var frame: Rect2=frames[key]
		var pad:=Vector2(10.,52. if key==primary else 45.)
		var box:=Rect2(frame.position+pad,frame.size-pad-Vector2(10,10))
		var tex: Texture2D=pictures.get(key)
		var dim:=tex.get_size() if tex else Vector2(1280,720)
		if dim.x<=1 or dim.y<=1: dim=Vector2(1280,720)
		dim*=minf(box.size.x/dim.x,box.size.y/dim.y)
		inks[key]=Rect2((box.get_center()-dim*.5).round(),dim.round())
	main_frame=inks[primary]

# Controls live in the program itself, so they work in the cinema,
# on a phone, on a 3D desk and in the enlarged output, using the same UV.
func tool_rect(action:String)->Rect2:
	var start:=300. if tall else 501.
	if action=="lens":return Rect2(start,24.,239.,44.)
	if action=="tape" and family!="live":return Rect2(start+249.,24.,232.,44.)
	return Rect2()

func control(uv:Vector2)->String:
	for id in ["lens","tape"]:
		if tool_rect(id).has_point(uv*size):return id
	return ""

func tool(action:String,caption:String)->void:
	var r:=tool_rect(action)
	if not r.has_area():return
	box(r,Color("2c3851"),12.)
	label(caption,r.position+Vector2(15,29),19,GOLD,true,r.size.x-44)
	var point:=Vector2(r.end.x-21,r.get_center().y)
	draw_polyline(PackedVector2Array([point+Vector2(-4,-6),point+Vector2(2,0),point+Vector2(-4,6)]),GOLD,2.,true)

func choose(uv: Vector2) -> String:
	for key in frames:
		if frames[key].has_point(uv*size): return key
	return ""

func local_uv(uv: Vector2, force:=false) -> Vector2:
	if not main_frame.has_area(): return INVALID
	if not force and not main_frame.has_point(uv*size): return INVALID
	return ((uv*size-main_frame.position)/main_frame.size).clamp(Vector2.ZERO,Vector2.ONE)

func device_uv(key: String, uv: Vector2) -> Vector2:
	if not key in inks: return INVALID
	return (inks[key].position+inks[key].size*uv)/size

func label(text: String, p: Vector2, px: int, ink:=TYPE, heavy:=false, width:=-1.) -> void:
	draw_string(bold if heavy else font,p,text,HORIZONTAL_ALIGNMENT_LEFT,width,px,ink)

func box(rect: Rect2, color: Color, radius:=13.) -> void:
	var style:=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(int(radius))
	draw_style_box(style,rect)

func _draw() -> void:
	if not enabled: return
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
	for ring in 3:
		draw_arc(Vector2(49,46),15.,-1.22+.6*ring,3.75+.6*ring,32,GOLD,2,true)
		draw_arc(Vector2(49+ring*6-6,46),11.,-PI*.5,PI*1.5,30,GOLD,1.5,true)
	label("World Circuit",Vector2(83,58),31,TYPE,true)
	if not tall:
		draw_line(Vector2(296,33),Vector2(296,61),Color("40465d"),2)
		label("Studio mix",Vector2(318,57),26,MUTE)
	if not tall or family=="live":
		label("LOCAL  /  "+host_name.to_upper(),Vector2(size.x-252,56),20,MINT,true)
	tool("lens","F4    Change camera")
	tool("tape","F5    "+("Game preview" if family=="film" else "Studio film"))
	for id in KEYS:
		var main:bool=primary==id
		var head: String
		var online:=true
		match id:
			"camera": head=host_name+("   /   Room 360°" if room_feed else "   /   Portrait" if portrait_feed else "   /   Camera 2")
			"desk": head="Fieldnote   /   Browser"
			_:
				online=family=="live"
				if online: head=mode_label
				elif family=="film": head="R1    /    "+host_name
				else: head=mode_label
		var video: Texture2D=pictures.get(id)
		var badge:="LIVE" if online else "RECORDED"
		if id=="game" and paused: badge="PAUSED" if online else "HELD"
		if not video: badge="WAIT"
		var badge_tint:=MINT if badge=="LIVE" else GOLD
		var f: Rect2=frames[id]
		box(f.grow(2),GOLD if main else Color("273452"),15.)
		box(f,PANEL)
		if main: draw_circle(f.position+Vector2(25,26),5.2,GOLD,true,-1.,true)
		label(head,f.position+Vector2(45 if main else 16,35 if main else 30),25 if main else 19,TYPE,true,f.size.x-138)
		var stamp:=bold.get_string_size(badge,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		box(Rect2(f.end.x-stamp-39,f.position.y+12,stamp+24,25),Color(badge_tint,.11),9.)
		label(badge,Vector2(f.end.x-stamp-27,f.position.y+31),15,badge_tint,true)
		var content: Rect2=inks[id]
		draw_rect(content,Color("080b13"))
		if video: draw_texture_rect(video,content,false)
	label("Select a window to bring it forward",Vector2(28,size.y-21),21,MUTE)
	label("F9   /   Single view",Vector2(size.x-194,size.y-21),20,GOLD,true)
