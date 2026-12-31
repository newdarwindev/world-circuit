extends "res://qa/arcade_sweep.gd"
## Bounded fixed-camera cadence comparison for the Meeting Studio Windowball path.
## It performs no screenshots during the measured windows.
const CASE_SECONDS := 15.0
const CADENCE_TARGET_MS := 16.667
const TWICE_TARGET_MS := 33.334
var cadence_rows: Array[Dictionary] = []
var cadence_cases: Array[Dictionary] = []

func layout() -> void:
	if not check("meeting room ready", room.running and room.screens != null, {"running": room.running}):
		write_cadence_outputs()
		return
	# Control: render the fixed 3D room with no arcade source or projected browser.
	room.screens.end()
	room.panel = ""
	await set_fixed_camera()
	await settle(1.0)
	cadence_cases.append(await measure_case("room-only-control", false, false))

	# Use the original source mode and real lens/key input to reach Windowball play.
	if room.panel != "menu": await tap("menu")
	var desk_tapped:=await tap("screen-room")
	check("projection source desk opened", desk_tapped and room.panel=="screen-room",
		{"panel":room.panel,"source_active":room.screens.opened})
	check("Windowball selected", await select_mode("windowball"), {"mode": room.screens.mode_id()})
	var arcade = room.screens.arcade
	check("Windowball browser source started", await tap("film-arcade"), {"status": arcade.status()})
	var browser_ready := await wait_until(func() -> bool:
		return arcade.ready_for_input() and arcade.game.pixels != null and arcade.game.received >= 4 and arcade.game.scene_frame().get("mode", "") == "windowball"
	, 16000)
	check("four original browser frames arrived before play", browser_ready, {"received": arcade.game.received, "status": arcade.status()})
	if not browser_ready:
		write_cadence_outputs()
		return
	if not room.magnify:
		check("lens opened for live input", await tap("lens"), {"magnify": room.magnify})
	var initial_tick := int(arcade.game.scene_frame().get("tick", -1))
	await start_live("windowball")
	var played := await wait_until(func() -> bool:
		var frame_state: Dictionary = arcade.game.scene_frame()
		var board: Dictionary = frame_state.get("board", {})
		return frame_state.get("mode", "") == "windowball" and int(frame_state.get("tick", -1)) > initial_tick and board.get("phase", "") in ["play", "watch"]
	, 7000)
	var live_state := game_state(arcade)
	check("Windowball play state advanced", played, live_state)
	# Close the handheld lens and overlay before timing only the room projection.
	if room.magnify: await tap("lens")
	room.panel = ""
	room.screens.output = 0 # Wall + device, same route in both projection cases.
	room.freeze_motion = true
	await set_fixed_camera()
	await settle(1.0)
	check("original browser is the room and wall texture", room.device_texture() == arcade.game.pixels
		and room.screens.picture(true) == arcade.game.pixels,
		{"device_matches_browser": room.device_texture() == arcade.game.pixels,
		"wall_matches_browser": room.screens.picture(true) == arcade.game.pixels})
	cadence_cases.append(await measure_case("windowball-original-browser", true, false))

	# Switch the same running game to its native 3D board, leaving its source live.
	check("native 3D board toggle accepted", await tap("film-native"), {"wanted": arcade.wanted_board})
	var board_ready := await wait_until(Callable(self, "native_board_ready").bind(arcade), 2500)
	check("native 3D board reaches device and wall", board_ready,
		{"active": arcade.tabletop.active, "view_count": arcade.tabletop.count,
		"device_matches_board": room.device_texture() == arcade.tabletop.get_texture(),
		"wall_matches_board": room.screens.picture(true) == arcade.tabletop.get_texture()})
	if board_ready:
		# The original play can naturally finish. Close it and start an identical
		# fresh Windowball session so the native-board window measures live play.
		var desk_reopened := await tap("screen-room")
		var old_source_stopped := await tap("film-stop")
		await tap("menu")
		var fresh_desk_opened := await tap("screen-room")
		var fresh_mode_selected := await select_mode("windowball")
		var fresh_source_started := await tap("film-arcade")
		var fresh_ready := await wait_until(Callable(self, "windowball_source_ready").bind(arcade), 16000)
		check("fresh Windowball source before native timing", desk_reopened and old_source_stopped
			and fresh_desk_opened and fresh_mode_selected and fresh_source_started and fresh_ready,
			{"old_source_stopped": old_source_stopped, "fresh_received": arcade.game.received,
			"fresh_ready": fresh_ready, "status": arcade.status()})
		if not fresh_ready:
			write_cadence_outputs()
			return
		if not room.magnify: await tap("lens")
		var fresh_initial_tick := int(arcade.game.scene_frame().get("tick", -1))
		await start_live("windowball")
		var fresh_played := await wait_until(Callable(self, "windowball_play_advanced").bind(arcade, fresh_initial_tick), 7000)
		check("fresh Windowball advanced for native board", fresh_played, game_state(arcade))
		if room.magnify: await tap("lens")
		room.panel = ""
		room.screens.output = 0
		await set_fixed_camera()
		await settle(1.0)
		var fresh_board_selected := await tap("film-native")
		var fresh_board_ready := await wait_until(Callable(self, "native_board_ready").bind(arcade), 2500)
		check("fresh native board projected before timing", fresh_board_selected and fresh_board_ready,
			{"active": arcade.tabletop.active, "view_count": arcade.tabletop.count})
		if not fresh_board_ready:
			write_cadence_outputs()
			return
		await set_fixed_camera()
		await settle(1.0)
		cadence_cases.append(await measure_case("windowball-native-3d-board", true, true))
		var toggled_back := await tap("film-native")
		var original_restored := await wait_until(Callable(self, "original_browser_ready").bind(arcade), 2500)
		check("browser original toggle restored", toggled_back and original_restored, {"device_matches_browser": room.device_texture() == arcade.game.pixels,
		"view_count": arcade.tabletop.count})
	else:
		check("native 3D board measurement omitted", false, {"status": arcade.status()})

	check("all cadence cases recorded", cadence_cases.size() == 3, {"cases": cadence_cases.size()})
	write_cadence_outputs()
	print("ARCADE_CADENCE cases=", cadence_cases.size(), " failures=", failures.size())

