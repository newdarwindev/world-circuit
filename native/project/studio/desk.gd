extends Control
## A fictional, fully local desk browser.  The host owns its screen surface and
## feeds normalized pointer input and a deterministic clock through this API.

signal launch_requested(mode: String)
signal cast_requested
var cast_page:Control
func cast_link() -> Rect2:
	return Rect2(view_size.x-186,3,171,30)

func in_call() -> bool: return cast_page!=null and cast_page.opened

const DESIGN_SIZE_LANDSCAPE := Vector2(1024.0, 576.0)
const DESIGN_SIZE_PORTRAIT := Vector2(540.0, 940.0)
const MODES := [
	{"id":"portal-arcade", "name":"Portal Arcade", "verb":"Align a quiet circuit", "color":Color("#68e3c6"), "mark":"◇"},
	{"id":"zoo-shift", "name":"Zoo Shift", "verb":"Plan a careful delivery", "color":Color("#f5bd64"), "mark":"▦"},
	{"id":"game-mutation", "name":"Game Mutation", "verb":"Change one small rule", "color":Color("#bc91ff"), "mark":"↗"},
	{"id":"camera-tag", "name":"Camera Tag", "verb":"Tag across the court", "color":Color("#ff897a"), "mark":"◉"},
	{"id":"world-anarchy", "name":"Floor Is Lava", "verb":"Find a path through the world", "color":Color("#79b7ff"), "mark":"✳"},
	{"id":"windowball", "name":"Windowball", "verb":"Return the bright serve", "color":Color("#f2d567"), "mark":"●"},
	{"id":"perspective-break", "name":"Perspective Break", "verb":"Bring two platforms together", "color":Color("#64d5dc"), "mark":"⌁"},
	{"id":"director-cut", "name":"Director’s Cut", "verb":"Arrange a tiny scene", "color":Color("#f28bb9"), "mark":"▤"},
]

const STAGES := {
	"owl": {"label":"Owl’s Study", "activity":"KEYKEEPER / DESK BRIEF", "headline":"A good key opens the right door.", "sub":"Your local studio is ready for a thoughtful next step.", "device":"Strix / Freepi agent cards", "desk":"Keeper’s review", "accent":Color("#d8a852"), "ink":Color("#25213b"), "wash":Color("#f0e5d1"), "glyph":"✦", "kind":"keys", "cards":["Trace the open question", "Compare two calm routes", "Leave a note for tomorrow"], "stats":["07", "03", "92%"]},
	"cat": {"label":"Cat’s Review Desk", "activity":"STUDIO / DESIGN REVIEW", "headline":"A clear review, one detail at a time.", "sub":"Three notes are ready beside the city window.", "device":"Dell Latitude · review", "desk":"Draft review", "accent":Color("#5ad4bd"), "ink":Color("#1d292b"), "wash":Color("#e8eee7"), "glyph":"◌", "kind":"review", "cards":["Spacing feels balanced", "Check the second note", "Summary is nearly ready"], "stats":["72%", "48%", "90%"]},
	"beetle": {"label":"Beetle’s Pixel Gallery", "activity":"GARDEN ARCADE / GALLERY", "headline":"Tiny worlds, made with care.", "sub":"Original pixel studies from a quiet garden lab.", "device":"Switch · original gallery", "desk":"Pixel gallery", "accent":Color("#68d6af"), "ink":Color("#142b2d"), "wash":Color("#e6f1dc"), "glyph":"▧", "kind":"pixel", "cards":["Mosslight / 08", "Daybreak / 12", "Little orbit / 04"], "stats":["08", "12", "04"]},
	"ganesha": {"label":"Ganesha’s Interview Room", "activity":"INTERVIEW / FIELD NOTES", "headline":"Make room for a good answer.", "sub":"Questions, sketches and a pencil line in progress.", "device":"iPad · interview notes", "desk":"Interview notes", "accent":Color("#ca786b"), "ink":Color("#332426"), "wash":Color("#f0e4db"), "glyph":"✎", "kind":"notes", "cards":["What changed since spring?", "Keep the question open", "Sketch the idea as it forms"], "stats":["03", "11", "2m"]},
	"lion": {"label":"Lion’s Evening Desk", "activity":"STUDIO / TWO CONVERSATIONS", "headline":"Two good threads. One steady pace.", "sub":"A project note and a thoughtful reply, side by side.", "device":"MacBook Pro · dual chat", "desk":"Conversation room", "accent":Color("#e0a45a"), "ink":Color("#302522"), "wash":Color("#f2e7d6"), "glyph":"◍", "kind":"chat", "cards":["Studio: next small step", "Garden: a warm reply", "Save both for later"], "stats":["02", "06", "14"]},
	"bear": {"label":"Bear’s Call Corner", "activity":"CALL / FIXTURE REVIEW", "headline":"A steady hand on the little details.", "sub":"Two local call tiles and a tidy fixture checklist.", "device":"Steam Deck · Langfuse call", "desk":"Fixture call", "accent":Color("#9bb47a"), "ink":Color("#263027"), "wash":Color("#e7eddf"), "glyph":"◒", "kind":"call", "cards":["Bear / listening", "Fox / sharing a note", "Fixture / 4 checks"], "stats":["2", "4", "OK"]},
	"frog": {"label":"Frog’s Draft Pocket", "activity":"MOBILE / DRAFTS", "headline":"A bright little draft is almost done.", "sub":"Keep the greeting warm and the next step simple.", "device":"Galaxy · draft mail", "desk":"Draft folder", "accent":Color("#73c875"), "ink":Color("#1f322d"), "wash":Color("#e8f1db"), "glyph":"✿", "kind":"mail", "cards":["Lion Friend · Draft", "Owl Friend · In draft", "Eagle Friend · Reviewing"], "stats":["03", "01", "✓"]},
	"panda": {"label":"Panda’s Practice Garden", "activity":"LESSON / WORD OF THE DAY", "headline":"Small steps make a lovely sentence.", "sub":"Try one phrase, then say it your way.", "device":"Motorola · English practice", "desk":"Practice card", "accent":Color("#d1ad76"), "ink":Color("#30302c"), "wash":Color("#f1eadb"), "glyph":"❀", "kind":"lesson", "cards":["Question · gentle", "Answer · a calm example", "Practice review · ready"], "stats":["01", "04", "A1"]},
	"otter": {"label":"Otter’s River Studio", "activity":"MOBILE / CREATIVE SPACE", "headline":"A small studio by the water.", "sub":"Choose a color, arrange a thought, save a draft.", "device":"Pixel · mobile studio", "desk":"Studio board", "accent":Color("#d38a61"), "ink":Color("#302721"), "wash":Color("#f0e4d8"), "glyph":"≈", "kind":"studio", "cards":["Palette · reed and rust", "Creative workspace · 72%", "Status · private draft"], "stats":["06", "02", "01"]},
	"eagle": {"label":"Eagle’s Proposal Desk", "activity":"STUDIO / PROPOSAL REVIEW", "headline":"A strong idea deserves a clear outline.", "sub":"Receipts and review notes stay close at hand.", "device":"MacBook Air · proposals", "desk":"Proposal review", "accent":Color("#78a9d8"), "ink":Color("#1e2c3a"), "wash":Color("#e5edf2"), "glyph":"⌁", "kind":"proposal", "cards":["Goal / one clear outcome", "Costs / three receipts", "Review / draft saved"], "stats":["01", "03", "84%"]},
	"tiger": {"label":"Tiger’s Workshop Notes", "activity":"WORKSHOP / MEETING NOTES", "headline":"Keep the useful details in view.", "sub":"A warm lamp, a sketch and three fresh notes.", "device":"Workshop laptop · meeting notes", "desk":"Meeting notebook", "accent":Color("#d68b4e"), "ink":Color("#35261e"), "wash":Color("#f0e2d2"), "glyph":"⌑", "kind":"workshop", "cards":["Prototype / hinge sketch", "Try the wider curve", "Next check / Thursday"], "stats":["03", "08", "1h"]},
	"bat": {"label":"Bat’s Moonlit Observatory", "activity":"OBSERVATORY / PREVIEW WALL", "headline":"Nine quiet windows into the night.", "sub":"A silent, local preview wall. No live feeds.", "device":"Local preview wall · 3 × 3", "desk":"Preview wall", "accent":Color("#a987e5"), "ink":Color("#211e37"), "wash":Color("#e9e3f2"), "glyph":"☾", "kind":"wall", "cards":["North arch / still", "Moon garden / still", "Night sky / still"], "stats":["09", "03", "∞"]},
	"wolf": {"label":"Wolf’s Dusk Workshop", "activity":"FIXTURE / HANDHELD PREVIEW", "headline":"Test the fit before the first call.", "sub":"A local fixture review with a steady checklist.", "device":"Steam Deck · fixture preview", "desk":"Fixture preview", "accent":Color("#dfa96c"), "ink":Color("#2c292b"), "wash":Color("#ebe5da"), "glyph":"◇", "kind":"fixture", "cards":["Grip / centered", "Light / warm", "Checklist / 4 of 4"], "stats":["04", "02", "OK"]},
	"fox": {"label":"Fox’s Flower Gallery", "activity":"MOBILE / AVATAR GALLERY", "headline":"A little color for the next hello.", "sub":"Original avatar studies in a violet garden.", "device":"Redmi Note · avatar gallery", "desk":"Avatar shelf", "accent":Color("#986acb"), "ink":Color("#302340"), "wash":Color("#f0e8f5"), "glyph":"❋", "kind":"gallery", "cards":["Lion · soft gold", "Owl · evening ink", "Bear · warm moss"], "stats":["05", "03", "12"]},
	"leopard": {"label":"Leopard’s Interface Atelier", "activity":"ATELIER / INTERFACE REVIEW", "headline":"Let the important shape breathe.", "sub":"Green accents, thoughtful spacing, quiet contrast.", "device":"RAZER Blade · interface review", "desk":"Design board", "accent":Color("#70d5a2"), "ink":Color("#1d2d29"), "wash":Color("#e5eee6"), "glyph":"◉", "kind":"interface", "cards":["Preview / balanced", "Contrast / strong", "Rosette detail / fixed"], "stats":["03", "05", "AA"]},
}

const BASE_BG := Color("#111522")
const PANEL := Color("#1d2433")
const PANEL_RAISED := Color("#252e40")
const MUTED := Color("#9ca9bb")
const PAPER := Color("#edf1f5")
const PLATE_CACHE_LIMIT := 15
const PLATE_CACHE_SIZE := Vector2i(320, 240)

var animal := "owl"
var room := ""
var view_size := DESIGN_SIZE_LANDSCAPE
var stage: Dictionary = STAGES["owl"]
var elapsed := 0.0
var active_tab := 0
var selected_mode := 0
var focused_item := 0
var local_selection := 0
var compact := false

var _font_regular: Font
var _font_bold: Font
var _plate_cache: Dictionary = {}
var _plate_cache_order: Array[String] = []
var _plate_missing: Dictionary = {}

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = description()
	_load_fonts()

