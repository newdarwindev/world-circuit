extends Node3D
## Information in the unused bands around a landscape picture on a phone.

const SIZE := Vector2i(540, 940)
const DEVICE_SCREEN_LAYER := 2

class FrameCanvas extends Control:
	var artist := ""
	var source := ""
	var title := ""
	var accent := Color("#75d6c0")
	var surface := Color("#101725")
	var soft := Color("#aab4c2")
	var regular: Font
	var bold: Font
	var top_edge := 318.0
	var bottom_edge := 622.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func configure(next_artist: String, next_source: String, next_title: String, fit: Vector2) -> void:
		artist = next_artist
		source = next_source
		title = next_title
		match artist.to_lower():
			"frog":
				accent = Color("#9edb77")
				surface = Color("#101d25")
				soft = Color("#aab9c1")
			"fox":
				accent = Color("#bd8ae8")
				surface = Color("#171328")
				soft = Color("#bdb5ce")
			"otter":
				accent = Color("#d79566")
				surface = Color("#1b1718")
				soft = Color("#c2b4aa")
			"panda":
				accent = Color("#d2b67e")
				surface = Color("#18171a")
				soft = Color("#c4c0b8")
		var content_h := SIZE.y * fit.y
		top_edge = (SIZE.y - content_h) * 0.5
		bottom_edge = top_edge + content_h
		queue_redraw()

	func _draw() -> void:
		if top_edge <= 0.0 or bottom_edge >= SIZE.y:
			return
		var upper := Rect2(0, 0, SIZE.x, top_edge)
		var lower := Rect2(0, bottom_edge, SIZE.x, SIZE.y - bottom_edge)
		draw_rect(upper, surface)
		draw_rect(lower, surface)
		# Quiet editorial rails keep the media boundary clear without covering it.
		draw_rect(Rect2(0, top_edge - 2, SIZE.x, 2), accent)
		draw_rect(Rect2(0, bottom_edge, SIZE.x, 2), accent)
		_draw_top_band(upper)
		_draw_bottom_band(lower)

	func _draw_top_band(rect: Rect2) -> void:
		var x := 34.0
		_draw_orbit_mark(Vector2(x + 13, 42), 11.0)
		_text("FIELDNOTE", Vector2(x + 34, 52), 24, Color("#f4f5f5"), true)
		_text("WORLD CIRCUIT  /  MOBILE STUDIO", Vector2(x, 82), 12, soft, true)
		_draw_line(Vector2(x, 96), Vector2(SIZE.x - x, 96), Color(accent, 0.42), 1.0)
		_text("NOW PROJECTING", Vector2(x, 128), 12, accent, true)
		_text(title if not title.is_empty() else artist.capitalize(), Vector2(x, 169), 29, Color("#f8f6f0"), true, SIZE.x - 154)
		_text(artist.to_upper() + "  /  " + _source_label(), Vector2(x, 200), 14, soft, true, SIZE.x - 68)
		_draw_orbit(Vector2(SIZE.x - 72, 168), 31.0)
		_draw_line(Vector2(x, rect.end.y - 42), Vector2(SIZE.x - x, rect.end.y - 42), Color("#ffffff", 0.14), 1.0)
		_text("PICTURE   /   01", Vector2(x, rect.end.y - 20), 11, Color("#8793a2"), true)

	func _draw_bottom_band(rect: Rect2) -> void:
		var x := 34.0
		var y := rect.position.y + 38.0
		_text("ON THIS SCREEN", Vector2(x, y + 10), 12, accent, true)
		_text(_source_label(), Vector2(x, y + 43), 23, Color("#f4f4ef"), true, 350.0)
		_text("Host  /  " + artist.capitalize(), Vector2(x, y + 72), 14, soft)
		_draw_line(Vector2(x, y + 88), Vector2(SIZE.x - x, y + 88), Color("#ffffff", 0.14), 1.0)
		var hint: String = {"Live camera":"Choose a source to switch cameras.",
			"Preview":"Select the picture to start a round.",
			"Portrait":"Move to catch their eye. Click to wave.",
			"R1 film":"Select the picture to restart after the last frame.",
			"Game":"Press F8 to switch between room and screen."}.get(source,"")
		if hint: _text(hint, Vector2(x, y + 118), 16, soft, false, SIZE.x - 68)
		_draw_orbit(Vector2(SIZE.x - 73, y + 68), 38.0)
		_text("WORLD CIRCUIT   /   FIELDNOTE", Vector2(x, rect.end.y - 20), 11, Color("#778392"), true)

	func _source_label() -> String:
		var lower := source.strip_edges().to_lower()
		if lower.contains("live camera"): return "LIVE CAMERA"
		if lower == "game": return "INTERACTIVE GAME"
		if lower == "r1 film": return "RECORDED FILM"
		if lower == "preview": return "RECORDED PREVIEW"
		if lower == "portrait": return "PORTRAIT FEED"
		return source.strip_edges().to_upper() if not source.strip_edges().is_empty() else "STUDIO SOURCE"

	func _draw_orbit_mark(center: Vector2, radius: float) -> void:
		draw_arc(center, radius, 0.0, TAU, 36, accent, 2.0, true)
		draw_arc(center, radius * 0.52, 0.0, TAU, 28, Color(accent, 0.6), 1.0, true)
		draw_line(center + Vector2(-radius * 0.7, radius * 0.7), center + Vector2(radius * 0.7, -radius * 0.7), accent, 1.0, true)
		draw_circle(center, 2.8, Color("#f3ede0"))

	func _draw_orbit(center: Vector2, radius: float) -> void:
		for i in 3:
			var r := radius * (1.0 - i * 0.22)
			draw_arc(center, r, -PI * 0.84, PI * 0.72, 40, Color(accent, 0.52 - i * 0.11), 1.0, true)
		var p := center + Vector2(cos(0.7) * radius * 0.8, sin(0.7) * radius * 0.8)
		draw_circle(p, 3.2, accent)
		draw_circle(center, 2.0, Color("#ede8db"))

	func _draw_line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
		draw_line(a, b, color, width, true)

	func _text(value: String, position: Vector2, size_px: int, color: Color, heavy := false, max_width := -1.0) -> void:
		var font := bold if heavy and bold else regular if regular else ThemeDB.fallback_font
		var draw_value := value
		if max_width > 0.0:
			while draw_value.length() > 4 and font.get_string_size(draw_value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > max_width:
				draw_value = draw_value.left(-1)
			if draw_value != value: draw_value = draw_value.trim_suffix(" ") + "…"
		draw_string(font, position, draw_value, HORIZONTAL_ALIGNMENT_LEFT, max_width, size_px, color)

var viewport: SubViewport
var canvas: FrameCanvas
var plane: MeshInstance3D
var last_metadata := ""

func _ready() -> void:
	_build()

func _exit_tree() -> void:
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.queue_free()

func _build() -> void:
	if viewport:
		return
	viewport = SubViewport.new()
	viewport.name = "ProgramFrameViewport"
	viewport.size = SIZE
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	canvas = FrameCanvas.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.regular = _dynamic_font("res://fonts/regular.ttf")
	canvas.bold = _dynamic_font("res://fonts/bold.ttf")
	viewport.add_child(canvas)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.478, 0.478 * 940.0 / 540.0)
	plane = MeshInstance3D.new()
	plane.name = "ProgramFramePlane"
	plane.mesh = mesh
	plane.position.z = 0.0006
	plane.layers = DEVICE_SCREEN_LAYER
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.texture_repeat = false
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.albedo_texture = viewport.get_texture()
	plane.material_override = material
	add_child(plane)