func set_fixed_camera() -> void:
	room.freeze_motion = true
	room.s.shot = 0
	room.current_shot = 0
	room.eased_target = Vector3(0, 1.57, 0.42)
	room.lens.position = Vector3(0, 1.91, 5.35)
	room.lens.fov = 34.0
	room.lens.look_at(Vector3(0, 1.57, 0.42))
	await frame(3)

func native_board_ready(arcade) -> bool:
	return arcade.tabletop.active and room.device_texture() == arcade.tabletop.get_texture() \
		and room.screens.picture(true) == arcade.tabletop.get_texture()

func original_browser_ready(arcade) -> bool:
	return not arcade.tabletop.active and room.device_texture() == arcade.game.pixels \
		and room.screens.picture(true) == arcade.game.pixels

func windowball_source_ready(arcade) -> bool:
	return arcade.ready_for_input() and arcade.game.pixels != null and arcade.game.received >= 4 \
		and arcade.game.scene_frame().get("mode", "") == "windowball"

func windowball_play_advanced(arcade, prior_tick: int) -> bool:
	var frame_state: Dictionary = arcade.game.scene_frame()
	var frame_board: Dictionary = frame_state.get("board", {})
	return int(frame_state.get("tick", -1)) > prior_tick and frame_board.get("phase", "") in ["play", "watch"]

func game_state(arcade) -> Dictionary:
	var state: Dictionary = arcade.game.scene_frame()
	var board: Dictionary = state.get("board", {})
	return {"mode": state.get("mode", ""), "tick": state.get("tick", -1),
		"phase": board.get("phase", ""), "board_version": board.get("v", 0),
		"board_items": board.get("items", []).size() if board.get("items", []) is Array else 0,
		"round_status": arcade.game.last.get("round", {}).get("status", ""),
		"offline": arcade.game.last.get("offline", false),
		"paused": arcade.game.last.get("paused", false)}

