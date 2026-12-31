extends RefCounted
## Native take editor. The MCP transport is optional, and files are always
## local. Preview grants expire on every load or source selection.
const Book = preload("res://app/cutbook.gd")
const Catalog = preload("res://app/catalog.gd")
const Motion = preload("res://app/motion.gd")
const FEEDS := ["mock-card","studio-browser","camera-two","recorded-r1","game"]
const NAMES := ["Mock card","Studio browser","Camera 2","R1 recording","Live game"]
var host
var book := Book.new()
var controls := false
var current := 0
var scope := "output"
var preview_ok := true
var output_ok := true
var guides := false
var last_message := ""
var status := "off"
var library := ""

func bind(stage) -> bool:
	host = stage
	book.setup(host.testing,host.option("--library"))
	host.take = book.read(Book.ORIGINAL)
	if host.take.is_empty():
		push_error(book.error)
		return false
	book.accept(Book.ORIGINAL,host.take)
	return true

func load_take(path: String) -> bool:
	var next := book.read(path)
	if next.is_empty():
		message(book.error)
		return false
	var who: String = next.cues[0].actor
	if who != host.artist and not host.select_artist(who):
		message("The actor could not be loaded")
		return false
	host.mixing.stop("revoked")
	host.take = next
	book.accept(path,next)
	host.clock = 0.0
	host.last_draw = -1
	host.pose = ""
	host.expression = ""
	host.granted = false
	current = 0
	preview_ok = false
	output_ok = false
	scope = "preview"
	host.paused = true
	host.change_view("director")
	message("Opened %s  ·  sources disabled" % next.take_id)
	return true

func message(text: String) -> void:
	last_message = text
	host.deck.info(text,3.6)

func accept_source() -> void:
	if scope=="output" and (current!=0 or not host.take.permission_at_export):
		message("This take allows local preview only")
		return
	if scope=="preview":
		preview_ok = not preview_ok
		host.granted = preview_ok
	else:
		output_ok = not output_ok
		host.granted = output_ok
	if not host.granted: host.mixing.stop("revoked")

func compose(f: int, cue: Dictionary, area: Rect2, directing: bool) -> void:
	var overlay = host.mixing
	var active: bool = directing and cue.media=="mock-card"
	var view := Book.view(host.take)
	if not active or view.is_empty() or view[6]<1:
		if overlay.visible or overlay.state!="off": overlay.stop("off")
		status="off"
		refresh_camera(false)
		return
	var id: String = FEEDS[current]
	# A user can re-enable an explicitly selected local preview. An export
	# from a saved take must also allow the output at this exact frame.
	var permit_out: bool = output_ok and cue.output_granted and host.take.permission_at_export
	if current!=0: permit_out = false
	var allowed: bool = host.granted and (preview_ok if scope=="preview" else permit_out)
	overlay.set_grants(host.granted and preview_ok,host.granted and permit_out)
	refresh_camera(allowed and id=="camera-two")
	if not allowed:
		overlay.stop("revoked")
		status="revoked"
		return
	var map := Rect2(view[1],view[2],view[3],view[4])
	var picture: Texture2D
	var age := 0.0
	var online := true
	var premul := false
	var frozen := false
	match id:
		"mock-card":
			picture = host.card_layer.get_texture()
			premul = true
		"studio-browser":
			picture = host.surface.get_texture()
		"camera-two":
			picture = host.alternate.get_texture()
		"recorded-r1":
			if host.feed_id==5:
				picture = host.last_projected
				frozen = true
			else: online = false
		"game":
			picture = host.game.pixels
			online = host.gaming and host.game.received>0
			age = (Time.get_ticks_msec()-host.game.last_frame_at)*.001
	overlay.show_source(id,picture,area,map,float(view[5]),scope,host.take.fit,frozen,age,online,premul)
	status = overlay.state

func refresh_camera(need: bool) -> void:
	var enabled: bool = host.feed_id==1 or (host.board.enabled and not host.portrait) or need
	var mode := SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	if host.alternate.render_target_update_mode!=mode: host.alternate.render_target_update_mode=mode

