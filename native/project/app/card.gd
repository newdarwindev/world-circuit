extends Control
## One fictional cutaway, with a permission gate independent of opacity.
const Catalog = preload("res://app/catalog.gd")
var regular: Font
var bold: Font
var current := "owl"

func _ready() -> void:
	regular = Catalog.font_file()
	bold = Catalog.font_file(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(400,225)

func configure(artist: String) -> void:
	current = artist
	queue_redraw()

func _draw() -> void:
	var r := StyleBoxFlat.new()
	r.bg_color = Color("121323")
	r.set_corner_radius_all(16)
	r.border_color = Color("827762")
	r.set_border_width_all(1)
	draw_style_box(r,Rect2(0,0,400,225))
	draw_circle(Vector2(27,27),5,Color("94e7c8"),true,-1,true)
	draw_string(bold,Vector2(46,33),"CIRCUIT   /   REVIEW",0,340,15,Color("ffe3a0"))
	draw_line(Vector2(19,54),Vector2(382,54),Color("454257"),1.3,true)
	draw_string(bold,Vector2(24,91),current.capitalize()+"’s project card",0,353,25,Color("fff6e0"))
	draw_string(regular,Vector2(24,121),Catalog.room(current),0,355,19,Color("ded9e9"))
	draw_string(regular,Vector2(24,157),"Select a window to begin a round.",0,349,17,Color("ded9e9"))
	for i in 8:
		draw_rect(Rect2(24+i*44,184,37,9),Color("e4b779") if i<=Catalog.SETS[current][3] else Color("53516a"))
