extends RefCounted
## One continuous pen or fingertip gesture per cue. The board and the arm
## use exactly the same sampled path, including the lift between cross strokes.
const U := Vector2(512,282)
const R := 159.
const TINT := [Color("5ae3ba"), Color("ffaf6f"),Color("84bfff"),Color("ffd874")]
const NAMES := ["CIRCLE","CROSS","SQUARE","DIAMOND"]
var paths := []
var current := -1
var symbol := -1
var progress := 0.
var tip := Vector2(.5,.5)
var contact := false
var drawing := false
var total := 0

func sample(s) -> void:
	symbol=-1
	contact=false
	paths.clear()
	if s.scene!="reveal" or not s.shift.sequence_visible or s.shift.sequence.is_empty():return
	var sh=s.shift
	drawing=sh.turn%2==0
	var time:float=s.state_age/sh.MARK_SECONDS
	total=sh.sequence.size()
	current=clampi(int(time),0,total-1)
	symbol=sh.sequence[current]
	progress=clampf((time-current-.04)/.82,0.,1.)
	var full := []
	match symbol:
		0:
			for i in 41:full.append(U+Vector2.from_angle(-PI*.5+TAU*i/40.)*R)
		1:full=[U-Vector2.ONE*R,U+Vector2.ONE*R,U+Vector2(1,-1)*R,U+Vector2(-1,1)*R]
		2:
			for n in [Vector2(-1,-1),Vector2(1,-1),Vector2.ONE,Vector2(-1,1),Vector2(-1,-1)]:full.append(U+n*R)
		3:
			for n in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:full.append(U+n*(R+17.))
	var leg := progress*(full.size()-1)
	var end := mini(int(leg),full.size()-2)
	var point:Vector2=full[end].lerp(full[end+1],leg-end)
	var line:=PackedVector2Array([full[0]])
	for i in range(end+1):
		var p:Vector2=point if i==end else full[i+1]
		if symbol==1 and i==1:
			paths.append(line)
			line=PackedVector2Array([p])
		else:line.append(p)
	paths.append(line)
	tip=point/Vector2(1024,576)
	contact=not (symbol==1 and end==1)

func paint(c:Control) -> void:
	var color:Color=TINT[symbol]
	var ink := Color("102536")
	c.draw_rect(Rect2(0,0,1024,576),ink)
	for x in range(24,1024,32):
		for y in range(25,550,32):
			c.draw_circle(Vector2(x,y),1.7,Color("2b4250"))
	var font := ThemeDB.fallback_font
	c.draw_string(font,Vector2(42,70),"FOX   /   "+("STYLUS" if drawing else "GESTURE"),HORIZONTAL_ALIGNMENT_LEFT,-1,28,color)
	c.draw_string(font,Vector2(42,158),"%02d"%[current+1],HORIZONTAL_ALIGNMENT_LEFT,-1,74,Color("eddab5"))
	c.draw_string(font,Vector2(148,152),"/  %02d"%total,HORIZONTAL_ALIGNMENT_LEFT,-1,36,Color("9eb6bc"))
	for i in total:
		c.draw_circle(Vector2(800+i*36,60),9,color if i<=current else Color("355969"))
	for path in paths:
		if path.size()>=2:
			c.draw_polyline(path,Color(color,.16),39.,true)
			c.draw_polyline(path,color,19.,true)
	c.draw_circle(tip*Vector2(1024,576),14.,Color("fbf2d8") if contact else ink)
	c.draw_string(font,Vector2(40,540),NAMES[symbol] if progress>.83 else "FOLLOW",HORIZONTAL_ALIGNMENT_LEFT,-1,43,Color("fff2d1"))