func _exit_tree() -> void:
	_release_plate_cache()

func _release_plate_cache() -> void:
	_plate_cache.clear()
	_plate_cache_order.clear()
	_plate_missing.clear()

func _load_fonts() -> void:
	_font_regular = _dynamic_font("res://fonts/regular.ttf")
	_font_bold = _dynamic_font("res://fonts/bold.ttf")

func _dynamic_font(path: String) -> Font:
	var font_file := FontFile.new()
	if font_file.load_dynamic_font(path) != OK:
		return ThemeDB.fallback_font
	font_file.generate_mipmaps = true
	return font_file

func configure(animal_name: String, room_name: String, size: Vector2) -> void:
	animal = _slug(animal_name)
	room = room_name.strip_edges()
	stage = STAGES.get(animal, STAGES["owl"])
	view_size = size if size.x > 0.0 and size.y > 0.0 else DESIGN_SIZE_LANDSCAPE
	compact = view_size.x / view_size.y < 0.82
	active_tab = 0
	selected_mode = 0
	focused_item = 0
	local_selection = 0
	tooltip_text = description()
	queue_redraw()

func seek(seconds: float) -> void:
	elapsed = maxf(0.0, seconds)
	queue_redraw()

func act(uv: Vector2) -> void:
	var p := Vector2(clampf(uv.x, 0.0, 1.0) * view_size.x, clampf(uv.y, 0.0, 1.0) * view_size.y)
	if cast_page and cast_link().has_point(p):
		cast_requested.emit()
		return
	if in_call():
		if cast_page.act(p): return
		if p.y>(80 if compact else 68) or p.y<34: return
		cast_page.close()
	if compact:
		_act_portrait(p)
	else:
		_act_landscape(p)
	tooltip_text = description()
	queue_redraw()

func key_action(code: int) -> void:
	if in_call():
		cast_page.key_input(code)
		return
	var selection_count := 9 if animal in ["bat", "eagle"] and active_tab != 2 else 4 if animal == "frog" and active_tab != 2 else 3
	match code:
		KEY_LEFT, KEY_A:
			if active_tab == 2:
				selected_mode = posmod(selected_mode - 1, MODES.size())
			else:
				local_selection = posmod(local_selection - 1, selection_count)
			focused_item = posmod(focused_item - 1, 8)
		KEY_RIGHT, KEY_D:
			if active_tab == 2:
				selected_mode = posmod(selected_mode + 1, MODES.size())
			else:
				local_selection = posmod(local_selection + 1, selection_count)
			focused_item = posmod(focused_item + 1, 8)
		KEY_UP, KEY_W:
			focused_item = posmod(focused_item - 1, 8)
		KEY_DOWN, KEY_S:
			focused_item = posmod(focused_item + 1, 8)
		KEY_TAB:
			active_tab = posmod(active_tab + 1, 3)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if active_tab == 2:
				launch_requested.emit(String(MODES[selected_mode].id))
			else:
				local_selection = posmod(local_selection + 1, 3)
		KEY_ESCAPE, KEY_BACKSPACE:
			active_tab = 0
	tooltip_text = description()
	queue_redraw()

func description() -> String:
	if in_call(): return "Cast room with "+str(cast_page.names[0]).capitalize()+" and "+str(cast_page.names[1]).capitalize()+". Both characters run locally."
	var screen_label := "Arcade catalog" if active_tab == 2 else String(stage.activity)
	var details := "Selected: " + String(MODES[selected_mode].name) if active_tab == 2 else String(stage.sub)
	if animal == "bat" and active_tab == 0:
		details = "Preview %02d is simulated and active; the other eight local frames are frozen. No live feed is connected." % (local_selection + 1)
	return "%s · %s. %s. Browser tab %s. %s" % [String(stage.label), screen_label,
		String(stage.headline), ["Studio", "Review", "Arcade"][active_tab],
		details]

func snapshot() -> Dictionary:
	var state := {
		"component":"offline-desk-browser", "version":1, "animal":animal,
		"room":room, "viewport":[view_size.x, view_size.y], "orientation":"portrait" if compact else "landscape",
		"tab":["studio", "review", "arcade"][active_tab], "selected_mode":String(MODES[selected_mode].id),
		"local_selection":local_selection, "focused_item":focused_item, "clock_seconds":elapsed,
		"offline":true, "external_sources":false, "accessibility_text":description(),
		"plate_cache_count":_plate_cache.size(), "plate_cache_actors":_plate_cache_order.duplicate()
	}
	if animal == "bat":
		state["preview_cells"] = _preview_cells()
	return state

func _preview_cells() -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for i in 9:
		cells.append({"index":i, "status":"live-simulated" if i == local_selection else "frozen-local",
			"active":i == local_selection})
	return cells

func _slug(value: String) -> String:
	var out := value.strip_edges().to_lower()
	for token in ["'", "’", " ", "-", "_"]:
		out = out.replace(token, "")
	return out

func _plate_texture(actor: String) -> Texture2D:
	var key := _slug(actor)
	if _plate_cache.has(key):
		_plate_cache_order.erase(key)
		_plate_cache_order.append(key)
		return _plate_cache[key] as Texture2D
	if _plate_missing.has(key):
		return null
	var file := FileAccess.open("res://plates/" + key + ".jpg", FileAccess.READ)
	if file == null:
		_plate_missing[key] = true
		return null
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var image := Image.new()
	if image.load_jpg_from_buffer(bytes) != OK or image.is_empty():
		_plate_missing[key] = true
		return null
	var image_scale := minf(PLATE_CACHE_SIZE.x / float(image.get_width()), PLATE_CACHE_SIZE.y / float(image.get_height()))
	var target := Vector2i(maxi(1, roundi(image.get_width() * image_scale)), maxi(1, roundi(image.get_height() * image_scale)))
	if target.x != image.get_width() or target.y != image.get_height():
		image.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
	var texture := ImageTexture.create_from_image(image)
	_plate_cache[key] = texture
	_plate_cache_order.append(key)
	while _plate_cache_order.size() > PLATE_CACHE_LIMIT:
		var evicted: String = _plate_cache_order.pop_front()
		_plate_cache.erase(evicted)
	return texture

func _draw_plate_photo(actor: String, rect: Rect2, border: Color = Color("#ffffff")) -> bool:
	var texture := _plate_texture(actor)
	if texture == null:
		return false
	var src_size := Vector2(texture.get_width(), texture.get_height())
	var target_aspect := rect.size.x / maxf(1.0, rect.size.y)
	var source_aspect := src_size.x / maxf(1.0, src_size.y)
	var region := Rect2(Vector2.ZERO, src_size)
	if source_aspect > target_aspect:
		region.size.x = src_size.y * target_aspect
		region.position.x = (src_size.x - region.size.x) * 0.5
	else:
		region.size.y = src_size.x / target_aspect
		region.position.y = (src_size.y - region.size.y) * 0.5
	draw_texture_rect_region(texture, rect, region, Color.WHITE, false)
	draw_rect(rect, Color(border, 0.78), false, 1.0, true)
	return true

func _paper_screen() -> bool:
	return animal in ["frog", "panda", "otter", "fox", "ganesha", "tiger", "eagle"]

func _surface_color(raised: bool = false) -> Color:
	if _paper_screen():
		return Color("#fffdf7") if raised else Color("#f4f1e8")
	if animal == "owl":
		return Color("#30234f") if raised else Color("#211735")
	if animal == "cat":
		return Color("#20443e") if raised else Color("#17312f")
	return PANEL_RAISED if raised else PANEL

func _main_ink() -> Color:
	return stage.ink if _paper_screen() else PAPER

func _muted_ink() -> Color:
	return stage.ink.lightened(0.25) if _paper_screen() else MUTED

func _act_landscape(p: Vector2) -> void:
	if p.y < 72.0 and p.x > 232.0 and p.x < 758.0:
		active_tab = clampi(int((p.x - 242.0) / 171.0), 0, 2)
		return
	if animal == "frog" and active_tab == 0:
		if p.y >= 233.0 and p.y < 264.0:
			local_selection = clampi(int((p.x - 90.0) / 225.0), 0, 3)
		elif p.y >= 272.0 and p.y < 501.0:
			local_selection = clampi(int((p.y - 272.0) / 56.0), 0, 3)
		return
	if _is_mobile_stage() and active_tab != 2 and p.y >= 265.0 and p.y < 302.0 and p.x >= 90.0:
		local_selection = clampi(int((p.x - 90.0) / 225.0), 0, 3)
		return
	if _is_mobile_stage() and active_tab != 2 and p.y >= 302.0 and p.x > 74.0:
		local_selection = clampi(int((p.y - 300.0) / 70.0), 0, 2)
		return
	if animal == "bat" and active_tab == 0 and Rect2(90, 318, 900, 204).has_point(p):
		var cell_w := (900.0 - 16.0) / 3.0
		var cell_h := (204.0 - 16.0) / 3.0
		local_selection = clampi(int((p.x - 90.0) / (cell_w + 8.0)), 0, 2) + clampi(int((p.y - 318.0) / (cell_h + 8.0)), 0, 2) * 3
		return
	if active_tab == 1 and Rect2(90, 386, 500, 144).has_point(p):
		local_selection = clampi(int((p.y - 386.0) / 48.0), 0, 2)
		return
	if active_tab == 0 and animal == "lion" and Rect2(90, 312, 900, 214).has_point(p):
		local_selection = clampi(int((p.y - 380.0) / 42.0), 0, 2)
		return
	if active_tab == 0 and animal == "cat" and p.y >= 392.0 and p.y < 501.0 and p.x >= 90.0 and p.x < 990.0:
		local_selection = clampi(int((p.x - 90.0) / 304.0), 0, 2)
		return
	if active_tab == 0 and animal == "wolf" and Rect2(90, 312, 900, 214).has_point(p):
		local_selection = 0 if p.x < 448.0 else clampi(int((p.y - 412.0) / 34.0), 0, 2)
		return
	if active_tab == 0 and animal == "eagle" and Rect2(90, 312, 900, 214).has_point(p):
		var col := clampi(int((p.x - 90.0) / 300.0), 0, 2)
		var row := clampi(int((p.y - 372.0) / 46.0), 0, 2)
		local_selection = row * 3 + col
		return
	if active_tab == 2:
		if p.y >= 204.0 and p.y < 470.0 and p.x >= 93.0 and p.x < 999.0:
			var col := clampi(int((p.x - 93.0) / 226.0), 0, 3)
			var row := clampi(int((p.y - 204.0) / 138.0), 0, 1)
			selected_mode = row * 4 + col
		elif p.y >= 492.0 and p.x >= 760.0:
			launch_requested.emit(String(MODES[selected_mode].id))
		return
	if p.x < 74.0 and p.y > 128.0:
		local_selection = clampi(int((p.y - 136.0) / 60.0), 0, 2)
	elif p.x >= 302.0 and p.x < 646.0 and p.y >= 246.0 and p.y < 430.0:
		local_selection = clampi(int((p.y - 246.0) / 61.0), 0, 2)
	elif p.x >= 738.0 and p.y >= 420.0:
		active_tab = 1

