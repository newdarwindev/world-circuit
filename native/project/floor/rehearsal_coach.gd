extends RefCounted
## One-step, player-facing timing hint from public Hot Potato Pipeline state.
## It never changes the session or reads hidden task answers.
const SCHEMA := "wc-rehearsal-coach-hint/1"

func hint(session) -> Dictionary:
	if session == null or session.mode != "zoo-shift" or session.scene != "relay": return {}
	if session.paused or session.blocked() or session.shift.stopped: return {}
	var snapshot: Dictionary = session.shift.board_snapshot()
	if snapshot.get("task", "") != "Hot Potato Pipeline": return {}
	var action_id := "hand-over"
	var label := ""
	for choice in session.choices():
		if choice is Array and choice.size() >= 2 and str(choice[0]) == action_id:
			label = str(choice[1])
	if label.is_empty(): return {}
	var delta := absf(float(snapshot.marker) - float(snapshot.target))
	if delta > float(snapshot.gate): return {}
	return {"schema":SCHEMA,"action_id":action_id,"label":label,
		"turn":int(snapshot.turn),"state_token":_token(session,snapshot),
		"requires_player_confirmation":true,
		"reason":"The public marker is inside the handoff band; you choose whether to pass."}

func is_current(session, suggestion: Dictionary) -> bool:
	if suggestion.get("schema", "") != SCHEMA: return false
	var fresh := hint(session)
	return not fresh.is_empty() and fresh.get("state_token", "") == suggestion.get("state_token", "")

func _token(session, snapshot: Dictionary) -> String:
	return "%s|%s|%d|%.5f|%.5f|%.5f|%d|%d" % [session.mode,session.scene,
		int(snapshot.turn),float(snapshot.marker),float(snapshot.target),float(snapshot.gate),
		int(session.new_event),int(session.owner)]
