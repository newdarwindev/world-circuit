extends SceneTree

const HttpFilm := preload("res://floor/http_film.gd")
var film
var failures: Array[String] = []
var events: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	film = HttpFilm.new()
	root.add_child(film)
	film.first_frame.connect(func(_texture): events.append("first-frame"))
	film.frame_ready.connect(func(_texture, meta): events.append("frame-%d" % int(meta.get("sequence",0))))
	film.failed.connect(func(message): events.append("failure:" + message))
	var timeout_s := float(option(OS.get_cmdline_user_args(), "--timeout", "8"))
	if not film.start():
		fail("start() rejected fixture: " + film.problem)
		finish()
		return
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < deadline and film.received < 12 and film.problem.is_empty(): await process_frame
	if film.received < 12: fail("did not receive 12 MJPEG frames: " + film.problem)
	if film.pixels == null or film.pixels.get_size() != Vector2(640,360): fail("ImageTexture size or delivery was wrong")
	if film.source_sequence < 12: fail("source frame sequence did not advance")
	if film.frame_meta.get("version") != 1: fail("frame metadata version was not v1")
	var before_suspend: int = int(film.received)
	film.suspend_stream()
	# The old watchdog used the time since the last frame even during
	# intentional pause, preventing any hold longer than 1.5 s from resuming.
	await create_timer(2.0).timeout
	if film.received != before_suspend: fail("suspended receiver continued consuming frames")
	film.resume_stream()
	deadline = Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < deadline and film.received < before_suspend + 8 and film.problem.is_empty(): await process_frame
	if film.received < before_suspend + 8: fail("MJPEG receiver did not recover after suspend/resume")
	if film.reconnects < 1: fail("recovery was not counted")
	var report: Dictionary = film.metrics()
	if int(report.get("bytes_received",0)) <= 0: fail("no HTTP bytes were accounted")
	if int(report.get("decode_usec",0)) <= 0: fail("JPEG decode timing was not recorded")
	if int(report.get("upload_usec",-1)) < 0: fail("ImageTexture upload timing was invalid")
	film.stop()
	# The old watchdog used the time since the last frame even during
	# intentional pause, preventing any hold longer than 1.5 s from resuming.
	await create_timer(2.0).timeout
	if film.active or film.server_ready: fail("stop did not clear active server state")
	if not film.start(): fail("fixture could not restart after a clean stop")
	deadline = Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < deadline and film.received < 6 and film.problem.is_empty(): await process_frame
	if film.received < 6: fail("fresh server instance did not return frames")
	var summary := {"schema":"wc-http-film-qa/1","interface_version":1,"frames_after_restart":film.received,"metrics":film.metrics(),"events":events,"errors":failures}
	var output := option(OS.get_cmdline_user_args(), "--out")
	if output.is_empty(): output = "user://http-film-qa.json"
	var absolute := output if output.is_absolute_path() else ProjectSettings.globalize_path(output)
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(summary, "\t") + "\n")
		file.close()
	else: fail("could not write QA summary: " + absolute)
	print("HTTP_FILM_QA ", JSON.stringify(summary))
	finish()

func fail(message: String) -> void:
	failures.append(message)
	push_error("HTTP_FILM_QA: " + message)

func finish() -> void:
	if film: film.stop()
	quit(0 if failures.is_empty() else 1)

func option(args: Array, key: String, fallback := "") -> String:
	var i := args.find(key)
	return str(args[i + 1]) if i >= 0 and i + 1 < args.size() else fallback
