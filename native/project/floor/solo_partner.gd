extends RefCounted
## Optional proposal-only teammate for a player-controlled fictional rehearsal.
## Never dispatches commands; the room owns confirmation and journaled handle().
const SCHEMA := "wc-solo-partner-proposal/1"
const SUPPORTED_MODES := ["director-cut", "zoo-shift"]

var enabled := false
var seat := 1
var proposals := 0

func set_enabled(value: bool) -> void:
	enabled = value

func propose(session) -> Dictionary:
	if not enabled or session == null or session.mode not in SUPPORTED_MODES:
		return {}
	if session.paused or session.blocked() or session.scene == "stopped":
		return {}
	var action_id := _candidate(session)
	if action_id.is_empty(): return {}
	var legal := _legal_choice(session, action_id)
	if legal.is_empty(): return {}
	proposals += 1
	return {"schema":SCHEMA, "action_id":action_id, "label":legal[1],
		"mode":session.mode, "scene":session.scene, "turn":_turn(session),
		"seat":seat, "state_token":_token(session), "source":"solo-partner",
		"requires_player_confirmation":true, "reason":_reason(session, action_id)}

func is_current(session, proposal: Dictionary) -> bool:
	if not enabled or session == null or proposal.get("schema", "") != SCHEMA:
		return false
	if session.paused or session.blocked() or session.scene == "stopped": return false
	if proposal.get("state_token", "") != _token(session): return false
	if str(proposal.get("action_id", "")) != _candidate(session): return false
	return not _legal_choice(session, str(proposal.get("action_id", ""))).is_empty()

func _candidate(session) -> String:
	if session.mode == "director-cut":
		match session.scene:
			"invite", "ask": return "agree" # fictional call acknowledgment
			"close-turn": return "switch-board" # return the shared turn
			"pass":
				if session.owner == seat: return "hand-over"
			"read-back": return "wave" # named greeting
			"last": return "bow" # named closing gesture
			"witness":
				if not session.live_a and session.live_b and session.proof_b >= 0 \
					and session.feed_frame_b > session.proof_b and session.witness >= 40:
					return "confirm" # observation counter is already satisfied
		return ""
	if session.mode == "zoo-shift":
		match session.scene:
			"conceal":
				if session.shift.handoff_owner == seat: return "receiver" # explicit receipt
		return ""
	return ""

func _legal_choice(session, action_id: String) -> Array:
	for choice in session.choices():
		if choice is Array and choice.size() >= 2 and str(choice[0]) == action_id:
			return choice
	return []

func _turn(session) -> int:
	return int(session.shift.turn) if session.mode == "zoo-shift" else int(session.step)

func _token(session) -> String:
	var turn := _turn(session)
	var choices: Array[String] = []
	for choice in session.choices():
		if choice is Array and not choice.is_empty(): choices.append(str(choice[0]))
	var public_state := "%s|%s|%d|%d|%d|%d|%d|%d|%s" % [session.mode, session.scene, turn,
		int(session.visit), int(session.new_view), int(session.new_event), int(session.score),
		int(session.owner), ",".join(choices)]
	if session.mode == "director-cut":
		public_state += "|%d|%d|%d|%d|%d|%d" % [int(session.live_a), int(session.live_b),
			int(session.proof_b), int(session.feed_frame_b), int(session.witness), int(session.handover_count)]
	else:
		public_state += "|%d|%d|%d|%d|%d" % [int(session.shift.track), int(session.shift.turn),
			int(session.shift.handoff_owner), int(session.shift.step), int(session.shift.waiting)]
	return public_state

func _reason(session, action_id: String) -> String:
	match action_id:
		"agree": return "Acknowledge the fictional invitation."
		"switch-board": return "Return the board turn to the player."
		"hand-over": return "Pass the in-game device to the other seat."
		"wave": return "Return the named greeting."
		"bow": return "Perform the named closing gesture."
		"confirm": return "Confirm only after the visible feed counter has reached its target."
		"receiver": return "Acknowledge receipt of the in-game Deck."
		"inspect": return "Open the public fictional cue for the player to review."
	return "Offer an available in-game action."
