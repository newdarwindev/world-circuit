extends SceneTree

const Stage := preload("res://app/stage.gd")
const REQUESTED_SIZE := Vector2i(1920, 1080)
const REFRESH_US := 16667.0
const CASES := {
	"browser-room": {"feed": 0, "label": "Owl room with animated studio browser"},
	"camera-two": {"feed": 1, "label": "Owl room with secondary live camera feed"},
	"movie": {"feed": 5, "label": "Owl room with looping R1 recording"},
	"studio-mix": {"feed": 4, "label": "Studio Mix with browser, Camera 2, and local Camera Tag highlight"},
	"portrait": {"feed": 6, "label": "Owl live portrait projection embedded in the 3D room"},
}
var stage: Node
var destination := ""
var failures: Array[String] = []
var manifest := {"schema": "wc-frame-times/1", "monitor_clock_unit":"ms", "cases": [], "errors": []}
var gpu_device: Object
var gpu_available := false
var gpu_timestamp_count := 0
var drawable := Vector2i.ZERO
var mix_restore_state := {}
var viewport_api:=false
var viewport_rid: RID

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	destination = option(args, "--out")
	if destination.is_empty() or not destination.is_absolute_path():
		print("FRAME_TIMES_ERROR --out must be an absolute directory")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	var duration_s := float(option(args, "--duration", "120"))
	var warmup_s := float(option(args, "--warmup", "10"))
	var validation := args.has("--validate")
	if duration_s <= 0.0 or warmup_s < 0.0 or (duration_s < 120.0 and not validation):
		print("FRAME_TIMES_ERROR duration must be >=120s unless --validate is present; warmup must be >=0")
		quit(2)
		return
	var case_names := option(args, "--cases", "browser-room,camera-two,movie,studio-mix,portrait").split(",", false)
	for case_name in case_names:
		if not CASES.has(case_name):
			print("FRAME_TIMES_ERROR unknown case: ", case_name)
			quit(2)
			return
	root.size = REQUESTED_SIZE
	root.title = "World Circuit frame timing QA"
	viewport_rid=root.get_viewport_rid()
	viewport_api=RenderingServer.has_method("viewport_set_measure_render_time") and RenderingServer.has_method("viewport_get_measured_render_time_cpu") and RenderingServer.has_method("viewport_get_measured_render_time_gpu")
	if viewport_api: RenderingServer.call("viewport_set_measure_render_time",viewport_rid,true)
	stage = Stage.new()
	stage.testing = true
	stage.paused = false
	root.add_child(stage)
	await process_frame
	# Allow normal asset and shader warm-up before recording any case.
	for i in 12:
		await RenderingServer.frame_post_draw
	var device_variant: Variant = RenderingServer.get_rendering_device()
	if device_variant is Object:
		gpu_device = device_variant
		gpu_available = gpu_device.has_method("capture_timestamp") and gpu_device.has_method("get_captured_timestamps_count") and gpu_device.has_method("get_captured_timestamp_gpu_time") and gpu_device.has_method("get_captured_timestamp_name")
	if gpu_available:
		gpu_timestamp_count = int(gpu_device.call("get_captured_timestamps_count"))
	var viewport_texture := root.get_texture()
	if viewport_texture:
		drawable = Vector2i(viewport_texture.get_size())
	for case_name in case_names:
		await record_case(case_name, duration_s, warmup_s)
	manifest["godot"] = Engine.get_version_info().string
	manifest["renderer"] = RenderingServer.get_current_rendering_method()
	manifest["adapter"] = RenderingServer.get_video_adapter_name()
	manifest["requested_window"] = [REQUESTED_SIZE.x, REQUESTED_SIZE.y]
	manifest["actual_window"] = [root.size.x, root.size.y]
	manifest["actual_drawable"] = [drawable.x, drawable.y]
	manifest["gpu_timestamp_api"] = gpu_available
	manifest["viewport_render_api"] = viewport_api
	manifest["cap"] = Engine.max_fps
	manifest["vsync_mode"] = DisplayServer.window_get_vsync_mode()
	manifest["main_viewport_only"] = true
	manifest["duration_seconds_per_case"] = duration_s
	manifest["warmup_seconds_per_case"] = warmup_s
	manifest["errors"] = failures.duplicate()
	var path := destination.path_join("manifest.json")
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		push_failure("Cannot write manifest: " + path)
	else:
		out.store_string(JSON.stringify(manifest, "\t") + "\n")
		out.close()
	print("FRAME_TIMES_DONE cases=", manifest["cases"].size(), " duration_s=", duration_s, " window=", root.size, " drawable=", drawable, " gpu_timestamps=", gpu_available, " errors=", failures.size())
	quit(0 if failures.is_empty() else 1)