func _dynamic_font(path: String) -> Font:
	var font := FontFile.new()
	if font.load_dynamic_font(path) != OK:
		return ThemeDB.fallback_font

	font.generate_mipmaps = true
	return font

func refresh(device, artist: String, source: String, title: String) -> void:
	if not is_instance_valid(device) or device.kind != "phone":
		_hide()
		return
	var fit: Vector2 = device.image_fit
	var landscape_letterbox: bool = device.source_aspect > 1.0 and device.source_aspect > device.extent.aspect() and fit.y < 0.999 and fit.x > 0.995
	if not landscape_letterbox:
		_hide()
		return
	if not plane:
		_build()
	var quad := plane.mesh as QuadMesh
	if quad == null:
		quad = QuadMesh.new()
		plane.mesh = quad
	if quad.size != device.extent:
		quad.size = device.extent
	plane.position = Vector3(0, 0, 0.0006)
	plane.layers = DEVICE_SCREEN_LAYER
	plane.visible = true
	var key := "%s|%s|%s|%.5f|%.5f" % [artist, source, title, fit.x, fit.y]
	if key == last_metadata:
		return
	last_metadata = key
	canvas.configure(artist, source, title, fit)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _hide() -> void:
	last_metadata = ""
	if plane: plane.visible = false
	if viewport: viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
