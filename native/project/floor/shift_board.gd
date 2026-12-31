extends Control
## Read-only 1024 × 576 objective panel for Zoo Shift.
## Optional live viewports can be attached with set_live_views().

const TRACE_SCRIPT = preload("res://floor/signal_trace.gd")
const TASKS := ["Hot Potato Pipeline", "Desk Raid", "Signal Jam", "Deadline Duel"]
const SHORT := ["PIPELINE", "DESK RAID", "SIGNAL JAM", "DEADLINE DUEL"]
const ACCENTS := [Color("#e9b85b"), Color("#54d8bf"), Color("#ff927b"), Color("#b8a5ff")]
const BG := Color("#0d151d")
const SURFACE := Color("#16232e")
const SURFACE_2 := Color("#1d303c")
const TEXT := Color("#f5f1e8")
const MUTED := Color("#9cafb7")
const GOOD := Color("#7be0ad")

var state: Dictionary = {}
var trace = TRACE_SCRIPT.new()
var pulse := 0.0
var live_view_a: Texture2D
var live_view_b: Texture2D
var live_label_a := "View A"
var live_label_b := "View B"
var has_live_views := false
var local_gnus_label := "REAL LOCAL GNUS · SEPARATE WORKSPACE"
var duel_credit:=""
var duel_sender: Texture2D
var duel_receiver: Texture2D
var duel_frozen_partner: Texture2D

func _ready() -> void:
	custom_minimum_size = Vector2(1024, 576)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)

func present(s) -> void:
	if s == null: return
	if s.shift != null: state = s.shift.board_snapshot()
	state["scene"] = str(s.scene)
	state["line"] = str(s.line()) if s.has_method("line") else ""
	state["cast"] = s.cast.duplicate() if s.cast is Array else []
	var handoff_active := str(s.act)=="hand-over"
	var before_owner := int(s.origin) if handoff_active else int(s.owner)
	state["owner_index"] = 1-before_owner if handoff_active else int(s.owner)
	state["current_owner_index"] = int(s.owner)
	state["before_owner_index"] = before_owner
	state["handoff_active"] = handoff_active
	trace.sample(s)
	queue_redraw()

## Attach two current viewport textures. Pass null to clear one pane.
## The board retains caller-owned textures and never updates their sources.
func set_live_views(a: Texture2D, b: Texture2D, label_a := "View A", label_b := "View B") -> void:
	live_view_a = a
	live_view_b = b
	live_label_a = str(label_a)
	live_label_b = str(label_b)
	has_live_views = a != null or b != null
	queue_redraw()

func clear_live_views() -> void:
	live_view_a = null
	live_view_b = null
	has_live_views = false
	queue_redraw()

## Supply real participant viewport frames for the three Duel visual checks.
## The optional frozen frame is only displayed when explicitly supplied.
## This panel never reads back from itself or from the projected wall.
func set_duel_views(sender_texture: Texture2D, receiver_texture: Texture2D, frozen_partner: Texture2D = null) -> void:
	duel_sender = sender_texture
	duel_receiver = receiver_texture
	duel_frozen_partner = frozen_partner
	queue_redraw()

func clear_duel_views() -> void:
	duel_sender = null
	duel_receiver = null
	duel_frozen_partner = null
	queue_redraw()

func _process(delta: float) -> void:
	pulse = fposmod(pulse + delta, 2.4)
	queue_redraw()

