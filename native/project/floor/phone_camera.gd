extends "res://floor/ink.gd"
## Portrait meeting glass for Deadline Duel. Display a crop of the actual
## participant viewport at its native aspect. The compact label belongs to
## the device face, so it remains visible from either 3D camera.
var show
var frame_id:=-1
var label:=""
var has_source:=false

func _draw()->void:
	if show==null or not show.running:return
	var focus=show.feeds[1]
	var tex:Texture2D=focus.texture()
	if not tex:return
	var s=show.s
	var edition:=int(s.shift.turn)==4
	var actor:String=str(s.cast[1]).capitalize()
	var body:=Rect2(0,0,324,576)
	box(body,INK)
	label="R18" if edition else actor
	frame_id=focus.sequence
	has_source=edition and show.rushes.build_image!=null
	if edition:
		box(Rect2(0,0,324,84),BRASS)
		center("R18",Rect2(8,0,308,84),58,INK)
		if has_source:
			photo(show.rushes.build_image,Rect2(0,92,324,181))
			center("F1   /   APPLIED",Rect2(4,277,316,62),31,LIME)
			photo(tex,Rect2(0,341,324,187))
		else:
			photo(tex,Rect2(0,85,324,342),true)
			center("REHEARSAL",Rect2(4,430,316,80),31,BRASS)
	else:
		draw_circle(Vector2(33,40),12,LIME)
		txt("ON AIR",57,52,35,FOAM,true,248)
		photo(tex,Rect2(0,83,324,376),true)
		center(actor,Rect2(6,462,312,65),43,FOAM)
	var phase:=float(frame_id%60)/60.
	meter(Rect2(30,544,264,6),phase,LIME)
