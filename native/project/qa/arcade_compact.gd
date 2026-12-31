extends "res://qa/arcade_sweep.gd"
## Responsive live-game QA: one Windowball process survives three orientations.

func button_info(id: String) -> Dictionary:
	for item in room.hud.targets:
		if item.id == id:
			return item
	return {}


func choice_label(id: String) -> String:
	for item in room.choices():
		if item[0] == id:
			return str(item[1])
	return ""


func screen_tap(id: String) -> bool:
	var item := button_info(id)
	if item.is_empty():
		return false
	await touch_at(item.r.get_center())
	return true


func touch_at(point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	await frame(3)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await frame(3)


func check_targets(where: String) -> void:
	var ids := {}
	var invalid: Array = []
	var overlaps: Array = []
	var seen_rects := {}
	for item in room.hud.targets:
		var rect: Rect2 = item.r
		var id := str(item.id)
		ids[id] = int(ids.get(id, 0)) + 1
		if rect.position.x < -0.5 or rect.position.y < -0.5 or rect.end.x > root.size.x + 0.5 \
			or rect.end.y > root.size.y + 0.5 or rect.size.x < 40.0 or rect.size.y < 40.0 \
			or room.hud.hit(rect.get_center()) != id:
			invalid.append({"id": id, "rect": rect})
		for other in seen_rects:
			if rect.intersects(seen_rects[other]):
				overlaps.append([id, other])
		if room.hud.glass.has_area() and rect.intersects(room.hud.glass):
			overlaps.append([id, "glass"])
		seen_rects[id] = rect
	var duplicates: Array = []
	for id in ids:
		if ids[id] != 1:
			duplicates.append({"id": id, "count": ids[id]})
	var missing := []
	for id in ["menu", "film-hold", "hand-over", "lens", "film-native", "camera", "screen-room"]:
		if not ids.has(id): missing.append(id)
	check(where + " controls are bounded and touch-sized", invalid.is_empty() and duplicates.is_empty()
		and overlaps.is_empty() and missing.is_empty(), {"viewport": root.size, "targets": room.hud.targets.size(),
		"invalid": invalid, "duplicates": duplicates, "overlaps": overlaps, "missing": missing})


func resize_to(dimensions: Vector2i) -> void:
	root.size = dimensions
	await frame(12)
	check("rendered viewport and HUD resize to " + str(dimensions), root.size == dimensions
		and root.get_texture().get_size() == Vector2(dimensions) and room.hud.size == Vector2(dimensions),
		{"window": root.size, "texture": root.get_texture().get_size(), "hud": room.hud.size})


func right_key(pressed: bool) -> void:
	# Use the same input owner that has to release the key on pause and board changes.
	var event := InputEventKey.new()
	event.keycode = KEY_RIGHT
	event.physical_keycode = KEY_RIGHT
	event.pressed = pressed
	root.push_input(event, true)
	await frame(2)


func wait_mode(arcade, mode: String, timeout_ms: int) -> bool:
	return await wait_until(func() -> bool:
		return arcade.ready_for_input() and arcade.game.scene_frame().get("mode", "") == mode
	, timeout_ms)


func check_reading_lens(arcade, fitted: Rect2) -> void:
	var before: int = arcade.game.writes
	var pixels: Vector2 = arcade.game.pixels.get_size()
	if not check("portrait zoom opens by touch", await screen_tap("game-lens-zoom")):
		return
	var close: Rect2 = room.hud.glass
	var crop: Rect2 = room.hud.game_region
	check("close-up shows native pixels without stretching", close.size.is_equal_approx(crop.size * pixels)
		and close.size.y > fitted.size.y and crop.size.x < 1.0 and crop.size.y < 1.0,
		{"texture": pixels, "crop": crop, "glass": close})
	check_targets("portrait close-up")
	await snap("compact-03a-portrait-close")
	var moved := await screen_tap("game-lens-left") and await screen_tap("game-lens-down")
	await snap("compact-03b-portrait-rules")
	moved = moved and await screen_tap("game-lens-left")
	crop = room.hud.game_region
	check("pan reaches bottom-left rules without sending game input", moved and is_zero_approx(crop.position.x)
		and is_equal_approx(crop.end.y, 1.0) and room.hud.glass == close and arcade.game.writes == before,
		{"crop": crop, "writes_delta": arcade.game.writes - before})
	# Independently count from the source's left and bottom edges at 1:1 scale.
	var point := close.position + close.size * Vector2(.74, .37)
	var expected := Vector2((point.x - close.position.x) / pixels.x, 1.0 - (close.end.y - point.y) / pixels.y)
	await touch_at(point)
	var actual: Vector2 = arcade.game.previous_target
	check("panned touch reaches the original X and Y and releases", actual.distance_to(expected) < .001
		and arcade.game.writes == before + 2 and room.circuit_input.pointer == -2 and not arcade.game.dragging,
		{"screen": point, "expected": expected, "actual": actual, "writes_delta": arcade.game.writes - before})
	var after_touch: int = arcade.game.writes
	var returned := await screen_tap("game-lens-right") and await screen_tap("game-lens-up")
	var opposite: Rect2 = room.hud.game_region
	check("pan reverses on both axes", returned and opposite.position.x > crop.position.x
		and opposite.position.y < crop.position.y, {"from": crop, "to": opposite})
	check("Fit restores the whole game without sending another input", await screen_tap("game-lens-fit")
		and room.hud.game_region == Rect2(0,0,1,1) and room.hud.glass == fitted and arcade.game.writes == after_touch,
		{"glass": room.hud.glass, "crop": room.hud.game_region, "writes_delta": arcade.game.writes - after_touch})


func layout() -> void:
	if not check("meeting room ready", room.running and room.screens != null, {"running": room.running}):
		return
	await tap("menu")
	await tap("screen-room")
	check("Windowball selected", await select_mode("windowball"), {"mode": room.screens.mode_id()})
	check("Windowball source started", await tap("film-arcade"), {"status": room.screens.status()})
	var arcade = room.screens.arcade
	if not await wait_mode(arcade, "windowball", 16000):
		check("original Windowball ready", false, {"status": arcade.status(), "trouble": arcade.trouble})
		await stop_source(arcade)
		return
	var pid: int = arcade.game.pid
	check("original Windowball ready", pid > 0 and arcade.game.pixels != null,
		{"pid": pid, "tick": arcade.game.scene_frame().get("tick", -1), "status": arcade.status()})
	if not room.magnify:
		check("open live game lens", await tap("lens"), {"magnify": room.magnify})
	await start_live("windowball")
	var playing := await wait_until(func() -> bool:
		var state: Dictionary = arcade.game.scene_frame()
		return state.get("mode", "") == "windowball" and state.get("board", {}).get("phase", "") in ["play", "watch"]
	, 7000)
	check("actual glass click and Space start Windowball", playing,
		{"phase": arcade.game.scene_frame().get("board", {}).get("phase", ""), "pid": arcade.game.pid})
	if not playing:
		await stop_source(arcade)
		return
	await settle(.22)
	await snap("compact-01-live-wide")
	await resize_to(Vector2i(390, 844))
	check("rotation preserves the open lens", room.magnify and room.hud.glass.has_area()
		and choice_label("lens") == "Reduce", {"glass": room.hud.glass, "label": choice_label("lens")})
	check("portrait can close the existing lens", await screen_tap("lens") and not room.magnify)
	var writes_before: int = arcade.game.writes
	await snap("compact-02-portrait")
	check("portrait orientation keeps the same game", room.hud.mobile and arcade.game.pid == pid
		and arcade.ready_for_input(), {"viewport": root.size, "mobile": room.hud.mobile, "pid": arcade.game.pid, "status": arcade.status()})
	check_targets("portrait")
	check("portrait offers Enlarge", choice_label("lens") == "Enlarge",
		{"label": choice_label("lens"), "magnify": room.magnify})
	var portrait_lens := button_info("lens")
	var portrait_glass := Rect2()
	check("portrait Enlarge target exists", not portrait_lens.is_empty(), {"glass": room.hud.glass})
	if not portrait_lens.is_empty():
		var lens_rect: Rect2 = portrait_lens.r
		check("portrait Enlarge target is at least 40 pixels", lens_rect.size.x >= 40.0 and lens_rect.size.y >= 40.0,
			{"rect": lens_rect})
		check("touch Enlarge is delivered once", await screen_tap("lens") and room.magnify
			and room.hud.glass.has_area() and arcade.game.writes == writes_before,
			{"magnify": room.magnify, "writes_delta": arcade.game.writes - writes_before})
		check("Reduce state is offered", choice_label("lens") == "Reduce", {"label": choice_label("lens")})
		portrait_glass = room.hud.glass
		check_targets("enlarged portrait")
		await snap("compact-03-portrait-enlarged")
		await check_reading_lens(arcade, portrait_glass)
		var close_writes: int = arcade.game.writes
		check("touch Reduce closes lens once", await screen_tap("lens") and not room.magnify and not room.hud.glass.has_area(),
			{"magnify": room.magnify, "game_write_delta": arcade.game.writes - close_writes})
		check("lens touches never write game actions", arcade.game.writes == close_writes,
			{"before": close_writes, "after": arcade.game.writes})

	if await screen_tap("lens") and room.hud.glass.has_area():
		await click(room.hud.glass.get_center())
	await right_key(true)
	check("live key is held before pause", room.circuit_input.focused and room.circuit_input.held.has(KEY_RIGHT)
		and arcade.game.down.has("ArrowRight"), {"focused": room.circuit_input.focused, "down": arcade.game.down.keys()})
	var hold_writes: int = arcade.game.writes
	check("touch Pause control is reachable", button_info("film-hold").size() > 0, {"targets": room.hud.targets.size()})
	var pause_touch := await screen_tap("film-hold")
	var paused := await wait_until(func() -> bool:
		return room.screens.manual_hold and arcade.game.last.get("paused", false)
	, 2600)
	check("pause sends one key release and one pause", pause_touch and paused and arcade.game.down.is_empty()
		and room.circuit_input.held.is_empty() and not room.circuit_input.focused and arcade.game.writes == hold_writes + 2,
		{"paused": arcade.game.last.get("paused", false), "manual_hold": room.screens.manual_hold,
		"down": arcade.game.down.keys(), "writes_delta": arcade.game.writes - hold_writes})
	var writes_paused: int = arcade.game.writes
	await right_key(false)
	check("held game rejects new input", not arcade.key(KEY_SPACE, true) and arcade.game.writes == writes_paused,
		{"writes_before": writes_paused, "writes_after": arcade.game.writes, "status": arcade.status()})
	var resume_touch := await screen_tap("film-hold")
	var resumed := await wait_mode(arcade, "windowball", 2600)
	check("one touch resumes the same game", resume_touch and resumed and arcade.game.pid == pid,
		{"resumed": resumed, "pid": arcade.game.pid, "status": arcade.status()})
	check("portrait can return to the studio after resume", await screen_tap("lens") and not room.magnify)
	await snap("compact-04-portrait-resumed")

	await resize_to(Vector2i(844, 390))
	check("landscape orientation keeps the same game", not room.hud.mobile and arcade.game.pid == pid
		and arcade.ready_for_input(), {"viewport": root.size, "mobile": room.hud.mobile, "pid": arcade.game.pid})
	check_targets("landscape")
	check("landscape exposes its Enlarge control", choice_label("lens") == "Enlarge",
		{"label": choice_label("lens"), "glass": room.hud.glass})
	var landscape_writes: int = arcade.game.writes
	check("landscape touch enlarges the game", await screen_tap("lens") and room.magnify and room.hud.glass.has_area()
		and choice_label("lens") == "Reduce" and arcade.game.writes == landscape_writes, {"glass": room.hud.glass})
	check_targets("enlarged landscape")
	var glass: Rect2 = room.hud.glass
	check("landscape gives the game more space", glass.size.x > portrait_glass.size.x
		and glass.size.y > portrait_glass.size.y and Rect2(Vector2.ZERO, room.hud.size).encloses(glass),
		{"portrait": portrait_glass, "landscape": glass})
	await snap("compact-05-landscape")
	check("landscape touch reduces the game", await screen_tap("lens") and not room.magnify
		and not room.hud.glass.has_area() and arcade.game.writes == landscape_writes)

	await resize_to(Vector2i(1440, 900))
	await snap("compact-06-restored-wide")
	check("return to wide keeps one live game", arcade.game.pid == pid and arcade.active and arcade.ready_for_input(),
		{"viewport": root.size, "pid": arcade.game.pid, "status": arcade.status()})
	check_targets("restored wide")
	check("restore the game lens and keyboard focus", await tap("lens") and room.magnify
		and await tap("film-input") and room.circuit_input.focused)
	await right_key(true)
	check("board switch starts with a held key", room.circuit_input.held.has(KEY_RIGHT)
		and arcade.game.down.has("ArrowRight"), {"down": arcade.game.down.keys()})
	var board_press_id: int = arcade.game.pid
	check("select native 3D board", await tap("film-native"), {"wanted": arcade.wanted_board})
	var board_ready := await wait_until(func() -> bool:
		return arcade.tabletop.active and room.device_texture() == arcade.tabletop.get_texture()
	, 1400)
	check("3D board is the actual device texture and releases input", board_ready and arcade.game.pid == board_press_id
		and arcade.game.down.is_empty() and room.circuit_input.held.is_empty() and not room.circuit_input.focused,
		{"active": arcade.tabletop.active, "device_matches": room.device_texture() == arcade.tabletop.get_texture(),
		"down": arcade.game.down.keys(), "pid": arcade.game.pid})
	await right_key(false)
	await snap("compact-07-native-board")
	check("return to original board without restart", await tap("film-native") and arcade.game.pid == pid,
		{"pid": arcade.game.pid, "active": arcade.active})
	await stop_source(arcade)
	root.size = Vector2i(1440, 900)
	await frame(8)
	check("stop leaves no child process or held input", not arcade.active and arcade.game.pid < 0
		and arcade.game.down.is_empty() and not arcade.tabletop.active,
		{"active": arcade.active, "pid": arcade.game.pid, "down": arcade.game.down,
		"tabletop": arcade.tabletop.active, "writes_at_start": writes_before})
	print("ARCADE_COMPACT windowball responsive checks failures=", failures)
