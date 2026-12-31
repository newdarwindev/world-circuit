extends RefCounted

const PACK_PATH := "res://partners/dispatch-pack.json"
const INK := Color("#f1f4f5")
const MUTED := Color("#a8b8c0")
const PANEL := Color("#17242d")
const PANEL_2 := Color("#20343e")
const TEAL := Color("#66d5c5")
const AMBER := Color("#f2bd70")
const LINE := Color("#36515c")
const GUIDE_IDS := ["portal-arcade", "zoo-shift", "game-mutation", "camera-tag", "world-anarchy", "windowball", "perspective-break", "director-cut"]

var host: Control
var pack: Dictionary = {}
var selected_id := "portal-arcade"
var state_id := "summary"
var task_view := false
var _play_rect := Rect2()
var _state_rects: Array[Rect2] = []
var _row_rects: Array[Rect2] = []

func setup(target: Control) -> void:
    host = target
    var file := FileAccess.open(PACK_PATH, FileAccess.READ)
    if file:
        var parsed: Variant = JSON.parse_string(file.get_as_text())
        if parsed is Dictionary and parsed.get("schema", "") == "world-circuit.gnus.dispatch.v1":
            pack = parsed
    if pack.has("threads") and not pack["threads"].is_empty():
        selected_id = String(pack["threads"][0].get("id", selected_id))

func _thread(id: String) -> Dictionary:
    for row in pack.get("threads", []):
        if String(row.get("id", "")) == id:
            return row
    return {}

func _section(id: String) -> Dictionary:
    for row in pack.get("sections", []):
        if String(row.get("id", "")) == id:
            return row
    return {}