func view_model() -> Dictionary:
	var task := str(state.get("task", TASKS[0]))
	var index := TASKS.find(task)
	if index < 0: index = 0
	var cast: Array = state.get("cast", [])
	var owner_index := clampi(int(state.get("owner_index", 0)), 0, maxi(0, cast.size()-1))
	var before_index := clampi(int(state.get("before_owner_index", owner_index)), 0, maxi(0, cast.size()-1))
	var current_actor := str(cast[owner_index]).capitalize() if not cast.is_empty() else str(state.get("owner", "Courier"))
	var previous_actor := str(cast[before_index]).capitalize() if not cast.is_empty() else str(state.get("owner", "Courier"))
	var in_game_mail := ""
	if index == 3:
		in_game_mail = "FICTIONAL IN-GAME MAIL · SIMULATED SUBMISSION"
	return {
		"task": task,
		"rehearsal_mode": bool(state.get("rehearsal_mode", false)),
		"practice_cue": state.get("practice_cue", {}),
		"station_options": state.get("station_options", {}),
		"short": SHORT[index],
		"accent": ACCENTS[index],
		"turn": int(state.get("turn", 0)),
		"total": maxi(1, int(state.get("total", 1))),
		"variant": str(state.get("variant", "")),
		"objective": str(state.get("line", state.get("variant", ""))),
		"ordered": state.get("ordered", []),
		"seconds": maxf(0., float(state.get("seconds", 0.))),
		"marker": clampf(float(state.get("marker", 0.)), 0., 1.),
		"target": clampf(float(state.get("target", .5)), 0., 1.),
		"gate": clampf(float(state.get("gate", .18)), .02, .5),
		"owner_before": previous_actor,
		"owner_after": current_actor,
		"owner_current": str(cast[int(state.get("current_owner_index", owner_index))]).capitalize() if not cast.is_empty() else current_actor,
		"handoff_active": bool(state.get("handoff_active", false)),
		"submission": bool(state.get("submitted", false)),
		"delivery": bool(state.get("delivered", false)),
		"acknowledgment": bool(state.get("acknowledged", false)),
		"cooldown": maxf(0., float(state.get("cooldown", 0.))),
		"waiting": bool(state.get("waiting", false)),
		"local_gnus": local_gnus_label,
		"fictional_mail": in_game_mail,
		"live_views": has_live_views,
		"live_labels": [live_label_a, live_label_b],
		"duel_comparison": duel_comparison_model()
	}

## Neutral objective contract: gives the requested view pair and supplied frames,
## never a winning side, classification, score, or inferred evidence result.
func duel_comparison_model() -> Dictionary:
	var active:bool = str(state.get("scene",""))=="duel" and state.get("task","")=="Deadline Duel" and int(state.get("turn",-1)) in [3,4,5] and state.get("variant","")=="camera-ready demonstration"
	var step := clampi(int(state.get("turn", 3))-3, 0, 2)
	var objectives := [
		"Compare the sender angle with the receiving-seat view.",
		"Compare the untitled view with the R18-labeled view.",
		"Compare the partner in motion with the frozen partner view."
	]
	var left_labels := ["RECEIVING SEAT", "UNTITLED VIEW", "PARTNER IN MOTION"]
	var right_labels := ["SENDER ANGLE", "R18-LABELED VIEW", "FROZEN PARTNER"]
	var left_texture: Texture2D = duel_sender if duel_sender != null else live_view_a
	var right_texture: Texture2D = duel_receiver if duel_receiver != null else live_view_b
	if step == 0:
		var tmp:=left_texture
		left_texture=right_texture
		right_texture=tmp
	if step == 2:
		left_texture = duel_receiver if duel_receiver != null else live_view_b
		right_texture = duel_frozen_partner
	return {
		"active": active,
		"step": step,
		"step_label": "DEMO %02d / 03" % (step+1),
		"objective": objectives[step],
		"left_label": left_labels[step],
		"right_label": right_labels[step],
		"left_texture": left_texture,
		"right_texture": right_texture,
		"left_supplied": left_texture != null,
		"right_supplied": right_texture != null,
		"frozen_partner_supplied": duel_frozen_partner != null
	}

func _draw() -> void:
	var model := view_model()
	var accent: Color = model.accent
	var duel: Dictionary = model.duel_comparison
	if duel.active:
		_draw_duel_comparison(model, duel)
		return
	if trace.symbol >= 0:
		trace.paint(self)
		_draw_live_pair(Rect2(700, 365, 278, 164))
		return

	draw_rect(Rect2(0, 0, 1024, 576), BG)
	_draw_header(model, accent)
	_draw_route(model, accent)
	_draw_objective(model, accent)
	_draw_identity(model, accent)
	_draw_timing(model, accent)
	_draw_status(model, accent)

func _draw_duel_comparison(model: Dictionary, duel: Dictionary) -> void:
	draw_rect(Rect2(0,0,1024,576), BG)
	draw_rect(Rect2(0,0,1024,88), Color("#111c25"))
	var accent: Color = model.accent
	_draw_text("DEADLINE DUEL  /  CAMERA-READY COMPARISON", Vector2(38,30), 12, MUTED)
	_draw_text(str(duel.step_label), Vector2(38,62), 23, TEXT)
	_draw_text("PRACTICE REHEARSAL" if bool(model.rehearsal_mode) else "DEMO VIEW PAIR", Vector2(791,42), 12, Color("#f0d184") if bool(model.rehearsal_mode) else accent)
	_draw_wrapped(str(duel.objective), Rect2(40,99,944,36), 18, TEXT, 1)
	var left_rect := Rect2(36,148,464,342)
	var right_rect := Rect2(524,148,464,342)
	_draw_comparison_frame(left_rect, duel.left_texture, str(duel.left_label), "VIEW A")
	_draw_comparison_frame(right_rect, duel.right_texture, str(duel.right_label), "VIEW B")
	draw_rect(Rect2(36,507,952,1), Color("#34434c"))
	var note := duel_credit if duel_credit else "Choose the matching take when the dot enters the green zone."
	if not bool(duel.left_supplied) or not bool(duel.right_supplied):
		note = "Waiting for a camera frame."
	_draw_text(note, Vector2(40,537), 12, MUTED)
	_draw_text("REHEARSAL" if bool(model.rehearsal_mode) else "WATCH THE MARK", Vector2(794,537), 11, accent)

