extends RefCounted
## Local, read-only verbatim interview playback. Transcript text is never saved or logged.

const TAKE_SCHEMA := "wc-private-take/1"
const DEFAULT_TAKE := "user://local-inputs/roleplay/take.json"
const BREATH_GAP_MS := 1800
const MIN_BREATH_MS := 900

const TUTORIAL := [
	{"role":"INTERVIEWER", "text":"Welcome to the rehearsal booth. This short tutorial is fictional practice material.", "ms":0},
	{"role":"YOU", "text":"I am ready to cue the next speaker.", "ms":2200},
	{"role":"INTERVIEWER", "text":"Keep the words in order, and use a pause when you need one.", "ms":4000},
	{"role":"YOU", "text":"I can rehearse the timing without changing the script.", "ms":6500}
]
const SOLO_EXERCISE := [
	{"role":"INTERVIEWER", "text":"What would you like the audience to understand?", "ms":0},
	{"role":"OMITTED", "text":"", "ms":2000},
	{"role":"INTERVIEWER", "text":"Thank you. We will leave the answer open for your practice.", "ms":4000}
]

var _path := ""
var _take_id := ""
var _turns: Array[Dictionary] = []
var _cues: Array[Dictionary] = []
var _index := 0
var _elapsed := 0.0
var _speaking := false
var _finished := false
var _private := false
var _mode := "empty"
var _intro := ""
var _ending := ""
var _message := ""
var _choices: Array = []
var duet:=preload("res://floor/interview_duet.gd").new()
var duet_mode:=false

func setup(path: String = "") -> bool:
	_path = path if not path.is_empty() else DEFAULT_TAKE
	_reset_state()
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		_message = "No local take is open. Choose a reviewed take or start the fictional tutorial."
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return load_turns(parsed)

# Consume the already validated object. Reopening the path here would allow a
# file replacement between the ordered-turn check and rehearsal.
func load_turns(parsed:Variant) -> bool:
	_reset_state()
	if not parsed is Dictionary or parsed.get("schema", "") != TAKE_SCHEMA:
		_message = "The selected file is not a supported reviewed take."
		return false
	var source: Variant = parsed.get("turns", [])
	if not source is Array or source.is_empty():
		_message = "The selected take has no turns."
		return false
	var validated: Array[Dictionary] = []
	for item in source:
		if not item is Dictionary or not item.has("role") or not item.has("text") or not item.has("ms"):
			_message = "The selected take contains an invalid turn."
			return false
		var role := str(item.role)
		var text := str(item.text)
		var ms := int(item.ms)
		if role not in ["INTERVIEWER", "YOU", "OMITTED"] or ms < 0:
			_message = "The selected take contains an unsupported role or time."
			return false
		if role == "OMITTED" and not text.is_empty():
			_message = "An omitted whole-turn marker must not contain text."
			return false
		if role != "OMITTED" and text.is_empty():
			_message = "A spoken turn cannot be empty."
			return false
		validated.append({"role":role, "text":text, "ms":ms})
	_turns = validated
	_take_id = str(parsed.get("id", "reviewed-take"))
	_intro = str(parsed.get("intro", ""))
	_ending = str(parsed.get("ending", ""))
	_private = true
	_mode = "take"
	_build_cues()
	_message = "Reviewed local take ready."
	return true

func start_tutorial() -> void:
	_open_builtin("tutorial", TUTORIAL, "Fictional tutorial", "Fictional tutorial", "End of the fictional tutorial.")

func start_solo_interviewer() -> void:
	_open_builtin("solo-interviewer", SOLO_EXERCISE, "Fictional interviewer exercise", "Solo interviewer exercise", "End of the fictional exercise.")

func _open_builtin(kind: String, source: Array, title: String, intro: String, ending: String) -> void:
	_reset_state()
	_mode = kind
	_take_id = title
	_intro = intro
	_ending = ending
	for item in source:
		_turns.append(item.duplicate())
	_build_cues()
	_message = title

