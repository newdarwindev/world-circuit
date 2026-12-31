extends RefCounted

const INK := Color("#f1f4f5")
const MUTED := Color("#a8b8c0")
const PANEL := Color("#17242d")
const PANEL_2 := Color("#20343e")
const TEAL := Color("#66d5c5")
const AMBER := Color("#f2bd70")
const LINE := Color("#36515c")

var host: Control
var io: Node
var pack: Dictionary = {}
var selected_id := ""
var state_id := "summary"
var task_view := true
var message_index := 0
var article_message_id := ""
var article_text := ""
var article_page := 0
var _article_width := 0.0
var _article_capacity := 9
var _action_rects: Array[Rect2] = []
var _action_ids: Array[String] = []
var _state_rects: Array[Rect2] = []
var _row_rects: Array[Rect2] = []

func setup(target: Control, rehearsal := false) -> void:
    host = target
    var script := load("res://partners/mail_io.gd") as Script
    if script == null:
        return
    io = Node.new()
    io.set_script(script)
    # Keep the adapter alive long enough to remove its private session even if
    # the room closes the containing SubViewport during a Gnus operation.
    host.get_tree().root.add_child(io)
    io.updated.connect(_on_mail_updated)
    io.begin(rehearsal)

func _on_mail_updated() -> void:
    if io == null:
        return
    var latest: Dictionary = io.latest
    var rows: Array = []
    var unread: Array = latest.get("unread_message_ids", [])
    for thread in latest.get("threads", []):
        var ids: Array = thread.get("message_ids", [])
        var is_unread := false
        for message_id in ids:
            if message_id in unread:
                is_unread = true
                break
        rows.append({
            "id": thread.get("id", ""), "name": thread.get("subject", "Thread"),
            "title": thread.get("subject", ""),
            "control": "%d messages · %s" % [int(thread.get("message_count", 0)), "unread" if is_unread else "read"],
            "message_ids": ids, "initially_unread": is_unread, "kind": "task-mail",
        })
    pack = {
        "threads": rows,
        "sections": latest.get("sections", []),
        "states": [
            {"id": "summary", "label": "INBOX"},
            {"id": "triage", "label": "UNREAD"},
            {"id": "receipts", "label": "RECEIPTS"},
        ],
        "release": String(latest.get("runtime", "Gnus unavailable")),
    }
    if selected_id.is_empty() and not rows.is_empty():
        selected_id = String(rows[0].get("id", ""))
    var previous_thread := selected_id
    # Read and unread return an article ID. Keep the containing conversation
    # selected so that the next action is directed to the same thread.
    var focused := String(latest.get("selected", ""))
    for row in rows:
        if focused == str(row.id) or focused in row.message_ids:
            selected_id = row.id
            if selected_id != previous_thread:
                message_index = 0
                article_text = ""
                article_message_id = ""
                article_page = 0
            var target_index: int = row.message_ids.find(focused)
            if target_index >= 0:
                message_index = target_index
            break
    if String(latest.get("action", "")) == "read":
        for section in latest.get("sections", []):
            var item: Dictionary = section.get("item", {})
            if section.get("kind", "") == "article" and item.has("text"):
                article_message_id = String(item.get("id", focused))
                article_text = String(item["text"])
                article_page = 0
                break
    elif String(latest.get("action", "")) in ["select", "focus"]:
        article_text = ""
        article_message_id = ""
        article_page = 0
    elif String(latest.get("action", "")) in ["summary", "return", "triage", "receipts"]:
        article_text = ""
        article_message_id = ""
        article_page = 0
    if is_instance_valid(host):
        host.queue_redraw()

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

func _message_id(row: Dictionary) -> String:
    var ids: Array = row.get("message_ids", [])
    return String(ids[clampi(message_index, 0, ids.size() - 1)]) if not ids.is_empty() else ""

