extends SceneTree
## Silent checks for the proposal-only optional co-op teammate.
const Session = preload("res://floor/session.gd")
const SoloPartner = preload("res://floor/solo_partner.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run()

func check(name: String, condition: bool) -> void:
	checks += 1
	if not condition: failures.append(name)

func _run() -> void:
	var s = Session.new()
	s.setup("director-cut", 901)
	var partner = SoloPartner.new()
	var initial_scene: String = s.scene
	var initial_events: int = s.new_event
	check("disabled_by_default", partner.propose(s).is_empty())
	partner.set_enabled(true)
	var invite := partner.propose(s)
	check("invitation_ack_is_offered", invite.get("action_id", "") == "agree")
	check("proposal_is_choice_backed", _has_choice(s, invite))
	check("proposal_requires_player_confirmation", invite.get("requires_player_confirmation", false))
	check("proposal_does_not_dispatch", s.scene == initial_scene and s.new_event == initial_events and s.history.is_empty())
	check("fresh_proposal_is_current", partner.is_current(s, invite))
	s.message("unrelated public event")
	check("stale_proposal_rejected", not partner.is_current(s, invite))

	s.jump("read-back")
	var greeting := partner.propose(s)
	check("named_greeting_proposed", greeting.get("action_id", "") == "wave" and _has_choice(s, greeting))
	s.jump("pass")
	s.owner = partner.seat
	var handoff := partner.propose(s)
	check("pass_proposed_for_partner_owner", handoff.get("action_id", "") == "hand-over" and _has_choice(s, handoff))
	check("handoff_is_only_a_proposal", s.handover_count == 0 and s.owner == partner.seat)
	s.jump("last")
	var bow := partner.propose(s)
	check("named_closing_gesture_proposed", bow.get("action_id", "") == "bow")

	s.jump("witness")
	s.live_a = false
	s.live_b = true
	s.proof_b = 12
	s.feed_frame_b = 13
	s.witness = 39
	check("confirmation_waits_for_visible_target", partner.propose(s).is_empty())
	s.witness = 40
	var confirmation := partner.propose(s)
	check("confirmation_requires_visible_evidence", confirmation.get("action_id", "") == "confirm" and _has_choice(s, confirmation))

	s.setup("zoo-shift", 902)
	s.shift.start(s, 2)
	s.shift.handoff_owner = partner.seat
	s.jump("conceal")
	var received := partner.propose(s)
	check("zoo_receipt_ack_proposed", received.get("action_id", "") == "receiver" and _has_choice(s, received))
	s.jump("answer")
	check("hidden_sequence_answer_never_automated", partner.propose(s).is_empty())
	s.shift.start(s, 3)
	check("global_inspect_command_not_shadowed", partner.propose(s).is_empty())

	s.setup("stage", 903)
	check("open_studio_has_no_unsolicited_teammate_action", partner.propose(s).is_empty())
	partner.set_enabled(false)
	check("disabled_again_returns_no_proposal", partner.propose(s).is_empty())
	print("SOLO_PARTNER_CHECK checks=%d failures=%s" % [checks, JSON.stringify(failures)])
	quit(0 if failures.is_empty() else 1)

func _has_choice(session, proposal: Dictionary) -> bool:
	if proposal.is_empty(): return false
	for choice in session.choices():
		if choice is Array and choice.size() >= 2 and str(choice[0]) == str(proposal.get("action_id", "")):
			return str(choice[1]) == str(proposal.get("label", ""))
	return false