func _act_portrait(p: Vector2) -> void:
	if p.y < 154.0 and p.x > 26.0:
		active_tab = clampi(int((p.x - 26.0) / 166.0), 0, 2)
		return
	if animal == "frog" and active_tab == 0:
		if p.y >= 235.0 and p.y < 264.0:
			local_selection = clampi(int((p.x - 28.0) / 121.0), 0, 3)
		elif p.y >= 277.0 and p.y < 721.0:
			local_selection = clampi(int((p.y - 277.0) / 111.0), 0, 3)
		return
	if _is_mobile_stage() and active_tab != 2 and p.y >= 270.0 and p.y < 310.0:
		local_selection = clampi(int((p.x - 28.0) / 121.0), 0, 3)
		return
	if _is_mobile_stage() and active_tab != 2 and p.y >= 310.0:
		local_selection = clampi(int((p.y - 316.0) / 155.0), 0, 2)
		return
	if animal == "bat" and active_tab == 0 and Rect2(28, 328, 484, 458).has_point(p):
		var cell_w := (484.0 - 16.0) / 3.0
		var cell_h := (458.0 - 16.0) / 3.0
		local_selection = clampi(int((p.x - 28.0) / (cell_w + 8.0)), 0, 2) + clampi(int((p.y - 328.0) / (cell_h + 8.0)), 0, 2) * 3
		return
	if active_tab == 1 and Rect2(80, 594, 260, 171).has_point(p):
		local_selection = clampi(int((p.y - 594.0) / 57.0), 0, 2)
		return
	if active_tab == 0 and animal == "lion" and p.y >= 322.0 and p.y < 812.0:
		local_selection = clampi(int((p.y - 390.0) / 47.0), 0, 2)
		return
	if active_tab == 0 and animal == "cat" and p.y >= 446.0 and p.y < 799.0:
		local_selection = clampi(int((p.y - 446.0) / 118.0), 0, 2)
		return
	if active_tab == 0 and animal == "wolf" and p.y >= 637.0 and p.y < 826.0:
		local_selection = clampi(int((p.y - 637.0) / 63.0), 0, 2)
		return
	if active_tab == 0 and animal == "eagle" and p.y >= 322.0 and p.y < 781.0:
		var col := clampi(int((p.y - 322.0) / 168.0), 0, 2)
		var row := clampi(int((p.y - (322.0 + col * 168.0 + 52.0)) / 31.0), 0, 2)
		local_selection = row * 3 + col
		return
	if active_tab == 2:
		if p.y >= 284.0 and p.y < 770.0:
			var col := clampi(int((p.x - 22.0) / 248.0), 0, 1)
			var row := clampi(int((p.y - 284.0) / 124.0), 0, 3)
			selected_mode = row * 2 + col
		elif p.y >= 824.0:
			launch_requested.emit(String(MODES[selected_mode].id))
		return
	if p.y >= 280.0:
		local_selection = clampi(int((p.y - 280.0) / 150.0), 0, 2)

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var canvas_size := DESIGN_SIZE_PORTRAIT if compact else DESIGN_SIZE_LANDSCAPE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(size.x / canvas_size.x, size.y / canvas_size.y))
	if compact:
		_draw_portrait()
	else:
		_draw_landscape()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_landscape() -> void:
	var accent: Color = stage.accent
	var backdrop: Color = Color("#17112a") if animal == "owl" else Color("#102522") if animal == "cat" else stage.wash if _paper_screen() else BASE_BG
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE_LANDSCAPE), backdrop)
	_draw_browser_chrome(false)
	if in_call(): return
	if active_tab == 2:
		_draw_arcade(false)
		return
	if _is_mobile_stage():
		_draw_mobile_desk(false)
		return
	_draw_side_rail(false)
	_draw_header(false)
	if active_tab == 1:
		_draw_review_page(false)
		return
	if animal == "bat":
		_draw_bat_gallery(false)
		return
	if animal in ["lion", "cat", "wolf", "eagle"]:
		_draw_stage_dashboard(false)
		return
	_draw_stage_art(Rect2(704, 130, 286, 148), false)
	_draw_main_cards(false)
	_draw_stats(false)
	_draw_right_panel(false)
	# A calm animated trace gives the screen life while remaining seekable.
	var wave_y := 536.0 + sin(elapsed * 0.7) * 2.0
	draw_line(Vector2(82, wave_y), Vector2(993, wave_y), Color(accent, 0.16), 1.0, true)
	if has_focus():
		draw_rect(Rect2(3, 3, 1018, 570), Color(accent, 0.65), false, 2.0)

func _draw_portrait() -> void:
	var backdrop: Color = stage.wash if _paper_screen() else Color("#111126") if animal == "owl" else Color("#102522") if animal == "cat" else BASE_BG
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE_PORTRAIT), backdrop)
	_draw_browser_chrome(true)
	if in_call(): return
	if active_tab == 2:
		_draw_arcade(true)
		return
	if _is_mobile_stage():
		_draw_mobile_desk(true)
		return
	_draw_side_rail(true)
	_draw_header(true)
	if active_tab == 1:
		_draw_review_page(true)
		return
	if animal == "bat":
		_draw_bat_gallery(true)
		return
	if animal in ["lion", "cat", "wolf", "eagle"]:
		_draw_stage_dashboard(true)
		return
	_draw_stage_art(Rect2(28, 324, 484, 170), true)
	_draw_main_cards(true)
	_draw_stats(true)
	_draw_right_panel(true)
	if has_focus():
		draw_rect(Rect2(3, 3, 534, 934), Color(stage.accent, 0.65), false, 2.0)

func _is_mobile_stage() -> bool:
	return animal in ["frog", "panda", "otter", "fox"]

func _draw_browser_chrome(portrait: bool) -> void:
	var accent: Color = stage.accent
	var width := 540.0 if portrait else 1024.0
	var scale_text := 16 if portrait else 13
	draw_rect(Rect2(0, 0, width, 37 if portrait else 34), Color("#171b27"))
	for i in 3:
		draw_circle(Vector2(17.0 + i * 14.0, 18.0), 4.2, [Color("#f17f73"), Color("#e6bd69"), Color("#70c995")][i])
	_draw_text("FIELDNOTE", Vector2(72 if portrait else 62, 23), scale_text, Color("#dbe3ef"), true)
	if cast_page:
		var link:=cast_link()
		_draw_round_rect(link,Color("285147") if in_call() else Color("323d51"),10)
		var point:=link.position+Vector2(19,15)
		draw_circle(point,5,Color("84e3c8"))
		_draw_text("Close cast    V" if in_call() else "Visit cast    V",link.position+Vector2(38,20),16 if portrait else 15,Color("f1fffc"),true)
	var tab_y := 38.0 if portrait else 34.0
	var tab_h := 42.0 if portrait else 34.0
	draw_rect(Rect2(0, tab_y, width, tab_h), Color("#202635"))
	var tab_names := ["Studio", "Review", "Arcade"]
	var tab_x := [24.0, 190.0, 356.0] if portrait else [248.0, 421.0, 594.0]
	for i in 3:
		var x: float = tab_x[i]
		var tab_w := 154.0 if portrait else 154.0
		if active_tab == i:
			_draw_round_rect(Rect2(x, tab_y + 4, tab_w, tab_h - 4), Color("#313b4e"), 9)
			draw_rect(Rect2(x + 14, tab_y + tab_h - 3, tab_w - 28, 2), accent)
		_draw_text(tab_names[i], Vector2(x + 22, tab_y + tab_h - 11), 15 if portrait else 13,
			Color("#f2f5f9") if active_tab == i else MUTED, active_tab == i)
	var tool_y := tab_y + tab_h
	draw_rect(Rect2(0, tool_y, width, 43 if portrait else 40), Color("#141923"))
	draw_circle(Vector2(21, tool_y + 20), 10, Color("#283143"))
	_draw_text("‹", Vector2(16, tool_y + 25), 20, Color("#c7d1dd"), true)
	draw_circle(Vector2(48, tool_y + 20), 10, Color("#283143"))
	_draw_text("›", Vector2(44, tool_y + 25), 20, MUTED, true)
	var addr_x := 71.0
	var addr_w := width - 158.0
	_draw_round_rect(Rect2(addr_x, tool_y + 7, addr_w, 27 if portrait else 25), Color("#202838"), 12)
	draw_circle(Vector2(addr_x + 14, tool_y + 20), 4, Color("#65d7ae"))
	_draw_text("offline.studio / " + animal + " / " + ("cast-room" if in_call() else "arcade" if active_tab == 2 else "desk"),
		Vector2(addr_x + 26, tool_y + 24), 11 if portrait else 10, Color("#b7c3d1"))
	draw_circle(Vector2(width - 28, tool_y + 20), 12, accent.darkened(0.52))
	_draw_text(String(stage.glyph), Vector2(width - 34, tool_y + 25), 14, Color("#fff7e9"), true)
	draw_line(Vector2(0, tool_y + 43), Vector2(width, tool_y + 43), Color("#3b4555"), 1.0)

func _draw_side_rail(portrait: bool) -> void:
	var y0 := 165.0 if portrait else 151.0
	var rail_w := 64.0 if portrait else 73.0
	var h := 711.0 if portrait else 405.0
	draw_rect(Rect2(0, y0, rail_w, h), Color("#211735") if animal == "owl" else Color("#171d29"))
	var glyphs := [String(stage.glyph), "▤", "◌", "⌕", "◉"]
	for i in 5:
		var y := y0 + 18 + i * (61 if portrait else 54)
		var active := i == 0 or (i == 2 and local_selection == 1)
		if active:
			_draw_round_rect(Rect2(9, y, rail_w - 18, 42 if portrait else 38), Color(stage.accent, 0.17), 11)
			draw_rect(Rect2(0, y + 8, 3, 24 if portrait else 21), stage.accent)
		_draw_text(glyphs[i], Vector2(rail_w * 0.5 - 7, y + (28 if portrait else 26)), 19 if portrait else 17,
			stage.accent if active else Color("#8f9bae"), true)
	_draw_round_rect(Rect2(rail_w + 15, y0 + 12, 426.0 if portrait else 924.0, 42.0 if portrait else 38.0),
		Color(stage.ink, 0.96), 10)
	_draw_text(String(stage.activity), Vector2(rail_w + 30, y0 + 38), 13 if portrait else 11, stage.accent, true)

