extends Control
## Engraver's artwork for the two printed Ferry 7 paper tickets.

const PAPER := Color("eee3c9")
const INK := Color("17313c")
const COPPER := Color("aa7046")
const MUTED := Color("66706b")

var card_id := "A"
var time_rows: Array[String] = ["18:10", "18:40"]
var row_labels: Array[String] = []
var content_evidence: Dictionary = {}

func set_card(which: String) -> void:
	card_id = "B" if which.strip_edges().to_upper() == "B" else "A"
	row_labels.clear()
	if card_id == "B":
		row_labels.append("BOARDING")
		row_labels.append("DEPARTURE")
	content_evidence = {
		"times": time_rows.duplicate(),
		"labels": row_labels.duplicate(),
		"departure_supported": card_id == "B"
	}
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	draw_rect(Rect2(Vector2(w*.018,h*.030), Vector2(w*.964,h*.940)), Color("d5c8a9"), false, maxf(1.0,h*.002))
	draw_rect(Rect2(Vector2(w*.028,h*.045), Vector2(w*.944,h*.910)), INK, false, maxf(2.0,h*.004))
	# A restrained woven-paper grain and letterpress corner marks.
	for i in range(34):
		var x := w * (0.055 + float((i * 37) % 881) / 1000.0)
		var y := h * (0.055 + float((i * 61) % 827) / 1000.0)
		draw_line(Vector2(x,y), Vector2(x+w*.006,y-h*.003), Color(INK, .045), maxf(1.0,h*.001))
	for side in [-1.0, 1.0]:
		var x := w*.064 if side < 0.0 else w*.936
		for y in [h*.078,h*.922]:
			draw_circle(Vector2(x,y), h*.008, COPPER)
	# The small detachable stub has the same geometry on both print states.
	var stub_x := w*.472
	draw_line(Vector2(stub_x,h*.125), Vector2(stub_x,h*.875), Color(COPPER,.76), maxf(1.5,h*.002), true)
	for i in range(9):
		var y := h*(.18 + float(i)*.08)
		draw_circle(Vector2(stub_x,y), h*.004, PAPER)
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	var small := int(h*.036)
	var medium := int(h*.046)
	var large := int(h*.165)
	var title_color := Color("f0e3c4")
	draw_rect(Rect2(w*.047,h*.060,w*.906,h*.116), INK)
	draw_string(font, Vector2(w*.075,h*.137), "FERRY 7   /   BAY SCHEDULE", HORIZONTAL_ALIGNMENT_LEFT, w*.73, medium, title_color)
	draw_string(font, Vector2(w*.075,h*.223), "PAPER BAY     •     FICTIONAL OFFLINE", HORIZONTAL_ALIGNMENT_LEFT, w*.73, small, Color("9d7852"))
	draw_line(Vector2(w*.075,h*.258), Vector2(w*.925,h*.258), Color(COPPER,.82), maxf(1.4,h*.0025), true)
	var rows_y := [h*.405, h*.650]
	for row in 2:
		var y: float = rows_y[row]
		draw_rect(Rect2(w*.065,y-h*.115,w*.870,h*.205), Color("f4ead4"), true)
		draw_string(font, Vector2(w*.097,y+h*.045), time_rows[row], HORIZONTAL_ALIGNMENT_LEFT, w*.53, large, INK)
		if card_id == "B":
			var pill := Rect2(w*.485,y-h*.093,w*.435,h*.163)
			draw_rect(pill, INK if row == 1 else Color("e5cf9e"), true)
			draw_string(font, Vector2(pill.position.x+w*.018,y+h*.024), row_labels[row], HORIZONTAL_ALIGNMENT_CENTER, pill.size.x-w*.036, int(h*.097), PAPER if row == 1 else INK)
		else:
			# Card A preserves the source's unlabeled rows: no guessed row names.
			draw_circle(Vector2(w*.702,y-h*.012),h*.017,Color("a88459"))
			draw_circle(Vector2(w*.702,y-h*.012),h*.007,PAPER)
		if row == 0:
			draw_line(Vector2(w*.075,h*.528),Vector2(w*.925,h*.528),Color(INK,.18),maxf(1.0,h*.0015),true)
	# Ticket stock carries a tiny fold tick and a clear stage-prop disclosure.
	draw_line(Vector2(w*.085,h*.762),Vector2(w*.225,h*.762),COPPER,maxf(2.0,h*.004),true)
	draw_string(font, Vector2(w*.075,h*.836), "STAGED PAPER PROP   /   FICTIONAL OFFLINE", HORIZONTAL_ALIGNMENT_LEFT, w*.85, small, MUTED)
	draw_string(font, Vector2(w*.075,h*.895), "A" if card_id == "A" else "B", HORIZONTAL_ALIGNMENT_LEFT, w*.12, medium, COPPER)
