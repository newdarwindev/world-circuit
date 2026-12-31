extends SceneTree

const Interview = preload("res://floor/interview.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool) -> void:
	if not ok: failures.append(label)
	print(("PASS " if ok else "FAIL ") + label)

func _run() -> void:
	var path := "user://interview-selftest.json"
	var fixture := {
		"schema":"wc-private-take/1", "id":"synthetic-longer",
		"intro":"A separately labeled synthetic intro.", "ending":"A separately labeled synthetic ending.",
		"turns":[
			{"role":"INTERVIEWER", "text":"Question, exactly?", "ms":0},
			{"role":"YOU", "text":"First exact phrase", "ms":1600},
			{"role":"YOU", "text":"followed by another segment.", "ms":2800},
			{"role":"OMITTED", "text":"", "ms":6200},
			{"role":"INTERVIEWER", "text":"The next question.", "ms":8000}
		]
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(fixture))
	file.close()
	var player = Interview.new()
	check("synthetic take loads", player.setup(path))
	var state: Dictionary = player.snapshot()
	check("interviewer maps to Lion", state.actor == 0 and state.speaker == "Lion · interviewer")
	check("initial wording is exact", state.line == "Question, exactly?")
	check("adjacent YOU segments group", player.handle("next") and player.snapshot().original_lines.size() == 2)
	state = player.snapshot()
	check("group retains original words", state.original_lines == ["First exact phrase", "followed by another segment."])
	check("group presentation keeps segment boundaries", state.line == "First exact phrase\nfollowed by another segment.")
	var page: Dictionary = player.line_page(0, 8)
	check("long-line paging is bounded", page.text == "First ex" and page.next_offset == 8)
	check("YOU maps to Eagle", state.actor == 1 and state.speaker == "Eagle · you")
	check("cue advances without synthesis", player.handle("select-next") and player.snapshot().role == "OMITTED")
	check("whole-turn omission is visible", player.snapshot().line == "[Whole turn omitted]" and player.snapshot().private)
	check("omission separates later cue", player.handle("next") and player.snapshot().line == "The next question.")
	check("final selection finishes", player.handle("select-next") and player.snapshot().finished)
	player.start_tutorial()
	check("fictional tutorial is separate", player.snapshot().mode == "tutorial" and not player.snapshot().private)
	check("custom intro is labeled", player.snapshot().intro.label == "New prologue · separate from transcript")
	player.start_solo_interviewer()
	check("solo interviewer exercise is available", player.snapshot().mode == "solo-interviewer")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures.is_empty():
		print("INTERVIEW_SELFTEST_OK")
		quit(0)
	else:
		print("INTERVIEW_SELFTEST_FAILED " + JSON.stringify(failures))
		quit(1)