func _draw_header(portrait: bool) -> void:
	var x := 90.0 if not portrait else 80.0
	var y := 250.0 if portrait else 244.0
	var text_width := 540.0 if not portrait else 430.0
	if not portrait:
		var room_name := room if not room.is_empty() else String(stage.label)
		_draw_text(room_name.to_upper(), Vector2(x, y - 29), 11, _muted_ink(), true)
	_draw_text(String(stage.headline), Vector2(x, y), 28 if not portrait else 25, _main_ink(), true, text_width)
	_draw_text(String(stage.sub), Vector2(x, y + (28 if portrait else 25)), 14 if portrait else 13, _muted_ink(), false, text_width)
	_draw_round_rect(Rect2(x, y + 38, 86, 24), Color(stage.accent, 0.15), 12)
	_draw_text("LOCAL ONLY", Vector2(x + 12, y + 55), 10, stage.accent, true)
	_draw_text(String(stage.device), Vector2(x + 100, y + 55), 12, _muted_ink())

func _draw_main_cards(portrait: bool) -> void:
	var x := 89.0 if not portrait else 80.0
	var y := 310.0 if not portrait else 520.0
	var w := 330.0 if not portrait else 430.0
	var card_h := 52.0 if not portrait else 56.0
	var gap := 9.0 if not portrait else 9.0
	for i in 3:
		var top: float = y + i * (card_h + gap)
		var focused := local_selection == i
		_draw_round_rect(Rect2(x, top, w, card_h), _surface_color(focused), 12)
		_draw_round_rect(Rect2(x + 13, top + 12, 28, 28), Color(stage.accent, 0.16), 8)
		_draw_text(["01", "02", "03"][i], Vector2(x + 18, top + (31 if not portrait else 34)), 11, stage.accent, true)
		_draw_text(String(stage.cards[i]), Vector2(x + 53, top + (23 if not portrait else 31)), 15 if not portrait else 16, _main_ink(), true, w - 90)
		_draw_text("›", Vector2(x + w - 26, top + (33 if not portrait else 43)), 22, _muted_ink())
		if focused:
			draw_rect(Rect2(x + 3, top + 8, 2, card_h - 16), stage.accent)

func _draw_review_page(portrait: bool) -> void:
	var x := 90.0 if not portrait else 80.0
	var y := 312.0 if not portrait else 520.0
	var w := 900.0 if not portrait else 430.0
	var h := 217.0 if not portrait else 300.0
	_draw_round_rect(Rect2(x, y, w, h), _surface_color(), 15)
	_draw_text("REVIEW / LOCAL SNAPSHOTS", Vector2(x + 20, y + 27), 11, stage.accent, true)
	_draw_text("The details worth keeping", Vector2(x + 20, y + 57), 21 if not portrait else 18, _main_ink(), true)
	var row_h := 48.0 if not portrait else 57.0
	for i in 3:
		var row_y := y + 74.0 + i * row_h
		var chosen := local_selection == i
		if chosen:
			_draw_round_rect(Rect2(x + 12, row_y, w * 0.53, row_h - 4), Color("#e3eee7") if _paper_screen() else Color("#303c4f"), 9)
		draw_circle(Vector2(x + 29, row_y + 18), 5, stage.accent if chosen else Color("#62758a"))
		_draw_text(String(stage.cards[i]), Vector2(x + 44, row_y + 21), 13, _main_ink() if chosen or _paper_screen() else MUTED, chosen, w * 0.46 - 48)
		_draw_text(["READY", "IN REVIEW", "SAVED"][i], Vector2(x + w * 0.43, row_y + 21), 9, stage.accent if i == local_selection else MUTED, true)
	var preview_x := x + w * 0.63
	var preview_w := w * 0.34
	_draw_round_rect(Rect2(preview_x, y + 73, preview_w, h - 87), _surface_color(true), 11)
	_draw_stage_art(Rect2(preview_x + 8, y + 82, preview_w - 16, h - 105), portrait)

func _draw_owl_activity_chart(rect: Rect2) -> void:
	_draw_round_rect(rect, Color("#261b40"), 14)
	_draw_text("ACTIVITY / THIS WEEK", rect.position + Vector2(16, 22), 10, Color("#c4b4e2"), true)
	_draw_text("A steady rhythm", rect.position + Vector2(16, 44), 15, Color("#fbf4ff"), true)
	var plot := Rect2(rect.position + Vector2(15, 58), Vector2(rect.size.x - 30, rect.size.y - 72))
	for i in 3:
		var gy := plot.position.y + i * plot.size.y * 0.5
		draw_line(Vector2(plot.position.x, gy), Vector2(plot.end.x, gy), Color("#bca6de", 0.12), 1.0)
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	var vals_a := [0.72, 0.57, 0.66, 0.38, 0.48, 0.22, 0.31]
	var vals_b := [0.88, 0.77, 0.81, 0.67, 0.72, 0.59, 0.63]
	for i in 7:
		var px := plot.position.x + i * plot.size.x / 6.0
		a.append(Vector2(px, plot.position.y + vals_a[i] * plot.size.y))
		b.append(Vector2(px, plot.position.y + vals_b[i] * plot.size.y))
	draw_polyline(b, Color(0.35, 0.96, 0.78, 0.12), 8.0, true)
	draw_polyline(b, Color("#62efc5"), 2.4, true)
	draw_polyline(a, Color("#eeaf6b"), 2.0, true)
	for p in b:
		draw_circle(p, 2.7, Color("#d5fff2"))

func _draw_owl_roster(rect: Rect2) -> void:
	_draw_round_rect(rect, Color("#211735"), 14)
	_draw_text("LOCAL AGENT ROSTER", rect.position + Vector2(17, 25), 10, Color("#d8a852"), true)
	_draw_text("5 collaborators", rect.position + Vector2(17, 49), 16, Color("#f8f3ff"), true)
	var names := ["Mira / researcher", "Sol / reviewer", "Arlo / designer", "Nia / archivist"]
	var animals := ["fox", "cat", "bear", "eagle"]
	var colors := [Color("#d9887c"), Color("#5ad4bd"), Color("#a7bc78"), Color("#78a9d8")]
	for i in 4:
		var cy := rect.position.y + 76 + i * 37
		if i == local_selection:
			_draw_round_rect(Rect2(rect.position.x + 9, cy - 15, rect.size.x - 18, 32), Color("#382953"), 9)
		var thumb := Rect2(rect.position.x + 15, cy - 12, 28, 24)
		if not _draw_plate_photo(animals[i], thumb, colors[i]):
			_draw_avatar(thumb.get_center(), 10, animals[i], colors[i])
		_draw_text(names[i], Vector2(rect.position.x + 49, cy + 4), 11, Color("#f6efff"), i == local_selection)
		draw_circle(Vector2(rect.end.x - 18, cy), 3.2, Color("#65e0ad") if i != 2 else Color("#e8b568"))
	_draw_text("All sessions remain on this device", rect.position + Vector2(17, rect.size.y - 11), 9, Color("#bdaed0"))

func _draw_bat_gallery(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var y := 328.0 if portrait else 318.0
	var width := 484.0 if portrait else 900.0
	var height := 458.0 if portrait else 204.0
	var gap := 8.0
	var cell_w := (width - gap * 2) / 3.0
	var cell_h := (height - gap * 2) / 3.0
	var actors := ["owl", "cat", "beetle", "ganesha", "lion", "bear", "frog", "panda", "otter"]
	var labels := ["Owl’s observatory", "Cat’s design review", "Beetle’s pixel garden", "Ganesha’s field notes", "Lion’s two threads", "Bear’s fixture call", "Frog’s draft pocket", "Panda’s practice", "Otter’s river studio"]
	for index in 9:
		var col: int = index % 3
		var row: int = index / 3
		var rect := Rect2(x + col * (cell_w + gap), y + row * (cell_h + gap), cell_w, cell_h)
		var selected := index == local_selection
		_draw_round_rect(rect, Color("#4a396d") if selected else Color("#25263b"), 9)
		var photo_rect := Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, cell_h - 25.0)) if portrait else Rect2(rect.position + Vector2(3, 3), Vector2(100.0, cell_h - 6))
		if not _draw_plate_photo(actors[index], photo_rect, stage.accent if selected else Color("#9189ac")):
			_draw_round_rect(photo_rect, Color("#3a3958"), 5)
			draw_circle(photo_rect.get_center(), minf(photo_rect.size.x, photo_rect.size.y) * 0.22, Color(stage.accent, 0.85))
		var status := "SIM · TAKE" if selected else "STILL · LOCAL"
		if portrait:
			var cap_y := rect.end.y - 7.0
			_draw_text(labels[index], Vector2(rect.position.x + 8, cap_y), 11, Color("#f4f0fa"), selected, cell_w - 16)
			_draw_round_rect(Rect2(rect.end.x - 83, rect.position.y + 6, 78, 17), Color("#1a1728", 0.88), 8)
			_draw_text(status, Vector2(rect.end.x - 78, rect.position.y + 18), 8, Color("#e5d8ff") if selected else Color("#d2cddd"), true, 70)
		else:
			_draw_text(labels[index], Vector2(rect.position.x + 111, rect.position.y + 27), 11, Color("#f4f0fa"), selected, cell_w - 118)
			_draw_text(status, Vector2(rect.position.x + 111, rect.position.y + 48), 9, Color("#e5d8ff") if selected else Color("#c3bdd4"), true, cell_w - 118)
	_draw_text("Selected photo is a simulated take; every other frame is a local still.", Vector2(x + 2, y + height + 24), 11 if portrait else 10, _muted_ink())

func _draw_stage_dashboard(portrait: bool) -> void:
	match animal:
		"lion": _draw_lion_research(portrait)
		"cat": _draw_cat_review(portrait)
		"wolf": _draw_wolf_preview(portrait)
		"eagle": _draw_eagle_proposals(portrait)

