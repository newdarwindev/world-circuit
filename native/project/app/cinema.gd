extends Control
## Preserve recorded pixels. A separate texture goes only on the filmed monitor.
const SIZE := Vector2(1280,720)
const NONE := Vector2(-1,-1)
const QUAD := "res://app/monitor.gdshader"
var film := VideoStreamPlayer.new()
var decal := ColorRect.new()
var shader := ShaderMaterial.new()
var library: Dictionary = {}
var record: Dictionary = {}
var polygons: Array[PackedVector2Array] = []
var placement := Rect2()
var coords := Basis.IDENTITY
var inverse := Basis.IDENTITY
var projection := false
var feed: Texture2D
var fit := Vector2.ONE
var clip := ""
var frame := -1
var ended := false
var paused := false
var keep_aspect := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var map := "res://takes/lenses.json"
	if FileAccess.file_exists(map):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(map))
		if data is Dictionary and data.get("version",0) == 1: library = data.sources
	film.expand = true
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film.volume = 0
	film.finished.connect(func(): ended = true)
	add_child(film)
	decal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader.shader = Shader.new()
	shader.shader.code = FileAccess.get_file_as_string(QUAD)
	decal.material = shader
	film.add_child(decal)
	decal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	decal.hide()
	hide()

func present(animal: String, region: Rect2, texture: Texture2D, aspect_safe: bool) -> void:
	show()
	if animal != clip: load_reel(animal)
	if placement != region:
		placement = region
		var scale_by := minf(region.size.x/SIZE.x,region.size.y/SIZE.y)
		film.size = SIZE*scale_by
		film.position = region.get_center()-film.size*0.5
		frame = -1
	if feed != texture or keep_aspect != aspect_safe:
		feed = texture
		keep_aspect = aspect_safe
		shader.set_shader_parameter("feed",feed)
		frame = -1
	var elapsed := 191 if ended else clampi(int(film.stream_position*24.0),0,191)
	if elapsed != frame:
		frame = elapsed
		update_registration()
	var hold := paused and film.stream_position>=0.045
	if film.paused != hold: film.paused = hold

func load_reel(animal: String) -> void:
	clear_reel()
	record = library.get(animal,{})
	clip = animal
	var path := "res://reels/%s.ogv" % animal
	if FileAccess.file_exists(path):
		var movie := VideoStreamTheora.new()
		movie.file = path
		film.stream = movie
		film.paused = false
		film.play()

func clear_reel() -> void:
	if film.stream: film.stop()
	film.stream = null
	clip = ""
	ended = false
	frame = -1
	projection = false
	decal.hide()
	polygons.clear()

func close() -> void:
	if clip: clear_reel()
	hide()

func rewind() -> void:
	if clip and film.stream:
		ended = false
		film.play()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("09080e"))

func interpolate_polygon(a: Array, b: Array, weight: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in a.size():
		var p := Vector2(a[i][0],a[i][1])
		if b.size() == a.size(): p = p.lerp(Vector2(b[i][0],b[i][1]),weight)
		out.append(p/SIZE)
	return out

func update_registration() -> void:
	projection = false
	decal.hide()
	polygons.clear()
	if feed == null or not record: return
	var left := record
	var right := record
	var weight := 0.0
	for key in record.get("keyframes",[]):
		if key.frame <= frame:
			left = key
			right = key
		else:
			right = key
			break
	if right != left:
		weight = clampf((frame-float(left.get("frame",0)))/(float(right.frame)-float(left.get("frame",0))),0,1)
	var p := interpolate_polygon(left.get("corners",[]),right.get("corners",[]),weight)
	if p.size()!=4: return
	var x := p[1]-p[2]
	var y := p[3]-p[2]
	var z := p[0]-p[1]+p[2]-p[3]
	var det := x.cross(y)
	if absf(det)<0.00001: return
	var u := z.cross(y)/det
	var v := x.cross(z)/det
	var a := p[1]*(1.0+u)-p[0]
	var b := p[3]*(1.0+v)-p[0]
	coords = Basis(Vector3(a.x,a.y,u),Vector3(b.x,b.y,v),Vector3(p[0].x,p[0].y,1.0))
	if absf(coords.determinant()) < 0.00001: return
	inverse = coords.inverse()
	shader.set_shader_parameter("screen_from_plate",inverse)
	var aspect := ((p[1]-p[0])*SIZE).length()/((p[3]-p[0])*SIZE).length()
	var ratio := feed.get_size().aspect()/aspect
	fit = Vector2(minf(1,ratio),minf(1,1.0/ratio)) if keep_aspect else Vector2.ONE
	shader.set_shader_parameter("fit",fit)
	var low: Array = left.get("occlusions",record.get("occlusions",[]))
	var high: Array = right.get("occlusions",low)
	var pts := PackedVector2Array()
	var box := Rect2()
	var boundary := 0
	for i in mini(2,low.size()):
		var shape := interpolate_polygon(low[i],high[i] if i<high.size() else [],weight)
		if shape.size() < 3 or pts.size()+shape.size()>64: continue
		polygons.append(shape)
		for pos in shape:
			if pts.is_empty(): box = Rect2(pos,Vector2.ZERO)
			else: box = box.expand(pos)
			pts.append(pos)
		if boundary==0: boundary = pts.size()
	shader.set_shader_parameter("count",pts.size())
	shader.set_shader_parameter("boundary",boundary)
	shader.set_shader_parameter("mask_box",Vector4(box.position.x,box.position.y,box.end.x,box.end.y))
	pts.resize(64)
	shader.set_shader_parameter("mask_points",pts)
	shader.set_shader_parameter("shape_aspect",aspect)
	shader.set_shader_parameter("roundness",0.045 if aspect<0.9 else 0.014)
	decal.show()
	projection = true

func hit(point: Vector2, clamp_edge := false) -> Vector2:
	if not projection: return NONE
	var local := (point-film.position)/film.size
	if not clamp_edge:
		for polygon in polygons:
			if Geometry2D.is_point_in_polygon(local,polygon): return NONE
	var p := inverse*Vector3(local.x,local.y,1)
	if p.z<=0: return NONE
	var uv := (Vector2(p.x,p.y)/p.z-Vector2(0.5,0.5))/fit+Vector2(0.5,0.5)
	if clamp_edge: return uv.clamp(Vector2.ZERO,Vector2.ONE)
	return uv if Rect2(Vector2.ZERO,Vector2.ONE).has_point(uv) else NONE

func position_on_screen(uv: Vector2) -> Vector2:
	var p := (uv-Vector2(0.5,0.5))*fit+Vector2(0.5,0.5)
	var mapped := coords*Vector3(p.x,p.y,1)
	return film.position+film.size*Vector2(mapped.x,mapped.y)/mapped.z
