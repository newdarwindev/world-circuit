extends SceneTree
## Synthetic cue turns only. The in-memory fixture records requests and delivers
## acknowledgements in the order chosen by the test.

const Router = preload("res://floor/voice_router.gd")
const Desk = preload("res://floor/cue_desk.gd")
const Workstation = preload("res://floor/workstation.gd")
var checks: Array = []
var failures: Array = []


class Fixture extends RefCounted:
	signal event(kind: String, data: Dictionary)
	signal failed(reason: String)
	signal appeared

	var pid := 1
	var online := true
	var requests: Array = []
	var edits: Array = []

	func action(op: String, item: Dictionary) -> bool:
		match op:
			"fixture_command": requests.append(item.duplicate())
			"paper_action": edits.append(item.duplicate(true))
			_: return false
		return true

	func acknowledge(view: int) -> void:
		var item: Dictionary = edits.back().duplicate(true)
		item.requestId = "test-%d" % view
		event.emit("paper.action", item)
		event.emit("paper.result", {"action": "advance_to", "requestId": item.requestId,
			"view_revision": view, "result": {"accepted": true}})

	func present(view: int, seconds: int, revision: String) -> void:
		event.emit("paper.state", {"state": {"fixture": "PB-01", "source": "synthetic / offline",
			"view_revision": view, "time_seconds": seconds, "mode": "Paused",
			"visible_fixture_text": revision, "caption": "Discard R19" if seconds == 315 else ""}})


class Room extends RefCounted:
	var browser := Fixture.new()
	var seat := Workstation.new()
	var cues := Desk.new()
	var running := true
	var live_time := 0.0
	var paper := {}
	var _linked := false
	var ledger := {"playback": false}
	var s := {"mode": "stage", "scene": "studio", "owner": 0, "paused": false,
		"handover_count": 0, "cast": ["lion", "eagle"], "replaying": false,
		"act": "", "flags": {}, "visit": 1, "shift": {"turn": 0}}
	var focus_seat := 0
	var control_mode := 2
	var operator_seat := 0
	var coop := 1
	var speech_target := 0
	var demo := false
	var panel := "palette"
	var pending_confirm := ""
	var performed: Array = []

	func _init() -> void:
		seat.setup(self)
		browser.present(1, 0, "R17")
		seat.writers.setup(true, 1)

	func route() -> String:
		return "stean"

	func private_active() -> bool:
		return false

	func notice(_message: String, _duration: float = 2.8) -> void:
		pass

	func _allowed(id: String, who: int, source: String) -> bool:
		return who in [0, 1] and source == "voice" and (id != "work-input" or seat.writers.ready(who))

	func from_seat(id: String, who: int) -> bool:
		performed.append([id, who])
		return true


func _initialize() -> void:
	if not (_target_turns() and _confirmations() and _fixture_turns() and _interruptions() and _paper_turns()):
		failures.append("cue test interrupted")
	print(JSON.stringify({"schema": "world-circuit-cue-guard/1", "checks": checks,
		"failures": failures, "microphone_used": false, "in_memory_fixture": true}))
	quit(0 if failures.is_empty() else 1)


