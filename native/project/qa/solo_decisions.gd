extends SceneTree
## Silent Session playthroughs. Only the test player submits choices.
const Session = preload("res://floor/session.gd")
const SoloPartner = preload("res://floor/solo_partner.gd")
var partner := SoloPartner.new()
var failures: Array[String] = []
var checks := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	_relay()
	_duel()
	_signal()
	_confirmations()
	print("SOLO_DECISIONS checks=%d failures=%s" % [checks, JSON.stringify(failures)])
	quit(0 if failures.is_empty() else 1)

func _settle(s) -> bool:
	for frame in 150:
		if not s.blocked(): return true
		s.advance(.05)
	return false

func _band(s, inside: bool) -> bool:
	for frame in 120:
		if s.shift.on_mark() == inside: return true
		s.advance(.05)
	return false

func _quiet(s) -> bool:
	return partner.intent(s).is_empty() and partner.propose(s).is_empty()

func _relay() -> void:
	var s := Session.new()
	s.setup("zoo-shift", 101)
	check("enter pipeline", s.handle("pipeline"))
	check("opt in required", _quiet(s))
	partner.set_enabled(true)
	check("pause", s.handle("pause") and _quiet(s) and s.handle("resume"))
	s.replaying = true
	check("replay", _quiet(s))
	s.replaying = false
	for turn in 4:
		var wait_text := "Pass on green" if turn % 2 == 0 else "Pass build on green"
		var catch_text := "Ready to catch" if turn % 2 == 0 else "Ready for the build"
		var before := s.history.size()
		check("wait %d" % turn, partner.intent(s) == wait_text and partner.propose(s).is_empty())
		check("catch %d" % turn, _band(s, true) and partner.intent(s) == catch_text)
		check("expired window %d" % turn, _band(s, false) and partner.intent(s) == wait_text)
		check("next window %d" % turn, _band(s, true) and partner.intent(s) == catch_text)
		check("player still owns pass %d" % turn, partner.propose(s).is_empty() and s.owner == 0
			and s.score == 100 * turn and s.history.size() == before and s.handover_count == turn)
		check("pass %d" % turn, s.handle("hand-over") and s.blocked() and _quiet(s) and _settle(s))
	check("four confirmed passes", s.scene == "break" and s.score == 400 and s.handover_count == 4 and _quiet(s))
	s.setup("zoo-shift", 101)
	check("no catch after reset", _quiet(s))
	s.shift.set_rehearsal_mode(true)
	check("practice keeps its own controls", s.handle("pipeline") and _band(s, true)
		and partner.intent(s) == "Ready to catch" and partner.propose(s).is_empty())
	for frame in 410: s.advance(.12)
	check("unattended practice times out", s.scene == "retry" and s.score == 0 and s.handover_count == 0 and _quiet(s))
	check("retry starts outside band", s.handle("try") and partner.intent(s) == "Pass on green")

func _duel() -> void:
	var s := Session.new()
	var slips := {}
	# Exercise both verdicts with identical coaching, then all three comparisons.
	for seed_number in range(201, 217):
		s.setup("zoo-shift", seed_number)
		check("enter duel", s.handle("deadline"))
		for turn in 6:
			var before := s.history.size()
			var score := s.score
			var wait_text: String = "Check the slip first" if turn < 3 else ["Compare angles", "Compare labels", "Watch for motion"][turn - 3]
			var ready_text := "Stamp only if true" if turn < 3 else "Pick a take now"
			check("public cue %d" % turn, s.shift.turn == turn and partner.intent(s) == wait_text)
			check("inspection remains manual", partner.propose(s).is_empty() and s.history.size() == before and s.handle("inspect"))
			check("timing only %d" % turn, _band(s, true) and partner.intent(s) == ready_text
				and partner.propose(s).is_empty() and s.score == score and s.history.size() == before + 1)
			# Test inputs come from the fixed public game fixtures, independently of the partner.
			var choice: String
			if turn < 3:
				var slip: String = s.shift.inspection().id
				slips[slip] = true
				choice = "stamp" if slip in ["F1", "F3", "X1"] else "withhold"
			else:
				choice = ["demo-a", "demo-b", "demo-a"][turn - 3]
			check("player decision %d" % turn, s.handle(choice) and _quiet(s) and _settle(s))
		check("six player submissions", s.scene == "break" and s.score == 675 and s.shift.stage_receipts.size() == 6)
		if slips.size() == 6: break
	check("all six slips", slips.size() == 6)
	check("timing hints made no proposals", partner.proposals == 0)

func _signal() -> void:
	var s := Session.new()
	s.setup("zoo-shift", 301)
	check("caller", s.handle("signal") and _quiet(s))
	for frame in 60: s.advance(.05)
	check("in flight", s.handle("hand-over") and _quiet(s) and _settle(s))
	var receipt := partner.propose(s)
	check("explicit receipt", s.owner == partner.seat and receipt.get("action_id") == "receiver" and partner.is_current(s, receipt))
	check("hidden signs", s.handle("receiver") and s.scene == "answer" and _quiet(s) and not partner.is_current(s, receipt))
	s.setup("zoo-shift", 301)
	check("same puzzle again", s.handle("signal") and s.handle("hand-over") and _settle(s))
	check("old receipt expired", not partner.is_current(s, receipt) and partner.is_current(s, partner.propose(s)))
	check("stop", s.handle("stop") and _quiet(s))

func _confirmations() -> void:
	var s := Session.new()
	var other := Session.new()
	s.setup("director-cut", 401)
	other.setup("director-cut", 401)
	var invite := partner.propose(s)
	check("no session", _quiet(null) and not partner.is_current(null, invite))
	partner.seat = 2
	check("invalid seat", _quiet(s) and not partner.is_current(s, invite))
	partner.seat = 1
	check("same counters, different session", not partner.is_current(other, invite))
	var replacement := partner.propose(other)
	check("replacement", partner.is_current(other, replacement) and not partner.is_current(other, invite))
	partner.set_enabled(false)
	partner.set_enabled(true)
	check("old suggestion stays cancelled", not partner.is_current(other, replacement))
	check("renewal does not revive old suggestion", partner.is_current(other, partner.propose(other)) and not partner.is_current(other, replacement))
	invite = partner.propose(s)
	var edits := {"seat":0, "source":"player", "requires_player_confirmation":false, "label":"Other action"}
	for field in edits:
		var edited := invite.duplicate()
		edited[field] = edits[field]
		check("changed " + field, not partner.is_current(s, edited))
	s.replaying = true
	check("replay cannot confirm", _quiet(s) and not partner.is_current(s, invite))
	s.replaying = false
	s.jump("feeds")
	check("open feeds", s.handle("retry"))
	s.observe(1, 1)
	check("cut", s.handle("close-a"))
	for frame in range(2, 41): s.observe(1, frame)
	check("still counting", _quiet(s))
	s.observe(1, 41)
	var proof := partner.propose(s)
	s.observe(1, 42)
	check("live frames preserve valid evidence", proof.get("action_id") == "confirm" and partner.is_current(s, proof))
	check("reset invalidates proof", s.handle("retry") and not partner.is_current(s, proof))
