extends RefCounted
## Readable, paged selector for exact alternatives from Interview.alternatives().
const Ink = preload("res://floor/ink.gd")
const PANEL := Color("101d28")
const HAIR := Color("304454")

const MIN_BUTTON := 48.0
const MAX_OPTIONS := 3
const BODY_FONT_MIN := 17
const BODY_FONT_MAX := 22

var alternatives: Array[Dictionary] = []
var selected := 0
var page := 0
var pages: Array[String] = []
var page_count := 0
var bounds := Rect2()
var status := "No exact alternatives are available."
var _fingerprint := ""

func setup(source: Array, width: float, height: float, font: Font) -> bool:
	alternatives.clear()
	selected = 0
	page = 0
	for entry in source:
		if alternatives.size() >= MAX_OPTIONS: break
		if not entry is Array or entry.size() < 2: continue
		var id := str(entry[0])
		var line := str(entry[1])
		if not id.begins_with("exact-") or line.is_empty(): continue
		alternatives.append({"id":id, "line":line})
	status = "Review every page, then select the exact line." if not alternatives.is_empty() else "No exact alternatives are available."
	return layout(width, height, font)

func layout(width: float, height: float, font: Font) -> bool:
	bounds = Rect2(Vector2.ZERO, Vector2(maxf(0.0, width), maxf(0.0, height)))
	if alternatives.is_empty():
		pages.clear()
		page_count = 0
		return false
	selected = clampi(selected, 0, alternatives.size() - 1)
	var face_size := clampi(roundi(width / 43.0), BODY_FONT_MIN, BODY_FONT_MAX)
	var text_width := maxf(64.0, width - 48.0)
	var text_height := maxf(72.0, height - 292.0 if width < 540.0 else height - 255.0)
	var key := "%s/%d/%d/%d/%d" % [alternatives[selected].line, roundi(width), roundi(height), face_size, selected]
	if key != _fingerprint:
		pages = _paginate(str(alternatives[selected].line), font, text_width, text_height, face_size)
		page_count = pages.size()
		page = clampi(page, 0, maxi(0, page_count - 1))
		_fingerprint = key
	return page_count > 0

func activate(id: String) -> String:
	if id == "take-choose":
		return "take-choose"
	if id == "line-page-prev":
		page = maxi(0, page - 1)
		return ""
	if id == "line-page-next":
		page = mini(maxi(0, page_count - 1), page + 1)
		return ""
	if id == "line-option-prev":
		selected = posmod(selected - 1, maxi(1, alternatives.size()))
		page = 0
		_fingerprint = ""
		return ""
	if id == "line-option-next":
		selected = posmod(selected + 1, maxi(1, alternatives.size()))
		page = 0
		_fingerprint = ""
		return ""
	if id.begins_with("line-card-"):
		var choice := int(id.trim_prefix("line-card-"))
		if choice >= 0 and choice < alternatives.size():
			selected = choice
			page = 0
			_fingerprint = ""
		return ""
	if id == "line-select" and not alternatives.is_empty():
		return str(alternatives[selected].id)
	return ""

func paint(ink, rect: Rect2) -> void:
	if alternatives.is_empty():
		ink.box(rect, Ink.DUSK, 16, HAIR)
		ink.paragraph(status, rect.grow(-18), 19, Ink.ASH, false, 3)
		ink.btn("take-choose", "Cue mode", Rect2(rect.position.x + 14, rect.end.y - 60, rect.size.x - 28, 48), false, false, -1, true, 16)
		return
	layout(rect.size.x, rect.size.y, ink.regular)
	ink.box(rect, Ink.DUSK, 16, HAIR)
	var pad := 18.0
	var title_size := 23 if rect.size.x >= 620.0 else 20
	ink.txt("Review exact next lines", rect.position.x + pad, rect.position.y + 30, title_size, Ink.FOAM, true, rect.size.x - 2 * pad)
	ink.txt("Read each page before choosing. Every word is from the reviewed take.", rect.position.x + pad, rect.position.y + 54, 15, Ink.ASH, false, rect.size.x - 2 * pad)
	var tab_y := rect.position.y + 68.0
	var content_top := tab_y + 61.0
	var footer_h := 164.0 if rect.size.x < 540.0 else 122.0
	var text_rect := Rect2(rect.position.x + pad, content_top, rect.size.x - pad * 2, maxf(52.0, rect.end.y - content_top - footer_h))
	ink.box(text_rect, PANEL, 12, HAIR)
	if page_count > 0:
		var face_size := clampi(roundi(rect.size.x / 43.0), BODY_FONT_MIN, BODY_FONT_MAX)
		ink.draw_multiline_string(ink.regular, Vector2(text_rect.position.x + 13, text_rect.position.y + face_size + 11), pages[page], HORIZONTAL_ALIGNMENT_LEFT, text_rect.size.x - 26, face_size, 80, Ink.FOAM)
		ink.txt("Page %d of %d" % [page + 1, page_count], text_rect.position.x + 14, text_rect.end.y - 10, 14, Ink.ASH, false, text_rect.size.x - 28)
	else:
		ink.paragraph("No exact alternative is available.", text_rect.grow(-12), 18, Ink.ASH, false, 2)
	for button in control_layout(rect):
		ink.btn(button.id, button.label, button.rect, button.selected, button.numbered, -1, button.enabled, button.font_size)
	status = "Option %d of %d, page %d of %d." % [selected + 1, alternatives.size(), page + 1, page_count]