func _draw_comparison_frame(rect: Rect2, texture: Texture2D, label: String, view_tag: String) -> void:
	_round_rect(rect, SURFACE, 10)
	_draw_text(view_tag, Vector2(rect.position.x+18,rect.position.y+25), 10, MUTED)
	_draw_text(label, Vector2(rect.position.x+18,rect.position.y+53), 17, TEXT)
	var viewport := Rect2(rect.position+Vector2(16,67), Vector2(rect.size.x-32,rect.size.y-83))
	_round_rect(viewport, Color("#091017"), 6)
	if texture == null:
		_draw_text("NO FRAME SUPPLIED", Vector2(viewport.position.x+20,viewport.position.y+viewport.size.y*.53), 14, MUTED)
		return
	_draw_fit_texture(texture, viewport.grow(-6))

func _draw_fit_texture(texture: Texture2D, area: Rect2) -> void:
	var source_size := texture.get_size()
	if source_size.x <= 0. or source_size.y <= 0.: return
	var scale := minf(area.size.x/source_size.x, area.size.y/source_size.y)
	var fit_size := source_size*scale
	var fit_rect := Rect2(area.position+(area.size-fit_size)*.5,fit_size)
	draw_texture_rect(texture,fit_rect,false)

func _draw_header(model: Dictionary, accent: Color) -> void:
	draw_rect(Rect2(0, 0, 1024, 86), Color("#111c25"))
	_draw_text("ZOO SHIFT", Vector2(36, 31), 13, MUTED)
	_draw_text(str(model.short), Vector2(36, 62), 24, TEXT)
	_draw_text("CONTEST  %02d / 04" % (TASKS.find(model.task)+1), Vector2(802, 29), 12, MUTED)
	_draw_text("ROUND  %02d / %02d" % [mini(model.turn+1, model.total), model.total], Vector2(802, 58), 17, accent)
	draw_rect(Rect2(36, 78, 952, 3), Color("#263641"))
	draw_rect(Rect2(36, 78, 952 * (float(model.turn)/float(model.total)), 3), accent)

func _draw_route(model: Dictionary, accent: Color) -> void:
	var labels := ["HOT POTATO", "DESK RAID", "SIGNAL JAM", "DEADLINE DUEL"]
	var x0 := 36.0
	for i in 4:
		var x := x0 + i * 240.0
		var current: bool = model.task == TASKS[i]
		_round_rect(Rect2(x, 96, 228, 45), SURFACE_2 if current else SURFACE, 6)
		var dot_radius := 5.0 + (sin(pulse*TAU/2.4)+1.)*1.1 if current else 5.0
		draw_circle(Vector2(x+17, 118), dot_radius, ACCENTS[i] if current else Color("#53636a"))
		_draw_text(labels[i], Vector2(x+31, 123), 12, TEXT if current else MUTED)

func _draw_objective(model: Dictionary, accent: Color) -> void:
	var r := Rect2(36, 156, 600, 247)
	_round_rect(r, SURFACE, 10)
	_draw_text("CURRENT OBJECTIVE", Vector2(58, 184), 12, MUTED)
	_draw_text(str(model.variant).to_upper(), Vector2(58, 217), 18, accent)
	var objective := str(model.objective)
	_draw_wrapped(objective, Rect2(58, 236, 548, 57), 16, TEXT, 2)
	_draw_text("TASK ORDER", Vector2(58, 319), 11, MUTED)
	var ordered: Array = model.ordered
	if ordered.is_empty():
		_draw_text(_task_sequence_text(str(model.task), int(model.turn)), Vector2(58, 350), 14, TEXT)
	else:
		var shapes := ["●", "×", "■", "◆"]
		for i in mini(ordered.size(), 8):
			var n := int(ordered[i])
			var sym: String = shapes[n] if n >= 0 and n < shapes.size() else "·"
			_draw_text("%02d  %s" % [i+1, sym], Vector2(58 + (i%4)*124, 350 + (i/4)*28), 17, accent)
	_draw_task_badge(model, Rect2(58, 370, 548, 22), accent)