func _target_turns() -> bool:
	var r := Router.new()
	_check(not r.switch_category("apply", 90).ok, "a category needs a live focus")
	r.set_focus(0, "deck", false, 100, 1)
	r.switch_category("show", 110)
	_check(not r.resolve_phrase("target pass the deck", "typed", 115).ok,
		"explicit target cannot become a different command")
	_check(r.resolve_phrase("target paper", "typed", 120).get("action") == "show",
		"valid retry completes the displayed category")
	r.switch_category("show", 121)
	_check(r.resolve_phrase("pause", "typed", 122).get("action") == "transport" and
		not r.resolve_phrase("target paper", "typed", 123).ok, "a complete cue replaces a category")
	r.switch_category("apply", 130)
	r.set_focus(1, "deck", false, 135, 1)
	_check(not r.resolve_intent("target", "amber", "recognizer", 140).ok,
		"handoff retires the previous category even at the same revision")
	r.switch_category("discard", 150)
	r.set_focus(1, "deck", false, 155, 2)
	_check(not r.resolve_phrase("target draft", "typed", 160).ok, "new revision retires a category")
	r.bind_seat_station(0, "screen-a")
	r.switch_category("restore", 170)
	r.set_mode("seat", 0)
	_check(not r.resolve_intent("target", "blue", "palette", 175).ok,
		"routing mode change cannot retarget a pending edit")
	r.set_mode("named")
	r.bind_named_target("lion", 0, "screen-a")
	r.switch_category("show", 180)
	r.bind_named_target("lion", 1, "screen-b")
	_check(not r.resolve_phrase("target lion", "typed", 185).ok, "a rebound name needs a fresh action")
	_check(not r.resolve_phrase("show tiger", "typed", 190).ok and r.snapshot().pending_route.is_empty(),
		"an absent animal cannot be substituted")
	_check(not r.resolve_intent("close", "feed-a", "recognizer", 195).ok,
		"missing screen cannot be sent to a different station")
	r.switch_category("show", 196)
	_check(not r.resolve_intent("target", "tiger", "recognizer", 197).ok and
		r.resolve_phrase("target lion", "typed", 198).get("seat") == 1,
		"a valid choice still works after an unavailable animal")
	r.switch_category("gesture", 199)
	_check(r.resolve_intent("target", "bow", "palette", 200).status == "need-station" and
		r.snapshot().category.is_empty() and r.resolve_phrase("target lion", "typed", 201).target == "bow",
		"category selection hands off to exactly one station prompt")
	_check(r.resolve_phrase("wave", "typed", 210).status == "need-station" and
		not r.resolve_phrase("target lion", "typed", 205).ok, "station choice cannot predate its prompt")
	r.resolve_phrase("bow", "typed", 220)
	r.set_focus(1, "screen-b", false, 225, 2)
	_check(not r.resolve_intent("target", "lion", "palette", 230).ok,
		"station change retires a pending named cue")
	r.resolve_phrase("wave", "typed", 240)
	_check(not r.switch_category("unknown", 250).ok and not r.resolve_phrase("target lion", "typed", 260).ok,
		"an invalid category cannot leave a previous station prompt armed")
	r.set_mode("seat", 0)
	r.switch_category("show", 270)
	_check(not r.resolve_phrase("target lion", "typed", 280).ok and
		r.resolve_intent("target", "paper", "palette", 290).get("seat") == 0,
		"wrong-seat rejection keeps the original seat's menu usable")
	_check(not r.set_focus(2, "deck", false, 300).ok and not r.resolve_phrase("wave", "typed", 310).ok,
		"invalid focus cannot fall back to the previous seat")
	return true


func _confirmations() -> bool:
	var r := Router.new()
	r.set_focus(0, "deck", true, 100, 1)
	var first := r.resolve_phrase("apply amber", "typed", 120)
	_check(not r.confirm(first.ticket, true, 110).ok, "confirmation cannot predate its prompt")
	var handoff := r.resolve_phrase("pass the deck", "typed", 130)
	r.set_focus(1, "deck", true, 140, 1)
	r.set_focus(0, "deck", true, 150, 1)
	_check(not r.confirm(handoff.ticket, true, 160).ok, "returning the deck cannot revive a ticket")
	var expired := r.resolve_phrase("discard draft", "typed", 170)
	r.set_focus(0, "deck", true, 4200, 1)
	_check(not r.confirm(expired.ticket, true, 4210).ok, "focus refresh after a gap cannot revive a ticket")
	var replaced := r.resolve_phrase("restore blue", "typed", 4220)
	var last := r.resolve_phrase("apply amber", "typed", 4230)
	r.set_focus(0, "deck", true, 4240, 1)
	_check(not r.confirm(replaced.ticket, true, 4250).ok and r.confirm(last.ticket, true, 4260).ok and
		not r.confirm(last.ticket, true, 4270).ok, "only the latest ticket survives refresh and is single use")
	return true


