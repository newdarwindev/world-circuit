extends Control
## Shared drawing for the studio switcher and physical screens.
const Catalog = preload("res://app/catalog.gd")
const INK := Color("0c141e")
const DUSK := Color("182531")
const FOAM := Color("f7f1dc")
const ASH := Color("a0b6c3")
const LIME := Color("a3e7b7")
const BRASS := Color("f8bc58")
const SPARK := Color("fa7e65")
const AZURE := Color("92c8ff")
var regular:Font = Catalog.font_file(false)
var bold:Font = Catalog.font_file(true)
var styles := {}

func box(r:Rect2,c:Color,radius:int=0,border:Color=Color.TRANSPARENT,stroke:int=1) -> void:
	if r.size.x <= 0 or r.size.y <= 0: return
	if radius == 0 and border.a <= 0:
		draw_rect(r,c)
		return
	var key := "%s%d%s%d" % [c.to_html(),radius,border.to_html(),stroke]
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = c
		style.set_corner_radius_all(radius)
		if border.a:
			style.border_color = border
			style.set_border_width_all(stroke)
		style.anti_aliasing = true
		styles[key] = style
	draw_style_box(styles[key],r)

func txt(s:String,x:float,y:float,sz:int,c:Color=FOAM,heavy:bool=false,w:float=-1.0,align:int=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(bold if heavy else regular,Vector2(floor(x),floor(y)),s,align,w,sz,c)

func length_of(s:String,sz:int,heavy:bool=false) -> float:
	return (bold if heavy else regular).get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x

func fit(s:String,sz:int,w:float,heavy:bool=false) -> String:
	if length_of(s,sz,heavy) <= w: return s
	var a := 0
	var b := s.length()
	while b-a > 1:
		var mid := (a+b)>>1
		if length_of(s.left(mid)+"…",sz,heavy) <= w: a=mid
		else: b=mid
	return s.left(a)+"…"

func center(s:String,r:Rect2,sz:int,c:Color=FOAM,heavy:bool=true) -> void:
	txt(fit(s,sz,r.size.x-8,heavy),r.position.x,r.get_center().y+sz*.345,sz,c,heavy,r.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func aspect(r:Rect2,ratio:float=16.0/9.0) -> Rect2:
	var extent := Vector2(minf(r.size.x,r.size.y*ratio),minf(r.size.x/ratio,r.size.y))
	return Rect2(r.get_center()-extent*.5,extent)

func photo(texture:Texture2D,r:Rect2,cover:bool=false) -> void:
	if not texture or texture.get_width()<1: return
	var dims := texture.get_size()
	var a := dims.x/dims.y
	if cover:
		var src := aspect(Rect2(Vector2.ZERO,dims),r.size.x/r.size.y)
		draw_texture_rect_region(texture,r,src)
	else:
		draw_texture_rect(texture,aspect(r,a),false)

func meter(r:Rect2,value:float,c:Color=BRASS) -> void:
	box(r,Color("354751"),int(r.size.y*.5))
	if value>0: box(Rect2(r.position,Vector2(r.size.x*minf(1.,value),r.size.y)),c,int(r.size.y*.5))
