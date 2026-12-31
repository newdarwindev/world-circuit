extends SceneTree
## Keep Room off the tree so it starts no devices or services. Exercise
## the actual control strip, measured hit boxes, dispatch and in-memory ledger.
const Room := preload("res://floor/room.gd")

class Strip extends "res://floor/switcher.gd":
	var labels: Array[String] = []

	func _picture(_area: Rect2) -> void:
		pass # The 3D studio is not needed by the controls.

	func txt(value: String, x: float, y: float, sz: int, color: Color = FOAM,
			heavy: bool = false, w: float = -1., align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
		if w < 0. or length_of(value, sz, heavy) <= w: labels.append(value)
		super.txt(value, x, y, sz, color, heavy, w, align)

var room := Room.new()
var hud := Strip.new()
var failures: Array[String] = []
var checks := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _show() -> void:
	hud.labels.clear()
	hud.queue_redraw()
	await process_frame
	await process_frame

func _open(mode: String, practice := false) -> void:
	room.s.setup(mode, 192)
	if practice: room.s.shift.set_rehearsal_mode(true)
	room.ledger.begin(room.s, not practice)
	room.activity = mode

func _press(id: String) -> bool:
	for target in hud.targets:
		if target.id == id:
			var point: Vector2 = target.r.get_center()
			return hud.hit(point) == id and room.command(id, hud.seat_for(point))
	return false

func _advance_to_green() -> void:
	for frame in 100:
		if room.s.shift.on_mark(): return
		room.ledger.advance(room.s, .05)

func _finish_pass() -> void:
	for frame in 180:
		if not room.s.blocked(): return
		room.ledger.advance(room.s, room.ledger.STEP)

func _run() -> void:
	room.verification = true
	room.running = true
	room.hud = hud
	hud.room = room
	hud.size = Vector2(1280, 720)
	root.add_child(hud)
	_open("zoo-shift")
	for button in ["settings", "co-op", "partner", "back", "pipeline"]:
		await _show()
		check("control " + button, _press(button))
	await _pipeline()
	await _duel()
	await _confirm()
	await _refuse()
	print("PARTNER_ROOM checks=%d failures=%s" % [checks, JSON.stringify(failures)])
	hud.free()
	# Release the nodes that Room._ready normally parents.
	for node in [room.kit.lens, room.kit.sun, room.kit.rim, room.kit, room.salon,
			room.ensemble, room.deck, room.cards, room.scribe, room.feeds[0], room.feeds[1],
			room.browser, room.portrait_phone, room.board, room.return_lens, room.monitor,
			room.call, room.wall_plane, room.seat, room.screens.movie, room.screens.stream,
			room.screens.arcade, room.screens.screening, room.screens, room.voice, room.speech]:
		node.free()
	room.free()
	quit(0 if failures.is_empty() else 1)

func _pipeline() -> void:
	await _show()
	check("role visible", "Lion   ·   Pass on green" in hud.labels)
	check("player controls", hud.rows == ["hand-over", "show-screen"])
	_advance_to_green()
	await _show()
	check("catch visible", "Lion   ·   Ready to catch" in hud.labels)
	check("no automatic pass", not room.command("assist-hand-over") and room.s.score == 0
		and room.ledger.record.events.size() == 1 and room.s.handover_count == 0)
	check("player passes", _press("hand-over") and room.s.score == 100)
	await _show()
	check("in flight", not "Lion   ·   Ready to catch" in hud.labels)
	_finish_pass()
	await _show()
	check("new receiver", "Owl   ·   Pass build on green" in hud.labels)
	for attempt in 3: check("early pass %d" % attempt, not _press("hand-over"))
	await _show()
	check("loss", room.s.scene == "retry" and hud.rows == ["try", "jobs"]
		and not "Owl   ·   Pass build on green" in hud.labels and room.s.score == 100)
	check("retry", _press("try") and room.s.shift.turn == 1)
	_open("zoo-shift", true)
	check("practice", room.command("pipeline"))
	await _show()
	check("practice refuses mistimed pass", hud.rows[0] == "coach-pass" and not _press("coach-pass") and room.s.errors == 0)
	_advance_to_green()
	await _show()
	for source in ["queue", "fixture", "demo"]:
		check("practice rejects " + source, not room.command("coach-pass", 0, source))
	room.panel = "settings"
	check("practice hidden by settings", not room.command("coach-pass"))
	room.panel = ""
	room._linked = true
	check("practice linked", not room.command("coach-pass"))
	room._linked = false
	check("practice still waiting", not room.s.blocked() and room.s.score == 0 and room.s.history.size() == 1)
	check("practice player confirms", "Lion   ·   Ready to catch" in hud.labels and _press("coach-pass")
		and room.s.blocked() and room.ledger.record.events.is_empty())
	check("practice duplicate", not _press("coach-pass") and room.s.history.size() == 2)

func _duel() -> void:
	hud.size = Vector2(390, 844)
	_open("zoo-shift")
	await _show()
	check("deadline", _press("deadline"))
	await _show()
	check("slip cue fits portrait", "Bear   ·   Check the slip first" in hud.labels)
	check("manual choices", hud.rows == ["stamp", "withhold", "inspect"])
	_advance_to_green()
	await _show()
	check("timing cue fits portrait", "Bear   ·   Stamp only if true" in hud.labels)
	for action in ["stamp", "withhold", "demo-a", "demo-b", "inspect"]:
		check("no partner " + action, not room.command("assist-" + action))
	check("no duel result", room.s.score == 0 and room.ledger.record.events.size() == 1)
	for frame in 470: room.ledger.advance(room.s, .1)
	await _show()
	check("deadline expires", room.s.scene == "retry" and hud.rows == ["try", "jobs"]
		and room.s.score == 0 and not "Bear   ·   Stamp only if true" in hud.labels)

func _confirm() -> void:
	_open("zoo-shift")
	check("caller", room.command("signal"))
	for frame in 34: room.ledger.advance(room.s, .1)
	check("pass", room.command("hand-over"))
	_finish_pass()
	await _show()
	check("offer visible", hud.rows == ["receiver", "assist-receiver"] and room.s.scene == "conceal")
	room.s.message("A new game cue")
	check("old button refused", not _press("assist-receiver") and room.ledger.record.events.size() == 2)
	await _show()
	hud.number(hud.rows.find("assist-receiver"), 0)
	var event: Dictionary = room.ledger.record.events.back()
	check("one explicit confirmation", room.s.scene == "answer" and room.ledger.record.events.size() == 3
		and event.id == "receiver" and event.source == "solo-partner" and event.ok)
	check("no duplicate", not _press("assist-receiver") and room.ledger.record.events.size() == 3)
	await _show()
	check("only player can answer", hud.rows == ["s0", "s1", "s2", "s3"] and room.s.score == 0)

func _refuse() -> void:
	for reason in ["queue", "fixture", "demo", "panel", "pending", "interruption", "replay", "linked", "pause", "disabled", "reset"]:
		_open("director-cut")
		await _show()
		check("visible before " + reason, "assist-agree" in hud.rows)
		var source := "player"
		match reason:
			"queue", "fixture": source = reason
			"demo": room.demo = true
			"panel": room.panel = "settings"
			"pending": room.pending_confirm = "another choice"
			"interruption": room.seat.interruption = {"phase":"changed"}
			"replay": room.ledger.playback = true
			"linked": room._linked = true
			"pause": room.s.paused = true
			"disabled": room.teammate.set_enabled(false)
			"reset": _open("director-cut")
		check("reject " + reason, not room.command("assist-agree", 0, source)
			and room.ledger.record.events.is_empty() and room.s.scene == "invite" and not room.s.blocked())
		room.demo = false
		room.panel = ""
		room.pending_confirm = ""
		room.seat.interruption.clear()
		room._linked = false
		room.teammate.set_enabled(true)
