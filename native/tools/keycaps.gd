extends SceneTree
## Draw the original keyboard legends once from the same OFL face as the UI.
## Emit a restart-independent mask, never capture a desktop or keyboard.
const Catalog=preload("res://app/catalog.gd")
class Keys extends Control:
	var type:=Catalog.font_file(true)
	const ROWS:=[
		["Esc","1","2","3","4","5","6","7","8","9","0","−","+","⌫","⌂","End"],
		["Tab","Q","W","E","R","T","Y","U","I","O","P","[","]","/","↑","⇥"],
		["Caps","A","S","D","F","G","H","J","K","L",";",":","'","Enter","←","→"],
		["Shift","Z","X","C","V","B","N","M",",",".","/","?","Shift","Pg","↓","Pg"],
		["Fn","Ctrl","Alt","◆","•","","","","","","","◀","Ⅱ","▶","Alt","Ctrl"]]
	func _draw() -> void:
		for y in 5:
			for x in 16:
				var text: String=ROWS[y][x]
				if text=="": continue
				var w:=18 if text.length()>1 else 30
				draw_string(type,Vector2(64*x,64*y+32+int(w*.34)),text,HORIZONTAL_ALIGNMENT_CENTER,64,w,Color.WHITE)
				if text in ["F","J"]:
					draw_line(Vector2(x*64+22,64*y+51),Vector2(x*64+42,64*y+51),Color.WHITE,3,true)
		draw_line(Vector2(450,295),Vector2(574,295),Color.WHITE,3,true)

func _initialize() -> void:
	build.call_deferred()

func build() -> void:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(1024,320)
	viewport.transparent_bg=true
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(Keys.new())
	for i in 3: await RenderingServer.frame_post_draw
	var mask:=viewport.get_texture().get_image()
	if mask.is_empty() or mask.get_used_rect().size.x<970: quit(2);return
	mask.fix_alpha_edges()
	var error:=mask.save_png("res://assets/keycaps.png")
	print("WC_KEY_LEGENDS ",mask.get_size()," ",error)
	quit(error)