func option(args: Array, key: String, fallback := "") -> String:
	var i := args.find(key)
	return str(args[i + 1]) if i >= 0 and i + 1 < args.size() else fallback

func push_failure(message: String) -> void:
	failures.append(message)
	manifest["errors"] = failures.duplicate()

func configure_case(case_name: String) -> void:
	stage.select_artist("owl")
	stage.change_view("room")
	stage.camera_id = "A"
	stage.clock = 0.0
	stage.paused = false
	stage.reel = false
	if case_name == "studio-mix":
		# Use a known browser baseline so source restoration is repeatable across runs.
		stage.select_source(0)
		mix_restore_state = {
			"feed_id": stage.feed_id,
			"camera_id": stage.camera_id,
			"view_mode": stage.view_mode,
			"paused": stage.paused,
			"clock": stage.clock,
			"player_loop": stage.player.loop,
		}
		stage.spot = "camera-tag"
		stage.select_source(int(CASES[case_name]["feed"]))
		stage.begin_mix("desk")
	elif case_name == "portrait":
		stage.select_source(0)
		stage.before_portrait = 0
		stage.portrait_return = "room"
		stage.select_source(6)
		stage.change_view("room")
	else:
		stage.select_source(int(CASES[case_name]["feed"]))
	if case_name == "movie":
		stage.player.loop = true
	stage.update_take()

func validate_mix() -> Dictionary:
	var panels := {}
	var all_active := true
	for key in ["desk", "camera", "game"]:
		var texture: Texture2D = stage.board.pictures.get(key)
		var active := texture != null and texture.get_width() > 0 and texture.get_height() > 0
		panels[key] = {"active": active, "size": [texture.get_width(), texture.get_height()] if texture else [0, 0]}
		all_active = all_active and active
	var evidence := {
		"board_enabled": stage.board.enabled,
		"primary": stage.board.primary,
		"panel_count": panels.size(),
		"panels": panels,
		"feed_id": stage.feed_id,
		"highlight_kind": stage.player.kind,
		"highlight_id": stage.player.id,
		"highlight_stream_active": stage.player.stream != null,
		"highlight_current_texture": stage.last_projected != null,
		"highlight_looping": stage.player.loop,
		"monitor_is_device_source": stage.device.active == stage.board.monitor(),
		"game_running": stage.gaming,
		"external_game_pid": stage.game.pid,
		"sink_update_mode": stage.board.sink.render_target_update_mode,
	}
	if not stage.board.enabled: push_failure("Studio Mix board was not enabled")
	if stage.board.primary != "desk": push_failure("Studio Mix primary was not desk")
	if not all_active: push_failure("Studio Mix did not have all three source textures active")
	if stage.player.kind != 4 or stage.player.id != "camera-tag" or stage.player.stream == null:
		push_failure("Studio Mix recorded highlight source was not camera-tag")
	if stage.device.active != stage.board.monitor(): push_failure("Studio Mix monitor was not projected to the Owl device")	
	if stage.gaming or stage.game.pid > 0: push_failure("Studio Mix unexpectedly started a game child")
	return evidence

