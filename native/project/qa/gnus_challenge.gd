extends SceneTree
## Synthetic-only acceptance. Never log a message ID, subject, sender or body.
var passed:=0
var failures:=0

func verify(condition:bool)->void:
	if condition:passed+=1
	else:
		failures+=1
		print("GNUS_CHALLENGE failed condition ",passed+failures)

const FIXTURE_PATH := "res://../out/gnus/challenge-reviewed-fixture.json"
const THREAD_ID := "challenge-thread-1"
const MESSAGE_IDS := ["challenge-message-1", "challenge-message-2", "challenge-message-3"]
const PRIVATE_MARKER := "SYNTHETIC-BODY-MARKER-DO-NOT-EXPOSE"

func _initialize() -> void:
	call_deferred("_run")

func _wait_for(predicate:Callable, timeout_ms:int=30_000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	verify(predicate.call())

func _run() -> void:
	var fixture_path := ProjectSettings.globalize_path(FIXTURE_PATH).trim_suffix(".json")+"-%d.json"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(fixture_path.get_base_dir())
	var fixture := {
		"schema": "wc-reviewed-excerpts/1",
		"threads": [{
			"id": THREAD_ID,
			"subject": "Synthetic challenge thread",
			"messages": [
				{"id": MESSAGE_IDS[0], "from": "Eagle", "body": "Synthetic first message. " + PRIVATE_MARKER, "read": false},
				{"id": MESSAGE_IDS[1], "from": "Lion", "body": "Synthetic second message. " + PRIVATE_MARKER, "read": false},
				{"id": MESSAGE_IDS[2], "from": "Eagle", "body": "Synthetic third message. " + PRIVATE_MARKER, "read": false},
			]
		}]
	}
	var writer := FileAccess.open(fixture_path, FileAccess.WRITE)
	if writer==null:
		quit(2)
		return
	writer.store_string(JSON.stringify(fixture))
	writer.close()
	OS.set_environment("WC_GNUS_EXCERPTS", fixture_path)

	var panel_script: Script = load("res://floor/mail_panel.gd")
	if not panel_script:
		quit(2)
		return
	var panel: Control = panel_script.new()
	root.add_child(panel)
	panel.start()
	verify(panel.activate_challenge(THREAD_ID))
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "receive_device")
	var started: Dictionary = panel.challenge_progress()
	verify(started.get("message_count", 0) == MESSAGE_IDS.size())
	verify(not started.has("thread_id"))
	verify(not String(started.get("report", "")).contains(PRIVATE_MARKER))
	verify(panel._advance_challenge())
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "read_messages")
	verify(panel.challenge_progress().get("message_count", 0) == MESSAGE_IDS.size())

	for expected in range(1, MESSAGE_IDS.size() + 1):
		verify(panel._advance_challenge())
		await _wait_for(func() -> bool: return panel.challenge_progress().get("read_count", 0) == expected)
		var progress: Dictionary = panel.challenge_progress()
		verify(not String(progress.get("report", "")).contains(PRIVATE_MARKER))
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "local_reply")
	verify(panel._advance_challenge())
	await _wait_for(func() -> bool: return panel.challenge_progress().get("step", "") == "handoff")
	var receipt_state: Dictionary = panel.challenge_progress()
	verify(receipt_state.get("step_index", -1) == 4)
	verify(receipt_state.get("report", "").contains("Receipt verified"))
	verify(not String(receipt_state.get("report", "")).contains(PRIVATE_MARKER))
	verify(panel._advance_challenge())
	var complete: Dictionary = panel.challenge_progress()
	verify(complete.get("complete", false))
	verify(complete.get("recognition", "") == "Local Gnus handoff complete")
	verify(not String(complete.get("report", "")).contains(PRIVATE_MARKER))

	var session_path := String(panel.desk.io._session)
	panel.close()
	var deadline := Time.get_ticks_msec() + 30_000
	while DirAccess.dir_exists_absolute(session_path) and Time.get_ticks_msec() < deadline:
		await process_frame
	verify(not DirAccess.dir_exists_absolute(session_path))
	DirAccess.remove_absolute(fixture_path)
	panel.queue_free()
	print("GNUS_CHALLENGE ",passed," checks passed, ",failures," failed")
	quit(1 if failures else 0)
