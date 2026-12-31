extends Control
const Catalog=preload("res://app/catalog.gd")
var regular:=Catalog.font_file()
var bold:=Catalog.font_file(true)
var nameplate:=""
var round_name:=""
var score:=""
var gold:=Color.WHITE
var pitched:=true
var phase:=""

func present(title:String,take:String,caption:String,tint:Color,tilted:bool,status:String)->void:
	if nameplate==title and score==caption and pitched==tilted and round_name==take and phase==status:return
	nameplate=title
	round_name=take
	score=caption
	gold=tint
	pitched=tilted
	phase=status
	queue_redraw()

func type_line(font:Font,p:Vector2,s:String,px:int,c:Color,span:=1050.,side:=HORIZONTAL_ALIGNMENT_LEFT)->void:
	draw_string(font,p,s,side,span,px,c)

func _draw()->void:
	var mag:=size.x/1200.
	if mag<=0. or nameplate=="":return
	draw_set_transform(Vector2.ZERO,0.,Vector2(mag,mag))
	var dim:=Color("bac8de")
	for y in [76.,642.]:
		draw_line(Vector2(44,y),Vector2(1156,y),Color(gold,.28),1.)
	draw_circle(Vector2(53,43),8.,gold)
	draw_arc(Vector2(53,43),13.5,0.,TAU,38,Color(gold,.46),1.4,true)
	type_line(bold,Vector2(84,52),nameplate,26,Color("fff4dc"),482)
	var label:=round_name.replace("-0","").replace("-main","").replace("-"," ").capitalize()
	type_line(bold,Vector2(593,50),label,19,gold,560,HORIZONTAL_ALIGNMENT_RIGHT)
	type_line(bold,Vector2(43,685),score if score!="" else ("Live" if phase=="play" else phase.capitalize()),20,Color("fff6e8"),630)
	type_line(regular,Vector2(696,684),"Recorded play   /   3D camera" if phase=="recorded" else "F2   Game controls      /      F3   "+("Overhead" if pitched else "With controls"),17,dim,460,HORIZONTAL_ALIGNMENT_RIGHT)
