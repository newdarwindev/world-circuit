extends SceneTree
## Headless lifecycle checks for the isolated projected take wrapper.
const ScreenTake = preload("res://floor/screen_take.gd")
const Relay = preload("res://floor/public_relay.gd")
const Session = preload("res://floor/session.gd")
var checks: Array[String] = []
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, ok: bool) -> void:
	checks.append(label)
	if not ok:
		failures.append(label)

func _packet() -> Dictionary:
	var source = Session.new()
	source.setup("director-cut", 712)
	if not source.handle("agree", "local-rehearsal"):
		return {}
	return Relay.new().packet_from_session(source, 1)

func _run() -> void:
	var take := ScreenTake.new()
	root.add_child(take)
	check("rejects_missing_packet", not take.start({}, true) and not take.fault.is_empty())
	var packet := _packet()
	check("fixture_is_public_schema", packet.get("schema", "") == "wc-public-relay/1")
	var injected := packet.duplicate(true)
	injected["file_path"] = "/tmp/never-read.json"
	check("rejects_unexpected_path_field", not take.start(injected, true))
	check("opens_valid_high_quality_take", take.start(packet, false))
	await process_frame
	await process_frame
	var high_picture := take.picture()
	check("high_program_texture_is_renderable", high_picture != null and high_picture.get_width() == 1280 and high_picture.get_height() == 720)
	check("gallery_controls_are_hidden", take.player != null and not take.player.visible)
	check("zero_duration_take_ends", take.ended() and take.status() == "Complete")
	take.hold(true)
	check("hold_reports_pause", take.status() == "Paused")
	take.turn()
	check("camera_turn_cycles_gallery_view", take.player.view == 1)
	take.restart()
	check("restart_resets_replay", take.player.tick == 0 and take.player.view == 1 and take.status() == "Complete")
	take.stop()
	check("stop_releases_player", take.player == null and take.status() == "Stopped")
	check("opens_valid_low_quality_take", take.start(packet, true))
	await process_frame
	var low_picture := take.picture()
	check("low_program_texture_is_renderable", low_picture != null and low_picture.get_width() == 1280 and low_picture.get_height() == 720)
	check("low_stage_is_configured", take.player != null and take.player.theatre.lite)
	take.stop()
	print(JSON.stringify({"schema":"wc-screen-take-qa/1", "status":"PASS" if failures.is_empty() else "FAIL", "headless":DisplayServer.get_name()=="headless", "checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
