extends SceneTree

const Speech = preload("res://floor/speech.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool) -> void:
	if not ok: failures.append(label)
	print(("PASS " if ok else "FAIL ") + label)

func _run() -> void:
	var speech: Node = Speech.new()
	root.add_child(speech)
	await process_frame
	check("speech starts disabled and muted", not speech.snapshot().enabled and speech.snapshot().muted)
	check("disabled speech is ignored", not speech.say("lion", "Synthetic private marker text.", true))
	speech.set_enabled(true)
	check("synthetic private line queues", speech.say("lion", "Synthetic private marker text.", true))
	check("adjacent duplicate is suppressed", not speech.say("lion", "Synthetic private marker text.", true))
	var initial: Dictionary = speech.snapshot()
	check("snapshot contains no transcript text", not JSON.stringify(initial).contains("Synthetic private marker text."))
	check("snapshot exposes no transcript property", not initial.has("line") and not initial.has("transcript"))
	var completed := false
	for i in 400:
		await create_timer(0.02).timeout
		await process_frame
		var state: Dictionary = speech.snapshot()
		if int(state.get("generated", 0)) >= 1 and not bool(state.get("speaking", true)):
			completed = true
			break
	check("local character line synthesizes", completed)
	check("synthesis remains file-only and muted", speech.snapshot().muted and int(speech.snapshot().played) == 0)
	check("private status contains no text", not speech.snapshot().private_active)
	check("speaker voices are distinct", Speech.CAST_VOICES.get("lion") != Speech.CAST_VOICES.get("eagle"))
	speech.stop()
	speech.set_enabled(false)
	speech.queue_free()
	if failures.is_empty():
		print("SPEECH_CHECK_OK")
		quit(0)
	else:
		print("SPEECH_CHECK_FAILED " + JSON.stringify(failures))
		quit(1)