func _draw_text(text: String, x: float, y: float, width: float, size: int, color: Color, max_lines: int = 2) -> void:
    if host == null:
        return
    var lines := _wrap(text, width, size)
    var count := mini(max_lines, lines.size())
    for i in range(count):
        host.draw_string(ThemeDB.fallback_font, Vector2(x, y + i * (size + 4)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
    if lines.size() > max_lines and count > 0:
        var line := lines[count - 1]
        host.draw_string(ThemeDB.fallback_font, Vector2(x, y + (count - 1) * (size + 4)), line.left(maxi(0, line.length() - 2)) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _wrap(text: String, width: float, size: int) -> PackedStringArray:
    var out := PackedStringArray()
    var line := ""
    for word in text.replace("\n", " ").split(" ", false):
        var candidate := word if line.is_empty() else line + " " + word
        if ThemeDB.fallback_font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and not line.is_empty():
            out.append(line)
            line = word
        else:
            line = candidate
    if not line.is_empty():
        out.append(line)
    return out

func _rect(rect: Rect2, color: Color, radius: float = 12.0) -> void:
    host.draw_rect(rect, color, true, -1.0, true)
    host.draw_rect(rect, LINE, false, 1.0, true)

func paint(tall: bool) -> void:
    if host == null:
        return
    _state_rects.clear()
    _row_rects.clear()
    _play_rect = Rect2()
    var bounds := Rect2(0, 108, 540, 852) if tall else Rect2(0, 108, 1024, 468)
    _rect(bounds, PANEL)
    var x := 20.0
    var y := 132.0 if not tall else 148.0
    _draw_text("FLEET MAIL   /   OFFLINE WORKBENCH", x, y, bounds.size.x - 40, 20, TEAL, 1)
    _draw_text("Gnus Fleet Workbench   ·   %s" % String(pack.get("release", "unavailable")), x, y + 24, bounds.size.x - 40, 12, MUTED, 1)

    var state_y := y + 46
    var states: Array = pack.get("states", [])
    var button_w := 106.0 if tall else 122.0
    var gap := 8.0
    for i in range(states.size()):
        var state: Dictionary = states[i]
        var rect := Rect2(x + i * (button_w + gap), state_y, button_w, 32)
        _state_rects.append(rect)
        var chosen := String(state.get("id", "")) == state_id
        _rect(rect, Color("#2a5960") if chosen else PANEL_2, 7)
        _draw_text(String(state.get("label", "View")), rect.position.x + 11, rect.position.y + 21, button_w - 20, 13, INK, 1)
    var task_rect := Rect2(x + states.size() * (button_w + gap), state_y, 100.0, 32)
    if task_rect.end.x > bounds.end.x - 16:
        task_rect.position = Vector2(x, state_y + 38)
    _state_rects.append(task_rect)
    _rect(task_rect, AMBER.darkened(0.62) if task_view else PANEL_2, 7)
    _draw_text("TASK MAIL" if not task_view else "TASKS · 3", task_rect.position.x + 10, task_rect.position.y + 21, 86, 12, INK, 1)

    var list_y := state_y + (74 if task_rect.position.y > state_y else 44)
    var items: Array = []
    for row in pack.get("threads", []):
        if (String(row.get("kind", "")) == "task-mail") == task_view:
            items.append(row)
    if state_id == "unread" and not task_view:
        var unread_ids: Array = []
        for row in items:
            if bool(row.get("initially_unread", false)) and String(row.get("id", "")) != "camera-tag":
                unread_ids.append(row)
        items = unread_ids
    elif state_id == "triage" and not task_view:
        for i in range(items.size()):
            if String(items[i].get("id", "")) == "camera-tag":
                items[i] = items[i].duplicate()
                items[i]["initially_unread"] = false
    elif state_id == "sorted":
        items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("title", "")) < String(b.get("title", "")))

    var selected := _thread(selected_id)
    var list_w := 294.0 if not tall else 500.0
    var row_h := 42.0 if tall else 40.0
    var columns := 1 if tall else 1
    var visible_max := mini(items.size(), 3 if tall and task_view else (4 if tall else 8))
    if tall:
        var two_cols := not task_view
        if two_cols:
            columns = 2
            list_w = 500.0
        row_h = 38.0
        for i in range(visible_max):
            var col := i % columns
            var rrow := i / columns
            var rect := Rect2(20 + col * 252, list_y + rrow * row_h, 244, 34)
            _row_rects.append(rect)
            _draw_item(items[i], rect)
        var detail_y := list_y + ((visible_max + columns - 1) / columns) * row_h + 12
        _draw_detail(selected, Rect2(20, detail_y, 500, bounds.end.y - detail_y - 28), true)
    else:
        for i in range(visible_max):
            var rect := Rect2(20, list_y + i * row_h, list_w, 34)
            _row_rects.append(rect)
            _draw_item(items[i], rect)
        _draw_detail(selected, Rect2(334, list_y, 670, bounds.end.y - list_y - 20), false)

func _draw_item(row: Dictionary, rect: Rect2) -> void:
    var current := String(row.get("id", "")) == selected_id
    _rect(rect, Color("#2b4e57") if current else PANEL_2, 7)
    var unseen := bool(row.get("initially_unread", false))
    var dot := AMBER if unseen else TEAL
    host.draw_circle(rect.position + Vector2(12, rect.size.y / 2), 3.5, dot)
    _draw_text(String(row.get("name", "Thread")), rect.position.x + 23, rect.position.y + 23, rect.size.x - 31, 12, INK, 1)

func _draw_detail(row: Dictionary, rect: Rect2, is_tall: bool) -> void:
    _rect(rect, PANEL_2)
    if row.is_empty():
        _draw_text("Private synthetic mail pack not loaded.", rect.position.x + 16, rect.position.y + 28, rect.size.x - 32, 15, MUTED, 2)
        return
    var inset := 16.0
    var width := rect.size.x - inset * 2
    _draw_text(String(row.get("name", "")), rect.position.x + inset, rect.position.y + 28, width, 18, INK, 1)
    _draw_text(String(row.get("title", "")), rect.position.x + inset, rect.position.y + 52, width, 12, AMBER, 2)
    _draw_text(String(row.get("control", "")), rect.position.x + inset, rect.position.y + 92, width, 14, INK, 5 if is_tall else 4)
    var reply := _section(String(row.get("reply_section", "")))
    var reply_text := String(reply.get("text", ""))
    if reply_text.is_empty():
        reply_text = "Replies and navigation are pre-rendered from the isolated native Gnus session."
    else:
        var body_start := reply_text.find("\n\n")
        if body_start >= 0:
            reply_text = reply_text.substr(body_start + 2)
    var reply_y := rect.end.y - (146 if is_tall else 104)
    _draw_text("REPLY", rect.position.x + inset, reply_y, width, 11, TEAL, 1)
    _draw_text(reply_text, rect.position.x + inset, reply_y + 22, width - 6, 12, MUTED, 4 if is_tall else 2)
    if String(row.get("kind", "")) == "guide":
        _play_rect = Rect2(rect.end.x - 156, rect.end.y - 48, 140, 34)
        _rect(_play_rect, Color("#2b756f"), 8)
        _draw_text("PLAY MODE  →", _play_rect.position.x + 14, _play_rect.position.y + 22, 120, 13, INK, 1)
    else:
        _draw_text("SYNTHETIC · OFFLINE · NO DELIVERY", rect.position.x + inset, rect.end.y - 26, width, 10, AMBER, 1)

func act(p: Vector2, tall: bool) -> String:
    if _play_rect.has_point(p):
        var row := _thread(selected_id)
        if row.get("kind", "") == "guide":
            return String(row.get("mode_id", ""))
        return ""
    var states: Array = pack.get("states", [])
    for i in range(_state_rects.size()):
        if _state_rects[i].has_point(p):
            if i < states.size():
                state_id = String(states[i].get("id", "summary"))
                task_view = false
            else:
                task_view = not task_view
                if task_view:
                    selected_id = String(pack.get("task_threads", ["meetings-lab-amber"])[0])
                else:
                    selected_id = "portal-arcade"
            return ""
    var items: Array = []
    for row in pack.get("threads", []):
        if (String(row.get("kind", "")) == "task-mail") == task_view:
            items.append(row)
    if state_id == "unread" and not task_view:
        items = items.filter(func(row: Dictionary) -> bool: return bool(row.get("initially_unread", false)) and String(row.get("id", "")) != "camera-tag")
    elif state_id == "sorted":
        items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("title", "")) < String(b.get("title", "")))
    for i in range(mini(items.size(), _row_rects.size())):
        if _row_rects[i].has_point(p):
            selected_id = String(items[i].get("id", selected_id))
            return ""
    return ""