func _reset_state() -> void:
	duet.clear()
	duet_mode=false
	_take_id = ""
	_turns.clear()
	_cues.clear()
	_index = 0
	_elapsed = 0.0
	_speaking = false
	_finished = false
	_private = false
	_mode = "empty"
	_intro = ""
	_ending = ""
	_message = ""
	_choices.clear()

## Duet cues preserve individual source turns, including consecutive
## lines by the same speaker. No new transcript file is opened here.
func stage_duet() -> bool:
	if _turns.is_empty() or not duet.setup(_turns):return false
	duet_mode=true
	_cues.clear()
	for i in _turns.size():
		_cues.append({"start":i,"stop":i+1,"role":_turns[i].role})
	_index=0
	_elapsed=0.
	_speaking=false
	_finished=false
	return true

func leave_duet() -> void:
	if not duet_mode:return
	duet.clear()
	duet_mode=false
	_build_cues()
	handle("restart")

func operate_duet(id:String) -> bool:
	if not duet_mode:return false
	if id=="take-turn" and _speaking:return false
	if not duet.handle(id):return false
	var view:=duet.snapshot()
	_index=view.index
	_elapsed=0.
	_speaking=view.cued
	_finished=view.finished
	_message=str(view.message)
	return true

func _build_cues() -> void:
	_cues.clear()
	var start := 0
	while start < _turns.size():
		var role: String = _turns[start].role
		var stop := start + 1
		if role != "OMITTED":
			while stop < _turns.size() and _turns[stop].role == role:
				var gap: int = int(_turns[stop].ms) - int(_turns[stop - 1].ms)
				if gap > BREATH_GAP_MS:
					break
				stop += 1
		_cues.append({"start":start, "stop":stop, "role":role})
		start = stop

func advance(dt: float) -> void:
	if _finished or not _speaking:
		return
	_elapsed += maxf(0.0, dt)
	var cue := _current_cue()
	if cue.is_empty():
		return
	var duration := _cue_duration(cue)
	if _elapsed >= duration:
		_speaking = false
		_message = "Cue complete. Select the next exact line when ready."

func handle(id: String) -> bool:
	if duet_mode and id not in ["pause"]:return false
	match id:
		"cue", "play", "resume":
			if _finished or _cues.is_empty(): return false
			_speaking = true
			_message = "Cueing " + _speaker_name(_current_cue().get("role", "")) + "."
			return true
		"pause":
			_speaking = false
			_message = "Paused."
			return true
		"next", "select-next": return _next()
		"previous": return _previous()
		"restart":
			_index = 0
			_elapsed = 0.0
			_speaking = false
			_finished = _cues.is_empty()
			_message = "Restarted."
			return not _cues.is_empty()
		"open-tutorial":
			start_tutorial()
			return true
		"open-solo":
			start_solo_interviewer()
			return true
		_: return false

func _next() -> bool:
	if _cues.is_empty() or _finished: return false
	if _index + 1 >= _cues.size():
		_finished = true
		_speaking = false
		_message = "Episode finished."
		return true
	_index += 1
	_elapsed = 0.0
	_speaking = false
	_message = "Next exact line selected."
	return true

func _previous() -> bool:
	if _cues.is_empty() or _index <= 0: return false
	_index -= 1
	_elapsed = 0.0
	_speaking = false
	_finished = false
	_message = "Previous cue selected."
	return true

func choices() -> Array:
	var out: Array = []
	if _mode == "empty":
		return [["open-tutorial", "Fictional tutorial"], ["open-solo", "Solo interviewer exercise"]]
	if _finished:
		return [["restart", "Replay episode"]]
	if _speaking:
		out.append(["pause", "Pause cue"])
	else:
		out.append(["cue", "Cue this speaker"])
	if _index > 0: out.append(["previous", "Previous cue"])
	if _index + 1 < _cues.size():
		var next: Dictionary = _cues[_index + 1]
		out.append(["select-next", "Select exact next line · " + _speaker_name(next.role) + ": " + _cue_line(next)])
	else:
		out.append(["select-next", "Finish episode"])
	return out

func _current_cue() -> Dictionary:
	return _cues[_index] if _index >= 0 and _index < _cues.size() else {}