func _task_sequence_text(task: String, turn: int) -> String:
	match task:
		"Hot Potato Pipeline": return "LIVE DEVICE  →  REVISION-BOUND BUILD  →  RECIPIENT CHECK"
		"Desk Raid": return "CAMERA RIG PAIR  →  SHARED WORKSTATION  →  VERIFIED CUE"
		"Signal Jam": return "FOX MARKS ORDER  →  HIDE THE DECK  →  RECEIVER RECALL"
		"Deadline Duel": return "FICTIONAL MAIL REPLIES  →  CAMERA DEMOS"
	return "Step %d" % (turn+1)

func _draw_task_badge(model: Dictionary, r: Rect2, accent: Color) -> void:
	if model.station_options is Dictionary and not model.station_options.is_empty():
		var opts:Dictionary=model.station_options
		_round_rect(r, Color("#23362f"), 5)
		_draw_text("A [%s]   B [%s]"%[" · ".join(opts.get("a",[]))," · ".join(opts.get("b",[]))], Vector2(r.position.x+9, r.position.y+16), 10, GOOD)
	elif bool(model.rehearsal_mode):
		_round_rect(r, Color("#3c3323"), 5)
		_draw_text("PRACTICE REHEARSAL · NO PRODUCTION RECEIPTS OR POINTS", Vector2(r.position.x+9, r.position.y+16), 10, Color("#f0d184"))
	elif model.task == "Deadline Duel":
		_round_rect(r, Color("#302a3f"), 5)
		_draw_text("GAME LANE · " + str(model.fictional_mail), Vector2(r.position.x+9, r.position.y+16), 11, Color("#dbceff"))
	elif model.task == "Desk Raid":
		_round_rect(r, Color("#23362f"), 5)
		var rig_done := not str(model.objective).begins_with("Rig the shot")
		_draw_text("TWO SEATS · " + ("RIGS MATCHED · WORKSTATION OPEN" if rig_done else "PAIR THE CAMERA RIGS"), Vector2(r.position.x+9, r.position.y+16), 11, GOOD)
	else:
		_round_rect(r, Color("#1d303c"), 5)
		_draw_text("LOCAL FIXTURE · NO EXTERNAL SUBMISSION", Vector2(r.position.x+9, r.position.y+16), 11, MUTED)

func _draw_identity(model: Dictionary, accent: Color) -> void:
	var r := Rect2(654, 156, 334, 247)
	_round_rect(r, SURFACE, 10)
	_draw_text("HANDOFF / OWNERSHIP", Vector2(676, 184), 12, MUTED)
	var before := str(model.owner_before)
	var after := str(model.owner_after)
	_draw_text("BEFORE", Vector2(676, 216), 10, MUTED)
	_draw_text(before, Vector2(676, 244), 20, TEXT)
	_draw_text("→", Vector2(785, 244), 20, accent)
	_draw_text("AFTER", Vector2(831, 216), 10, MUTED)
	_draw_text(after, Vector2(831, 244), 20, TEXT)
	var transfer := "TRANSFER IN MOTION" if model.handoff_active else "CURRENT HOLDER: " + after.to_upper()
	_round_rect(Rect2(676, 263, 290, 27), Color("#23362f") if not model.handoff_active else Color("#443b29"), 5)
	_draw_text(transfer, Vector2(686, 282), 11, GOOD if not model.handoff_active else Color("#f0d184"))
	if model.task == "Deadline Duel":
		_draw_text(str(model.local_gnus), Vector2(676, 321), 11, Color("#80c9ff"))
		_draw_wrapped("Separate local workbench. This game does not read or send its mail.", Rect2(676, 339, 282, 46), 12, MUTED, 2)
	else:
		_draw_text("CURRENT HOLDER / ROLE", Vector2(676, 321), 11, MUTED)
		_draw_text(str(model.owner_current).to_upper(), Vector2(676, 348), 15, accent)

func _draw_timing(model: Dictionary, accent: Color) -> void:
	var r := Rect2(36, 419, 600, 94)
	_round_rect(r, SURFACE, 8)
	_draw_text("TIMING GATE", Vector2(56, 445), 11, MUTED)
	var x := 56.0
	var w := 552.0
	_round_rect(Rect2(x, 461, w, 11), Color("#34434c"), 5)
	var gate_w := w * float(model.gate) * 2.0
	var gate_x := x + w * float(model.target)
	_round_rect(Rect2(clampf(gate_x-gate_w/2, x, x+w-gate_w), 461, gate_w, 11), Color("#365845"), 5)
	_round_rect(Rect2(x+w*float(model.marker)-2, 455, 4, 23), accent, 2)
	_draw_text("%02d SEC" % int(ceil(model.seconds)), Vector2(56, 497), 12, TEXT)
	var cooldown := float(model.cooldown)
	_draw_text("PAIR WINDOW %.1f S" % cooldown if cooldown > 0. else "PAIR WINDOW READY", Vector2(174, 497), 12, MUTED)
	if model.waiting:
		_draw_text("WAITING FOR CONFIRMATION", Vector2(413, 497), 11, accent)

