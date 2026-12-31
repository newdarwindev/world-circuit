extends SceneTree

const Duet = preload("res://floor/interview_duet.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run()

func check(name: String, passed: bool) -> void:
	if not passed: failures.append(name)
	print(("PASS " if passed else "FAIL ") + name)

func joined(parts: Array[String]) -> String:
	var text := ""
	for part in parts: text += part
	return text

func _run() -> void:
	var turns := [
		{"role":"YOU", "text":"Synthetic first reply.", "ms":0},
		{"role":"YOU", "text":"Synthetic adjacent reply segment.", "ms":800},
		{"role":"INTERVIEWER", "text":"Synthetic next question?", "ms":1800},
		{"role":"OMITTED", "text":"", "ms":3100},
		{"role":"YOU", "text":"Synthetic last answer.", "ms":4300}
	]
	var duet = Duet.new()
	check("synthetic ordered turns stage", duet.setup(turns))
	var state: Dictionary = duet.snapshot()
	check("actual first speaker controls first cue", state.role == "YOU" and state.actor == 1 and duet.choices()[0][0] == "cue-you")
	check("wrong side cannot cue", not duet.cue("INTERVIEWER") and duet.snapshot().index == 0)
	check("exact selected line is visible", duet.snapshot().line == "Synthetic first reply.")
	check("take requires an explicit speaker cue", not duet.take())
	check("right side cues exact turn", duet.handle("cue-you") and duet.snapshot().cued)
	check("retry keeps same actual source turn", duet.handle("retry-turn") and duet.snapshot().index == 0 and duet.snapshot().line == "Synthetic first reply.")
	check("retry counter tracks staging only", duet.snapshot().retries == 1 and duet.snapshot().takes == 0)
	check("first take advances to next source turn", duet.cue("YOU") and duet.handle("take-turn") and duet.snapshot().index == 1)
	check("adjacent same-speaker source turn is preserved", duet.snapshot().role == "YOU" and duet.snapshot().line == "Synthetic adjacent reply segment.")
	check("question follows source order", duet.cue("YOU") and duet.take() and duet.snapshot().role == "INTERVIEWER")
	check("interviewer gets its own cue", duet.choices()[0][0] == "cue-interviewer" and duet.cue("INTERVIEWER"))
	check("whole-turn omission remains visible", duet.take() and duet.snapshot().role == "OMITTED" and duet.snapshot().line == "[Whole turn omitted]")
	check("omission advances without inventing a speaker", duet.choices()[0][0] == "take-turn" and duet.take() and duet.snapshot().role == "YOU")
	check("final line must be explicitly cued", not duet.take() and duet.cue("YOU") and duet.take() and duet.snapshot().finished)
	check("completed take offers restart only", duet.choices().size() == 1 and duet.choices()[0][0] == "restart-take")
	check("restart clears rehearsal counters", duet.restart() and duet.snapshot().index == 0 and duet.snapshot().takes == 0 and duet.snapshot().retries == 0)

	var long_line := "Synthetic exact text remains intact through each page. ".repeat(72)
	var long_duet = Duet.new()
	check("long synthetic turn stages", long_duet.setup([{"role":"INTERVIEWER", "text":long_line, "ms":0}]))
	var pages: Array[String] = []
	var offset := 0
	while true:
		var part: Dictionary = long_duet.line_page(offset, 97)
		pages.append(part.text)
		if int(part.next_offset) < 0: break
		offset = int(part.next_offset)
	check("long-line pages preserve every character", joined(pages) == long_line and pages.size() > 1)
	check("pagination does not change exact turn", long_duet.snapshot().line == long_line and long_duet.snapshot().index == 0)
	long_duet.clear()
	check("clear forgets staged turns", not long_duet.snapshot().ready and not long_duet.snapshot().private)

	var bad = Duet.new()
	check("unsupported third speaker fails closed", not bad.setup([{"role":"SAMPLE", "text":"Synthetic excluded sample.", "ms":0}]))
	check("invalid timestamp order fails closed", not bad.setup([{"role":"YOU", "text":"Synthetic line.", "ms":200}, {"role":"INTERVIEWER", "text":"Synthetic question.", "ms":100}]))
	if failures.is_empty():
		print("INTERVIEW_DUET_QA_OK")
		quit(0)
	else:
		print("INTERVIEW_DUET_QA_FAILED " + JSON.stringify(failures))
		quit(1)
