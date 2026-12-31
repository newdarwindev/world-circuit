extends Node
## Asynchronous local bridge to the real, offline Gnus service.

signal updated

const REHEARSAL := "res://partners/gnus-rehearsal.json"
const REHEARSAL_HASH := "4e0288ebd4c4572d3f9a12d34571fddd63d370423991c6514b9982d1f907b158"
var synthetic := false
var latest: Dictionary = {}
var ready_for_use := false
var status := "Not started"

var _python := ""
var _script := ""
var _session := ""
var _excerpts := ""
var _pid := -1
var _ticket := 0
var _response_path := ""
var _busy := false
var _closing := false
var _queue: Array[Dictionary] = []

func begin(rehearsal := false) -> void:
	if _busy or ready_for_use:
		return
	set_process(true)
	var root := ProjectSettings.globalize_path("res://")
	_script = root.path_join("../partners/gnus/service.py").simplify_path()
	_python = _find_python()
	if _python.is_empty() or not FileAccess.file_exists(_script):
		ready_for_use = false
		status = "Local Python service is unavailable"
		updated.emit()
		return
	var input := ""
	if rehearsal:
		if FileAccess.get_sha256(REHEARSAL) != REHEARSAL_HASH:
			status = "The fictional Gnus pack is missing or changed."
			updated.emit()
			return
		input = ProjectSettings.globalize_path(REHEARSAL)
	else:
		input = OS.get_environment("WC_GNUS_EXCERPTS")
		if input.is_empty():
			input = root.path_join("../../local-inputs/gnus/reviewed-excerpts.json")
	synthetic = rehearsal
	_excerpts = input.simplify_path()
	var out_root := root.path_join("../out/gnus").simplify_path()
	DirAccess.make_dir_recursive_absolute(out_root)
	_session = out_root.path_join("session-%d-%d" % [Time.get_ticks_usec(), randi()]).simplify_path()
	DirAccess.make_dir_recursive_absolute(_session)
	ready_for_use = false
	status = "Starting isolated Emacs and Gnus"
	updated.emit()
	send_cmd("begin")

func send_cmd(kind: String, id: String = "") -> void:
	if _closing:
		return
	if not ["begin", "summary", "return", "triage", "focus", "select", "read", "unread", "submit", "receipts"].has(kind):
		status = "Unsupported mail action"
		updated.emit()
		return
	_queue.append({"kind": kind, "id": id})
	_start_next()

func finish() -> void:
	_closing = true
	_queue.clear()
	ready_for_use = false
	status = "Closing local Gnus session"
	updated.emit()
	if not _busy:
		_cleanup()

func _start_next() -> void:
	if _busy or _closing or _queue.is_empty():
		return
	_ticket += 1
	var command: Dictionary = _queue.pop_front()
	var request_path := _session.path_join("request-%06d.json" % _ticket)
	_response_path = _session.path_join("response-%06d.json" % _ticket)
	var file := FileAccess.open(request_path, FileAccess.WRITE)
	if file == null:
		status = "Cannot write the local Gnus request"
		updated.emit()
		return
	file.store_string(JSON.stringify(command) + "\n")
	file.close()
	var args := [
		_script, "--session", _session,
		"--request", request_path,
		"--response", _response_path,
		"--excerpts", _excerpts,
	]
	_busy = true
	status = "Running native Gnus %s" % String(command.get("kind", "operation"))
	updated.emit()
	_pid = OS.create_process(_python, args, false)
	if _pid <= 0:
		_busy = false
		ready_for_use = false
		status = "Could not start the local Gnus service"
		updated.emit()
		_start_next()

func _process(_delta: float) -> void:
	if not _busy:
		return
	if FileAccess.file_exists(_response_path):
		var raw := FileAccess.get_file_as_string(_response_path)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			latest = parsed
			ready_for_use = bool(latest.get("ready_for_use", false))
			status = String(latest.get("status", "Gnus response received"))
		else:
			ready_for_use = false
			status = "The local Gnus service returned invalid JSON"
		_busy = false
		_pid = -1
		DirAccess.remove_absolute(_response_path)
		updated.emit()
		if _closing:
			_cleanup()
		else:
			_start_next()
	elif _pid > 0 and not OS.is_process_running(_pid):
		_busy = false
		_pid = -1
		ready_for_use = false
		status = "The required Emacs/Gnus service exited without a response"
		updated.emit()
		if _closing:
			_cleanup()

func _cleanup() -> void:
	if not _session.is_empty() and DirAccess.dir_exists_absolute(_session):
		_remove_tree(_session)
	_session = ""
	_busy = false
	_pid = -1
	status = "Closed"
	updated.emit()
	queue_free()

func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(path.path_join(name))
	for name in dir.get_directories():
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(path)

func _find_python() -> String:
	for candidate in ["/opt/homebrew/bin/python3", "/usr/bin/python3"]:
		if FileAccess.file_exists(candidate):
			return candidate
	for directory in OS.get_environment("PATH").split(":", false):
		var candidate := directory.path_join("python3")
		if FileAccess.file_exists(candidate):
			return candidate
	return ""
