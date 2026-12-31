extends Control
const Catalog=preload("res://app/catalog.gd")
const TRIM:=["6cf7d2","ffc16a","fba7e7","9bd1ff","ff9577","61efdb","d4acff","ffb789"]
const INK:=Color("0a1223df")
const PEARL:=Color("fff8ec")
const SMOKE:=Color("d2deef")
var regular:=Catalog.font_file()
var bold:=Catalog.font_file(true)
var accents:Color
var nameplate:=""
var round_name:=""
var score:=""
var lens:=0
var phase:=""
var keys:=""
var goal:=""
var tape:=false
var prompt:=""
var previous:=0
var buttons:=[]
var explicit_controls:=false

func show_frame(order:int,words:Array,shot:Dictionary,recorded:bool,angle:int)->void:
	var board:Dictionary=shot.board
	var info:Dictionary=board.get("info",{})
	var readout:String=shot.get("readout","")
	var state:=hash([order,words,readout,info,board.phase,recorded,angle])
	if previous==state:return
	previous=state
	tape=recorded
	nameplate=Catalog.TITLES[order]
	accents=Color(TRIM[order])
	round_name=words[0]
	goal=words[1]
	keys=words[2]
	score=readout.strip_edges()
	lens=angle
	phase=str(board.phase)
	prompt=info.get("prompt","")
	var clock:String=info.get("clock","")
	var callout:String=info.get("status","")
	if callout!="" and not callout in score:score=callout
	if clock and not clock in score:score=(score+"     /     " if score else "")+clock
	if not score:score=round_name
	buttons=info.get("pads",[])
	explicit_controls=not buttons.is_empty() and not tape
	queue_redraw()

func label(font:Font,p:Vector2,s:String,px:int,c:Color,span:float,align:=HORIZONTAL_ALIGNMENT_LEFT)->void:
	while px>14 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>span:px-=1
	draw_string(font,p,s,align,span,px,c)

func box(x:float,y:float,w:float,h:float,c:Color,b:=11.)->void:
	var fill:=StyleBoxFlat.new()
	fill.bg_color=c
	fill.set_corner_radius_all(int(b))
	fill.anti_aliasing=true
	draw_style_box(fill,Rect2(x,y,w,h))

func _draw()->void:
	if size.x<=0. or not nameplate:return
	var mag:=size.x/1200.
	var h:=size.y/mag
	draw_set_transform(Vector2.ZERO,0.,Vector2(mag,mag))
	box(21,16,1158,62,INK,16)
	draw_line(Vector2(350,28),Vector2(350,66),Color("65708a77"),1.5)
	for i in 3:
		var x:=42.+7.*i
		draw_line(Vector2(x,56.),Vector2(x+7.,39.),Color(accents,.44+.27*i),3.4,true)
	label(bold,Vector2(84,55),nameplate,23,PEARL,255)
	label(bold,Vector2(370,54),score,21,accents,537.,HORIZONTAL_ALIGNMENT_CENTER)
	var film:="REPLAY" if tape else ("WATCH" if phase=="watch" else "LIVE" if phase=="play" else phase.to_upper())
	box(932,29,90,36,Color(accents,.11),8)
	label(bold,Vector2(932,53),film,15,accents,90,HORIZONTAL_ALIGNMENT_CENTER)
	label(bold,Vector2(1032,52),["CAM  01","CAM  02","CAM  03"][lens],16,SMOKE,123,HORIZONTAL_ALIGNMENT_CENTER)
	box(21,h-80,1158,64,INK,16)
	var obj:=prompt if prompt else goal
	var lower:=keys if not tape else "Recorded play     /     Live 3D camera"
	label(bold,Vector2(44,h-53),obj,20,PEARL,804)
	label(regular,Vector2(44,h-30),lower,16,SMOKE,828)
	label(bold,Vector2(846,h-53),round_name if score!=round_name else nameplate,17,accents,309,HORIZONTAL_ALIGNMENT_RIGHT)
	label(regular,Vector2(846,h-30),"World Circuit" if tape else "F2   Classic      F3   Camera",15,SMOKE,309,HORIZONTAL_ALIGNMENT_RIGHT)
	if explicit_controls:
		for i in buttons.size():
			var b:=pad(i)
			box(b.position.x,b.position.y,b.size.x,b.size.y,INK,11)
			draw_line(b.position+Vector2(14,1),b.position+Vector2(b.size.x-14,1),accents,2.,true)
			label(bold,b.position+Vector2(6,27),buttons[i][0],16,PEARL,b.size.x-12,HORIZONTAL_ALIGNMENT_CENTER)

func pad(i:int)->Rect2:
	var step:=minf(158.,1100./float(maxi(1,buttons.size())))
	return Rect2(600.-.5*buttons.size()*step+i*step+3.,size.y*1200./size.x-134.,step-6.,42.)

func pad_target(uv:Vector2)->Vector2:
	if explicit_controls:
		var xy:=uv*size*1200./maxf(1.,size.x)
		for i in buttons.size():
			if pad(i).has_point(xy):
				return Vector2(buttons[i][1],buttons[i][2])/Vector2(1200,720)
	return -Vector2.ONE