func measure_case(label: String, source_expected: bool, board_expected: bool) -> Dictionary:
	var arcade = room.screens.arcade
	var frame_start: int = arcade.game.received if arcade.active else 0
	var skipped_start: int = arcade.game.dropped if arcade.active else 0
	var decode_times: Array[float] = []
	var publish_times: Array[float] = []
	var source_ages: Array[float] = []
	var decoded_bytes := 0
	var view_start: int = arcade.tabletop.count
	var state_start: Dictionary = game_state(arcade) if arcade.active else {}
	var camera_start: Transform3D = room.lens.global_transform
	var fov_start: float = room.lens.fov
	var start_usec := Time.get_ticks_usec()
	var end_usec := start_usec + int(CASE_SECONDS * 1000000.0)
	var prior_post_usec := 0
	var prior_process_usec := 0
	var prior_browser_usec := 0
	var prior_view_usec := 0
	var prior_received: int = frame_start
	var prior_view_count: int = view_start
	var post_intervals: Array[float] = []
	var process_intervals: Array[float] = []
	var browser_intervals: Array[float] = []
	var view_intervals: Array[float] = []
	var unobserved_browser := 0
	var unobserved_view := 0
	var projection_mismatches := 0
	var sample := 0
	while Time.get_ticks_usec() < end_usec:
		await process_frame
		var before_draw_usec := Time.get_ticks_usec()
		var process_interval := -1.0
		if prior_process_usec > 0:
			process_interval = float(before_draw_usec - prior_process_usec) / 1000.0
			process_intervals.append(process_interval)
		var received: int = arcade.game.received if arcade.active else 0
		var view_count: int = arcade.tabletop.count
		var browser_delta := maxi(0, received - prior_received)
		var view_delta := maxi(0, view_count - prior_view_count)
		var browser_interval := -1.0
		var view_interval := -1.0
		var info:Dictionary = arcade.game.receipt if browser_delta>0 else {}
		if not info.is_empty():
			decode_times.append(info.decode_us/1000.)
			publish_times.append(info.publish_us/1000.)
			source_ages.append(info.arrival_to_texture_us/1000.)
			decoded_bytes+=int(info.bytes)
		if browser_delta > 0:
			if prior_browser_usec > 0:
				browser_interval = float(before_draw_usec - prior_browser_usec) / 1000.0
				browser_intervals.append(browser_interval)
			if browser_delta > 1: unobserved_browser += browser_delta - 1
			prior_browser_usec = before_draw_usec
		if view_delta > 0:
			if prior_view_usec > 0:
				view_interval = float(before_draw_usec - prior_view_usec) / 1000.0
				view_intervals.append(view_interval)
			if view_delta > 1: unobserved_view += view_delta - 1
			prior_view_usec = before_draw_usec
		await RenderingServer.frame_post_draw
		var post_usec := Time.get_ticks_usec()
		var post_interval := -1.0
		if prior_post_usec > 0:
			post_interval = float(post_usec - prior_post_usec) / 1000.0
			post_intervals.append(post_interval)
		sample += 1
		var state: Dictionary = arcade.game.scene_frame() if arcade.active else {}
		var sample_browser_path: bool = arcade.active and room.device_texture() == arcade.game.pixels \
			and room.screens.picture(true) == arcade.game.pixels
		var sample_board_path: bool = arcade.active and arcade.tabletop.active \
			and room.device_texture() == arcade.tabletop.get_texture() \
			and room.screens.picture(true) == arcade.tabletop.get_texture()
		var sample_projection_ok: bool = false
		if not source_expected: sample_projection_ok = not arcade.active and not arcade.tabletop.active
		elif board_expected: sample_projection_ok = sample_board_path
		else: sample_projection_ok = sample_browser_path
		if not sample_projection_ok: projection_mismatches += 1
		cadence_rows.append({"case": label, "sample": sample,
			"process_observed_usec": before_draw_usec, "post_draw_usec": post_usec,
			"process_interval_us": int(round(process_interval * 1000.0)) if process_interval >= 0.0 else -1,
			"post_draw_interval_us": int(round(post_interval * 1000.0)) if post_interval >= 0.0 else -1,
			"browser_received": received, "browser_received_delta": browser_delta,
			"browser_receipt_interval_ms": browser_interval,
			"native_view_count": view_count, "native_view_count_delta": view_delta,
			"native_view_interval_ms": view_interval,
			"game_tick": int(state.get("tick", -1)), "game_phase": str(state.get("board", {}).get("phase", "")),
			"projection_path_ok": sample_projection_ok,
			"decode_us":info.get("decode_us",-1),"publish_us":info.get("publish_us",-1),
			"arrival_to_texture_us":info.get("arrival_to_texture_us",-1),"jpeg_bytes":info.get("bytes",0),
			"device_is_browser": arcade.active and room.device_texture() == arcade.game.pixels,
			"wall_is_browser": arcade.active and room.screens.picture(true) == arcade.game.pixels,
			"device_is_native_board": arcade.active and room.device_texture() == arcade.tabletop.get_texture(),
			"wall_is_native_board": arcade.active and room.screens.picture(true) == arcade.tabletop.get_texture()})
		prior_post_usec = post_usec
		prior_process_usec = before_draw_usec
		prior_received = received
		prior_view_count = view_count
	var camera_end: Transform3D = room.lens.global_transform
	var camera_drift := camera_start.origin.distance_to(camera_end.origin)
	var camera_angle_drift := camera_start.basis.get_rotation_quaternion().angle_to(camera_end.basis.get_rotation_quaternion())
	var state_end: Dictionary = game_state(arcade) if arcade.active else {}
	var textures := {"source_active": arcade.active, "browser_texture_available": arcade.active and arcade.game.pixels != null,
		"device_is_browser": arcade.active and room.device_texture() == arcade.game.pixels,
		"wall_is_browser": arcade.active and room.screens.picture(true) == arcade.game.pixels,
		"native_board_active": arcade.tabletop.active,
		"device_is_native_board": arcade.active and room.device_texture() == arcade.tabletop.get_texture(),
		"wall_is_native_board": arcade.active and room.screens.picture(true) == arcade.tabletop.get_texture()}
	var received_delta_total: int = (arcade.game.received - frame_start) if arcade.active else 0
	var view_delta_total: int = arcade.tabletop.count - view_start
	var result := {"case": label, "duration_s": float(Time.get_ticks_usec() - start_usec) / 1000000.0,
		"samples": post_intervals.size(), "process_interval_ms": interval_stats(process_intervals),
		"post_draw_interval_ms": interval_stats(post_intervals),
		"timing_threshold_failures": {"post_draw_over_16_667_ms": count_over(post_intervals, CADENCE_TARGET_MS),
			"post_draw_over_33_334_ms": count_over(post_intervals, TWICE_TARGET_MS),
			"browser_receipt_over_16_667_ms": count_over(browser_intervals, CADENCE_TARGET_MS),
			"browser_receipt_over_33_334_ms": count_over(browser_intervals, TWICE_TARGET_MS),
			"native_view_over_16_667_ms": count_over(view_intervals, CADENCE_TARGET_MS),
			"native_view_over_33_334_ms": count_over(view_intervals, TWICE_TARGET_MS),
			"reported_separately_from_projection_checks": true},
		"browser_receiver_observed_interval_ms": interval_stats(browser_intervals),
		"native_view_count_interval_ms": interval_stats(view_intervals),
		"browser_frames_received": received_delta_total, "unobserved_browser_frame_increments": unobserved_browser,
		"projection_sample_mismatches": projection_mismatches,
		"decode_ms":interval_stats(decode_times),"publish_ms":interval_stats(publish_times),
		"parse_to_texture_ms":interval_stats(source_ages),"displayed_jpeg_bytes":decoded_bytes,
		"decode_worker":arcade.active and arcade.game.pictures!=null,
		"discarded_pictures":arcade.game.dropped-skipped_start if arcade.active else 0,
		"native_view_count_start": view_start, "native_view_count_end": arcade.tabletop.count,
		"native_view_count_delta": view_delta_total, "unobserved_native_view_count_increments": unobserved_view,
		"fixed_camera": {"position": vector3_array(camera_start.origin), "fov_degrees": fov_start,
			"end_position": vector3_array(camera_end.origin), "end_fov_degrees": room.lens.fov,
			"position_drift_m": camera_drift, "angle_drift_radians": camera_angle_drift,
			"stable": camera_drift < 0.0001 and camera_angle_drift < 0.0001 and absf(room.lens.fov - fov_start) < 0.001},
		"textures": textures, "visible_game_state_start": state_start, "visible_game_state_end": state_end}
	check(label + " fixed camera", result.fixed_camera.stable, result.fixed_camera)
	var expected_route_ok := false
	if not source_expected: expected_route_ok = not arcade.active and not arcade.tabletop.active
	elif board_expected: expected_route_ok = textures.browser_texture_available and textures.device_is_native_board and textures.wall_is_native_board
	else: expected_route_ok = textures.browser_texture_available and textures.device_is_browser and textures.wall_is_browser
	check(label + " expected projection path", expected_route_ok and projection_mismatches == 0,
		{"mismatched_samples": projection_mismatches, "sample_count": sample, "textures": textures})
	if source_expected:
		check(label + " live Windowball tick advanced", int(state_end.get("tick", -1)) > int(state_start.get("tick", -1)), {"start": state_start.get("tick", -1), "end": state_end.get("tick", -1)})
	return result

