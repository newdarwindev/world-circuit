extends "res://qa/meeting_lab.gd"
## Exercise all eight original games through the Meeting Studio screen and 3D board.

const MODES := [
	"portal-arcade", "zoo-shift", "game-mutation", "camera-tag",
	"world-anarchy", "windowball", "perspective-break", "director-cut",
]


func browser_point(uv: Vector2) -> Vector2:
	return room.hud.glass.position + room.hud.glass.size * uv


func browser_click(x: float, y: float) -> void:
	var point := browser_point(Vector2(x / 1200.0, y / 720.0))
	await click(point)


func browser_key(code: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	root.push_input(down, true)
	await frame(2)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	root.push_input(up, true)
	await frame(2)


func browser_wheel_down() -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = browser_point(Vector2(0.75, 0.66))
	wheel.global_position = wheel.position
	wheel.factor = 1.0
	wheel.pressed = true
	root.push_input(wheel, true)
	await frame(3)


func start_live(mode: String) -> void:
	# These coordinates are the verified 1200 × 720 original game controls.
	match mode:
		"portal-arcade":
			await browser_click(415, 617)
		"zoo-shift":
			await browser_click(189, 666)
			await settle(.42)
			await browser_click(600, 539)
		"game-mutation":
			await browser_click(572, 693)
		"camera-tag":
			await browser_click(600, 374)
			await settle(.38)
			await browser_wheel_down()
			await settle(.38)
			await snap("camera-before")
			await browser_click(1002, 688)
			await settle(.35)
			await snap("camera-after")
		"world-anarchy":
			await browser_click(583, 351)
			await browser_key(KEY_RIGHT)
		"windowball":
			await browser_click(600, 360)
			await browser_key(KEY_SPACE)
		"perspective-break":
			await browser_click(470, 606)
		"director-cut":
			await browser_click(968, 542)


func textured(texture: Texture2D) -> Dictionary:
	if texture == null:
		return {"available": false}
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return {"available": false}
	var low := 1.0
	var high := 0.0
	var distinct := {}
	var y_step := maxi(1, int(image.get_height() / 14))
	var x_step := maxi(1, int(image.get_width() / 20))
	for y in range(0, image.get_height(), y_step):
		for x in range(0, image.get_width(), x_step):
			var color := image.get_pixel(x, y)
			var luminance := color.get_luminance()
			low = minf(low, luminance)
			high = maxf(high, luminance)
			distinct[color.to_rgba32()] = true
	return {"available": true, "size": [image.get_width(), image.get_height()],
		"luminance_span": high - low, "distinct_samples": distinct.size()}


func texture_signature(texture: Texture2D) -> PackedByteArray:
	if texture == null:
		return PackedByteArray()
	var image := texture.get_image()
	if image == null or image.is_empty():
		return PackedByteArray()
	image.resize(40, 24, Image.INTERPOLATE_BILINEAR)
	return image.get_data()


func select_mode(mode: String) -> bool:
	for _attempt in MODES.size():
		if room.screens.mode_id() == mode:
			return true
		if not await tap("film-mode"):
			return false
	return room.screens.mode_id() == mode


func game_snapshot(mode: String) -> Dictionary:
	var arcade = room.screens.arcade
	var frame_state: Dictionary = arcade.game.scene_frame()
	var board: Dictionary = frame_state.get("board", {})
	return {
		"mode": frame_state.get("mode", ""),
		"tick": frame_state.get("tick", -1),
		"phase": board.get("phase", ""),
		"board_version": board.get("v", 0),
		"items": board.get("items", []).size() if board.get("items", []) is Array else 0,
		"round": arcade.game.last.get("round", {}),
		"offline": arcade.game.last.get("offline", false),
		"requested_mode": mode,
	}


func stop_source(arcade) -> bool:
	var desk := await tap("screen-room")
	var stopped := await tap("film-stop")
	var inactive := await wait_until(func() -> bool: return not arcade.active, 300)
	return desk and stopped and inactive


func sweep_mode(mode: String) -> void:
	var arcade = room.screens.arcade
	if room.panel!="menu":await tap("menu")
	var tapped := await tap("screen-room")
	check(mode + " projection desk opened", tapped and room.screens != null)
	if not tapped or room.screens == null:
		return
	check(mode + " source selected", await select_mode(mode), {"selected": room.screens.mode_id()})
	if room.screens.mode_id() != mode:
		return
	check(mode + " arcade source started", await tap("film-arcade"), {"status": arcade.status()})
	if not await wait_until(func() -> bool:
		return arcade.ready_for_input() and arcade.game.scene_frame().get("mode", "") == mode
	, 16000):
		check(mode + " original live frame", false, {"status": arcade.status(), "trouble": arcade.trouble})
		await stop_source(arcade)
		return
	await settle(.32)
	check(mode + " original live frame", arcade.game.received>=1 and arcade.game.pixels!=null, game_snapshot(mode))

	if not room.magnify:
		check(mode + " hand-held lens opens", await tap("lens"), {"magnify": room.magnify})
	if not room.hud.glass.has_area():
		check(mode + " lens has input bounds", false, {"glass": room.hud.glass})
		await stop_source(arcade)
		return

	var idle_frame: Dictionary = arcade.game.scene_frame()
	var idle_tick := int(idle_frame.get("tick", -1))
	var idle_pixels := texture_signature(arcade.game.pixels)
	await start_live(mode)
	var playing := await wait_until(func() -> bool:
		var frame_state: Dictionary = arcade.game.scene_frame()
		var board: Dictionary = frame_state.get("board", {})
		return frame_state.get("mode", "") == mode and board.get("phase", "") in ["play", "watch"] and int(frame_state.get("tick", -1))>idle_tick
	, 7000)
	var observation := game_snapshot(mode)
	check(mode + " observed substantive live state", playing and observation.board_version == 1
		and observation.items > 0 and observation.tick > idle_tick and observation.offline,
		observation)
	if not playing:
		await snap("failed-"+mode)
		await stop_source(arcade)
		return

	await settle(.32)
	var live_visual := textured(arcade.game.pixels)
	var live_pixels := texture_signature(arcade.game.pixels)
	check(mode + " live screenshot visible and advanced", live_visual.available
		and live_visual.distinct_samples > 8 and live_pixels != idle_pixels,
		{"visual": live_visual, "pixels_changed": live_pixels != idle_pixels, "idle_tick": idle_tick, "tick": observation.tick})
	check(mode + " native source selected", await tap("film-native"), {"source": room.screens.kind})
	var native_ready := await wait_until(func() -> bool:
		return arcade.tabletop.active and room.device_texture() == arcade.tabletop.get_texture()
	, 900)
	check(mode + " actual native tabletop projected", native_ready,
		{"active": arcade.tabletop.active, "device_matches": room.device_texture() == arcade.tabletop.get_texture(), "view_mode": arcade.tabletop.mode})
	if native_ready:
		await settle(.36)
		await snap("board-"+mode)
		var visual := textured(room.device_texture())
		check(mode + " native projection contains rendered detail", visual.available and visual.distinct_samples > 8 and visual.luminance_span > 0.08, visual)
		check(mode + " projected board retains observed evidence", arcade.tabletop.mode == mode
			and arcade.tabletop.source_frame == arcade.game.pixels and arcade.tabletop.active,
			{"mode": arcade.tabletop.mode, "tick": observation.tick, "phase": observation.phase, "items": observation.items})

	check(mode + " source returns to original arcade", await tap("film-native"), {"status": arcade.status()})
	var original_ready := await wait_until(func() -> bool:
		return room.device_texture() == arcade.game.pixels and arcade.game.pixels != null
	, 600)
	check(mode + " original texture restored", original_ready and arcade.ready_for_input(),
		{"device_matches": room.device_texture() == arcade.game.pixels, "status": arcade.status()})
	var stopped := await stop_source(arcade)
	check(mode + " source stopped cleanly", stopped, {"status": arcade.status()})
	check(mode + " no live process remains", not arcade.active and arcade.game.pid < 0 and not arcade.tabletop.active,
		{"active": arcade.active, "pid": arcade.game.pid, "tabletop": arcade.tabletop.active})


func layout() -> void:
	if not check("meeting room ready", room.running and room.screens != null, {"running": room.running}):
		return
	await tap("menu")
	for mode in MODES:
		await sweep_mode(mode)
	if room.screens.arcade.active:
		await tap("screen-room")
		await tap("film-stop")
	if room.magnify:
		await tap("lens")
	check("all eight modes exercised", evidence.filter(func(row: Dictionary) -> bool:
		return String(row.get("case", "")).ends_with(" projected board retains observed evidence") and bool(row.get("passed", false))
	).size() == MODES.size())
	print("ARCADE_SWEEP ", MODES.size(), " original modes; failures=", failures)