func _fixture_turns() -> bool:
	var room := Room.new()
	var desk := room.cues
	_check(desk.phrase(room, "wave") and not desk.phrase(room, "bow") and
		room.browser.requests.size() == 1, "overlapping requests leave the first in flight")
	var nonce := desk.next_request
	_check(not desk.echo(room, "bow", nonce) and not desk.echo(room, "wave", nonce + 1) and
		desk.echo(room, "wave", nonce) and not desk.echo(room, "wave", nonce) and
		room.performed == [["wave", 0]], "only one matching fixture receipt performs the cue")
	desk.capture(room)
	room.s.handover_count += 2
	_check(not desk.recognizer(room, "gesture", "bow"), "a captured cue cannot cross a handoff and return")
	_check(desk.phrase(room, "bow"), "a fresh cue can follow the handoff")
	room.browser.present(2, 0, "R17")
	_check(not desk.echo(room, "bow", desk.next_request), "view revisions retire in-flight requests")
	_check(desk.phrase(room, "wave"), "a fresh cue can follow a view revision")
	room.ledger.playback = true
	_check(not desk.echo(room, "wave", desk.next_request) and not desk.phrase(room, "bow"),
		"playback retires live requests and declines new ones")
	room.ledger.playback = false
	room.s.replaying = true
	_check(not desk.phrase(room, "wave") and room.browser.requests.size() == 3,
		"replay cannot send fixture commands")
	room.s.replaying = false
	room.speech_target = 1
	room.seat.season = 2
	room.s.owner = 1
	_check(desk.phrase(room, "pass the deck") and desk.button(room, "pick-eagle") and
		not desk.decision(room, true, 0) and desk.pending.get("seat", -1) == 1 and
		room.browser.requests.size() == 3,
		"seat A cannot authorize a scored cue addressed to B")
	_check(desk.decision(room, true, 1) and not desk.decision(room, true, 1) and
		desk.echo(room, "hand-over", desk.next_request) and room.browser.requests.size() == 4 and
		room.performed == [["wave", 0], ["hand-over", 1]], "B authorizes once and receives the handoff")
	room.seat.free()
	return true


func _interruptions() -> bool:
	var room := Room.new()
	var desk := room.cues
	desk.capture(room)
	_check(desk.recognizer(room, "gesture", "wave") and desk.echo(room, "wave", desk.next_request),
		"one recognized action completes")
	_check(not desk.recognizer(room, "gesture", "wave") and room.browser.requests.size() == 1,
		"a duplicate recognizer result cannot start a second request")
	desk.reset(room)
	desk.capture(room)
	_check(desk.phrase(room, "gesture") and not desk.recognizer(room, "target", "bow") and
		desk.category == "gesture", "a late target cannot answer a newer prompt")
	desk.reset(room)
	desk.capture(room)
	desk.cancel(room)
	_check(not desk.recognizer(room, "gesture", "bow"), "leaving a prompt also cancels recognition")
	desk.phrase(room, "gesture")
	desk.capture(room)
	desk.clock_step(room, desk.until + 1)
	_check(not desk.recognizer(room, "gesture", "bow") and desk.waiting.is_empty(),
		"a result from an expired prompt cannot become a standalone action")
	desk.reset(room)
	desk.capture(room)
	room.s.visit += 1
	_check(not desk.recognizer(room, "gesture", "bow"), "revisiting a scene retires its previous cue")
	desk.reset(room)
	room.s.mode = "zoo-shift"
	desk.capture(room)
	room.s.shift.turn += 1
	_check(not desk.recognizer(room, "gesture", "bow"), "a target cannot move to the next turn")
	desk.reset(room)
	room.s.mode = "stage"
	_check(desk.phrase(room, "bow"), "a cue can wait for the player")
	room.s.act = "beads"
	_check(not desk.echo(room, "bow", desk.next_request) and room.performed == [["wave", 0]],
		"a late acknowledgement cannot interrupt a quiet moment")
	room.s.act = ""
	room.s.paused = true
	_check(desk.button(room, "group-transport") and not desk.button(room, "pick-pause") and
		desk.waiting.is_empty() and room.panel == "palette", "repeated pause returns to usable controls")
	room.s.paused = false
	desk.button(room, "type")
	desk.typed = "wave"
	room.focus_seat = 1
	_check(not desk.button(room, "send") and desk.typed.is_empty() and room.panel == "palette" and
		desk.waiting.is_empty(), "a typed draft cannot move to another seat")
	desk.reset(room)
	_check(desk.phrase(room, "bow"), "the active player receives the cue")
	room.browser.pid += 1
	_check(not desk.echo(room, "bow", desk.next_request), "a restarted player cannot acknowledge an old cue")
	room.seat.free()
	return true