func _cue_line(cue: Dictionary) -> String:
	if cue.is_empty() or cue.get("role", "") == "OMITTED":
		return "[Whole turn omitted]" if not cue.is_empty() else ""
	var parts: Array[String] = []
	for i in range(int(cue.start), int(cue.stop)):
		parts.append(_turns[i].text)
	return "\n".join(parts)

## Read one bounded page while keeping the complete literal line available.
func line_page(offset: int = 0, page_size: int = 240) -> Dictionary:
	var line := _cue_line(_current_cue())
	var size := maxi(1, page_size)
	var start := clampi(offset, 0, line.length())
	var stop := mini(line.length(), start + size)
	return {"text":line.substr(start, stop - start), "offset":start, "next_offset":stop if stop < line.length() else -1, "total_chars":line.length()}

func _cue_duration(cue: Dictionary) -> float:
	var duration := 0.0
	for i in range(int(cue.start), int(cue.stop)):
		var text: String = _turns[i].text
		var spoken_ms := maxi(MIN_BREATH_MS, text.length() * 42)
		duration += float(spoken_ms) / 1000.0
		if i + 1 < int(cue.stop):
			duration += minf(0.65, maxf(0.0, float(int(_turns[i + 1].ms) - int(_turns[i].ms)) / 1000.0))
	return maxf(duration, 0.1)

func _speaker_name(role: String) -> String:
	if role == "INTERVIEWER": return "Lion · interviewer"
	if role == "YOU": return "Eagle · you"
	return "Omitted turn"

func snapshot() -> Dictionary:
	var cue := _current_cue()
	var role: String = cue.get("role", "")
	var line := _cue_line(cue)
	var originals: Array[String] = []
	if not cue.is_empty() and role != "OMITTED":
		for i in range(int(cue.start), int(cue.stop)):
			originals.append(_turns[i].text)
	var actor := 1 if role == "YOU" else 0
	var progress := 0.0
	if _speaking and not cue.is_empty(): progress = clampf(_elapsed / _cue_duration(cue), 0.0, 1.0)
	return {
		"actor":actor,
		"line":line,
		"line_page":line_page(),
		"speaker":_speaker_name(role),
		"role":role,
		"progress":progress,
		"speaking":_speaking,
		"finished":_finished,
		"index":_index,
		"total":_cues.size(),
		"private":_private,
		"mode":_mode,
		"take_id":_take_id,
		"title":_take_id,
		"intro":{"label":"New prologue · separate from transcript", "line":_intro},
		"ending":{"label":"New epilogue · separate from transcript", "line":_ending},
		"original_lines":originals,
		"cue_turns":cue.get("start", -1),
		"cue_turn_end":cue.get("stop", -1),
		"message":_message
	}

## Lines are verbatim. Foils are other real lines, never invented replies.
func alternatives() -> Array:
	var out := []
	if _finished or _index+1>=_cues.size(): return out
	var expected := _index+1
	var role:String = _cues[expected].role
	var used := {}
	for off in _cues.size():
		var slot := (expected+off)%_cues.size()
		if _cues[slot].role!=role or slot==_index: continue
		var line := _cue_line(_cues[slot])
		if used.has(line): continue
		used[line]=true
		out.append(["exact-"+str(slot),line])
		if out.size()>=3: break
	if out.size()>1:
		for i in (_index+1)%out.size(): out.append(out.pop_front())
	return out

func select_line(id:String) -> bool:
	if duet_mode:return false
	if _finished or _speaking or not id.begins_with("exact-"): return false
	if id!="exact-"+str(_index+1):
		_message = "That line belongs to another turn. Listen to the previous cue."
		return false
	return _next()

func start_meeting() -> void:
	var source := [
		{"role":"INTERVIEWER","text":"Eagle, I saw two colors on your board. Which one did you approve?","ms":0},
		{"role":"YOU","text":"Amber. The second edit never went through. Can you bring up the handoff log?","ms":3300},
		{"role":"INTERVIEWER","text":"I’ll pull it up. Let’s check what the log can actually prove.","ms":7500}]
	_open_builtin("meeting",source,"The amber edit","Fictional meeting · 04","Find the log in the shared room.")