## Geometry and semantics are public for keyboard/controller integrations and QA.
func control_layout(rect: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if alternatives.is_empty():
		out.append(_control("take-choose", "Cue mode", Rect2(rect.position.x + 14, rect.end.y - 60, rect.size.x - 28, 48), true, false, 16))
		return out
	var pad := 18.0
	var gap := 8.0
	var tab_y := rect.position.y + 68.0
	var tab_w := (rect.size.x - pad * 2 - gap * (alternatives.size() - 1)) / float(alternatives.size())
	for i in alternatives.size():
		var tab := Rect2(rect.position.x + pad + i * (tab_w + gap), tab_y, tab_w, MIN_BUTTON)
		out.append(_control("line-card-" + str(i), "Option " + str(i + 1), tab, true, true, 16, i == selected))
	var controls: Array = []
	if alternatives.size() > 1:
		controls.append(["line-option-prev", "Previous line", selected > 0])
	if page_count > 1:
		controls.append(["line-page-prev", "Previous page", page > 0])
		controls.append(["line-page-next", "Next page", page + 1 < page_count])
	if alternatives.size() > 1:
		controls.append(["line-option-next", "Next line", selected + 1 < alternatives.size()])
	var button_h := MIN_BUTTON
	if rect.size.x < 540.0:
		var button_w := (rect.size.x - 2 * pad - gap) / 2.0
		var control_rows := ceili(float(controls.size()) / 2.0)
		var action_row := maxi(1, control_rows)
		var button_y := rect.end.y - (action_row + 1) * (button_h + 5.0)
		for i in controls.size():
			var r := Rect2(rect.position.x + pad + (i % 2) * (button_w + gap), button_y + (i / 2) * (button_h + 5.0), button_w, button_h)
			out.append(_control(str(controls[i][0]), str(controls[i][1]), r, bool(controls[i][2]), false, 14))
		var action_w := button_w
		var action_y := button_y + float(action_row) * (button_h + 5.0)
		out.append(_control("line-select", "Select exact line", Rect2(rect.position.x + pad, action_y, action_w, button_h), true, false, 15, true))
		out.append(_control("take-choose", "Return to cue mode", Rect2(rect.position.x + pad + action_w + gap, action_y, action_w, button_h), true, false, 14))
	else:
		var columns := maxi(1, controls.size())
		var button_w := (rect.size.x - 2 * pad - gap * float(columns - 1)) / float(columns)
		var button_y := rect.end.y - 54.0
		for i in controls.size():
			var r := Rect2(rect.position.x + pad + i * (button_w + gap), button_y, button_w, button_h)
			out.append(_control(str(controls[i][0]), str(controls[i][1]), r, bool(controls[i][2]), false, 15))
		var action_w := minf(260.0, rect.size.x * 0.28)
		out.append(_control("line-select", "Select this exact line", Rect2(rect.position.x + pad, rect.end.y - 2 * (button_h + 7), action_w, button_h), true, false, 16, true))
		out.append(_control("take-choose", "Return to cue mode", Rect2(rect.end.x - pad - action_w, rect.end.y - 2 * (button_h + 7), action_w, button_h), true, false, 16))
	return out

func _control(id: String, label: String, rect: Rect2, enabled: bool, numbered: bool, font_size: int, is_selected: bool = false) -> Dictionary:
	return {"id":id, "label":label, "rect":rect, "enabled":enabled, "numbered":numbered, "selected":is_selected, "font_size":font_size}

func _paginate(line: String, font: Font, width: float, height: float, font_size: int) -> Array[String]:
	var result: Array[String] = []
	if line.is_empty() or font == null:
		return [line]
	var start := 0
	while start < line.length():
		var remaining := line.substr(start)
		if _fits(font, remaining, width, height, font_size):
			result.append(remaining)
			break
		var low := 1
		var high := remaining.length()
		while low < high:
			var mid := int(ceil(float(low + high) / 2.0))
			if _fits(font, remaining.substr(0, mid), width, height, font_size): low = mid
			else: high = mid - 1
		var take := maxi(1, low)
		if take < remaining.length():
			var split := -1
			for i in range(take - 1, maxi(0, take / 2) - 1, -1):
				if remaining.substr(i, 1) in [" ", "\t", "\n", "\r"]:
					split = i + 1
					break
			if split > 0: take = split
		result.append(remaining.substr(0, take))
		start += take
	return result

func _fits(font: Font, text: String, width: float, height: float, font_size: int) -> bool:
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size)
	return measured.y <= height + 0.5