func action(id: String) -> void:
	var f := clampi(floori(host.clock*24),0,191)
	var take: Dictionary = host.take
	var c: Dictionary = take.cues[f]
	var view := Book.view(take)
	var lens: Dictionary = take.cameras[c.camera]
	match id:
		"tools":
			controls = not controls
			if controls and host.view_mode!="director": host.change_view("director")
		"undo":
			host.take=book.undo(take)
		"guide": guides = not guides
		"save_take":
			var path := book.save(take,host.artist)
			message(book.error if path.is_empty() else "Saved  ·  "+path.get_file())
		"open_take":
			var path := book.recent()
			if path.is_empty(): message("No saved take in this studio")
			else: load_take(path)
		"original":
			var d := book.read(Book.ORIGINAL)
			if d.is_empty(): return
			host.take=d
			book.accept(Book.ORIGINAL,d)
			current=0
			host.granted=false
			preview_ok=false
			output_ok=false
			scope="preview"
			message("Opening cut restored. Sources are off.")
		"angle-a","angle-b","remove":
			book.cut(take,f,"remove" if id=="remove" else "A" if id=="angle-a" else "B")
			host.paused = true
		"lens-","lens+":
			book.begin(take)
			lens.mm=clampf(lens.mm+(-4 if id=="lens-" else 4),18,120)
		"source-cycle":
			current=(current+1)%FEEDS.size()
			scope="preview"
			host.granted=false
			preview_ok=false
			output_ok=false
			host.mixing.stop("revoked")
			if current==3 and host.feed_id!=5: message("Select R1 film on the device for this preview")
			if current==4 and not host.gaming: message("Play a game before selecting its feed")
		"scope":
			scope="preview" if scope=="output" else "output"
			host.granted=preview_ok if scope=="preview" else output_ok
		"enable":
			accept_source()
		"alpha-","alpha+":
			if view.is_empty(): return
			book.begin(take)
			view[5]=clampf(view[5]+(-.25 if id=="alpha-" else .25),0,1)
		"strength-","strength+":
			var delta := -.15 if id=="strength-" else .15
			book.cue(take,f,"intensity",clampf(c.intensity+delta,0,1))
		"fit":
			book.begin(take)
			take.fit="cover" if take.fit=="contain" else "contain"
		"corner":
			if view.is_empty(): return
			book.begin(take)
			if view[1]>.35 and view[2]<.35: view[2]=1.0-view[4]-.06
			elif view[1]>.35: view[1]=.05
			elif view[2]>.35: view[2]=.06
			else: view[1]=1.0-view[3]-.05
			view[1]=clampf(view[1],0,1.-view[3])
			view[2]=clampf(view[2],0,1.-view[4])
		"eyes":
			var targets := ["eyes","card","desk"]
			book.cue(take,f,"eye_target",targets[(targets.find(c.get("eye_target","eyes"))+1)%3])
		_:
			if id in Motion.POSES: book.cue(take,f,"pose",id)
			elif id in Motion.EXPRESSIONS: book.cue(take,f,"emotion",id)
	host.last_draw = -1