func _paper_turns() -> bool:
	var room := Room.new()
	var desk := room.cues
	var fixture := room.browser
	var writers := room.seat.writers
	room.speech_target = 1
	desk.capture(room)
	_check(desk.recognizer(room, "apply", "amber") and desk.button(room, "pick-eagle") and
		fixture.edits.is_empty() and fixture.requests == [{"id": "apply-18", "nonce": desk.next_request}],
		"named edit waits for the fixture")
	var first := desk.next_request
	_check(not desk.echo(room, "restore-17", first), "a conflicting receipt cannot edit Paper Bay")
	fixture.event.emit("fixture.command", fixture.requests[0])
	fixture.event.emit("fixture.command", fixture.requests[0])
	_check(fixture.edits.size() == 1 and room.seat.request == 150 and room.focus_seat == 0 and
		writers.pending.get("actor") == 1, "only Eagle submits the named edit while Lion stays focused")
	fixture.acknowledge(2)
	_check(writers.accepted == 0 and room.seat.last_confirmed == 0, "a result alone cannot credit a writer")
	fixture.present(2, 150, "R18")
	_check(writers.last_actor == 1 and writers.seen == [1, 2] and writers.accepted == 1,
		"the matching view credits seat B exactly once")
	room.speech_target = 0
	room.focus_seat = 1
	_check(not desk.phrase(room, "apply amber") and desk.reason == "forward-only" and
		fixture.requests.size() == 1, "duplicate edit never leaves the desk")
	_check(desk.phrase(room, "discard draft"), "current writer can request discard")
	var old := desk.next_request
	room.s.handover_count += 1
	room.focus_seat = 0
	_check(not desk.echo(room, "discard-19", old) and not desk.phrase(room, "discard draft") and
		fixture.edits.size() == 1, "handoff drops the old request and the next writer needs a current view")
	_check(writers.refresh(0) and desk.phrase(room, "discard draft") and
		not desk.echo(room, "discard-19", old) and desk.echo(room, "discard-19", desk.next_request),
		"the new writer needs a fresh receipt for the same action")
	fixture.acknowledge(3)
	fixture.present(3, 315, "R18")
	_check(writers.last_actor == 0 and writers.accepted == 2, "seat A receives the second edit")
	room.seat.season = 2
	_check(desk.phrase(room, "restore blue") and not desk.decision(room, true, 0) and
		desk.reason == "scored-seek" and fixture.requests.size() == 3,
		"confirmation cannot bypass a scored timeline")
	room.seat.season = 0
	_check(desk.phrase(room, "restore blue") and desk.echo(room, "restore-17", desk.next_request),
		"rehearsal allows a fresh restore")
	fixture.acknowledge(4)
	fixture.present(4, 440, "R17")
	_check(room.seat.revision_ledger == [0, 150, 315, 440] and writers.accepted == 3,
		"Paper Bay confirms the three requested marks")
	room.seat.free()
	return true


func _check(passed: bool, name: String) -> void:
	checks.append({"name": name, "ok": passed})
	if not passed:
		failures.append(name)
		push_error(name)
