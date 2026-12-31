extends RefCounted
## Optional proposal-only teammate for a player-controlled fictional rehearsal.
## Never dispatches commands; the room owns confirmation and journaled handle().
const SCHEMA := "wc-solo-partner-proposal/1"
const SUPPORTED_MODES := ["director-cut", "zoo-shift"]
const CAMERA_CUES := ["Compare angles", "Compare labels", "Watch for motion"]

var enabled := false
var seat := 1
var proposals := 0
var _issued_for: WeakRef
var _generation := 0

func set_enabled(value: bool) -> void:
	if enabled != value: _issued_for = null
	enabled = value

func _available(session) -> bool:
	return enabled and seat >= 0 and seat < 2 and session != null and session.mode in SUPPORTED_MODES \
		and not session.paused and not session.replaying and not session.blocked() \
		and session.scene != "stopped" and (session.mode != "zoo-shift" or not session.shift.stopped)

## Read each frame for the solo role label. A timing cue has no command or
## confirmation path. The player still reads the slip and picks the take.
func intent(session) -> String:
	if not _available(session) or session.mode != "zoo-shift": return ""
	var shift = session.shift
	if shift.submitted or shift.waiting: return ""
	if session.scene == "relay" and shift.track == 0:
		if session.owner == seat or shift.handoff_owner == seat: return ""
		if shift.variant == "revision-bound build":
			return "Ready for the build" if shift.on_mark() else "Pass build on green"
		return "Ready to catch" if shift.on_mark() else "Pass on green"
	if session.scene == "duel" and shift.track == 3:
		# Both verdicts get the same prompt at the same point on the meter.
		if shift.turn >= 0 and shift.turn < 3:
			return "Stamp only if true" if shift.on_mark() else "Check the slip first"
		var camera_round := int(shift.turn) - 3
		if camera_round >= 0 and camera_round < CAMERA_CUES.size():
			if shift.on_mark(): return "Pick a take now"
			return CAMERA_CUES[camera_round]
	return ""

func propose(session) -> Dictionary:
	if not _available(session): return {}
	# Replacement sessions can have identical public counters. Keep their
	# identity local and let a discarded session be freed normally.
	if _issued_for == null or _issued_for.get_ref() != session:
		_issued_for = weakref(session)
		_generation += 1
	var proposal := _proposal(session)
	if not proposal.is_empty(): proposals += 1
	return proposal

func is_current(session, proposal: Dictionary) -> bool:
	if proposal.is_empty() or not _available(session): return false
	if _issued_for == null or _issued_for.get_ref() != session: return false
	return proposal == _proposal(session)

func _proposal(session) -> Dictionary:
	var action_id := _candidate(session)
	if action_id.is_empty(): return {}
	var legal := _legal_choice(session, action_id)
	if legal.is_empty(): return {}
	return {"schema":SCHEMA, "action_id":action_id, "label":legal[1],
		"mode":session.mode, "scene":session.scene, "turn":_turn(session),
		"seat":seat, "state_token":_token(session), "source":"solo-partner",
		"requires_player_confirmation":true, "reason":_reason(action_id)}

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
	public_state += "|%d|%d|%d" % [_generation, int(session.round_id), int(session.handover_count)]
	if session.mode == "director-cut":
		# New frames can arrive between drawing a button and confirming it.
		# _candidate rechecks the live evidence threshold at confirmation.
		public_state += "|%d|%d|%d" % [int(session.live_a), int(session.live_b), int(session.proof_b)]
	else:
		public_state += "|%d|%d|%d|%d|%d" % [int(session.shift.track), int(session.shift.turn),
			int(session.shift.handoff_owner), int(session.shift.step), int(session.shift.waiting)]
	return public_state

func _reason(action_id: String) -> String:
	match action_id:
		"agree": return "Acknowledge the fictional invitation."
		"switch-board": return "Return the board turn to the player."
		"hand-over": return "Pass the in-game device to the other seat."
		"wave": return "Return the named greeting."
		"bow": return "Perform the named closing gesture."
		"confirm": return "Confirm only after the visible feed counter has reached its target."
		"receiver": return "Acknowledge receipt of the in-game Deck."
	return "Offer an available in-game action."
