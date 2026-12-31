extends SceneTree

const Reader = preload("res://partners/take_reader.gd")
var failures: Array[String] = []
var root_path := ""

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, passed: bool) -> void:
	if not passed: failures.append(label)
	print(("PASS " if passed else "FAIL ") + label)

func write_payload(filename: String, kind: String, turns: Array, tamper := false) -> String:
	var model = Reader.new()
	var path := root_path.path_join(filename)
	var digest: String = model._checksum(turns)
	if tamper: digest = "0".repeat(64)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema":"wc-private-take/1", "kind":kind, "id":"synthetic", "turns":turns, "turns_sha256":digest}))
	file.close()
	return path

func _run() -> void:
	root_path = OS.get_temp_dir().path_join("wc-take-reader-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(root_path)
	var turns := [
		{"role":"INTERVIEWER", "text":"Synthetic exact question?", "ms":250},
		{"role":"YOU", "text":"Synthetic exact reply.", "ms":900},
		{"role":"OMITTED", "text":"", "ms":2500}
	]
	var checksum_model = Reader.new()
	check("cross-language checksum fixture is stable", checksum_model._checksum(turns) == "f4798e2a781cd9d2c1120cf6df972fbd19fa1aebca011f24c45aef385e0c8eb1")
	var take_path := write_payload("take.json", "take", turns)
	var reader = Reader.new()
	check("reviewed take opens opt-in", reader.setup(take_path, "take"))
	var state: Dictionary = reader.snapshot()
	check("ordered exact text passes checksum", state.integrity_ok and state.original_lines == ["Synthetic exact question?"])
	check("interviewer maps to Lion", state.actor == 0 and state.role == "INTERVIEWER")
	check("next turn remains exact and ordered", reader.handle("select-next") and reader.snapshot().line == "Synthetic exact reply.")
	check("whole-turn omission survives export", reader.handle("select-next") and reader.snapshot().line == "[Whole turn omitted]")
	var bad_path := write_payload("bad.json", "take", turns, true)
	var bad = Reader.new()
	check("changed checksum is rejected", not bad.setup(bad_path, "take") and not bad.snapshot().integrity_ok)
	var question_turns := [{"role":"INTERVIEWER", "text":"Synthetic selected question.", "ms":0}]
	var question_path := write_payload("question.json", "question", question_turns)
	var question = Reader.new()
	check("separate question schema selection opens", question.setup(question_path, "question") and question.snapshot().kind == "question")
	var wrong = Reader.new()
	check("question cannot open as full take", not wrong.setup(question_path, "take"))
	for filename in ["take.json", "bad.json", "question.json"]:
		DirAccess.remove_absolute(root_path.path_join(filename))
	DirAccess.remove_absolute(root_path)
	if failures.is_empty():
		print("TAKE_READER_QA_OK")
		quit(0)
	else:
		print("TAKE_READER_QA_FAILED " + JSON.stringify(failures))
		quit(1)
