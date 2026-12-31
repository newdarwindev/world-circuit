extends Control
## A fictional two-guest page in Fieldnote. Both participants have their
## own world, clock and camera. Only packaged, approved cast data is used.
const Booth=preload("res://portrait/booth.gd")
const Catalog=preload("res://app/catalog.gd")
const Pairing={
	"bear":["wolf","fox"], "lion":["owl","cat"], "owl":["lion","panda"],
	"fox":["cat","tiger"], "wolf":["bear","bat"], "tiger":["eagle","lion"],
	"cat":["fox","frog"], "panda":["bear","ganesha"], "bat":["owl","wolf"],
	"eagle":["frog","bat"], "frog":["panda","cat"], "ganesha":["eagle","owl"],
	"leopard":["cat","tiger"], "beetle":["frog","fox"], "otter":["bear","panda"]
}
const INK=Color("121423")
const TITLE=Color("fff7e9")
const DIM=Color("aab4c6")
const MINT=Color("85ebcd")
const GOLD=Color("ffc379")
var stage
var opened:=false
var host:=""
var names:Array=[]
var guests:Array=[]
var mode:=""
var phase:=[0.,0.]
var framed:=[-1,-1]
var selected:=0
var condensed:=false
var clicked:=""
var choices:={}
var stages:={}
var regular:Font
var bold:Font
var playing:=false
var previous:=""
var lite:=false
var visible_ticks:=0
var media_extent:=Vector2i(768,432)