func _step_message(delta: int) -> void:
    var row := _thread(selected_id)
    var ids: Array = row.get("message_ids", [])
    if ids.is_empty():
        return
    var next_index := clampi(message_index + delta, 0, ids.size() - 1)
    if next_index == message_index:
        return
    message_index = next_index
    article_text = ""
    article_message_id = ""
    article_page = 0
    if io != null:
        io.send_cmd("read", String(ids[message_index]))

func _article_page_lines(text: String, width: float, size: int, capacity: int) -> PackedStringArray:
    var lines := _wrap(text, width, size)
    if lines.is_empty():
        return PackedStringArray()
    var pages := maxi(1, ceili(float(lines.size()) / capacity))
    article_page = clampi(article_page, 0, pages - 1)
    var start := article_page * capacity
    return lines.slice(start, mini(lines.size(), start + capacity))

func step_page(delta: int) -> void:
    var pages := maxi(1, ceili(float(_wrap(article_text, _article_width, 12).size()) / _article_capacity))
    article_page = clampi(article_page + delta, 0, pages - 1)
    if is_instance_valid(host):
        host.queue_redraw()

func _service_text() -> String:
    if not article_text.is_empty() and article_message_id == _message_id(_thread(selected_id)):
        return article_text
    if io == null:
        return "Local Gnus service is unavailable."
    var latest: Dictionary = io.latest
    if String(latest.get("action", "")) == "receipts":
        for section in latest.get("sections", []):
            if section.get("kind", "") == "receipts":
                var receipts: Array = section.get("items", [])
                if not receipts.is_empty():
                    return String(receipts[-1].get("text", ""))
    if not bool(latest.get("ready_for_use", false)):
        return String(io.status)
    return "Select READ to open this message in native Gnus."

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
    for paragraph in text.split("\n", true):
        var line := ""
        for word in paragraph.split(" ", false):
            var candidate := word if line.is_empty() else line + " " + word
            if ThemeDB.fallback_font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and not line.is_empty():
                out.append(line)
                line = word
            else:
                line = candidate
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
    _action_rects.clear()
    _action_ids.clear()
    var bounds := Rect2(0, 108, 540, 852) if tall else Rect2(0, 108, 1024, 468)
    _rect(bounds, PANEL)
    var x := 20.0
    var y := 132.0 if not tall else 148.0
    _draw_text("LOCAL MAIL   /   NATIVE GNUS", x, y, bounds.size.x - 40, 20, TEAL, 1)
    _draw_text(String(io.status if io != null else "Local Gnus service unavailable"), x, y + 24, bounds.size.x - 40, 12, MUTED, 1)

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
    var list_y := state_y + 44
    var items: Array = []
    for row in pack.get("threads", []):
        if String(row.get("kind", "")) == "task-mail":
            items.append(row)
    if state_id == "triage":
        var unread_ids: Array = []
        for row in items:
            if bool(row.get("initially_unread", false)):
                unread_ids.append(row)
        items = unread_ids

    var selected := _thread(selected_id)
    var list_w := 294.0 if not tall else 500.0
    var row_h := 42.0 if tall else 40.0
    var columns := 1 if tall else 1
    var visible_max := mini(items.size(), 3 if tall else 8)
    if tall:
        var two_cols := true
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
        _draw_text("Local reviewed excerpts are not loaded.", rect.position.x + 16, rect.position.y + 28, rect.size.x - 32, 15, MUTED, 2)
        return
    var inset := 16.0
    var width := rect.size.x - inset * 2
    _draw_text(String(row.get("name", "")), rect.position.x + inset, rect.position.y + 28, width, 18, INK, 1)
    _draw_text(String(row.get("title", "")), rect.position.x + inset, rect.position.y + 52, width, 12, AMBER, 2)
    _draw_text(String(row.get("control", "")), rect.position.x + inset, rect.position.y + 82, width, 13, TEAL, 2)
    var body_y := rect.position.y + 112
    var body_bottom := rect.end.y - 116
    _article_width = width
    _article_capacity = maxi(3, int(floor((body_bottom - body_y) / 16.0)))
    var current_text := _service_text()
    var current_is_article := not article_text.is_empty() and article_message_id == _message_id(row)
    var lines := _article_page_lines(current_text, width, 12, _article_capacity) if current_is_article else _wrap(current_text, width, 12).slice(0, _article_capacity)
    for i in range(lines.size()):
        _draw_text(lines[i], rect.position.x + inset, body_y + i * 16, width, 12, MUTED, 1)
    if current_is_article:
        var total_pages := maxi(1, ceili(float(_wrap(article_text, width, 12).size()) / _article_capacity))
        _draw_text("MESSAGE %d / %d     PAGE %d / %d" % [message_index + 1, row.get("message_ids", []).size(), article_page + 1, total_pages], rect.position.x + inset, rect.end.y - 98, width, 10, TEAL, 1)
    else:
        _draw_text("MESSAGE %d / %d · READ opens the complete article" % [message_index + 1, row.get("message_ids", []).size()], rect.position.x + inset, rect.end.y - 98, width, 10, TEAL, 1)
    var labels := ["MSG ◀", "READ", "MSG ▶", "UNREAD", "PAGE ◀", "PAGE ▶", "FOCUS", "SUBMIT"]
    var commands := ["message-prev", "read", "message-next", "unread", "page-prev", "page-next", "focus", "submit"]
    var gap := 5.0
    var button_w := (width - gap * 3) / 4.0
    for i in range(labels.size()):
        var col := i % 4
        var row_i := i / 4
        var action_rect := Rect2(rect.position.x + inset + col * (button_w + gap), rect.end.y - 76 + row_i * 35, button_w, 30)
        _action_rects.append(action_rect)
        _action_ids.append(commands[i] + "|" + (String(row.get("id", "")) if i == 6 or i == 7 else _message_id(row)))
        _rect(action_rect, Color("#2b756f") if i == 7 else PANEL, 7)
        _draw_text(labels[i], action_rect.position.x + 7, action_rect.position.y + 20, button_w - 12, 10, INK, 1)