func _draw_status(model: Dictionary, accent: Color) -> void:
	var r := Rect2(654, 419, 334, 94)
	_round_rect(r, SURFACE, 8)
	_draw_text("PRACTICE REHEARSAL · NO PRODUCTION RECEIPTS / POINTS" if bool(model.rehearsal_mode) else "RESULT TRACKING", Vector2(676, 445), 10 if bool(model.rehearsal_mode) else 11, Color("#f0d184") if bool(model.rehearsal_mode) else MUTED)
	var submission := "SUBMITTED" if model.submission else "NOT SUBMITTED"
	var delivery := "DELIVERED" if model.delivery else "DELIVERY PENDING"
	var ack := "ACKNOWLEDGED" if model.acknowledgment else "ACK PENDING"
	_draw_text(submission, Vector2(676, 472), 12, accent if model.submission else MUTED)
	_draw_text(delivery, Vector2(676, 492), 11, GOOD if model.delivery else MUTED)
	_draw_text(ack, Vector2(834, 492), 11, GOOD if model.acknowledgment else MUTED)
	if bool(model.rehearsal_mode) and model.practice_cue is Dictionary and not model.practice_cue.is_empty():
		var cue:Dictionary=model.practice_cue
		_draw_text("PRACTICE CUE %s · %s · %s"%[cue.get("cue","?"),cue.get("revision","?"),cue.get("slip","?")], Vector2(676, 512), 10, Color("#f0d184"))
	if has_live_views:
		_draw_live_pair(Rect2(654, 523, 334, 49))
	else:
		_draw_text("LOCAL TASK VIEW · " + str(state.get("source", "PRACTICE")), Vector2(654, 552), 10, MUTED)

func _draw_live_pair(area: Rect2) -> void:
	var gap := 8.0
	var pane_w := (area.size.x-gap)/2.0
	var left := Rect2(area.position, Vector2(pane_w, area.size.y))
	var right := Rect2(Vector2(area.position.x+pane_w+gap, area.position.y), Vector2(pane_w, area.size.y))
	_draw_feed(left, live_view_a, live_label_a)
	_draw_feed(right, live_view_b, live_label_b)

func _draw_feed(r: Rect2, texture: Texture2D, label: String) -> void:
	_round_rect(r, Color("#1b2933"), 4)
	if texture != null:
		var image_rect := Rect2(r.position, Vector2(r.size.x, r.size.y-17))
		draw_texture_rect(texture, image_rect, false)
	_draw_text(label.to_upper(), Vector2(r.position.x+5, r.end.y-4), 9, TEXT)

func _draw_text(value: String, pos: Vector2, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font: draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _round_rect(r: Rect2, color: Color, radius: float) -> void:
	var rr := minf(radius, minf(r.size.x, r.size.y)*.5)
	draw_rect(Rect2(r.position.x+rr, r.position.y, r.size.x-2*rr, r.size.y), color)
	draw_rect(Rect2(r.position.x, r.position.y+rr, rr, r.size.y-2*rr), color)
	draw_rect(Rect2(r.end.x-rr, r.position.y+rr, rr, r.size.y-2*rr), color)
	for corner in [Vector2(r.position.x+rr,r.position.y+rr),Vector2(r.end.x-rr,r.position.y+rr),Vector2(r.end.x-rr,r.end.y-rr),Vector2(r.position.x+rr,r.end.y-rr)]:
		draw_circle(corner, rr, color)

func _draw_wrapped(value: String, rect: Rect2, size: int, color: Color, max_lines: int) -> void:
	var words := value.split(" ", false)
	var lines: Array[String] = []
	var line := ""
	var font := ThemeDB.fallback_font
	for word in words:
		var attempt := word if line.is_empty() else line + " " + word
		if font and font.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > rect.size.x and not line.is_empty():
			lines.append(line)
			line = word
		else:
			line = attempt
	if not line.is_empty(): lines.append(line)
	for i in mini(lines.size(), max_lines):
		_draw_text(lines[i], Vector2(rect.position.x, rect.position.y+size+i*(size+4)), size, color)