func _draw_lion_research(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var y := 322.0 if portrait else 312.0
	var width := 484.0 if portrait else 900.0
	var gap := 12.0
	var panel_w := width if portrait else (width - gap) * 0.5
	var panel_h := 238.0 if portrait else 214.0
	var heads := ["CODEX / ML RESEARCH", "HERMES / SECURITY REVIEW"]
	var subheads := ["Evaluation workspace", "Review workspace"]
	var lines := [
		["Evaluate tiny classifier", "Dataset split ready", "Validation accuracy · 0.932"],
		["Review checklist", "Documentation review underway", "Awaiting reviewer"]
	]
	var colors := [Color("#62e6d0"), Color("#efbd63")]
	for pane in 2:
		var px := x if portrait else x + pane * (panel_w + gap)
		var py := y + pane * (panel_h + gap) if portrait else y
		var panel := Rect2(px, py, panel_w, panel_h)
		_draw_round_rect(panel, Color("#211834") if pane == 0 else Color("#251b3a"), 14)
		_draw_round_rect(Rect2(px + 13, py + 13, 33, 33), Color(colors[pane], 0.15), 10)
		_draw_text("◇" if pane == 0 else "⬡", Vector2(px + 21, py + 38), 18, colors[pane], true)
		_draw_text(heads[pane], Vector2(px + 56, py + 29), 12 if portrait else 13, Color("#f7f2ff"), true, panel_w - 70)
		_draw_text(subheads[pane], Vector2(px + 56, py + 49), 10, Color("#b9afcb"), false, panel_w - 70)
		for row in 3:
			var row_step := 47.0 if portrait else 33.0
			var ry := py + 68 + row * row_step
			var chosen := local_selection == row
			if chosen:
				_draw_round_rect(Rect2(px + 12, ry, panel_w - 24, 37), Color("#382d50"), 9)
			draw_circle(Vector2(px + 27, ry + 18), 8, Color(colors[pane], 0.18))
			_draw_text("●" if row != 2 else "✓", Vector2(px + 23, ry + 22), 9, colors[pane], true)
			_draw_text(lines[pane][row], Vector2(px + 43, ry + 22), 11 if portrait else 12, Color("#f3edf9"), chosen, panel_w - 88)
		if pane == 0:
			var chart := Rect2(px + 16, py + panel_h - 51, panel_w - 32, 26)
			_draw_round_rect(chart, Color("#171528"), 7)
			var pts := PackedVector2Array()
			for j in 6:
				pts.append(Vector2(chart.position.x + 8 + j * (chart.size.x - 16) / 5.0, chart.end.y - 5 - [4, 10, 9, 15, 17, 19][j]))
			draw_polyline(pts, colors[pane], 2.0, true)
		else:
			_draw_round_rect(Rect2(px + 16, py + panel_h - 43, panel_w - 32, 7), Color("#393049"), 4)
			_draw_round_rect(Rect2(px + 16, py + panel_h - 43, (panel_w - 32) * 0.74, 7), colors[pane], 4)

func _draw_cat_review(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var width := 484.0 if portrait else 900.0
	var banner_y := 322.0 if portrait else 312.0
	var banner_h := 112.0 if portrait else 68.0
	_draw_round_rect(Rect2(x, banner_y, width, banner_h), Color("#14302d"), 14)
	var img_rect := Rect2(x + 4, banner_y + 4, 150, banner_h - 8)
	_draw_plate_photo("cat", img_rect, stage.accent)
	_draw_text("CAT · REVIEW DESK", Vector2(x + 170, banner_y + (34 if portrait else 28)), 11, stage.accent, true)
	_draw_text("Three details, clear and calm.", Vector2(x + 170, banner_y + (61 if portrait else 51)), 17 if portrait else 18, Color("#f4faf7"), true, width - 188)
	if portrait:
		_draw_text("Draft · Notes · Summary", Vector2(x + 170, banner_y + 84), 11, Color("#c1d3cc"))
	var titles := ["Draft review", "Notes", "Summary"]
	var descriptions := ["Spacing and hierarchy", "Two notes to revisit", "Ready for a final pass"]
	var values := ["72%", "48%", "90%"]
	var bars := [0.72, 0.48, 0.90]
	var colors := [Color("#52d5ba"), Color("#e5b564"), Color("#b48aff")]
	if portrait:
		var cy := banner_y + banner_h + 12
		for i in 3:
			var card := Rect2(x, cy + i * 118, width, 108)
			_draw_round_rect(card, Color("#1a2928"), 12)
			_draw_cat_eye(Vector2(card.position.x + 30, card.position.y + 32), colors[i])
			_draw_text(titles[i], Vector2(card.position.x + 56, card.position.y + 34), 16, Color("#f1f5f2"), true)
			_draw_text(descriptions[i], Vector2(card.position.x + 56, card.position.y + 57), 11, Color("#b3c2bd"), false, width - 145)
			_draw_text(values[i], Vector2(card.end.x - 56, card.position.y + 32), 14, colors[i], true)
			_draw_round_rect(Rect2(card.position.x + 56, card.position.y + 76, width - 126, 8), Color("#384846"), 4)
			_draw_round_rect(Rect2(card.position.x + 56, card.position.y + 76, (width - 126) * bars[i], 8), colors[i], 4)
		_draw_round_rect(Rect2(x, 804, width, 48), Color("#102320"), 12)
		_draw_text("LIVE DEMO", Vector2(x + 16, 833), 11, stage.accent, true)
		_draw_text("Local preview ready", Vector2(x + 126, 833), 12, Color("#e6f1eb"))
	else:
		var gap := 12.0
		var cw := (width - gap * 2) / 3.0
		for i in 3:
			var card := Rect2(x + i * (cw + gap), 392, cw, 108)
			_draw_round_rect(card, Color("#182b29"), 12)
			_draw_cat_eye(Vector2(card.position.x + 28, card.position.y + 30), colors[i])
			_draw_text(titles[i], Vector2(card.position.x + 52, card.position.y + 31), 15, Color("#f1f5f2"), true, cw - 96)
			_draw_text(descriptions[i], Vector2(card.position.x + 16, card.position.y + 57), 11, Color("#b3c2bd"), false, cw - 30)
			_draw_text(values[i], Vector2(card.end.x - 48, card.position.y + 31), 13, colors[i], true)
			_draw_round_rect(Rect2(card.position.x + 16, card.position.y + 80, cw - 32, 8), Color("#384846"), 4)
			_draw_round_rect(Rect2(card.position.x + 16, card.position.y + 80, (cw - 32) * bars[i], 8), colors[i], 4)
		_draw_round_rect(Rect2(x, 511, width, 46), Color("#102320"), 12)
		_draw_text("LIVE DEMO", Vector2(x + 16, 540), 11, stage.accent, true)
		_draw_text("A quiet interactive review preview, saved on this device", Vector2(x + 126, 540), 12, Color("#e6f1eb"), false, width - 150)

func _draw_cat_eye(center: Vector2, accent: Color) -> void:
	_draw_oval(center, Vector2(13, 7), Color(accent, 0.22))
	_draw_oval(center, Vector2(9, 5), accent)
	draw_line(center + Vector2(0, -4), center + Vector2(0, 4), Color("#152522"), 2.0, true)

func _draw_oval(center: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var angle := TAU * float(i) / 24.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(points, color)

func _draw_wolf_preview(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var width := 484.0 if portrait else 900.0
	if portrait:
		_draw_text("FEATURED RESULT", Vector2(x, 322), 11, stage.accent, true)
		_draw_plate_photo("wolf", Rect2(x, 337, width, 224), stage.accent)
		_draw_round_rect(Rect2(x, 578, width, 46), Color("#29213a"), 12)
		_draw_text("Sample result · local still", Vector2(x + 16, 607), 13, Color("#f8f1e5"), true)
		var actions := ["Show the idle portrait", "Media preview", "Expression set"]
		for i in 3:
			var yy := 637 + i * 63
			_draw_round_rect(Rect2(x, yy, width, 53), Color("#2c2540") if local_selection == i else Color("#211c31"), 11)
			_draw_text(["✧", "▧", "◉"][i], Vector2(x + 18, yy + 34), 19, stage.accent, true)
			_draw_text(actions[i], Vector2(x + 52, yy + 33), 13, Color("#f2ecfa"), local_selection == i)
		_draw_text("STILL / FICTIONAL FIXTURE", Vector2(x, 851), 9, Color("#a9a0b7"), true)
	else:
		var y := 312.0
		_draw_round_rect(Rect2(x, y, 344, 214), Color("#211a31"), 14)
		_draw_plate_photo("wolf", Rect2(x + 4, y + 4, 336, 206), stage.accent)
		var panel := Rect2(x + 358, y, width - 358, 214)
		_draw_round_rect(panel, Color("#211a31"), 14)
		_draw_text("FEATURED RESULT", Vector2(panel.position.x + 18, y + 28), 11, stage.accent, true)
		_draw_text("Fixture workshop", Vector2(panel.position.x + 18, y + 56), 21, Color("#f8f1e5"), true)
		_draw_text("A careful media preview before the first call.", Vector2(panel.position.x + 18, y + 80), 12, Color("#c5bdce"), false, panel.size.x - 36)
		var actions := ["Idle portrait", "Media preview", "Expression set"]
		for i in 3:
			var yy := y + 100 + i * 34
			_draw_round_rect(Rect2(panel.position.x + 15, yy, panel.size.x - 30, 27), Color("#302744") if local_selection == i else Color("#282138"), 8)
			_draw_text(actions[i], Vector2(panel.position.x + 28, yy + 18), 11, Color("#f3edf8"), local_selection == i)
		_draw_text("SIMULATED SAMPLE · LOCAL STILL", Vector2(panel.position.x + 18, y + 207), 9, Color("#aaa1bb"), true)

func _draw_eagle_proposals(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var width := 484.0 if portrait else 900.0
	var titles := ["RECEIVED", "REVIEW", "FORWARD DRAFT"]
	var rows := [
		["Proposal A", "Proposal B", "Proposal C"],
		["In review", "Reviewed", "In review"],
		["Drafting", "Ready to forward", "Drafting"]
	]
	var head_colors := [Color("#d7a158"), Color("#79a7e9"), Color("#e1ad63")]
	if portrait:
		for col in 3:
			var y := 322.0 + col * 168.0
			var panel := Rect2(x, y, width, 153)
			_draw_round_rect(panel, Color("#13233b"), 13)
			_draw_round_rect(Rect2(x + 10, y + 10, width - 20, 28), Color(head_colors[col], 0.18), 8)
			_draw_text(titles[col], Vector2(x + 22, y + 30), 11, head_colors[col], true)
			for row in 3:
				var yy := y + 52 + row * 31
				var selected := local_selection == row * 3 + col
				if selected: _draw_round_rect(Rect2(x + 10, yy - 4, width - 20, 27), Color("#253754"), 7)
				_draw_text(["●", "◌", "➤"][col], Vector2(x + 20, yy + 13), 12, head_colors[col], true)
				_draw_text(rows[col][row], Vector2(x + 47, yy + 13), 12, Color("#f1f4fa"), selected, width - 145)
				_draw_text(["LOCAL", "OK", "READY"][row], Vector2(x + width - 85, yy + 13), 9, head_colors[col], true)
	else:
		var y := 312.0
		var gap := 10.0
		var cw := (width - gap * 2) / 3.0
		for col in 3:
			var panel := Rect2(x + col * (cw + gap), y, cw, 214)
			_draw_round_rect(panel, Color("#13233b"), 13)
			_draw_round_rect(Rect2(panel.position.x + 10, y + 10, cw - 20, 31), Color(head_colors[col], 0.18), 8)
			_draw_text(titles[col], Vector2(panel.position.x + 20, y + 31), 11, head_colors[col], true, cw - 40)
			for row in 3:
				var yy := y + 60 + row * 46
				var selected := local_selection == row * 3 + col
				if selected: _draw_round_rect(Rect2(panel.position.x + 9, yy - 8, cw - 18, 39), Color("#243650"), 8)
				_draw_text(["●", "◌", "➤"][col], Vector2(panel.position.x + 18, yy + 13), 13, head_colors[col], true)
				_draw_text(rows[col][row], Vector2(panel.position.x + 43, yy + 13), 12, Color("#f1f4fa"), selected, cw - 60)
				_draw_text(["LOCAL", "OK", "READY"][row], Vector2(panel.position.x + 43, yy + 31), 8, Color("#adb9ca"), true)
			_draw_round_rect(Rect2(panel.position.x + 11, y + 196, cw - 22, 3), head_colors[col], 2)

func _draw_frog_mail(portrait: bool) -> void:
	var x := 28.0 if portrait else 90.0
	var width := 484.0 if portrait else 900.0
	var head_y := 166.0 if portrait else 164.0
	_draw_text("MOBILE / DRAFTS", Vector2(x, head_y), 10, Color("#579a54"), true)
	_draw_text("A bright little mailroom", Vector2(x, head_y + 30), 23 if portrait else 25, stage.ink, true)
	_draw_text("Four notes, each with its own next step.", Vector2(x, head_y + 52), 12, stage.ink.lightened(0.22))
	var nav_y := head_y + 69
	var folders := ["INBOX", "DRAFTS", "SENT", "GALLERY"]
	for i in 4:
		var fw := width / 4.0
		var fx := x + i * fw
		var active := i == local_selection
		if active: _draw_round_rect(Rect2(fx + 2, nav_y, fw - 8, 28), Color("#cfe5c6"), 10)
		_draw_text(folders[i], Vector2(fx + 10, nav_y + 19), 10, stage.ink if active else stage.ink.lightened(0.22), true)
	var names := ["Lion Friend", "Owl Friend", "Eagle Friend", "Bear Friend"]
	var subjects := ["A kind hello", "Thought for later", "Proposal note", "Fixture update"]
	var statuses := ["Drafting", "In draft", "Reviewing", "Polishing"]
	var actors := ["lion", "owl", "eagle", "bear"]
	var colors := [Color("#e5a85d"), Color("#a891df"), Color("#82a9d5"), Color("#94ad7b")]
	if portrait:
		var start := nav_y + 42
		for i in 4:
			var yy := start + i * 111
			var card := Rect2(x, yy, width, 101)
			_draw_round_rect(card, Color("#fffdf7"), 14)
			_draw_avatar(Vector2(x + 37, yy + 45), 23, actors[i], colors[i])
			_draw_text(names[i], Vector2(x + 75, yy + 32), 15, stage.ink, true)
			_draw_text("Draft  ·  " + subjects[i], Vector2(x + 75, yy + 55), 12, stage.ink.lightened(0.22), false, width - 190)
			var chip := Rect2(x + width - 120, yy + 66, 105, 24)
			_draw_round_rect(chip, Color(colors[i], 0.18), 12)
			_draw_text(statuses[i], Vector2(chip.position.x + 10, chip.position.y + 16), 10, stage.ink, true, 89)
			if local_selection == i: draw_rect(Rect2(x + 2, yy + 14, 3, 73), colors[i])
		_draw_round_rect(Rect2(x, 800, width, 48), Color("#183125"), 12)
		_draw_text("LOCAL MAIL", Vector2(x + 16, 829), 11, Color("#9cdc83"), true)
		_draw_text("Drafts stay on this device", Vector2(x + 132, 829), 12, Color("#e4f0df"))
	else:
		var body_y := nav_y + 39
		var side := Rect2(x, body_y, 168, 228)
		_draw_round_rect(side, Color("#fffdf7"), 13)
		_draw_text("FOLDERS", Vector2(x + 16, body_y + 25), 10, Color("#438a48"), true)
		for i in 4:
			var yy := body_y + 48 + i * 42
			if local_selection == i: _draw_round_rect(Rect2(x + 9, yy - 18, 148, 31), Color("#e3f0dc"), 8)
			_draw_text(folders[i], Vector2(x + 20, yy), 11, stage.ink, local_selection == i)
			_draw_text(["04", "03", "01", "06"][i], Vector2(x + 130, yy), 10, Color("#528d50"), true)
		var list_x := x + 182
		for i in 4:
			var yy := body_y + i * 56
			var row := Rect2(list_x, yy, width - 182, 49)
			_draw_round_rect(row, Color("#fffdf7") if local_selection == i else Color("#f5f4e9"), 10)
			_draw_avatar(Vector2(list_x + 27, yy + 24), 16, actors[i], colors[i])
			_draw_text(names[i], Vector2(list_x + 52, yy + 21), 12, stage.ink, true)
			_draw_text(subjects[i], Vector2(list_x + 52, yy + 38), 10, stage.ink.lightened(0.22), false)
			var chip_x := row.end.x - 112
			_draw_round_rect(Rect2(chip_x, yy + 12, 101, 25), Color(colors[i], 0.18), 12)
			_draw_text(statuses[i], Vector2(chip_x + 9, yy + 29), 10, stage.ink, true, 83)

func _draw_mobile_desk(portrait: bool) -> void:
	if animal == "frog":
		_draw_frog_mail(portrait)
		return
	var x := 28.0 if portrait else 90.0
	var y := 229.0 if portrait else 221.0
	var w := 484.0 if portrait else 900.0
	_draw_text(String(stage.activity), Vector2(x, y - 27), 10, stage.accent.darkened(0.2), true)
	_draw_text(String(stage.headline), Vector2(x, y), 25 if portrait else 28, stage.ink, true, w)
	_draw_text(String(stage.sub), Vector2(x, y + 26), 13 if portrait else 14, stage.ink.lightened(0.2), false, w)
	var nav_y := y + 44
	var labels := ["INBOX", "WORK", "SAVED", "PROFILE"]
	for i in 4:
		var nx := x + i * (w / 4.0)
		var chosen := i == local_selection
		if chosen:
			_draw_round_rect(Rect2(nx + 2, nav_y, w / 4.0 - 8, 31), Color(stage.accent, 0.22), 10)
		_draw_text(labels[i], Vector2(nx + 10, nav_y + 20), 10, stage.ink if chosen else stage.ink.lightened(0.27), true)
	var top := nav_y + 43
	if portrait:
		var card := Rect2(x, top, w, 310)
		_draw_round_rect(card, Color("#fffdf7"), 18)
		_draw_mobile_feature(card, true)
		var row_y := card.end.y + 14
		for i in 2:
			var yy := row_y + i * 76
			var selected := i + 1 == local_selection
			_draw_round_rect(Rect2(x, yy, w, 64), Color("#fffdf7") if not selected else Color("#f5f0df"), 14)
			_draw_avatar(Vector2(x + 32, yy + 32), 17, ["lion", "owl"][i], [Color("#d89b55"), Color("#6262a0")][i])
			_draw_text(String(stage.cards[i + 1]), Vector2(x + 63, yy + 29), 15, stage.ink, true, w - 85)
			_draw_text("OPEN  ›", Vector2(x + 63, yy + 49), 9, stage.accent.darkened(0.2), true)
	else:
		var left := Rect2(x, top, 530, 274)
		var right := Rect2(x + 550, top, 350, 274)
		_draw_round_rect(left, Color("#fffdf7"), 17)
		_draw_mobile_feature(left, false)
		_draw_round_rect(right, Color("#fffdf7"), 17)
		_draw_text("YOUR SHORTLIST", right.position + Vector2(19, 28), 10, stage.accent.darkened(0.25), true)
		for i in 3:
			var yy := right.position.y + 67 + i * 59
			_draw_avatar(Vector2(right.position.x + 30, yy), 15, ["lion", "owl", "eagle"][i], [Color("#d89b55"), Color("#6262a0"), Color("#7298c2")][i])
			_draw_text(String(stage.cards[i]), Vector2(right.position.x + 57, yy + 4), 11, stage.ink, i == local_selection, 250)
			if i < 2: draw_line(Vector2(right.position.x + 19, yy + 29), Vector2(right.end.x - 18, yy + 29), Color(stage.ink, 0.10), 1)

func _draw_mobile_feature(r: Rect2, portrait: bool) -> void:
	var accent: Color = stage.accent
	var x := r.position.x + 21
	_draw_text(["MAIL / DRAFTS", "PRACTICE / TODAY", "STUDIO / CANVAS", "GALLERY / FRIENDS"][ ["frog", "panda", "otter", "fox"].find(animal) ], Vector2(x, r.position.y + 28), 10, accent.darkened(0.25), true)
	match animal:
		"frog":
			_draw_avatar(Vector2(x + 28, r.position.y + 83), 23, "lion", Color("#d89b55"))
			_draw_text("A note to a friend", Vector2(x + 67, r.position.y + 78), 17, stage.ink, true, r.size.x - 100)
			_draw_text("Hello! I saved a bright thought for later.", Vector2(x + 67, r.position.y + 101), 11, stage.ink.lightened(0.25), false, r.size.x - 100)
			for i in 3:
				var yy := r.position.y + 142 + i * 37
				_draw_round_rect(Rect2(x, yy, r.size.x - 42, 27), Color("#f3f5ee"), 8)
				_draw_text(["To  Lion Friend", "Subject  A kind hello", "Status  Saved locally"][i], Vector2(x + 12, yy + 18), 10, stage.ink, i == local_selection)
		"panda":
			_draw_text("Today’s gentle phrase", Vector2(x, r.position.y + 73), 17, stage.ink, true)
			_draw_round_rect(Rect2(x, r.position.y + 91, r.size.x - 42, 75), Color("#f6f1e6"), 12)
			_draw_text("“Little by little”", Vector2(x + 16, r.position.y + 128), 19, stage.ink, true)
			_draw_text("Small steps make a lovely sentence.", Vector2(x, r.position.y + 193), 11, stage.ink.lightened(0.22))
			_draw_round_rect(Rect2(x, r.position.y + 216, 168, 36), Color("#705bb5"), 18)
			_draw_text("PRACTICE  →", Vector2(x + 20, r.position.y + 239), 11, Color.WHITE, true)
		"otter":
			_draw_text("A small studio by the water", Vector2(x, r.position.y + 72), 16, stage.ink, true)
			var swatches := [Color("#347d79"), Color("#d38a61"), Color("#d4b06c"), Color("#81a995"), Color("#7687b1")]
			for i in 5:
				draw_circle(Vector2(x + 22 + i * 41, r.position.y + 112), 15, swatches[i])
			_draw_round_rect(Rect2(x, r.position.y + 147, r.size.x - 42, 86), Color("#e1eee9"), 10)
			for i in 4:
				draw_line(Vector2(x + 13, r.position.y + 165 + i * 16), Vector2(r.end.x - 26 - i * 18, r.position.y + 165 + i * 16), Color("#83a8a0"), 1.0)
		"fox":
			_draw_text("Original avatar studies", Vector2(x, r.position.y + 72), 16, stage.ink, true)
			for i in 6:
				var col := i % 3
				var row := i / 3
				var cx := x + 36 + col * (r.size.x - 95) / 3.0
				var cy := r.position.y + 137 + row * 74
				var actor: String = ["lion", "owl", "bear", "fox", "cat", "eagle"][i]
				var photo_rect := Rect2(cx - 27, cy - 23, 54, 46)
				if not _draw_plate_photo(actor, photo_rect, stage.accent):
					_draw_avatar(Vector2(cx, cy), 23, actor, [Color("#d89b55"), Color("#6763aa"), Color("#8ba66a"), Color("#d17e66"), Color("#62bda8"), Color("#7396c3")][i])
				_draw_text(["Leo", "Ollie", "Bo", "Fenn", "Mimi", "Eli"][i], Vector2(cx - 20, cy + 37), 9, stage.ink, true)

func _draw_avatar(center: Vector2, radius: float, kind: String, base: Color) -> void:
	draw_circle(center + Vector2(0, 1), radius + 1, Color(base.darkened(0.22)))
	draw_circle(center, radius, base)
	var ears := PackedVector2Array([center + Vector2(-radius * 0.72, -radius * 0.30), center + Vector2(-radius * 0.54, -radius * 1.12), center + Vector2(-radius * 0.05, -radius * 0.76), center + Vector2(radius * 0.48, -radius * 1.12), center + Vector2(radius * 0.72, -radius * 0.25)])
	if kind in ["fox", "cat", "owl"]: draw_colored_polygon(ears, base.lightened(0.13))
	if kind == "owl":
		draw_circle(center + Vector2(-radius * 0.35, 0), radius * 0.27, Color("#f4dfad"))
		draw_circle(center + Vector2(radius * 0.35, 0), radius * 0.27, Color("#f4dfad"))
		draw_circle(center + Vector2(-radius * 0.35, 0), radius * 0.11, Color("#22203c"))
		draw_circle(center + Vector2(radius * 0.35, 0), radius * 0.11, Color("#22203c"))
	else:
		draw_circle(center + Vector2(-radius * 0.30, -radius * 0.08), maxf(1.5, radius * 0.09), Color("#292532"))
		draw_circle(center + Vector2(radius * 0.30, -radius * 0.08), maxf(1.5, radius * 0.09), Color("#292532"))
		draw_arc(center + Vector2(0, radius * 0.10), radius * 0.25, 0.25, PI - 0.25, 14, Color("#442e2d"), 1.5, true)

func _draw_stats(portrait: bool) -> void:
	var x := 438.0 if not portrait else 80.0
	var y := 310.0 if not portrait else 722.0
	var w := 248.0 if not portrait else 430.0
	var h := 148.0 if not portrait else 78.0
	_draw_round_rect(Rect2(x, y, w, h), _surface_color(), 14)
	_draw_text("TODAY, AT A GLANCE", Vector2(x + 16, y + 23), 10, _muted_ink(), true)
	if animal == "owl" and not portrait:
		_draw_owl_activity_chart(Rect2(x, y, w, h))
		return
	if portrait:
		for i in 3:
			var xx := x + 16 + i * 137
			_draw_text(String(stage.stats[i]), Vector2(xx, y + 51), 18, stage.accent, true)
			_draw_text(["NOTES", "SAVED", "READY"][i], Vector2(xx, y + 68), 9, MUTED, true)
	else:
		for i in 3:
			var xx := x + 16 + i * 76
			_draw_text(String(stage.stats[i]), Vector2(xx, y + 60), 20, stage.accent, true)
			_draw_text(["NOTES", "SAVED", "READY"][i], Vector2(xx, y + 80), 9, MUTED, true)
		_draw_round_rect(Rect2(x + 15, y + 104, w - 30, 7), Color("#394456"), 4)
		_draw_round_rect(Rect2(x + 15, y + 104, (w - 30) * (0.63 + 0.06 * sin(elapsed * 0.4)), 7), stage.accent, 4)
		_draw_text("A steady pace", Vector2(x + 15, y + 132), 10, Color("#b5c1cd"))

func _draw_right_panel(portrait: bool) -> void:
	var x := 704.0 if not portrait else 80.0
	var y := 294.0 if not portrait else 814.0
	var w := 286.0 if not portrait else 430.0
	var h := 237.0 if not portrait else 96.0
	_draw_round_rect(Rect2(x, y, w, h), _surface_color(), 14)
	if animal == "owl" and not portrait:
		_draw_owl_roster(Rect2(x, y, w, h))
		return
	_draw_text(String(stage.desk).to_upper(), Vector2(x + 18, y + 26), 10, stage.accent, true)
	if portrait:
		_draw_text("A small local queue", Vector2(x + 18, y + 45), 11, Color("#b8c3d0"), true)
	else:
		_draw_text("A small queue", Vector2(x + 18, y + 55), 17, _main_ink(), true)
	for i in 3:
		var row_y: float = y + (54 + i * 14 if portrait else 73 + i * 47)
		var chosen := local_selection == i
		if not portrait and chosen:
			_draw_round_rect(Rect2(x + 12, row_y, w - 24, 42), Color("#273344"), 9)
		draw_circle(Vector2(x + 27, row_y + (4 if portrait else 20)), 3.5 if portrait else 5, stage.accent if chosen else Color("#75869b"))
		_draw_text(String(stage.cards[i]), Vector2(x + 40, row_y + (8 if portrait else 24)), 8 if portrait else 11, _main_ink() if chosen else _muted_ink(), chosen, w - 63)
	if portrait:
		return
	else:
		_draw_text("Nothing leaves this device", Vector2(x + 18, y + h - 18), 10, _muted_ink())

func _draw_stage_art(rect: Rect2, portrait: bool) -> void:
	var accent: Color = stage.accent
	var ink: Color = stage.ink
	_draw_round_rect(rect, ink, 14)
	# Subtle tonal grain is replaced by composed shapes so the surface stays crisp
	# and deterministic on laptop as well as portrait screens.
	for i in 7:
		var yy := rect.position.y + 15 + i * (rect.size.y - 25) / 7.0
		draw_line(Vector2(rect.position.x + 1, yy), Vector2(rect.end.x - 1, yy), Color(accent, 0.055), 1.0)
	match String(stage.kind):
		"keys": _art_keys(rect, accent)
		"review", "interface": _art_review(rect, accent)
		"pixel", "gallery": _art_gallery(rect, accent)
		"chat", "call": _art_chat(rect, accent)
		"wall": _art_wall(rect, accent)
		"mail", "lesson": _art_mobile(rect, accent)
		"proposal", "notes", "workshop": _art_notes(rect, accent)
		"studio", "fixture": _art_studio(rect, accent)
		_:
			_art_review(rect, accent)

func _art_keys(r: Rect2, accent: Color) -> void:
	var panel := Rect2(r.position + Vector2(13, 19), r.size - Vector2(26, 38))
	_draw_round_rect(panel, Color("#17172a"), 10)
	_draw_text("LOCAL AGENT DESK", panel.position + Vector2(12, 23), 10, Color("#d4b773"), true)
	var labels := ["Map the brief", "Check the draft", "Review the result"]
	for i in 3:
		var yy := panel.position.y + 43 + i * (26 if r.size.x > 350 else 20)
		draw_circle(Vector2(panel.position.x + 16, yy), 5, accent if i == local_selection else Color("#668477"))
		_draw_text(labels[i], Vector2(panel.position.x + 28, yy + 4), 10, Color("#e4e3ee"), i == local_selection)
	_draw_key(Vector2(panel.end.x - 50, panel.position.y + 82), 0.82, accent)

func _art_review(r: Rect2, accent: Color) -> void:
	_draw_round_rect(Rect2(r.position + Vector2(12, 14), r.size - Vector2(24, 28)), Color("#121d20"), 10)
	for i in 3:
		var yy := r.position.y + 31 + i * (36 if r.size.x < 350 else 39)
		var bar_w: float = r.size.x * [0.54, 0.40, 0.68][i]
		_draw_round_rect(Rect2(r.position.x + 22, yy, bar_w, 7), Color("#39454b"), 4)
		_draw_round_rect(Rect2(r.position.x + 22, yy, bar_w * [0.72, 0.48, 0.90][i], 7), [accent, Color("#d8ae5d"), Color("#ae91e7")][i], 4)
		_draw_text(["Draft review", "Margin note", "Summary"][i], Vector2(r.position.x + 22, yy + 22), 10, Color("#d7e3df"))
	var cx := r.end.x - 48
	_draw_round_rect(Rect2(cx - 21, r.position.y + 33, 41, 41), Color(accent, 0.17), 12)
	_draw_text(String(stage.glyph), Vector2(cx - 12, r.position.y + 61), 22, accent, true)

func _art_gallery(r: Rect2, accent: Color) -> void:
	var w := (r.size.x - 60) / 3.0
	var colors := [Color("#5f66a8"), Color("#d17a88"), Color("#397e72")]
	for i in 3:
		var card := Rect2(r.position + Vector2(12 + i * (w + 12), 20), Vector2(w, r.size.y - 40))
		_draw_round_rect(card, Color("#26313c"), 8)
		var art := Rect2(card.position + Vector2(5, 5), Vector2(card.size.x - 10, card.size.y * 0.64))
		_draw_round_rect(art, colors[i], 5)
		if String(stage.kind) == "pixel" or animal == "beetle":
			for yy in 5:
				for xx in 8:
					if (xx * 3 + yy * 5 + i) % 4 != 0:
						draw_rect(Rect2(art.position + Vector2(4 + xx * (art.size.x - 8) / 8, 5 + yy * (art.size.y - 10) / 5), Vector2(4, 4)), [accent, Color("#efc368"), Color("#dc8bbb")][(xx + yy + i) % 3])
		else:
			draw_circle(art.get_center() + Vector2(0, -2), minf(art.size.x, art.size.y) * 0.22, Color(accent, 0.76))
		_draw_text(String(stage.cards[i]).split("/")[0].strip_edges(), Vector2(card.position.x + 8, card.end.y - 8), 9, PAPER, true, card.size.x - 15)

func _art_chat(r: Rect2, accent: Color) -> void:
	if animal == "bear":
		_draw_round_rect(Rect2(r.position + Vector2(10, 12), r.size - Vector2(20, 24)), Color("#1b2725"), 10)
		_draw_text("PRIVATE FIXTURE CALL", r.position + Vector2(18, 30), 8, Color("#aebfa8"), true)
		for i in 2:
			var cx := r.position.x + r.size.x * (0.34 if i == 0 else 0.72)
			var cy := r.position.y + r.size.y * 0.54
			_draw_round_rect(Rect2(cx - 42, cy - 33, 84, 69), Color("#293c36") if i == 0 else Color("#392b35"), 10)
			var actor := "bear" if i == 0 else "fox"
			var photo_rect := Rect2(cx - 31, cy - 26, 62, 46)
			if not _draw_plate_photo(actor, photo_rect, Color("#9bb47a") if i == 0 else Color("#cb826e")):
				_draw_avatar(Vector2(cx, cy - 4), 22, actor, Color("#9bb47a") if i == 0 else Color("#cb826e"))
			_draw_text("Bear · here" if i == 0 else "Fox · here", Vector2(cx - 29, cy + 30), 8, Color("#eff3e9"), true)
		for i in 5:
			var xx := r.position.x + 22 + i * 13
			var height := 5.0 + float((i * 7 + int(elapsed * 2.0)) % 11)
			draw_line(Vector2(xx, r.end.y - 13 - height * 0.5), Vector2(xx, r.end.y - 13 + height * 0.5), Color(accent, 0.8), 2.0, true)
		return
	var gap := 10.0
	var pane_w := (r.size.x - 37) / 2.0
	for i in 2:
		var pane := Rect2(r.position + Vector2(9 + i * (pane_w + gap), 14), Vector2(pane_w, r.size.y - 28))
		_draw_round_rect(pane, Color("#24303b"), 9)
		draw_circle(Vector2(pane.position.x + 18, pane.position.y + 18), 7, accent if i == 0 else Color("#ce9d75"))
		_draw_text(["Studio", "Garden"][i], pane.position + Vector2(32, 22), 10, PAPER, true)
		for row in 3:
			var left := pane.position.x + 8 + (row % 2) * 9
			var width := pane.size.x - 22 - (row % 2) * 8
			_draw_round_rect(Rect2(left, pane.position.y + 39 + row * 24, width, 16), Color("#344453"), 7)
		_draw_text("Draft / saved" if i == 0 else "Reply / ready", pane.position + Vector2(9, pane.size.y - 8), 8, accent)

func _art_wall(r: Rect2, accent: Color) -> void:
	var cell_w := (r.size.x - 34) / 3.0
	var cell_h := (r.size.y - 37) / 3.0
	var actors := ["owl", "cat", "beetle", "ganesha", "lion", "bear", "frog", "panda", "otter"]
	for yy in 3:
		for xx in 3:
			var i := yy * 3 + xx
			var tile := Rect2(r.position + Vector2(9 + xx * (cell_w + 4), 12 + yy * (cell_h + 4)), Vector2(cell_w, cell_h))
			var live := i == local_selection
			_draw_round_rect(tile, Color("#51427a") if live else [Color("#34315e"), Color("#3c4166"), Color("#272d48")][i % 3], 5)
			var image_rect := Rect2(tile.position + Vector2(2, 2), Vector2(tile.size.x - 4, tile.size.y - 13))
			var has_photo := _draw_plate_photo(actors[i], image_rect, accent if live else Color("#a9a3c8"))
			if not has_photo:
				var moon := image_rect.get_center() + Vector2(sin(elapsed * 0.25 + i) * 4, cos(i * 1.4) * 3)
				draw_circle(moon, 5 + (i % 2) * 2 + (1.5 if live else 0.0), Color(accent, 0.95 if live else 0.72))
				draw_circle(moon + Vector2(3, -2), 4, Color("#333255"))
			_draw_round_rect(Rect2(tile.position.x + 3, tile.end.y - 9, tile.size.x - 6, 7), Color("#221a38", 0.92), 3)
			_draw_text("SIM · TAKE" if live else "STILL · LOCAL", Vector2(tile.position.x + 5, tile.end.y - 3), 6 if r.size.x < 300 else 7, Color("#f4eaff") if live else Color("#c3bdd4"), true)

func _art_mobile(r: Rect2, accent: Color) -> void:
	var phone := Rect2(r.get_center() - Vector2(44, r.size.y * 0.43), Vector2(88, r.size.y * 0.86))
	_draw_round_rect(phone, Color("#090d12"), 15)
	_draw_round_rect(Rect2(phone.position + Vector2(4, 6), phone.size - Vector2(8, 12)), Color("#283446"), 11)
	draw_circle(Vector2(phone.get_center().x, phone.position.y + 9), 2.3, Color("#0a111b"))
	_draw_text("TODAY", phone.position + Vector2(12, 30), 7, accent, true)
	_draw_round_rect(Rect2(phone.position + Vector2(10, 40), Vector2(phone.size.x - 20, 30)), Color("#3c5060"), 6)
	_draw_text("A kind thought", phone.position + Vector2(13, 58), 7, PAPER, true)
	for i in 3:
		draw_circle(Vector2(phone.position.x + 20 + i * 24, phone.position.y + 90), 7, [accent, Color("#e4bb72"), Color("#b58be0")][i])
	_draw_text(String(stage.cards[local_selection]), Vector2(r.position.x + 13, r.get_center().y + 4), 10, PAPER, true, 95)

func _art_notes(r: Rect2, accent: Color) -> void:
	var paper := Rect2(r.position + Vector2(15, 16), r.size - Vector2(30, 32))
	_draw_round_rect(paper, Color("#f0e5d0"), 8)
	_draw_text("FIELD NOTES", paper.position + Vector2(13, 22), 9, Color("#403a37"), true)
	for i in 4:
		var yy := paper.position.y + 37 + i * 19
		_draw_text("%02d" % (i + 1), paper.position + Vector2(14, yy + 3), 7, accent.darkened(0.25), true)
		draw_line(Vector2(paper.position.x + 37, yy), Vector2(paper.end.x - 15 - i * 9, yy), Color("#a29a89"), 1.2)
	var cx := paper.end.x - 45
	draw_arc(Vector2(cx, paper.end.y - 24), 22, -2.8, 0.2 + 0.3 * sin(elapsed), 22, accent, 3, true)

func _art_studio(r: Rect2, accent: Color) -> void:
	var left := Rect2(r.position + Vector2(13, 17), Vector2(r.size.x * 0.58, r.size.y - 34))
	_draw_round_rect(left, Color("#334451"), 8)
	for i in 5:
		var v := Vector2(left.position.x + 22 + i * (left.size.x - 45) / 4, left.position.y + 20 + (i % 2) * 9)
		draw_circle(v, 8, [accent, Color("#f0c272"), Color("#9d98dc"), Color("#df9775"), Color("#75c8a5")][i])
	_draw_round_rect(Rect2(left.position.x + 14, left.end.y - 31, left.size.x - 28, 14), Color("#222d36"), 6)
	_draw_round_rect(Rect2(left.position.x + 14, left.end.y - 31, (left.size.x - 28) * 0.62, 14), accent, 6)
	var pane := Rect2(left.end.x + 13, r.position.y + 17, r.end.x - left.end.x - 26, r.size.y - 34)
	_draw_round_rect(pane, Color("#252f3b"), 8)
	_draw_text("LOCAL", pane.position + Vector2(9, 19), 8, accent, true)
	_draw_text("Saved", pane.position + Vector2(9, 43), 10, PAPER)
	_draw_text("No upload", pane.position + Vector2(9, 59), 8, MUTED)

func _draw_arcade(portrait: bool) -> void:
	var accent: Color = stage.accent
	var x := 24.0 if portrait else 93.0
	var y := 226.0 if portrait else 160.0
	var w := 492.0 if portrait else 906.0
	_draw_text("A small world of playable ideas.", Vector2(x, y), 25 if portrait else 28, PAPER, true)
	_draw_text("Eight local games · choose a card, then launch it into the studio.",
		Vector2(x, y + 24), 12 if portrait else 13, MUTED)
	var cols := 2 if portrait else 4
	var card_w := 235.0 if portrait else 214.0
	var card_h := 112.0 if portrait else 126.0
	var gap_x := 10.0 if portrait else 12.0
	var gap_y := 12.0 if portrait else 12.0
	var cards_y := 284.0 if portrait else 204.0
	for i in MODES.size():
		var row: int = i / cols
		var col := i % cols
		var xx := x + col * (card_w + gap_x)
		var yy := cards_y + row * (card_h + gap_y)
		var item: Dictionary = MODES[i]
		var chosen := i == selected_mode
		_draw_round_rect(Rect2(xx, yy, card_w, card_h), Color("#2a3445") if chosen else PANEL, 13)
		_draw_round_rect(Rect2(xx + 11, yy + 12, 36, 36), Color(item.color, 0.17), 11)
		_draw_text(String(item.mark), Vector2(xx + 20, yy + 38), 20, item.color, true)
		_draw_text(String(item.name), Vector2(xx + 58, yy + 28), 12 if portrait else 14, PAPER, true, card_w - 69)
		_draw_text(String(item.verb), Vector2(xx + 14, yy + 67), 10 if portrait else 11, Color("#b7c3d0"), false, card_w - 24)
		_draw_text("LOCAL · READY", Vector2(xx + 14, yy + card_h - 13), 8, item.color, true)
		if chosen:
			draw_rect(Rect2(xx + 8, yy + card_h - 4, card_w - 16, 2), item.color)
	var button_y := 824.0 if portrait else 492.0
	var button_w := 210.0 if portrait else 224.0
	var button_x := w - button_w - 12.0 + x if portrait else x + w - button_w
	_draw_round_rect(Rect2(button_x, button_y, button_w, 44 if portrait else 42), accent, 14)
	_draw_text("Launch " + String(MODES[selected_mode].name) + "  →",
		Vector2(button_x + 17, button_y + (28 if portrait else 27)), 12 if portrait else 13, Color("#15202a"), true, button_w - 25)
	var selected_id := String(MODES[selected_mode].id)
	_draw_text("MODE ID   " + selected_id, Vector2(x, button_y + 28), 10, MUTED, true)

func _draw_key(center: Vector2, scale_factor: float, color: Color) -> void:
	var ring_radius := 12.0 * scale_factor
	draw_arc(center, ring_radius, 0, TAU, 32, color, 5.0 * scale_factor, true)
	draw_line(center + Vector2(0, ring_radius - 1), center + Vector2(0, ring_radius + 32 * scale_factor), color, 5.0 * scale_factor, true)
	draw_line(center + Vector2(0, ring_radius + 19 * scale_factor), center + Vector2(11 * scale_factor, ring_radius + 19 * scale_factor), color, 4.0 * scale_factor, true)
	draw_line(center + Vector2(0, ring_radius + 28 * scale_factor), center + Vector2(9 * scale_factor, ring_radius + 28 * scale_factor), color, 4.0 * scale_factor, true)

func _draw_round_rect(rect: Rect2, color: Color, radius: float) -> void:
	var rr := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var points := PackedVector2Array()
	for corner in 4:
		var center := rect.position + Vector2(rr, rr)
		match corner:
			1: center = rect.position + Vector2(rect.size.x - rr, rr)
			2: center = rect.position + rect.size - Vector2(rr, rr)
			3: center = rect.position + Vector2(rr, rect.size.y - rr)
		var start := -PI + corner * PI * 0.5
		for step in 6:
			var angle := start + float(step) / 5.0 * PI * 0.5
			points.append(center + Vector2(cos(angle), sin(angle)) * rr)
	draw_colored_polygon(points, color)

func _draw_text(text: String, pos: Vector2, font_size: int, color: Color,
		bold: bool = false, max_width: float = -1.0) -> void:
	var font: Font = _font_bold if bold and _font_bold != null else _font_regular
	if font == null:
		font = ThemeDB.fallback_font
	var draw_text := text
	if max_width > 0.0 and font.get_string_size(draw_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
		while draw_text.length() > 4 and font.get_string_size(draw_text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			draw_text = draw_text.left(-1)
		draw_text += "…"
	draw_string(font, pos, draw_text, HORIZONTAL_ALIGNMENT_LEFT, max_width, font_size, color)
