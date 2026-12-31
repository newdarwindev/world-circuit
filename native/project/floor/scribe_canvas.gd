extends Control
## A live, private meeting note rendered onto the tablet's glass.

const INK := Color("16385d")
const DIM := Color("657077")
const PAPER := Color("eee4ce")

var progress := 0.0
var completed_strokes := 0
var active_point := Vector2(0.22, 0.64)

var _strokes: Array[PackedVector2Array] = []
var _lengths: PackedFloat32Array = PackedFloat32Array()
var _total_length := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strokes = [
		PackedVector2Array([Vector2(.22,.64),Vector2(.25,.41),Vector2(.28,.64)]),
		PackedVector2Array([Vector2(.235,.535),Vector2(.266,.535)]),
		PackedVector2Array([Vector2(.34,.535),Vector2(.655,.535),Vector2(.622,.495)]),
		PackedVector2Array([Vector2(.655,.535),Vector2(.622,.575)]),
		PackedVector2Array([Vector2(.72,.64),Vector2(.72,.41),Vector2(.764,.41),Vector2(.793,.43),Vector2(.799,.46),Vector2(.786,.49),Vector2(.763,.515),Vector2(.72,.52)]),
		PackedVector2Array([Vector2(.72,.52),Vector2(.766,.52),Vector2(.796,.54),Vector2(.807,.57),Vector2(.798,.605),Vector2(.775,.632),Vector2(.72,.64)])
	]
	_lengths.resize(_strokes.size())
	_total_length = 0.0
	for i in _strokes.size():
		var d := _polyline_length(_strokes[i])
		_lengths[i] = d
		_total_length += d
	active_point = _strokes[0][0]

func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	var remaining := progress * _total_length
	completed_strokes = 0
	active_point = _strokes[0][0] if not _strokes.is_empty() else Vector2(.5,.5)
	for i in _strokes.size():
		var path := _strokes[i]
		var length := _lengths[i]
		if remaining + 0.00001 >= length:
			completed_strokes += 1
			active_point = path[path.size()-1]
			remaining -= length
			continue
		var cursor := 0.0
		for j in range(1,path.size()):
			var span := path[j-1].distance_to(path[j])
			if cursor + span >= remaining:
				var fraction := clampf((remaining-cursor)/maxf(span,.00001),0.0,1.0)
				active_point = path[j-1].lerp(path[j],fraction)
				break
			cursor += span
		break
	queue_redraw()

func tip_uv() -> Vector2:
	return active_point

func _polyline_length(points: PackedVector2Array) -> float:
	var result := 0.0
	for i in range(1,points.size()): result += points[i-1].distance_to(points[i])
	return result

func _px(p: Vector2) -> Vector2:
	return p * size

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO,size),PAPER)
	# A warm writing surface, light guide rules, and a quiet header band.
	draw_rect(Rect2(0.0,0.0,w,h*.145),Color("203a50"))
	draw_rect(Rect2(0.0,h*.145,w,h*.008),Color("c08c4b"))
	var font: Font = ThemeDB.fallback_font
	if font:
		draw_string(font,Vector2(w*.055,h*.093),"FIELD NOTES   /   STUDIO CALL",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.042),Color("f3ddb2"))
		draw_string(font,Vector2(w*.055,h*.255),"HANDOFF SEQUENCE",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.033),Color("37515b"))
		draw_string(font,Vector2(w*.055,h*.83),"LISTEN   /   DISTILL   /   FOLLOW THROUGH",HORIZONTAL_ALIGNMENT_LEFT,-1,int(h*.025),DIM)
	for row in range(3):
		var y := h*(.315+row*.145)
		draw_line(Vector2(w*.055,y),Vector2(w*.945,y),Color("c9bdab"),1.0,true)
	# The ink is the writing itself: one A, a linking arrow, and one B.
	var amount_left := progress * _total_length
	completed_strokes = 0
	for i in _strokes.size():
		var path := _strokes[i]
		var length := _lengths[i]
		if amount_left <= 0.00001: break
		var fraction := clampf(amount_left/maxf(length,.00001),0.0,1.0)
		var line := PackedVector2Array()
		line.append(_px(path[0]))
		var cursor := 0.0
		for j in range(1,path.size()):
			var span := path[j-1].distance_to(path[j])
			if cursor+span <= length*fraction:
				line.append(_px(path[j]))
			else:
				var f := clampf((length*fraction-cursor)/maxf(span,.00001),0.0,1.0)
				line.append(_px(path[j-1].lerp(path[j],f)))
				break
			cursor += span
		if line.size()>1:
			draw_polyline(line,INK,maxf(2.2,h*.008),true)
		if fraction>=.999:
			completed_strokes += 1
		amount_left -= length
	# A small graphite ruling, rendered beneath the ink.
	draw_line(Vector2(w*.065,h*.72),Vector2(w*.935,h*.72),Color("d0c2ae"),1.0,true)
	if progress>0.0 and progress<1.0:
		var tip := _px(active_point)
		draw_circle(tip,maxf(2.5,h*.009),Color("173450"))
		draw_circle(tip,maxf(1.0,h*.003),Color("b8d3de"))
