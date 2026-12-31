extends "res://qa/arcade_seats.gd"
## Input to the first changed simulation sample and the corresponding native
## paddle's completed draw. No screenshots, direct game commands or manual pumps.
const TRIALS := 24
var rows: Array[Dictionary] = []
var worker := false
var child := -1
var probe := SampleProbe.new()

# The game has priority -2 and the board -1. A same-priority child runs
# immediately after its parent, before the board consumes the observation.
class SampleProbe extends Node:
	signal sampled(at_us: int)
	func _process(_delta: float) -> void:
		sampled.emit(Time.get_ticks_usec())

func layout() -> void:
	live = room.screens.arcade
	game = live.game
	input = room.circuit_input
	if await open_match():
		probe.process_priority = game.process_priority
		game.add_child(probe)
		for i in TRIALS:
			if not await measure(i): break
		if rows.size() == TRIALS:
			check("last movement stopped after release", await stationary(), context())
		game.remove_child(probe)
	probe.free()
	check("24 complete alternating Cat movements", rows.size() == TRIALS, {"samples": rows.size()})
	if live.active:
		await tap("screen-room")
		await tap("film-stop")
	check("closed with keyboard released", game.pid < 0 and game.down.is_empty() and input.held.is_empty())
	write_response()

func open_match() -> bool:
	if not check("trial save and offline game required", live.testing): return false
	if not await tap("menu") or not await tap("screen-room"): return false
	for i in 8:
		if room.screens.mode_id() == "windowball": break
		if not await tap("film-mode"): return false
	if not check("Windowball selected", room.screens.mode_id() == "windowball"): return false
	if not await tap("film-arcade"): return false
	var ready := await wait_until(func():
		return live.ready_for_input() and board().get("variant") == "classic-cpu" and game.received > 5
	, 15800)
	if not check("original Windowball ready", ready, {"status":live.status()}): return false
	child = game.pid
	worker = game.pictures != null
	if not check("requested JPEG path", game.stream != null and worker == (not args.has("--sync-images"))
			and game.receipt.get("worker") == worker): return false
	await settle(.28)
	if not await tap("lens"): return false
	var glass: Rect2 = room.hud.glass
	if not check("original lens open", room.magnify and glass.has_area() and not live.tabletop.active): return false
	await click(glass.position + glass.size * Vector2(464. / 1200., 194. / 720.))
	for code in [KEY_DOWN, KEY_ENTER]:
		await key(code, true)
		await key(code, false)
	await settle(.48)
	if not check("selected classic-two", await wait_until(func(): return board().get("variant") == "classic-two", 3200)): return false
	await click(glass.get_center())
	await key(KEY_SPACE, true)
	await key(KEY_SPACE, false)
	if not check("two-player match started", await wait_until(func(): return board().get("phase") == "play", 3700)): return false
	if not await tap("lens") or not await tap("film-native"): return false
	if not check("native court active", await wait_until(func(): return live.tabletop.active and not room.magnify, 2800)): return false
	await settle(.35)
	if not await tap("film-input"): return false
	return check("game keys focused on native court", in_match(), context())

func in_match() -> bool:
	var shot: Dictionary = game.scene_frame()
	var view: Dictionary = shot.get("board", {})
	return game.pid == child and live.ready_for_input() and game.last.get("offline", false) \
		and shot.get("mode") == "windowball" and view.get("variant") == "classic-two" and view.get("phase") == "play" \
		and not room.magnify and input.focused and input.available(room) and live.tabletop.active \
		and live.tabletop.mode == "windowball" and live.tabletop.driver != null and live.tabletop.driver.sticks.size() == 2 \
		and live.picture() == live.tabletop.get_texture() and game.receipt.get("worker") == worker

func context() -> Dictionary:
	return {"trial":rows.size() + 1, "status":live.status(), "phase":board().get("phase"),
		"variant":board().get("variant"), "focused":input.focused, "keys":game.down.keys()}

func sticks() -> Vector2:
	var nodes: Array = live.tabletop.driver.sticks
	return Vector2(nodes[0].position.z, nodes[1].position.z)

func matches_scene(y: Vector2, z: Vector2) -> bool:
	return y.x >= 0 and y.y >= 0 and z.distance_to((y / 420. - Vector2(.5, .5)) * 6.3) < .0001

# A key release travels through the same asynchronous pipe. Require fresh
# stationary observations before starting the next movement. Avoid serves
# resetting the paddles by waiting out a ball approaching either goal.
func stationary() -> bool:
	var limit := Time.get_ticks_usec() + 2800000
	var last := paddles()
	var since := Time.get_ticks_usec()
	var samples: int = game.samples
	while Time.get_ticks_usec() < limit:
		await RenderingServer.frame_post_draw
		if not in_match() or not game.down.is_empty() or not input.held.is_empty(): return false
		var pos := paddles()
		if pos != last:
			last = pos
			since = Time.get_ticks_usec()
			samples = game.samples
		if game.samples < samples + 2 or Time.get_ticks_usec() - since < 70000: continue
		for item in board().get("items", []):
			if item[0] == "ball" and float(item[1]) >= 95. and float(item[1]) <= 1105.:
				return matches_scene(pos, sticks())
	return false

