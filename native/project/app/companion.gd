extends TextureRect
## A dedicated, synchronized host camera beside the game. Screen surfaces are
## excluded at the layer mask, including when the device itself shows camera 2.
var track := SubViewport.new()
var lens := Camera3D.new()
var active := false
var hero := ""
var size_limit := 960.0
var panel := Rect2()
var picture := Rect2()
var game_frame := Rect2()
var gap := 0.0
var dirty := true
var model := preload("res://app/arena.gd").new()
var info_y := 0.0

func setup(shared: World3D, lite: bool) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_limit = 640 if lite else 960
	track.world_3d = shared
	track.gui_disable_input = true
	track.render_target_update_mode = SubViewport.UPDATE_DISABLED
	track.size = Vector2i(4,6)
	add_child(track)
	add_child(model)
	track.add_child(lens)
	lens.cull_mask = 1 | 4
	lens.current = true
	lens.near = .045
	lens.far = 24.0
	hide()

func close() -> void:
	if not active: return
	active = false
	model.clear()
	hide()
	track.render_target_update_mode = SubViewport.UPDATE_DISABLED
	texture = null
	track.size = Vector2i(4,6)
	dirty = true

func compose(artist: String, region: Rect2, scene: Dictionary = {}) -> Rect2:
	active = true
	var w := region.size.x
	var h := region.size.y
	gap = clampf(roundf(minf(w,h)*.027),10.,46.)
	var first := minf(floorf(w*.235),floorf(h*.515))
	panel = Rect2(region.position+Vector2.ONE*gap,Vector2(first,h-gap*2.0))
	picture = Rect2(panel.position,Vector2(first,minf(floorf(panel.size.y*.70),floorf(first*1.32))))
	var tracked: bool = scene.get("point") is Array and scene.get("mode","") in ["camera-tag","windowball"]
	var plane := Vector2(first,roundf(first*208/480))
	if tracked:
		picture.size.y = minf(picture.size.y,floorf(panel.size.y*.685-plane.y))
		picture.size.y = maxf(picture.size.y,floorf(panel.size.y*.374))
	info_y = picture.end.y
	if tracked:
		model.present(scene,Rect2(Vector2(0,picture.size.y),plane))
		if model.visible: info_y+=plane.y
	elif model.visible: model.clear()
	game_frame = Rect2(Vector2(panel.end.x+gap,region.position.y+gap),
		Vector2(w-first-3.0*gap,h-2.0*gap))
	if dirty or hero!=artist or picture.position!=position or picture.size!=size:
		dirty = false
		hero = artist
		track.size = Vector2i((picture.size*minf(1.38,size_limit/picture.size.y)).ceil())
		position = picture.position
		size = picture.size
		var width := 1.48 if artist=="ganesha" else 1.16 if artist in ["bat","lion","owl","eagle","fox"] else 1.075
		var d := maxf(width/picture.size.aspect(),1.38)
		lens.fov = rad_to_deg(2.0*atan(d/(2.0*2.15)))
		lens.position = Vector3(-.31,1.51,2.30)
		lens.look_at(Vector3(-.64,1.31,.17))
		track.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		texture = track.get_texture()
		show()
	return game_frame