func restore_after_mix() -> Dictionary:
	var state := mix_restore_state.duplicate(true)
	stage.close_mix()
	stage.select_source(int(state.get("feed_id", 0)))
	stage.change_view(str(state.get("view_mode", "room")))
	stage.camera_id = str(state.get("camera_id", "A"))
	stage.paused = bool(state.get("paused", false))
	stage.clock = float(state.get("clock", 0.0))
	stage.player.loop = bool(state.get("player_loop", false))
	stage.update_take()
	for i in 2: await RenderingServer.frame_post_draw
	var restored := {
		"board_disabled": not stage.board.enabled,
		"sink_disabled": stage.board.sink.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"panel_textures_cleared": stage.board.pictures.is_empty(),
		"feed_restored": stage.feed_id == int(state.get("feed_id", 0)),
		"view_restored": stage.view_mode == str(state.get("view_mode", "room")),
		"camera_restored": stage.camera_id == str(state.get("camera_id", "A")),
		"device_no_longer_mix": stage.device.active != stage.board.monitor(),
	}
	for key in restored:
		if not restored[key]: push_failure("Studio Mix restore check failed: " + str(key))
	return restored

func wait_duration(duration_s: float) -> void:
	var deadline := Time.get_ticks_usec() + int(duration_s * 1000000.0)
	while Time.get_ticks_usec() < deadline:
		await RenderingServer.frame_post_draw

func validate_portrait() -> Dictionary:
	var portrait: Variant = stage.portrait
	var active: bool = portrait != null and portrait.artist == "owl" and portrait.has_outfit
	var projected: bool = active and stage.feed_id == 6 and stage.device.active == portrait.get_texture()
	var evidence := {
		"portrait_active": active,
		"artist": portrait.artist if portrait else "",
		"has_outfit": portrait.has_outfit if portrait else false,
		"portrait_size": [portrait.size.x, portrait.size.y] if portrait else [0, 0],
		"portrait_frame_count_before_timing": portrait.frame_count if portrait else 0,
		"portrait_shown_time_before_timing": portrait.shown_time if portrait else -1.0,
		"portrait_update_mode": portrait.render_target_update_mode if portrait else -1,
		"portrait_info": portrait.info.duplicate(true) if portrait else {},
		"feed_id": stage.feed_id,
		"view_mode": stage.view_mode,
		"projected_to_device": projected,
		"device_texture_size": [stage.device.active.get_width(), stage.device.active.get_height()] if stage.device.active else [0, 0],
		"paused": stage.paused,
	}
	if not active: push_failure("Portrait setup failed or did not have a complete Owl outfit")
	if not projected: push_failure("Portrait texture was not projected on the device in the room")
	if stage.paused: push_failure("Portrait case was paused before timing")
	return evidence

func restore_after_portrait() -> Dictionary:
	var old_frame_count: int = stage.portrait.frame_count if stage.portrait else -1
	stage.greet()
	for i in 3: await RenderingServer.frame_post_draw
	var restored := {
		"portrait_reference_released": stage.portrait == null,
		"portrait_feed_exited": stage.feed_id != 6,
		"feed_restored": stage.feed_id == 0,
		"room_restored": stage.view_mode == "room",
		"device_no_longer_portrait": stage.portrait == null or stage.device.active != stage.portrait.get_texture(),
		"frame_count_before_release": old_frame_count,
	}
	for key in ["portrait_reference_released", "portrait_feed_exited", "feed_restored", "room_restored", "device_no_longer_portrait"]:
		if not restored[key]: push_failure("Portrait return/release check failed: " + str(key))
	return restored

