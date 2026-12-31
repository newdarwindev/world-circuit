extends TextureRect
## Named internal feeds only. A hidden or revoked source never retains a bound texture.
const IDS := ["mock-card","studio-browser","game","camera-two","recorded-r1"]
var shader := ShaderMaterial.new()
var state := "off"
var source_id := ""
var alpha := 0.0
var region := Rect2()
var crop := Rect2(Vector2.ZERO,Vector2.ONE)
var scope := ""
var preview := false
var output := false
var stale := false
var disconnected := false
var snapshot := {}

func _ready() -> void:
	shader.shader = Shader.new()
	shader.shader.code = FileAccess.get_file_as_string("res://app/over.gdshader")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	material = shader
	stop("off")

func stop(reason: String) -> void:
	state = reason
	visible = false
	texture = null
	alpha = 0.0
	shader.set_shader_parameter("opacity",0.0)

func set_grants(preview_ok: bool, output_ok: bool) -> void:
	preview = preview_ok
	output = output_ok
	if (scope=="preview" and not preview) or (scope=="output" and not output):
		stop("revoked")

func gate(scope_id: String) -> bool:
	return (scope_id=="preview" and preview) or (scope_id=="output" and output)

func mapped(program: Rect2, normalized: Rect2, dimensions: Vector2, fit: String) -> Dictionary:
	var box := Rect2(program.position+program.size*normalized.position,program.size*normalized.size)
	var extent := box.size/dimensions
	var scale_by := minf(extent.x,extent.y) if fit=="contain" else maxf(extent.x,extent.y)
	var actual := dimensions*scale_by
	var dim := box.size if fit=="cover" else actual
	var portion := dim/actual
	return {"content":Rect2(box.get_center()-dim*0.5,dim),"crop":Rect2((Vector2.ONE-portion)*0.5,portion)}

func show_source(id: String, image: Texture2D, program: Rect2, normalized: Rect2,
		value: float, purpose: String, fit := "contain", frozen := false, age := 0.0,
		connected := true, premul := false) -> void:
	scope = purpose
	source_id = id
	disconnected = not connected
	stale = age > 5.0 and not frozen
	if not id in IDS or not gate(purpose):
		stop("revoked")
		return
	if disconnected:
		stop("disconnected")
		return
	if stale:
		stop("stale")
		return
	if not image or not normalized.has_area() or not program.has_area() or not Rect2(Vector2.ZERO,Vector2.ONE).encloses(normalized) or not fit in ["contain","cover"] or not is_finite(value) or value<=0:
		stop("off")
		return
	var dimensions := image.get_size()
	if minf(dimensions.x,dimensions.y)<=0:
		stop("unavailable")
		return
	var params := mapped(program,normalized,dimensions,fit)
	region = params.content
	crop = params.crop
	position = region.position.round()
	size = (region.end.round()-position).max(Vector2.ONE)
	alpha = clampf(value,0.0,1.0)
	shader.set_shader_parameter("crop",Vector4(crop.position.x,crop.position.y,crop.size.x,crop.size.y))
	shader.set_shader_parameter("opacity",alpha)
	shader.set_shader_parameter("premultiplied",premul)
	texture = image
	state = "recorded" if frozen else "current"
	show()

func sample_uv(p: Vector2) -> Vector2:
	if not visible or not Rect2(position,size).has_point(p): return Vector2(-1,-1)
	return crop.position+((p-position)/size)*crop.size
