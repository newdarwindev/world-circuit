extends SceneTree
## Headless integration child for the fixed Stean workshop launcher.
## It observes only the local synthetic seat/game state and writes one JSON receipt.
const RoomScene := preload("res://floor/room.tscn")
const Inbound := preload("res://partners/inbound.gd")
var room: Control
var output_path := ""
var run_id := ""
var requested := {}
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func _arg_value(args: PackedStringArray, name: String) -> String:
	var index := args.find(name)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""

func _receipt(data: Dictionary) -> void:
	if output_path.is_empty(): return
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(data, "  ") + "\n")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	output_path = _arg_value(args, "--out")
	run_id = _arg_value(args, "--launcher-run")
	if DisplayServer.get_name() != "headless" or not args.has("--qa") or run_id.is_empty():
		_receipt({"schema":"wc-launcher-child/1", "status":"REJECTED", "reason":"headless-qa-required"})
		quit(2)
		return
	requested = Inbound.parse(args)
	if not requested.get("accepted", false) or not requested.get("requested", false):
		_receipt({"schema":"wc-launcher-child/1", "status":"REJECTED", "reason":"startup-arguments-rejected"})
		quit(2)
		return
	room = RoomScene.instantiate()
	root.add_child(room)
	var deadline := Time.get_ticks_msec() + 45000
	var observed := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if room.browser.problem:
			failures.append("browser-startup")
			break
		var paper: Dictionary = room.browser.last.get("paper", {})
		var native_id := str(requested.get("fixture_id", ""))
		var expected_mode := "zoo-shift" if requested.get("fixture") == "shift" else "stage"
		if room.seat.active == native_id and room._linked and room.entered_from == requested.get("entry") and room.s.mode == expected_mode and paper.get("fixture") == "PB-01" and paper.get("source") == "synthetic / offline":
			observed = true
			break
	if not observed and failures.is_empty(): failures.append("launch-not-observed")
	var result := {
		"schema":"wc-launcher-child/1",
		"run_id":run_id,
		"status":"PASS" if failures.is_empty() else "FAIL",
		"display":"headless",
		"requested":{"entry":requested.get("entry", ""),"fixture":requested.get("fixture", ""),"fixture_id":requested.get("fixture_id", "")},
		"observed":{"active_fixture":room.seat.active,"entered_from":room.entered_from,"linked":room._linked,"room_mode":room.s.mode,"paper_fixture":room.browser.last.get("paper", {}).get("fixture", ""),"paper_source":room.browser.last.get("paper", {}).get("source", ""),"browser_frames":room.browser.received,"browser_online":room.browser.online},
		"failures":failures,
	}
	_receipt(result)
	print("WC_LAUNCHER_CHILD " + JSON.stringify(result))
	room.browser.stop()
	room.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
