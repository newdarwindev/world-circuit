extends SceneTree

const FIXTURE_PATH := "res://../out/gnus/godot-reviewed-fixture.json"

func _initialize() -> void:
	call_deferred("_run")

func _wait_action(io: Node, action: String) -> void:
	var deadline := Time.get_ticks_msec() + 20_000
	while io.latest.get("action", "") != action and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(io.latest.get("action", "") == action)

func _wait_target(io: Node, action: String, target: String) -> void:
	var deadline := Time.get_ticks_msec() + 20_000
	while (io.latest.get("action", "") != action or io.latest.get("selected", "") != target) and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(io.latest.get("action", "") == action)
	assert(io.latest.get("selected", "") == target)

func _run() -> void:
	assert(load("res://partners/dispatch.gd") != null)
	assert(load("res://floor/mail_panel.gd") != null)
	var absolute_fixture := ProjectSettings.globalize_path(FIXTURE_PATH)
	DirAccess.make_dir_recursive_absolute(absolute_fixture.get_base_dir())
	var long_body := "Long synthetic paragraph with every word preserved. ".repeat(90)
	var fixture := {
		"schema": "wc-reviewed-excerpts/1",
		"threads": [{
			"id": "godot-thread-1", "subject": "Godot local service smoke",
			"messages": [
				{"id": "godot-message-1", "from": "Eagle", "body": "First synthetic article.", "read": false},
				{"id": "godot-message-2", "from": "Lion", "body": "Second synthetic article.", "read": false},
				{"id": "godot-message-3", "from": "Eagle", "body": long_body, "read": false},
			]
		}],
	}
	var writer := FileAccess.open(absolute_fixture, FileAccess.WRITE)
	assert(writer != null)
	writer.store_string(JSON.stringify(fixture))
	writer.close()
	OS.set_environment("WC_GNUS_EXCERPTS", absolute_fixture)
	var host := Control.new()
	root.add_child(host)
	var desk_script: Script = load("res://partners/dispatch.gd")
	var desk: RefCounted = desk_script.new()
	desk.setup(host)
	var io: Node = desk.io
	var deadline := Time.get_ticks_msec() + 20_000
	while not bool(io.latest.get("ready_for_use", false)) and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(bool(io.latest.get("ready_for_use", false)))
	assert(io.latest.get("threads", []).size() == 1)
	io.send_cmd("select", "godot-thread-1")
	await _wait_action(io, "select")
	desk._step_message(1)
	await _wait_target(io, "read", "godot-message-2")
	assert(desk.message_index == 1)
	desk._step_message(1)
	await _wait_target(io, "read", "godot-message-3")
	assert(desk.message_index == 2)
	assert(desk.article_text.ends_with(long_body.strip_edges()))
	var first_page: PackedStringArray = desk._article_page_lines(desk.article_text, 360.0, 12, 5)
	assert(first_page.size() == 5)
	desk.step_page(1)
	assert(desk.article_page == 1)
	io.send_cmd("unread", "godot-message-3")
	await _wait_action(io, "unread")
	assert("godot-message-3" in io.latest.get("unread_message_ids", []))
	io.send_cmd("submit", "godot-thread-1")
	await _wait_action(io, "submit")
	assert(not bool(io.latest.get("sending", true)))
	io.send_cmd("receipts")
	await _wait_action(io, "receipts")
	io.send_cmd("return")
	await _wait_action(io, "return")
	var session_path := String(io._session)
	io.send_cmd("read", "godot-message-1")
	io.finish()
	deadline = Time.get_ticks_msec() + 20_000
	while DirAccess.dir_exists_absolute(session_path) and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(not DirAccess.dir_exists_absolute(session_path))
	DirAccess.remove_absolute(absolute_fixture)
	host.queue_free()
	quit(0)
