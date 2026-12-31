extends Control
## Interactive transport and room selector. It never takes focus from a game.
const Catalog = preload("res://app/catalog.gd")
const INK := Color("111019")
const EDGE := Color("36323f")
const TEXT := Color("fff6e3")
const MUTED := Color("b4afbe")
const GOLD := Color("ffd28c")
const MINT := Color("93e9cb")
const HOVER := Color("383344")
const OFF := Color("23212e")
const STRIP := 56.0
const FOOT := 66.0
var bold: Font
var normal: Font
var host
var areas := {}
var styles := {}
var over := ""
var expanded := ""
var note := ""
var note_until := 0
var view := Vector2.ZERO
var factor := 1.0
var clean := false
var current_frame := 0
var markers := Rect2()

func _ready() -> void:
	normal = Catalog.font_file(false)
	bold = Catalog.font_file(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func info(message: String, seconds := 3.5) -> void:
	note = message
	note_until = Time.get_ticks_msec()+int(1000*seconds)
	queue_redraw()

func measure() -> void:
	factor = clampf(minf(size.x/1120.0,size.y/640.0),0.55,1.8)
	view = size/factor

func content() -> Rect2:
	measure()
	if clean: return Rect2(Vector2.ZERO,size)
	return Rect2(0.0,STRIP*factor,size.x,maxf(1.0,size.y-(STRIP+FOOT)*factor))

func action(p: Vector2) -> String:
	if clean: return ""
	var pos := p/factor
	var keys := areas.keys()
	keys.reverse()
	for key in keys:
		if areas[key].has_point(pos): return key
	return "outside" if expanded else ""

func time_at(p: Vector2) -> int:
	return clampi(roundi(((p.x/factor-markers.position.x)/markers.size.x)*191.0),0,191)

func label(words: String, x: float, y: float, px: int, ink := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, heavy := false) -> void:
	var font := bold if heavy else normal
	var baseline := y+(font.get_ascent(px)-font.get_descent(px))*0.5
	draw_string(font,Vector2(x,baseline),words,align,width,px,ink)

func plate(r: Rect2, color: Color, radius := 9.0) -> void:
	var key := str(color.to_rgba32())+"/"+str(radius)
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(int(radius))
		style.corner_detail = 8
		styles[key] = style
	draw_style_box(styles[key],r)

func button(id: String, text: String, x: float, y: float, w: float, h := 34.0, active := false, main := false) -> void:
	var rect := Rect2(x,y-h*0.5,w,h)
	areas[id] = rect
	var bg := GOLD if main else HOVER if id==over else Color("3c332d") if active else OFF
	var color := INK if main else GOLD if active else TEXT
	plate(rect,bg,9.0)
	label(text,x,y,14,color,HORIZONTAL_ALIGNMENT_CENTER,w,true)

func mark(x: float, y: float) -> void:
	var c := Vector2(x,y)
	draw_arc(c,13.0,0,TAU,56,GOLD,1.6,true)
	for axis in [-0.45,0.45]:
		var points := PackedVector2Array()
		for j in 33:
			var t := j*TAU/32.0
			points.append(c+Vector2(5.5*cos(t),13.0*sin(t)).rotated(axis))
		draw_polyline(points,GOLD,1.0,true)
	draw_circle(c+Vector2(11,-8),3,MINT)

func _draw() -> void:
	areas.clear()
	if not host or clean: return
	measure()
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	var w := view.x
	var y := view.y-FOOT
	var cut: String = host.camera_id
	var cinema: bool = host.view_mode == "cinema"
	var focus: bool = host.view_mode in ["screen","split"]
	if host.view_mode=="split": companion_panel()
	var directing: bool = host.view_mode == "director"
	var city: String = host.artist.capitalize()
	draw_rect(Rect2(0,0,w,STRIP),INK)
	draw_rect(Rect2(0,y,w,FOOT),INK)
	draw_rect(Rect2(0,STRIP-1,w,1),EDGE)
	draw_rect(Rect2(0,y,w,1),EDGE)
	areas["circuit"]=Rect2(6,6,242,44)
	if over=="circuit": plate(areas["circuit"],HOVER)
	mark(32,28)
	label("World Circuit",56,27,21,TEXT,0,-1,true)
	if w>1080: label("MAP  ›",192,28,11,GOLD,0,-1,true)
	var have_portrait:bool=not host.gaming and w>=1100 and host.Portrait.supported(host.artist)
	var x := roundf(w*0.5-(264 if have_portrait else 218))
	for row in [["room","Room",76],["cinema","Cinema",88],["director","Director",88],["split","Split",71],["screen","Screen",80]]:
		var selected: bool = host.view_mode==row[0]
		areas[row[0]] = Rect2(x,8,row[2],40)
		if over==row[0] or selected: plate(areas[row[0]],HOVER if over==row[0] else OFF,10.0)
		label(row[1],x,28,15,GOLD if selected else TEXT if row[0]==over else MUTED,1,row[2],true)
		x += row[2]+6
	if have_portrait:
		button("greet","Back    P" if host.feed_id==6 else "Portrait   P",w-363,28,94,32,host.feed_id==6)
	button("reel","End tour" if host.reel else "Tour",w-260,28,82,32,host.reel)
	button("help","?",w-168,28,33,32,expanded=="help")
	button("arcade","Play games",w-125,28,107,34,false,true)

	var m := y+FOOT*0.5
	for sign_x in [-1,1]:
		var k := "next" if sign_x>0 else "prev"
		var c := Vector2(54.0+sign_x*19.5,m)
		areas[k] = Rect2(c-Vector2(17,17),Vector2(34,34))
		plate(areas[k],HOVER if over==k else OFF)
		draw_polyline(PackedVector2Array([c+Vector2(-sign_x*2.5,-5),c+Vector2(sign_x*2.5,0),c+Vector2(-sign_x*2.5,5)]),TEXT,1.6,true)
	var room_index := Catalog.ARTISTS.find(host.artist)+1
	areas["cast"] = Rect2(101,m-24,224,48)
	label("%02d / %02d" % [room_index,Catalog.ARTISTS.size()],108,m-11,11,MUTED,0,-1,true)
	label(city,173,m-11,15,GOLD if over=="cast" else TEXT,0,-1,true)
	label(Catalog.room(host.artist),108,m+11,14,MUTED)
	if host.view_mode=="gallery":
		exhibit_panel(w,y,m)
	elif host.gaming:
		var status: Dictionary = host.game.last
		var mode: String = status.get("mode","")
		if host.tabletop.active and w>1010:
			button("frame-angle","F3   Lens "+str((host.tabletop.angle+1)%3+1),333,m,115,34)
		elif w>972:label(Catalog.label_for(mode) if mode else "Opening arcade…",321,m,15,TEXT,0,w-925,true)
		button("table","Classic" if host.request_table else "3D view",w-585,m,97,34,host.request_table)
		button("mix","Mix off" if host.board.enabled else "Mix",w-479,m,84,34,host.board.enabled)
		button("game_pause","Resume" if status.get("paused",false) else "Pause",w-386,m,84,34)
		button("hub","Game hub",w-293,m,95)
		button("leave","End game",w-188,m,87)
		button("wide","Fill" if not clean else "Back",w-91,m,70)
	else:
		var media_end: bool = (cinema and host.cinema.ended) or host.player.ended
		button("pause","Replay" if media_end else "Play" if host.paused else "Pause",309,m,74)
		var nx := 400.0
		if host.feed_id in [4,5]:
			var caption := "R1  /  " + city + ("  ·  ended" if media_end else "  ·  recording")
			if host.feed_id==4:
				caption = "Preview   /   " + Catalog.label_for(host.spot) + "   ·   Click to play"
			label(caption,nx,m,14,MINT,0,w-708,true)
		elif host.feed_id==7:label("Drag to turn   ·   Scroll to zoom   ·   0 to center",nx,m,14,MINT,0,w-708,true)
		elif not cinema:
			markers = Rect2(nx,m-14,maxf(90,w-785),28)
			areas["scrub"] = markers
			draw_rect(Rect2(nx,m-1,markers.size.x,2),EDGE)
			var at := nx+markers.size.x*current_frame/191.0
			draw_rect(Rect2(nx,m-1,at-nx,2),GOLD)
			if directing:
				for row in host.take.cuts:
					if row[0]==0: continue
					var tick: float = nx+markers.size.x*row[0]/191.0
					draw_line(Vector2(tick,m-6),Vector2(tick,m+6),MINT,1.3,true)
			draw_circle(Vector2(at,m),5.5 if over=="scrub" else 4.0,GOLD,true,-1,true)
			label("%03d  /  192"%(current_frame+1),markers.end.x+15,m,13,TEXT,0,-1,true)
		else:
			var film_note := "Recorded  ·  R1  /  " + ("ended" if media_end else "live screen" if host.cinema.projection else "original")
			label(film_note,nx,m,14,MINT,0,maxf(140,w-710),true)
		button("source",host.feed_title(),w-293,m,108,34,expanded=="source")
		if directing:
			button("inset","Inset on" if host.granted else "Inset off",w-175,m,85,34,host.granted)
		elif cinema or focus:
			button("full","Full view",w-175,m,85,34)
		else:
			button("camera","Cam "+cut,w-175,m,85,34,cut!="A")
		if directing:
			button("dir-tools","Edit",w-80,m,60,34,host.direction.controls)
		else: button("clean","Hide",w-80,m,60)
	if directing: host.direction.draw_ui(self,w,y,current_frame)
	if note_until>Time.get_ticks_msec() and not expanded:
		var span := minf(w-36.0,normal.get_string_size(note,0,-1,15).x+36)
		plate(Rect2((w-span)*0.5,y-53,span,37),Color("181521f5"),16)
		label(note,(w-span)*0.5,y-35,15,TEXT,1,span)
	if expanded:
		areas.clear()
		areas["outside"] = Rect2(Vector2.ZERO,view)
		draw_rect(areas["outside"],Color(0.02,0.015,0.05,0.64))
		popup(w,view.y)

func popup(w: float, h: float) -> void:
	if expanded=="cast":
		cast_sheet(w,h)
		return
	var options := {"help":"Studio controls","arcade":"Choose a game","source":"On the device","cast":"Visit a room"}
	var total := 388.0
	var left := roundf((w-626.0)*0.5)
	var top := roundf((h-total)*0.5)
	var frame := Rect2(left,top,626.0,total)
	plate(frame.grow(1.0),Color("574b49"),18)
	plate(frame,INK,17)
	label(options[expanded],left+28,top+40,23,TEXT,0,-1,true)
	button("dismiss","Close",left+522,top+40,76,32)
	var x := left+27.0
	var y := top+92.0
	match expanded:
		"arcade":
			for i in 8:
				var col := i%2
				var row := i/2
				button("play-"+Catalog.MODES[i],"%02d     %s"%[i+1,Catalog.TITLES[i]],x+col*292,y+11+row*56,278,46,i==Catalog.SETS[host.artist][3])
			button("hub","Open the World Circuit game hub",x,top+340,570,40,false,true)
		"source":
			for i in 6:
				var ids := ["desk","camera_feed","library","hub","highlight","film"]
				var names := ["Studio browser","Second camera","Game catalog","World Circuit","Recorded game preview","R1 character film"]
				button(ids[i],names[i],x+(i%2)*292,y+10+(i/2)*51,278,43,i==host.feed_id)
			if host.Portrait.supported(host.artist):
				button("portrait","Live portrait on device",x,top+269,278,42,host.feed_id==6)
				button("greet","Close portrait    /    P" if host.feed_id==6 else "Meet "+host.artist.capitalize()+"    /    P",x+292,top+269,278,42,false,true)
			else:
				label("This character has a Studio film only. Select a different cast member for portraits.",x,top+269,15,MUTED,0,570)
			button("mix","Close Studio mix" if host.board.enabled else "Studio mix    /    F9",x,top+318,278,39,host.board.enabled)
			button("scout","360° room    /    F2",x+292,top+318,278,39,host.feed_id==7)
			label("F9 opens the mix. F4 changes cameras. F5 swaps films. F10 moves focus.",x,top+364,14,MUTED)
		"help":
			var bindings := [["F6  /  Map","Open the 3D circuit. Choose a stop, then press Enter."],["Director","Follow the cut. Click the timeline to inspect a pose."],["Screen","Enlarge the device. Tab and Enter select a tab or game."],["Space  /  [  ]","Play or pause. Step back or forward one frame."],["F2   /   F3","Look around the room or turn the character."],["P   /   F7   /   F8","Portrait, split view or switch between game and room."],["Escape","Bring back controls or leave the enlarged view."]]
			for i in bindings.size():
				label(bindings[i][0],x,y+i*37,14,GOLD,0,-1,true)
				label(bindings[i][1],x+137,y+i*37,15,TEXT)
			label("Studio mix uses F9. Switch cameras with F4 and move focus with F10.",x,top+354,14,MUTED)

func companion_panel() -> void:
	var p: Rect2 = host.host_view.panel
	var foot: float = host.host_view.info_y
	var base := Rect2(Vector2(p.position.x,foot)/factor, Vector2(p.size.x,p.end.y-foot)/factor)
	if base.size.y<=0.0: return
	draw_rect(base,Color("191922"))
	var badge: String = host.artist.capitalize()
	var activity: String = "Room host"
	var title: String = host.feed_title()
	var note_text := "Select a room"
	if host.gaming:
		var st: Dictionary = host.game.last
		var round_state: Dictionary = st.get("round",{})
		title = Catalog.label_for(st.get("mode","hub"))
		activity = "Connected" if host.game.received>0 else "Opening…"
		note_text = st.get("badges",{}).get("count","World Circuit")
		if round_state.get("status")=="complete":
			var score: Variant = round_state.get("score")
			activity = {"win":"Victory","draw":"Draw","loss":"Round over"}.get(round_state.get("outcome"),"Round over")
			if score is Array and score.size()==2:
				note_text = "%d  –  %d      %s" % [score[0],score[1],note_text]
		elif st.get("paused",false):
			activity = "Paused"
		elif round_state.get("status")=="playing":
			activity = "In play"
		var observation: Dictionary = host.game.scene_frame()
		if not observation.is_empty() and not st.get("paused",false) and round_state.get("status")!="complete":
			if observation.get("readout","")!="": note_text = observation.readout
			if observation.get("point") is Array: activity = "Live ball" if st.mode=="windowball" else "Live runner"
	elif host.feed_id==4:
		title = Catalog.label_for(host.spot)
		activity = "Recorded preview"
		note_text = "Click the game to play"
	elif host.feed_id==7:
		activity="Room panorama"
		note_text="Drag to turn   ·   Scroll to zoom"
	elif host.feed_id==6:
		activity="Live portrait"
		note_text="Click to wave"
	elif host.feed_id==5:
		activity = "Recorded R1"
		note_text = "Film ended" if host.player.ended else "Silent film"
	else:
		title = Catalog.room(host.artist)
		note_text = "Choose a game"
	var x := base.position.x+17.
	var w := base.size.x-34.
	var y := base.position.y
	var height := base.size.y
	label(badge,x,y+height*.17,22,TEXT,0,w,true)
	draw_circle(Vector2(x+5.,y+height*.365),3.5,MINT)
	label(activity,x+16.,y+height*.365,14,MINT,0,w-14.,true)
	if height>92:
		draw_line(Vector2(x,y+height*.505),Vector2(x+w,y+height*.505),EDGE)
		label(title,x,y+height*.665,16,GOLD,0,w,true)
		label(note_text,x,y+height*.85,14,MUTED,0,w)
	elif height>56:
		label(title,x,y+height*.73,15,GOLD,0,w,true)

func cast_sheet(w: float,h: float) -> void:
	var width := minf(1040.,w-42.)
	var height := minf(603.,h-30.)
	var left := roundf((w-width)*.5)
	var top := roundf((h-height)*.5)
	var region:=Rect2(left,top,width,height)
	plate(region.grow(1.),Color("85705a"),17.)
	plate(region,Color("10101b"),16.)
	label("Visit a room",left+27.,top+35.,25,TEXT,0,-1,true)
	label("Studio R1  /  Reference stills",left+208.,top+36.,15,MUTED)
	if not host.gaming:button("gallery","Leave stage" if host.view_mode=="gallery" else "Character stage   F3",left+width-286.,top+35.,171.,32.,false,true)
	button("dismiss","Close",left+width-100.,top+35.,75.,32.)
	var span:=Vector2((width-38.)/5.,(height-84.)/3.)
	var card_size:=span-Vector2(12.,11.)
	for i in Catalog.ARTISTS.size():
		var name_tag: String=Catalog.ARTISTS[i]
		var id: String="cast-"+name_tag
		var at:=Vector2(left+25.+span.x*(i%5),top+68.+span.y*(i/5)).round()
		var bounds:=Rect2(at,card_size.round())
		areas[id]=bounds
		var active: bool=name_tag==host.artist
		var raised:=over==id
		plate(bounds.grow(1.5),GOLD if active else MINT if raised else Color("373545"),9.)
		plate(bounds,HOVER if raised else OFF,8.)
		var stock: Texture2D=host.desk._plate_texture(name_tag)
		if stock:
			var image_box:=Rect2(at+Vector2(4,4),Vector2(bounds.size.x-8.,bounds.size.y-40.))
			var crop:=stock.get_size()
			var scaled:=crop*minf(image_box.size.x/crop.x,image_box.size.y/crop.y)
			draw_texture_rect(stock,Rect2((image_box.get_center()-scaled*.5).round(),scaled.round()),false)
		var base:=bounds.end.y-18.
		label(name_tag.capitalize(),at.x+11.,base,16,GOLD if active else TEXT,0,-1,true)
		label("%02d"%(i+1),bounds.end.x-36.,base,11,MINT if raised else MUTED,1,27.,true)

func exhibit_panel(w:float,y:float,m:float)->void:
	var show=host.exhibit
	var top:=STRIP+50.
	var side:=w-188.
	var bh:=minf(43.,(y-STRIP-158.)/7.)
	label("CAST    /    %02d"%[Catalog.ARTISTS.find(host.artist)+1],38,top,13,GOLD,0,166,true)
	label(host.artist.capitalize(),36,top+38,32,TEXT,0,196,true)
	label("Expression",side,top,16,GOLD,0,172,true)
	var dy:=top+bh
	for mood in host.Motion.EXPRESSIONS:
		button("statue-"+mood,mood.capitalize(),side,dy,150.,minf(33.,bh-5.),show.mood==mood)
		dy+=bh
	label("Pose",side,dy+2.,16,GOLD,0,170,true)
	dy+=bh
	for gesture in host.Motion.POSES:
		button("statue-"+gesture,gesture.capitalize(),side,dy,150.,minf(33.,bh-5.),show.gesture==gesture)
		dy+=bh
	var sy:=top+bh*2.7
	for angle in ["front","side","back"]:
		var target:float={"front":0.,"side":PI*.5,"back":PI}[angle]
		button("statue-"+angle,"Profile" if angle=="side" else angle.capitalize(),38,sy,146.,minf(34.,bh-5.),not show.turning and absf(angle_difference(target,show.yaw))<.01)
		sy+=bh
	button("statue-spin","Stop turning" if show.turning else "Turntable",38,sy+10.,146.,minf(34.,bh-5.),show.turning)
	button("statue-color","Backdrop",38,sy+10.+bh,146.,minf(34.,bh-5.))
	label("Drag to turn   ·   Scroll to zoom",38,y-35.,14,MUTED)
	button("pause","Play" if host.paused else "Pause",309,m,74)
	button("statue-wide","Full figure",w*.5-127.,m,118.,34.,show.zoom<=.001)
	button("statue-close","Close-up",w*.5,m,118.,34.,show.zoom>=.999)
	button("statue-home","Reset",w-291,m,74)
	button("gallery","To room    F3",w-208,m,118,34,false,true)
	button("clean","Hide",w-80,m,60)
