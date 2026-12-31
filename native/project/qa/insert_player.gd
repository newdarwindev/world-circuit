extends SceneTree

const Player = preload("res://floor/insert_player.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var uninitialized: Node = Player.new()
	_check(not uninitialized.cue_reel("lion"), "pre-setup cue rejected safely")
	_check(uninitialized.failed, "pre-setup cue reports missing setup")
	uninitialized.free()
	var host := Node.new()
	root.add_child(host)
	var player: Node = Player.new()
	host.add_child(player)
	player.setup(host, true)
	_check(player.viewport.size == Vector2i(640, 360), "low-detail viewport")
	_check(not player.cue({"kind": "still", "texture": null}), "missing still rejected")
	_check(not player.cue_reel("otter"), "unverified reel rejected")
	_check(player.failed and not player.playing, "missing source is safe")
	var still := _synthetic_still()
	_check(player.cue_reference(still, "Synthetic QA still"), "synthetic still accepted")
	for frame in 8:
		player.advance(0.05)
		await process_frame
	_check(player.fade_alpha > 0.8, "still fades in")
	_check(player.state().label == "Reference still · not animation", "still is honestly labeled")
	player.pause()
	_check(player.paused, "still pause state")
	_check(player.resume(), "still resumes")
	player.skip(0.04)
	for frame in 8:
		player.advance(0.01)
		await process_frame
	_check(player.ended and not player.playing, "still skip fades out")
	_check(player.cue_reel("lion"), "verified silent character reel loads")
	_check(player.state().label == "Approved silent character reel", "reel is honestly labeled")
	_check(player.video.volume_db <= -80.0, "clip audio is muted")
	for frame in 3:
		await process_frame
	player.pause()
	_check(player.paused, "video pauses")
	_check(player.resume(), "video resumes")
	player.skip(0.04)
	for frame in 8:
		player.advance(0.01)
		await process_frame
	_check(player.ended and not player.playing, "video skip fades out")
	_check(player.cue_highlight("zoo-shift"), "verified silent gameplay highlight loads")
	_check(player.state().label == "Silent gameplay highlight", "highlight is honestly labeled")
	_check(not player.cue_highlight("../outside"), "highlight id is allowlisted")
	_check(player.failed and player.failure != "", "invalid source returns a clear failure")
	host.queue_free()
	await process_frame
	if failures.is_empty():
		print("insert player QA: still, fade, pause, resume, skip, silent reel, highlight and missing-input checks passed")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)

func _synthetic_still() -> Texture2D:
	var image := Image.create(64, 36, false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			image.set_pixel(x, y, Color(float(x) / 63.0, float(y) / 35.0, 0.24, 1.0))
	return ImageTexture.create_from_image(image)

func _check(ok: bool, name: String) -> void:
	if not ok:
		failures.append(name)