func interval_stats(values: Array[float]) -> Dictionary:
	var ordered := values.duplicate()
	ordered.sort()
	var over_target := 0
	var over_double := 0
	for value in ordered:
		if value > CADENCE_TARGET_MS: over_target += 1
		if value > TWICE_TARGET_MS: over_double += 1
	return {"samples": ordered.size(), "p50_ms": nearest_rank(ordered, 0.50),
		"p95_ms": nearest_rank(ordered, 0.95), "p99_ms": nearest_rank(ordered, 0.99),
		"over_16_667_ms": over_target, "over_33_334_ms": over_double}

func count_over(values: Array[float], threshold: float) -> int:
	var count := 0
	for value in values:
		if value > threshold: count += 1
	return count

func nearest_rank(values: Array, fraction: float) -> Variant:
	if values.is_empty(): return null
	return float(values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)])

func vector3_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]

func write_cadence_outputs() -> void:
	var csv := FileAccess.open(out.path_join("arcade-cadence.csv"), FileAccess.WRITE)
	if csv == null:
		failures.append("cannot write arcade-cadence.csv")
	else:
		csv.store_line("case,sample,process_observed_usec,post_draw_usec,process_interval_us,post_draw_interval_us,browser_received,browser_received_delta,browser_receipt_interval_ms,native_view_count,native_view_count_delta,native_view_interval_ms,game_tick,game_phase,device_is_browser,wall_is_browser,device_is_native_board,wall_is_native_board,projection_path_ok,decode_us,publish_us,arrival_to_texture_us,jpeg_bytes")
		for row in cadence_rows:
			csv.store_csv_line(PackedStringArray([row.case, str(row.sample), str(row.process_observed_usec), str(row.post_draw_usec), str(row.process_interval_us), str(row.post_draw_interval_us), str(row.browser_received), str(row.browser_received_delta), str(row.browser_receipt_interval_ms), str(row.native_view_count), str(row.native_view_count_delta), str(row.native_view_interval_ms), str(row.game_tick), row.game_phase, str(row.device_is_browser), str(row.wall_is_browser), str(row.device_is_native_board), str(row.wall_is_native_board), str(row.projection_path_ok),str(row.decode_us),str(row.publish_us),str(row.arrival_to_texture_us),str(row.jpeg_bytes)]))
		csv.close()
	var output := {"schema": "wc-arcade-cadence/1", "mode": "windowball", "duration_target_s": CASE_SECONDS,
		"cadence_target_ms": CADENCE_TARGET_MS, "twice_target_ms": TWICE_TARGET_MS,
		"renderer": RenderingServer.get_current_rendering_method(), "fps_cap": Engine.max_fps,
		"percentile_method":"nearest-rank", "lite":room.lite,
		"vsync_mode": DisplayServer.window_get_vsync_mode(), "window_size": [root.size.x, root.size.y],
		"measurement_boundary": "Godot process observation of decoded browser frames and RenderingServer.frame_post_draw completion; not physical scanout",
		"browser_interval_note": "receiver-observed interval between changes to game.received, not a browser compositor timestamp",
		"projection_cases": cadence_cases, "failures": failures}
	var file := FileAccess.open(out.path_join("arcade-cadence.json"), FileAccess.WRITE)
	if file == null: failures.append("cannot write arcade-cadence.json")
	else:
		file.store_string(JSON.stringify(output, "\t") + "\n")
		file.close()