func measure(index: int) -> bool:
	if not await stationary(): return check("interrupted before key press", false, context())
	var direction := -1 if index % 2 == 0 else 1
	var event := InputEventKey.new()
	event.keycode = KEY_W if direction < 0 else KEY_S
	event.pressed = true
	var label := "KeyW" if direction < 0 else "KeyS"
	var before := paddles()
	var initial_z := sticks()
	var samples: int = game.samples
	var view_count: int = live.tabletop.count
	var tick: int = int(game.scene_frame().tick)
	var score := str(game.scene_frame().get("readout", "")).get_slice(" · ", 0)
	var writes: int = game.writes
	var row := {"trial":index+1, "key":label, "variant":board().variant, "tick_before":tick, "score":score,
		"cat_y_before":before.x, "owl_y_before":before.y, "cat_z_before":initial_z.x, "owl_z_before":initial_z.y}
	var start_us := Time.get_ticks_usec()
	root.push_input(event, true)
	var error := ""
	if not game.down.has(label) or game.down.size() != 1 or not input.held.get(event.keycode, {}).has(-1) or game.writes != writes + 1:
		error = "keyboard press missed the selected player"
	while error.is_empty() and Time.get_ticks_usec() - start_us < 1800000:
		var sample_us: int = await probe.sampled
		var pos := paddles()
		var moved := pos.x != before.x
		if not in_match() or not game.down.has(label) or pos.y != before.y:
			error = "match interrupted or Owl moved"
		elif score != str(game.scene_frame().get("readout", "")).get_slice(" · ", 0):
			error = "score reset interrupted the movement"
		elif moved and ((pos.x - before.x) * direction <= 0 or game.samples <= samples):
			error = "wrong Cat direction or stale sample"
		await RenderingServer.frame_post_draw
		var post_us := Time.get_ticks_usec()
		if not error.is_empty(): break
		if not in_match():
			error = "projection interrupted before draw"
			break
		var z := sticks()
		if not matches_scene(pos, z) or z.y != initial_z.y:
			error = "native paddles do not match the game sample"
			break
		if not moved: continue
		if (z.x - initial_z.x) * direction <= 0 or live.tabletop.count <= view_count:
			error = "Cat stick did not move in the requested direction"
			break
		row.merge({"press_us":start_us, "observed_us":sample_us, "post_draw_us":post_us,
			"game_ms":(sample_us - start_us) / 1000., "native_post_draw_ms":(post_us - start_us) / 1000.,
			"tick_after":int(game.scene_frame().tick), "view_count":live.tabletop.count,
			"cat_y_after":pos.x, "owl_y_after":pos.y, "cat_z_after":z.x, "owl_z_after":z.y})
		break
	var up: InputEventKey = event.duplicate()
	up.pressed = false
	root.push_input(up, true)
	row.released = game.down.is_empty() and input.held.is_empty() and game.writes == writes + 2
	if not error.is_empty(): return check(error, false, context())
	if not row.has("post_draw_us"): return check("timed out waiting for Cat movement", false, context())
	if not row.released: return check("keyboard release failed", false, context())
	rows.append(row)
	return true

func stats(field: String) -> Dictionary:
	var values: Array[float] = []
	for row in rows: values.append(row[field])
	values.sort()
	var result := {"samples":values.size()}
	for percentile in [50, 95, 99]:
		var rank := ceili(values.size() * percentile / 100.)
		result["p%d_ms" % percentile] = values[rank-1] if rank else null
	return result

func write_response() -> void:
	var report := {"schema":"wc-arcade-response/1", "mode":"windowball", "variant":"classic-two",
		"renderer":RenderingServer.get_current_rendering_method(), "fps_cap":Engine.max_fps,
		"decode_worker":worker, "sync_images":args.has("--sync-images"), "target_samples":TRIALS,
		"game":stats("game_ms"), "native_post_draw":stats("native_post_draw_ms"), "raw":rows,
		"measurement":"Root keyboard press to Godot observation and frame_post_draw of the matching native paddle. Physical scanout excluded.",
		"percentiles":"nearest rank", "errors":failures}
	var file := FileAccess.open(out.path_join("response.json"), FileAccess.WRITE)
	if not file:
		check("write response.json", false)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("ARCADE_RESPONSE worker=", worker, " game=", report.game, " native_post_draw=", report.native_post_draw)