func draw_ui(deck, w: float, end_y: float, f: int) -> void:
	var sheet: Dictionary=host.take
	var cue: Dictionary=sheet.cues[f]
	if guides:
		var safe := Rect2(w*.05,56+(end_y-56)*.05,w*.9,(end_y-56)*.9)
		deck.draw_rect(safe,Color("ffe8bb99"),false,1.1)
		for third in [1.0/3.0,2.0/3.0]:
			deck.draw_line(Vector2(0,56+(end_y-56)*third),Vector2(w,56+(end_y-56)*third),Color("ffffff39"),.7)
			deck.draw_line(Vector2(w*third,56),Vector2(w*third,end_y),Color("ffffff39"),.7)
	if not controls: return
	var x := w-365.0
	var card := Book.view(sheet)
	if cue.camera=="B" and card and card[1]>.5: x=17.0
	var h := 471.0
	var y := 56.+(end_y-56.-h)*.5
	var plate := Rect2(x,y,348,h)
	deck.areas["dir-background"]=plate
	deck.plate(plate.grow(1),Color("5e5354"),19)
	deck.plate(plate,Color("111019fa"),18)
	x+=16.
	var span := Book.segment(sheet,f)
	deck.label("Take  %02d" % book.revision,x,y+25,17,deck.TEXT,0,-1,true)
	deck.label("Frames %03d–%03d" % [span.x+1,span.y],x+89,y+25,12,deck.MUTED)
	deck.button("dir-tools","Done",x+253,y+25,63,28,false,true)
	deck.label("CAMERA",x,y+62,11,deck.GOLD,0,-1,true)
	for i in 2:
		var name := "A" if i==0 else "B"
		deck.button("dir-angle-"+name.to_lower(),name,x+66+35*i,y+62,30,28,cue.camera==name)
	deck.button("dir-remove","Join",x+136,y+62,48,28)
	deck.button("dir-lens-","−",x+193,y+62,28,28)
	deck.label("%d mm" % int(sheet.cameras[cue.camera].mm),x+223,y+62,13,deck.TEXT,1,62)
	deck.button("dir-lens+","+",x+288,y+62,28,28)
	deck.label("GESTURE",x,y+99,11,deck.GOLD,0,-1,true)
	for i in 3:
		var key: String=Motion.POSES[i]
		deck.button("dir-"+key,key.capitalize(),x+65+85*i,y+99,80,29,cue.pose==key)
	deck.label("EXPRESSION",x,y+134,11,deck.GOLD,0,-1,true)
	deck.button("dir-strength-","−",x+194,y+134,27,27)
	deck.label("%d%%" % roundi(cue.intensity*100),x+222,y+134,13,deck.TEXT,1,64)
	deck.button("dir-strength+","+",x+288,y+134,28,27)
	for i in 4:
		var key: String=Motion.EXPRESSIONS[i]
		deck.button("dir-"+key,key.capitalize(),x+80*i,y+169,76,30,cue.emotion==key)
	deck.button("dir-eyes","Gaze  ·  "+str(cue.get("eye_target","eyes")).capitalize(),x,y+207,153,30)
	deck.button("dir-guide","Safe frame",x+160,y+207,156,30,guides)
	deck.draw_line(Vector2(x,y+232.),Vector2(x+316.,y+232.),deck.EDGE)
	deck.label("INSET",x,y+251.,11,deck.GOLD,0,-1,true)
	var state := status if status!="off" else "outside cue"
	if not host.granted: state = "disabled"
	deck.label(state.capitalize(),x+85.,y+251.,12,deck.MINT if status in ["current","recorded"] else deck.MUTED,2,230,true)
	deck.button("dir-source-cycle",NAMES[current],x,y+284.,130,31)
	deck.button("dir-scope",scope.capitalize(),x+136,y+284.,84,31)
	var allow: bool=host.granted and (scope=="preview" or (current==0 and host.take.permission_at_export))
	deck.button("dir-enable","Hide" if allow else "Enable",x+226,y+284.,90,31,allow)
	var v := Book.view(sheet)
	deck.button("dir-alpha-","−",x,y+322.,29,30)
	deck.label("%d%%" % roundi(100*v[5] if v else 0),x+32,y+322.,13,deck.TEXT,1,54)
	deck.button("dir-alpha+","+",x+88,y+322.,29,30)
	deck.button("dir-corner","Corner",x+125,y+322.,83,30)
	deck.button("dir-fit",sheet.fit.capitalize(),x+215,y+322.,101,30)
	deck.draw_line(Vector2(x,y+349),Vector2(x+316.,y+349),deck.EDGE)
	deck.button("dir-undo","Undo",x,y+375,72,30)
	deck.button("dir-original","Reset cuts",x+79,y+375,112,30)
	deck.button("dir-open_take","Open latest",x+198,y+375,118,30)
	deck.button("dir-save_take","Save local take",x,y+416,316,35,false,true)
	deck.label("E closes controls    ·    H hides the interface",x,y+451,12,deck.MUTED,1,316)
