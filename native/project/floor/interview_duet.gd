extends RefCounted
## In-memory two-party staging over an already selected exact turn sequence.
## No file, replay, history, or transcript export is provided here.

const PAGE_SIZE := 240

var _turns: Array[Dictionary] = []
var _index := 0
var _phase := "empty"
var _finished := false
var _takes := 0
var _retries := 0
var _message := "No selected take is staged."

## Accept only the ordered turn array supplied by the caller's selected take.
func setup(turns: Array) -> bool:
	clear()
	if turns.is_empty():
		_message = "The selected take has no turns."
		return false
	var checked: Array[Dictionary] = []
	var previous_ms := -1
	for source in turns:
		if not source is Dictionary or not source.has("role") or not source.has("text") or not source.has("ms"):
			_message = "The selected take contains an invalid turn."
			return false
		var role := str(source.role)
		var text: Variant = source.text
		var ms := int(source.get("ms", 0))
		if role not in ["INTERVIEWER", "YOU", "OMITTED"] or not text is String or ms < 0 or ms < previous_ms:
			_message = "The selected take contains an unsupported role, text, or time."
			return false
		if role == "OMITTED" and not text.is_empty():
			_message = "An omitted whole-turn marker must not contain text."
			return false
		if role != "OMITTED" and text.is_empty():
			_message = "A speaker turn cannot be empty."
			return false
		checked.append({"role":role, "text":text, "ms":ms})
		previous_ms = ms
	_turns = checked
	_index = 0
	_phase = "staged"
	_finished = false
	_message = "Exact turn order staged."
	return true

## Forget the in-memory take and all rehearsal counters.
func clear() -> void:
	_turns.clear()
	_index = 0
	_phase = "empty"
	_finished = false
	_takes = 0
	_retries = 0
	_message = "No selected take is staged."

func cue(role: String) -> bool:
	if _finished or _turns.is_empty() or _phase not in ["staged", "cued"]:
		return false
	if _current_role() == "OMITTED" or role != _current_role():
		_message = "Cue the speaker shown for this turn."
		return false
	_phase = "cued"
	_message = "" + _speaker_label(role) + " is cued with the exact line."
	return true

func take() -> bool:
	if _finished or _turns.is_empty(): return false
	if _current_role() != "OMITTED" and _phase != "cued":
		_message = "Cue the current speaker before taking this turn."
		return false
	_takes += 1
	if _index + 1 >= _turns.size():
		_finished = true
		_phase = "finished"
		_message = "The selected exact take is complete."
		return true
	_index += 1
	_phase = "staged"
	_message = "Next source turn staged."
	return true

func retry() -> bool:
	if _finished or _turns.is_empty(): return false
	if _current_role() != "OMITTED" and _phase != "cued":
		_message = "Cue the current speaker before retrying this turn."
		return false
	_retries += 1
	_phase = "staged"
	_message = "Same source turn staged for a retry."
	return true

func restart() -> bool:
	if _turns.is_empty(): return false
	_index = 0
	_phase = "staged"
	_finished = false
	_takes = 0
	_retries = 0
	_message = "Exact take restarted from its first source turn."
	return true

func handle(id: String) -> bool:
	match id:
		"cue-interviewer": return cue("INTERVIEWER")
		"cue-you": return cue("YOU")
		"take-turn": return take()
		"retry-turn": return retry()
		"restart-take": return restart()
		_: return false

func choices() -> Array:
	if _turns.is_empty(): return []
	if _finished: return [["restart-take", "Restart exact take"]]
	if _current_role() == "OMITTED":
		return [["take-turn", "Continue past whole-turn omission"], ["retry-turn", "Review omission marker again"]]
	if _phase == "cued":
		return [["take-turn", "Take exact turn"], ["retry-turn", "Retry this turn"]]
	var role := _current_role()
	return [["cue-interviewer" if role == "INTERVIEWER" else "cue-you", "Cue " + _speaker_label(role)]]

func line_page(offset: int = 0, page_size: int = PAGE_SIZE) -> Dictionary:
	var line := _current_line()
	var size := maxi(1, page_size)
	var start := clampi(offset, 0, line.length())
	var stop := mini(line.length(), start + size)
	return {"text":line.substr(start, stop - start), "offset":start, "next_offset":stop if stop < line.length() else -1, "total_chars":line.length()}

func snapshot() -> Dictionary:
	var role := _current_role()
	return {
		"ready":not _turns.is_empty(),
		"actor":0 if role == "INTERVIEWER" else (1 if role == "YOU" else -1),
		"role":role,
		"speaker":_speaker_label(role),
		"line":_current_line(),
		"line_page":line_page(),
		"index":_index,
		"total":_turns.size(),
		"phase":_phase,
		"cued":_phase == "cued",
		"finished":_finished,
		"takes":_takes,
		"retries":_retries,
		"private":not _turns.is_empty(),
		"message":_message
	}

func _current_role() -> String:
	return str(_turns[_index].role) if _index >= 0 and _index < _turns.size() else ""

func _current_line() -> String:
	if _current_role() == "OMITTED": return "[Whole turn omitted]"
	return str(_turns[_index].text) if _index >= 0 and _index < _turns.size() else ""

func _speaker_label(role: String) -> String:
	if role == "INTERVIEWER": return "Lion · interviewer"
	if role == "YOU": return "Eagle · you"
	if role == "OMITTED": return "Omitted whole turn"
	return "No speaker"