func act(p: Vector2, tall: bool) -> String:
    for i in range(_action_rects.size()):
        if _action_rects[i].has_point(p):
            var parts := _action_ids[i].split("|", false, 1)
            if parts.size() == 2:
                if parts[0] == "message-prev": _step_message(-1)
                elif parts[0] == "message-next": _step_message(1)
                elif parts[0] == "page-prev":
                    article_page = maxi(0, article_page - 1)
                    if is_instance_valid(host): host.queue_redraw()
                elif parts[0] == "page-next":
                    var pages := maxi(1, ceili(float(_wrap(article_text, _article_width, 12).size()) / _article_capacity))
                    article_page = mini(pages - 1, article_page + 1)
                    if is_instance_valid(host): host.queue_redraw()
                elif io != null:
                    io.send_cmd(parts[0], parts[1])
            return ""
    var states: Array = pack.get("states", [])
    for i in range(_state_rects.size()):
        if _state_rects[i].has_point(p):
            if i < states.size():
                var previous_state := state_id
                state_id = String(states[i].get("id", "summary"))
                if io != null:
                    io.send_cmd("return" if previous_state == "receipts" and state_id == "summary" else state_id)
            return ""
    var items: Array = []
    for row in pack.get("threads", []):
        if String(row.get("kind", "")) == "task-mail":
            items.append(row)
    if state_id == "triage":
        items = items.filter(func(row: Dictionary) -> bool: return bool(row.get("initially_unread", false)))
    for i in range(mini(items.size(), _row_rects.size())):
        if _row_rects[i].has_point(p):
            var next_id := String(items[i].get("id", selected_id))
            if next_id != selected_id:
                message_index = 0
                article_text = ""
                article_message_id = ""
                article_page = 0
            selected_id = next_id
            if io != null:
                io.send_cmd("select", selected_id)
            return ""
    return ""