func prepare(owner_stage) -> void:
	stage=owner_stage
	stage.desk.add_child(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	regular=Catalog.font_file()
	bold=Catalog.font_file(true)
	hide()

func attach(which:int, guest:String) -> bool:
	if guest==host or guest in names or not Booth.supported(guest): return false
	var model:=Booth.new()
	stage.add_child(model)
	if not model.prepare(guest,2 if lite else 0) or not model.has_outfit:
		model.queue_free()
		return false
	model.size=media_extent
	# The call is displayed at a fraction of the main stage resolution.
	# The world keeps its shadows, without another full resolution post pass.
	model.msaa_3d=Viewport.MSAA_DISABLED
	model.fixture.environment.ssao_enabled=false
	model.fixture.environment.glow_enabled=false
	if model.lens.attributes: model.lens.attributes.dof_blur_far_enabled=false
	if guests[which]:
		guests[which].render_target_update_mode=SubViewport.UPDATE_DISABLED
		guests[which].queue_free()
	guests[which]=model
	names[which]=guest
	framed[which]=-1
	return true

func open() -> bool:
	if opened: return true
	host=stage.artist
	condensed=stage.desk.compact
	lite=stage.lite
	media_extent=Vector2i(448,252) if lite else Vector2i(768,432)
	mode=Catalog.MODES[Catalog.SETS[host][3]]
	names=["",""]
	guests=[null,null]
	size=stage.desk.view_size
	var initial:Array=Pairing[host]
	for n in 2:
		if not attach(n,initial[n]):
			close()
			return false
	opened=true
	selected=0
	playing=false
	visible_ticks=0
	previous=""
	clicked=""
	phase=[.02,3.7]
	show()
	refresh()
	return true

func close() -> void:
	hide()
	for camera in guests:
		if camera:
			camera.render_target_update_mode=SubViewport.UPDATE_DISABLED
			camera.queue_free()
	guests=[]
	names=[]
	opened=false
	choices.clear()
	stages.clear()
	refresh()

func refresh() -> void:
	queue_redraw()
	stage.desk.queue_redraw()
	stage.surface.render_target_update_mode=SubViewport.UPDATE_ONCE
	stage.last_draw=-1

func next(which:int,step:int) -> bool:
	var pool:=Catalog.ARTISTS
	var search:=pool.find(names[which])
	for count in pool.size():
		search=posmod(search+step,pool.size())
		var name_choice:String=pool[search]
		if name_choice in names or name_choice==host or not Booth.supported(name_choice): continue
		if not attach(which,name_choice): return false
		selected=which
		greet(which)
		return true
	return false

func greet(which:int) -> void:
	selected=which
	guests[which].wave()
	refresh()

func advance(delta:float) -> void:
	if not opened: return
	if playing!=stage.gaming:
		playing=stage.gaming
		refresh()
	if stage.gaming:
		var match_state:Dictionary=stage.game.last.get("round",{})
		if match_state.get("status")=="complete":
			var result:=JSON.stringify(match_state)
			if result!=previous:
				previous=result
				for g in guests: g.wave()
		elif not match_state.is_empty(): previous=""
	if stage.paused: return
	for i in 2:
		phase[i]=fposmod(phase[i]+delta*(1. if i==0 else .873),8.)
		var frame:=int(phase[i]*(15. if lite else 24.))
		if framed[i]==frame: continue
		framed[i]=frame
		guests[i].evaluate(phase[i],1./(15. if lite else 24.),false)
	visible_ticks+=1

func hover(uv:Vector2) -> void:
	if not opened: return
	var point:=uv*size
	for i in 2:
		var rect:Rect2=stages.get(i,Rect2())
		guests[i].watch((point-rect.position)/rect.size if rect.has_point(point) else Vector2(-1.,-1.))

func act(point:Vector2) -> bool:
	if not opened: return false
	if point.y<(123. if condensed else 108.): return false
	for key in choices.keys():
		if choices[key].has_point(point):
			dispatch(key)
			return true
	for i in 2:
		if stages[i].has_point(point): greet(i)
	return true

func dispatch(key:String) -> void:
	clicked=key
	match key:
		"leave": close()
		"swap0","swap1": next(int(key[-1]),1)
		"wave": greet(selected)
		"game":
			if stage.gaming:
				stage.choose_monitor("game")
				stage.change_view("screen")
			else:
				if not stage.board.enabled: stage.begin_mix("game")
				stage.desk_request(mode)

func key_input(code:int) -> void:
	match code:
		KEY_LEFT,KEY_A: next(selected,-1)
		KEY_RIGHT,KEY_D: next(selected,1)
		KEY_UP,KEY_W,KEY_DOWN,KEY_S,KEY_TAB:
			selected=1-selected
			refresh()
		KEY_SPACE: greet(selected)
		KEY_ENTER,KEY_KP_ENTER: dispatch("game")
		KEY_ESCAPE,KEY_BACKSPACE,KEY_V: close()

func plate(r:Rect2,tone:Color,radius:int=12) -> void:
	var box:=StyleBoxFlat.new()
	box.bg_color=tone
	box.set_corner_radius_all(radius)
	draw_style_box(box,r)

func letters(word:String,x:float,base:float,px:int,ink:Color=TITLE,strong:=false,w:float=-1.,center:=false) -> void:
	draw_string(bold if strong else regular,Vector2(x,base),word,HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT,w,px,ink)

func button(key:String,caption:String,r:Rect2,primary:=false) -> void:
	choices[key]=r
	plate(r,GOLD if primary else Color("30374f"),10)
	letters(caption,r.position.x,r.get_center().y+6,17,INK if primary else TITLE,true,r.size.x,true)

func panel(i:int,r:Rect2) -> void:
	var who:String=names[i]
	var texture:Texture2D=guests[i].get_texture()
	plate(r.grow(2),MINT if selected==i else Color("3b4354"))
	plate(r,Color("1b2032"))
	var lane:=Rect2(r.position+Vector2(5,5),Vector2(r.size.x-10,roundf((r.size.x-10)*9./16.)))
	stages[i]=lane
	draw_texture_rect(texture,lane,false)
	var row:=.5*(lane.end.y+r.end.y)
	draw_circle(Vector2(r.position.x+22,row),4,MINT,true,-1,true)
	letters(who.capitalize(),r.position.x+36,row+6,19,TITLE,true)
	button("swap"+str(i),"Next guest   ›",Rect2(r.end.x-136,row-16,124,32))
	plate(Rect2(lane.position+Vector2(10,10),Vector2(114,25)),Color("161827db"),5)
	letters("3D  /  CAMERA "+str(i+1),lane.position.x+18,lane.position.y+27,12,MINT,true)

func _draw() -> void:
	if not opened: return
	choices.clear()
	stages.clear()
	var start:=123 if condensed else 108
	draw_rect(Rect2(0,start,size.x,size.y-start),INK)
	if condensed:
		letters("Cast room",22,159,24,TITLE,true)
		letters("Local  /  2 guests",156,157,14,MINT,true)
		button("leave","End visit",Rect2(401,131,117,37))
		for i in 2: panel(i,Rect2(28,182+i*324,484,317))
		button("wave","Wave to "+str(names[selected]).capitalize(),Rect2(24,841,212,53))
		button("game","Return to game" if playing else "Play "+Catalog.label_for(mode),Rect2(250,841,268,53),true)
		letters("Tap a guest to wave. Both characters run locally.",25,923,15,DIM)
	else:
		letters("Cast room",26,150,26,TITLE,true)
		letters("TWO GUESTS   /   IN GAME",166,147,13,MINT,true)
		button("leave","End visit",Rect2(880,120,119,39))
		for i in 2: panel(i,Rect2(25+495*i,175,479,316))
		letters("Click a guest to wave",25,526,18,TITLE,true)
		letters("Tab selects a seat. The arrow keys change guests.",25,552,15,DIM)
		button("wave","Wave to "+str(names[selected]).capitalize(),Rect2(516,510,197,47))
		button("game","Return to game" if playing else "Play "+Catalog.label_for(mode),Rect2(725,510,274,47),true)