func record_case(case_name: String, duration_s: float, warmup_s: float) -> void:
	configure_case(case_name)
	for i in 4:
		await RenderingServer.frame_post_draw
	await wait_duration(warmup_s)
	stage.clock = 0.0
	if case_name == "movie":
		stage.player.stop()
		stage.player.loop = true
		stage.player.play()
	elif case_name == "studio-mix" and stage.player.stream != null:
		stage.player.stop()
		stage.player.loop = true
		stage.player.play()
	stage.update_take()
	await RenderingServer.frame_post_draw
	var mix_evidence: Dictionary = validate_mix() if case_name == "studio-mix" else {}
	var portrait_evidence: Dictionary = validate_portrait() if case_name == "portrait" else {}
	var started_us := Time.get_ticks_usec()
	var previous_us := started_us
	var deadline_us := started_us + int(duration_s * 1000000.0)
	var sequence := 0
	var gpu_matches := 0
	var gpu_trace: Array[Dictionary] = []
	var mix_bad_frames := 0
	var portrait_bad_frames := 0
	var portrait_frame_counts := {}
	var portrait_shown_times := {}
	var rows := PackedStringArray()
	rows.append("case,sequence,elapsed_us,interval_us,app_process_ms,physics_process_ms,fps_monitor,draw_calls,primitives,video_mem_bytes,texture_mem_bytes,gpu_timestamp_raw,gpu_timestamp_name,window_w,window_h,drawable_w,drawable_h,stage_clock_s,stage_frame,camera_id,feed_id,view_mode,viewport_cpu_ms,viewport_gpu_ms,projected_frame,mix_enabled,mix_primary,mix_panel_count,mix_source_kind,mix_recording_id,mix_source_frame,mix_device_projected,external_game_pid,portrait_frame_count,portrait_shown_time,portrait_texture_w,portrait_texture_h,portrait_projected,portrait_paused,portrait_update_mode")
	while true:
		var gpu_name := "%s-%d" % [case_name, sequence]
		if gpu_available:
			gpu_device.call("capture_timestamp", StringName(gpu_name))
		await RenderingServer.frame_post_draw
		var now_us := Time.get_ticks_usec()
		var interval_us := now_us - previous_us
		previous_us = now_us
		var elapsed_us := now_us - started_us
		var wall_cpu:=0.
		var wall_gpu:=0.
		if viewport_api:
			wall_cpu=float(RenderingServer.call("viewport_get_measured_render_time_cpu",viewport_rid))
			wall_gpu=float(RenderingServer.call("viewport_get_measured_render_time_gpu",viewport_rid))
		var gpu_raw := ""
		var gpu_mark := ""
		if gpu_available:
			var available_count := int(gpu_device.call("get_captured_timestamps_count"))
			var observed_names: Array[String] = []
			while gpu_timestamp_count < available_count:
				var mark_name := str(gpu_device.call("get_captured_timestamp_name", gpu_timestamp_count))
				var mark_time := int(gpu_device.call("get_captured_timestamp_gpu_time", gpu_timestamp_count))
				observed_names.append(mark_name)
				if mark_name == gpu_name:
					gpu_raw = str(mark_time)
					gpu_mark = mark_name
					gpu_matches += 1
				gpu_timestamp_count += 1
			if sequence < 6:
				gpu_trace.append({"sequence": sequence, "before_count": gpu_timestamp_count - observed_names.size(), "after_count": available_count, "expected_name": gpu_name, "observed_names": observed_names})
		var process_ms := 1000.0*Performance.get_monitor(Performance.TIME_PROCESS)
		var physics_ms := 1000.0*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		var fps_monitor := Performance.get_monitor(Performance.TIME_FPS)
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var video_bytes := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		var texture_bytes := int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
		var mix_panel_count := 0
		if stage.board.enabled:
			for key in ["desk", "camera", "game"]:
				if stage.board.pictures.get(key) != null: mix_panel_count += 1
		if case_name == "studio-mix" and (not stage.board.enabled or mix_panel_count != 3 or stage.device.active != stage.board.monitor()):
			mix_bad_frames += 1
		var portrait_frame := -1
		var portrait_time := -1.0
		var portrait_w := 0
		var portrait_h := 0
		var portrait_projected := false
		var portrait_paused := true
		var portrait_mode := -1
		if case_name == "portrait":
			if stage.portrait:
				portrait_frame = stage.portrait.frame_count
				portrait_time = stage.portrait.shown_time
				portrait_w = stage.portrait.size.x
				portrait_h = stage.portrait.size.y
				portrait_mode = stage.portrait.render_target_update_mode
				portrait_projected = stage.feed_id == 6 and stage.device.active == stage.portrait.get_texture()
				portrait_paused = stage.paused
				portrait_frame_counts[str(portrait_frame)] = true
				portrait_shown_times["%.6f" % portrait_time] = true
			if portrait_frame < 0 or not portrait_projected or portrait_paused:
				portrait_bad_frames += 1
		rows.append(",".join([
			case_name, str(sequence), str(elapsed_us), str(interval_us), str(process_ms), str(physics_ms), str(fps_monitor),
			str(draws), str(primitives), str(video_bytes), str(texture_bytes), gpu_raw, gpu_mark,
			str(root.size.x), str(root.size.y), str(drawable.x), str(drawable.y),
			str(stage.clock), str(floori(stage.clock * 24.0)), stage.camera_id, str(stage.feed_id), stage.view_mode,
			str(wall_cpu) if wall_cpu>0. else "",str(wall_gpu) if wall_gpu>0. else "",str(stage.player.recorded_frame),
			str(stage.board.enabled), stage.board.primary, str(mix_panel_count), str(stage.player.kind), stage.player.id,
			str(stage.player.recorded_frame), str(stage.device.active == stage.board.monitor()), str(stage.game.pid),
			str(portrait_frame), str(portrait_time), str(portrait_w), str(portrait_h), str(portrait_projected), str(portrait_paused), str(portrait_mode)
		]))
		sequence += 1
		if now_us>=deadline_us: break
	var csv_path := destination.path_join(case_name + ".csv")
	var file := FileAccess.open(csv_path, FileAccess.WRITE)
	if file == null:
		push_failure("Cannot write CSV: " + csv_path)
	else:
		file.store_string("\n".join(rows) + "\n")
		file.close()
	var case_row := {
		"name": case_name,
		"label": CASES[case_name]["label"],
		"feed_id": CASES[case_name]["feed"],
		"camera_id": "A",
		"view_mode": "room",
		"warmup_seconds": warmup_s,
		"requested_seconds": duration_s,
		"sample_count": sequence,
		"gpu_timestamp_matches": gpu_matches,
		"gpu_timestamp_trace": gpu_trace,
		"csv": case_name + ".csv"
	}
	if case_name == "studio-mix":
		if mix_bad_frames > 0:
			push_failure("Studio Mix lost an active panel or monitor projection on %d measured frames" % mix_bad_frames)
		case_row["mix_bad_frame_count"] = mix_bad_frames
		case_row["mix_source_evidence"] = mix_evidence
		case_row["restore_evidence"] = await restore_after_mix()
	if case_name == "portrait":
		if portrait_bad_frames > 0:
			push_failure("Portrait was inactive, paused, or not projected on %d measured frames" % portrait_bad_frames)
		if portrait_frame_counts.size() < 2 or portrait_shown_times.size() < 2:
			push_failure("Portrait did not progress during the measured interval")
		case_row["portrait_bad_frame_count"] = portrait_bad_frames
		case_row["distinct_portrait_frame_counts"] = portrait_frame_counts.size()
		case_row["distinct_portrait_shown_times"] = portrait_shown_times.size()
	case_row["portrait_source_evidence"] = portrait_evidence if case_name == "portrait" else null
	if case_name == "portrait": case_row["restore_evidence"] = await restore_after_portrait()
	manifest["cases"].append(case_row)
	print("FRAME_TIMES_CASE ", case_name, " samples=", sequence, " file=", csv_path)
