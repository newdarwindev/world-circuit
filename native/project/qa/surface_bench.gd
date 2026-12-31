extends SceneTree

const Workspace := preload("res://floor/workspace.gd")
const PANEL_SIZE := Vector2(2.4, 1.35)
const LATENCY_LIMIT_MS := 50.0
var destination := ""
var duration_s := 60.0
var warmup_s := 10.0
var failures: Array[String] = []
var summaries: Array[Dictionary] = []
var workspaces: Array = []
var panels: Array[Node3D] = []
var materials: Array[StandardMaterial3D] = []
var frame_rows: Array = []
var input_rows: Array = []
var present_rows: Array[Dictionary] = []
var event_by_channel: Dictionary = {}
var pending_by_channel: Dictionary = {}
var input_counts: Dictionary = {}
var last_frame_counts: Dictionary = {}
var last_frame_at: Dictionary = {}
var last_source_seq: Dictionary = {}
var source_gaps: Dictionary = {}
var video_gaps: Dictionary = {}
var unobserved_uploads: Dictionary = {}
var last_video_frame: Dictionary = {}
var input_misses: Dictionary = {}
var present_intervals: Array[float] = []
var previous_present_usec := 0
var camera: Camera3D
var world_root: Node3D
var current_count := 0
var run_started_usec := 0
var measuring := false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	destination = option(args, "--out")
	duration_s = float(option(args, "--duration", "60"))
	warmup_s = float(option(args, "--warmup", "10"))
	if destination.is_empty() or not destination.is_absolute_path():
		print("SURFACE_BENCH_ERROR --out must be absolute")
		quit(2)
		return
	if (duration_s < 60.0 and not args.has("--validate")) or duration_s<=0 or warmup_s < 0.0:
		print("SURFACE_BENCH_ERROR timed runs require at least 60s per stream count")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	build_scene()
	for count in [1, 2, 3]:
		await run_case(count)
	var summary := {"schema":"wc-surface-bench/2","engine":"Godot","renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"duration_s":duration_s,"warmup_s":warmup_s,"present_fps_cap":Engine.max_fps,"vsync_mode":DisplayServer.window_get_vsync_mode(),"summaries":summaries,"errors":failures}
	write_json(destination.path_join("godot-summary.json"), summary)
	print("SURFACE_BENCH_DONE counts=", summaries.size(), " errors=", failures.size(), " out=", destination)
	quit(0 if failures.is_empty() else 1)

func build_scene() -> void:
	root.size = Vector2i(1600, 900)
	root.title = "World Circuit surface benchmark"
	world_root = Node3D.new()
	world_root.name = "SurfaceBenchmarkWorld"
	root.add_child(world_root)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("101722")
	env.environment = environment
	world_root.add_child(env)
	camera = Camera3D.new()
	camera.name = "BenchmarkCamera"
	camera.position = Vector3(0, 0, 6.6)
	camera.fov = 46.0
	camera.current = true
	world_root.add_child(camera)
	camera.look_at(Vector3.ZERO)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-25, -20, 0)
	world_root.add_child(light)

func make_panel(channel: int, count: int) -> Node3D:
	var panel := Node3D.new()
	panel.name = "ProjectedSurface%d" % channel
	var slot := channel - (count - 1) * 0.5
	panel.position = Vector3(slot * 3.05, 0.0, 0.0)
	panel.rotation_degrees = Vector3(0.0, slot * 5.0, -slot * 2.0)
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PANEL_SIZE
	mesh.mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.WHITE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mesh.material_override = material
	panel.add_child(mesh)
	var body := StaticBody3D.new()
	body.name = "UVHitPlane"
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(PANEL_SIZE.x, PANEL_SIZE.y, 0.06)
	collision.shape = box
	body.add_child(collision)
	panel.add_child(body)
	world_root.add_child(panel)
	materials.append(material)
	panels.append(panel)
	return panel

func run_case(count: int) -> void:
	current_count = count
	workspaces.clear()
	panels.clear()
	materials.clear()
	frame_rows.clear()
	input_rows.clear()
	event_by_channel.clear()
	pending_by_channel.clear()
	input_counts.clear()
	last_frame_counts.clear()
	last_frame_at.clear()
	last_source_seq.clear()
	source_gaps.clear()
	input_misses.clear()
	present_intervals.clear()
	for i in count:
		var worker = Workspace.new()
		world_root.add_child(worker)
		worker.event.connect(_on_workspace_event.bind(i))
		workspaces.append(worker)
		make_panel(i, count)
		input_counts[i] = 0
		pending_by_channel[i] = {}
		event_by_channel[i] = {}
		last_frame_counts[i] = 0
		last_frame_at[i] = Time.get_ticks_msec()
		last_source_seq[i] = -1
		source_gaps[i] = 0
		video_gaps[i] = 0
		unobserved_uploads[i] = 0
		last_video_frame[i] = -1
		input_misses[i] = 0
		if not worker.start_benchmark(i):
			failures.append("%d-stream case failed to start source %d: %s" % [count, i, worker.problem])
			stop_workspaces()
			return
		# The QA loop owns polling so each texture upload can be paired with its marker metadata.
		worker.set_process(false)
	var ready_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < ready_deadline and not all_ready(count):
		for worker in workspaces: worker.pump()
		await process_frame
	if not all_ready(count):
		failures.append("%d-stream case did not produce frames for every source" % count)
		for i in count:
			if workspaces[i].problem: failures.append("source %d: %s" % [i, workspaces[i].problem])
		stop_workspaces()
		return
	var warm_until := Time.get_ticks_msec() + int(warmup_s * 1000.0)
	while Time.get_ticks_msec() < warm_until:
		await sample_frame(count, false)
	await root.get_tree().process_frame
	var capture_path := destination.path_join("godot-projection-%d-streams.png" % count)
	if root.get_texture() == null or root.get_texture().get_image().save_png(capture_path) != OK:
		failures.append("could not capture %d-stream projected scene" % count)
	present_intervals.clear()
	present_rows.clear()
	previous_present_usec = 0
	for i in count: source_gaps[i] = 0
	for i in count: video_gaps[i] = 0
	for i in count: unobserved_uploads[i] = 0
	for i in count: last_source_seq[i] = -1
	for i in count: last_video_frame[i] = -1
	var measure_at := Time.get_ticks_msec()
	var finish_at := measure_at + int(duration_s * 1000.0)
	measuring = true
	run_started_usec = Time.get_ticks_usec()
	while Time.get_ticks_msec() < finish_at:
		await sample_frame(count, true)
	measuring = false
	var present := present_stats()
	var channel_summaries: Array[Dictionary] = []
	for i in count:
		var records: Array[Dictionary] = []
		var lats: Array[float] = []
		var late := 0
		for row in frame_rows:
			if int(row.get("channel", -1)) != i: continue
			records.append(row)
			if row.has("source_to_godot_epoch_ms"):
				var latency := float(row.source_to_godot_epoch_ms)
				lats.append(latency)
				if latency > LATENCY_LIMIT_MS: late += 1
		var channel_inputs: Array[Dictionary] = []
		var rts: Array[float] = []
		for input_row in input_rows:
			if int(input_row.get("channel", -1)) == i:
				channel_inputs.append(input_row)
				if input_row.has("round_trip_ms"): rts.append(float(input_row.round_trip_ms))
		var decode_drops := int(workspaces[i].dropped)
		var marker_projected := 0
		var marker_assigned := 0
		for row in records:
			if bool(row.get("marker_projected_in_viewport", false)): marker_projected += 1
			if bool(row.get("marker_texture_assigned", false)): marker_assigned += 1
		var input_receipts := 0
		var input_hits := 0
		for item in channel_inputs:
			if item.get("receipt", false): input_receipts += 1
			if item.get("hit", false): input_hits += 1
		var source_stats := metric_stats(lats)
		var input_stats := metric_stats(rts)
		input_stats["count"] = rts.size()
		var summary := {"channel":i,"stream_count":count,"frames":records.size(),"source_fps":float(records.size())/duration_s,"source_to_godot_epoch_ms":source_stats,"input_round_trip_ms":input_stats,"late_over_50ms":late,"late_source_frames_over_50ms":late,"source_sequence_gaps":int(source_gaps[i]),"unobserved_source_marker_ticks":int(source_gaps[i]),"video_frame_gaps":int(video_gaps[i]),"unobserved_workspace_uploads":int(unobserved_uploads[i]),"receiver_decode_drops":decode_drops,"dropped_frames_observed":int(source_gaps[i]),"input_misses":int(input_misses[i]),"input_receipts":input_receipts,"input_hits":input_hits,"pointer_uv_correct":int(input_misses[i]) == 0 and input_receipts > 0,"distinct_input_stamps":distinct_source_ticks(channel_inputs),"markers_logged":records.size(),"markers_projected_in_viewport":marker_projected,"marker_textures_assigned":marker_assigned,"marker_projection_rate":float(marker_projected)/records.size() if not records.is_empty() else 0.0,"marker_color":records.back().get("marker",{}).get("color","") if not records.is_empty() else "","receiver_upload_ms_mean":mean_field(records,"upload_usec",1000.0),"receiver_decode_ms_mean":mean_field(records,"decode_usec",1000.0)}
		if records.size() < 2 or int(records.back().get("decoded_video",0)) <= int(records.front().get("decoded_video",0)):
			failures.append("source %d video frames did not advance" % i)
		if records:
			summary["video_frames_advanced"] = int(records.back().get("decoded_video",0))-int(records.front().get("decoded_video",0))
		channel_summaries.append(summary)
		write_jsonl(destination.path_join("godot-%d-streams-channel-%d.jsonl" % [count, i]), records, channel_inputs, summary)
		if int(workspaces[i].received) <= 0 or Time.get_ticks_msec() - int(last_frame_at[i]) > 1000:
			failures.append("source %d returned a stale or missing picture in %d-stream case" % [i, count])
		if workspaces[i].problem:
			failures.append("source %d failed in %d-stream case: %s" % [i, count, workspaces[i].problem])
	write_present_jsonl(destination.path_join("godot-%d-streams-present.jsonl" % count), present_rows, present)
	summaries.append({"stream_count":count,"present":present,"channels":channel_summaries})
	stop_workspaces()
	for panel in panels:
		if is_instance_valid(panel): panel.queue_free()
	await process_frame

func sample_frame(count: int, measure: bool) -> void:
	await process_frame
	for worker in workspaces: worker.pump()
	var captured_rows: Array[Dictionary] = []
	for i in count:
		var worker = workspaces[i]
		if worker.pixels != null:
			materials[i].albedo_texture = worker.pixels
		if worker.received != int(last_frame_counts[i]):
			var received_delta := int(worker.received) - int(last_frame_counts[i])
			if received_delta > 1: unobserved_uploads[i] = int(unobserved_uploads[i]) + received_delta - 1
			last_frame_counts[i] = int(worker.received)
			last_frame_at[i] = Time.get_ticks_msec()
			var meta: Dictionary = worker.frame_meta.duplicate(true)
			var source_seq := int(meta.get("source_seq", meta.get("frame_seq", -1)))
			var prior := int(last_source_seq[i])
			if prior >= 0 and source_seq > prior + 1: source_gaps[i] = int(source_gaps[i]) + source_seq - prior - 1
			last_source_seq[i] = source_seq
			var video_seq := int(meta.get("decoded_video", -1))
			var prior_video := int(last_video_frame[i])
			if prior_video >= 0 and video_seq > prior_video + 1: video_gaps[i] = int(video_gaps[i]) + video_seq - prior_video - 1
			if video_seq >= 0: last_video_frame[i] = video_seq
			var received_epoch := float(meta.received_epoch_ms)
			var marker: Dictionary = meta.get("marker", {})
			var projection := project_marker(i, marker)
			meta["channel"] = i
			meta["godot_received_epoch_ms"] = received_epoch
			meta["godot_received_at_ms"] = Time.get_ticks_msec()
			meta["observed_upload_delta"] = received_delta
			meta["unobserved_uploads_before_this_record"] = maxi(0, received_delta - 1)
			meta["marker_projection"] = projection
			meta["marker_projected_in_viewport"] = bool(projection.get("projected_in_viewport", false))
			meta["marker_texture_assigned"] = worker.pixels != null and materials[i].albedo_texture == worker.pixels
			meta["input_ack_sequence_at_frame"] = int(meta.get("ack", 0))
			if meta.has("source_epoch_ms"): meta["source_to_godot_epoch_ms"] = received_epoch - float(meta.source_epoch_ms)
			if measure: captured_rows.append(meta)
		if worker.pixels == null and Time.get_ticks_msec() - int(last_frame_at[i]) > 1000:
			failures.append("source %d has no ImageTexture" % i)
		if worker.pixels != null and Time.get_ticks_msec() - int(last_frame_at[i]) > 1000:
			failures.append("source %d picture became stale" % i)
			last_frame_at[i] = Time.get_ticks_msec()
		var pending: Dictionary = pending_by_channel[i]
		if not pending.is_empty() and worker.ack >= int(pending.get("seq", 0)):
			var ev: Dictionary = event_by_channel[i]
			var rt := float(Time.get_ticks_msec() - int(pending.at))
			var hit := bool(ev.get("hit", false))
			input_rows.append({"channel":i,"stream_count":count,"input_seq":int(pending.seq),"receipt":true,"outcome":"hit" if hit else "page-hit-miss","u":float(pending.u),"v":float(pending.v),"hit":hit,"source_tick":float(ev.get("source_tick",-1.0)),"source_seq":int(ev.get("source_seq",-1)),"round_trip_ms":rt,"projected_ray_hit":true})
			if not hit: input_misses[i] = int(input_misses[i]) + 1
			pending_by_channel[i] = {}
		elif not pending.is_empty() and Time.get_ticks_msec() - int(pending.at) > 2000:
			input_misses[i] = int(input_misses[i]) + 1
			input_rows.append({"channel":i,"stream_count":count,"input_seq":int(pending.seq),"receipt":false,"outcome":"timeout","hit":false,"u":float(pending.u),"v":float(pending.v),"timeout_ms":Time.get_ticks_msec()-int(pending.at)})
			pending_by_channel[i] = {}
		if measure and pending_by_channel[i].is_empty() and Time.get_ticks_msec() >= int(run_started_usec / 1000.0) + int(input_counts[i]) * 2000:
			var marker: Dictionary = worker.frame_meta.get("marker", {})
			if marker.has("u") and marker.has("v"):
				var uv := Vector2(float(marker.u), float(marker.v))
				var hit_result := ray_uv_hit(i, uv)
				input_counts[i] = int(input_counts[i]) + 1
				if bool(hit_result.get("hit", false)) and worker.pointer("click", Vector2(float(hit_result.u),float(hit_result.v))):
					pending_by_channel[i] = {"seq":worker.input_seq,"at":Time.get_ticks_msec(),"u":hit_result.u,"v":hit_result.v}
				else:
					input_misses[i] = int(input_misses[i]) + 1
					input_rows.append({"channel":i,"stream_count":count,"receipt":false,"outcome":"ray-miss","hit":false,"ray":hit_result,"marker_uv":[uv.x,uv.y]})
	await RenderingServer.frame_post_draw
	var post_draw_usec := Time.get_ticks_usec()
	var post_draw_epoch := Time.get_unix_time_from_system() * 1000.0
	if previous_present_usec > 0:
		var interval_ms := float(post_draw_usec - previous_present_usec) / 1000.0
		present_intervals.append(interval_ms)
		if measure:
			present_rows.append({"kind":"frame_post_draw_interval","stream_count":count,"sample":present_rows.size()+1,"post_draw_usec":post_draw_usec,"post_draw_epoch_ms":post_draw_epoch,"interval_ms":interval_ms,"over_16_667_ms":interval_ms > 16.667,"over_25_ms":interval_ms > 25.0})
	previous_present_usec = post_draw_usec
	if measure:
		for meta in captured_rows:
			meta["godot_post_draw_usec"] = post_draw_usec
			meta["godot_post_draw_epoch_ms"] = post_draw_epoch
			meta["render_cycle_completed_after_upload"] = true
			frame_rows.append(meta)

func project_marker(channel: int, marker: Dictionary) -> Dictionary:
	if not marker.has("u") or not marker.has("v") or channel >= panels.size():
		return {"projected_in_viewport":false,"reason":"marker-unavailable"}
	var panel: Node3D = panels[channel]
	var local_point := Vector3((float(marker.u) - 0.5) * PANEL_SIZE.x, (0.5 - float(marker.v)) * PANEL_SIZE.y, 0.0)
	var world_point := panel.to_global(local_point)
	var behind := camera.is_position_behind(world_point)
	var screen_point := camera.unproject_position(world_point)
	var inside := not behind and screen_point.x >= 0.0 and screen_point.y >= 0.0 and screen_point.x < root.size.x and screen_point.y < root.size.y
	return {"projected_in_viewport":inside,"camera_behind":behind,"screen_x":screen_point.x,"screen_y":screen_point.y,"marker_u":float(marker.u),"marker_v":float(marker.v)}

func ray_uv_hit(channel: int, uv: Vector2) -> Dictionary:
	var panel: Node3D = panels[channel]
	var local_point := Vector3((uv.x - 0.5) * PANEL_SIZE.x, (0.5 - uv.y) * PANEL_SIZE.y, 0.0)
	var world_point := panel.to_global(local_point)
	var screen_point := camera.unproject_position(world_point)
	var origin := camera.project_ray_origin(screen_point)
	var direction := camera.project_ray_normal(screen_point)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 40.0)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.get("collider") != panel.get_child(1):
		return {"hit":false,"screen":[screen_point.x,screen_point.y]}
	var local_hit: Vector3 = panel.to_local(hit.position)
	var recovered := Vector2(local_hit.x / PANEL_SIZE.x + 0.5, 0.5 - local_hit.y / PANEL_SIZE.y)
	var error := recovered.distance_to(uv)
	return {"hit":error <= 0.01,"u":recovered.x,"v":recovered.y,"error":error,"screen":[screen_point.x,screen_point.y]}

func all_ready(count: int) -> bool:
	for i in count:
		if not workspaces[i].online or workspaces[i].received < 2 or workspaces[i].pixels == null: return false
	return true

func _on_workspace_event(name: String, detail: Dictionary, channel: int) -> void:
	if name == "input-ack": event_by_channel[channel] = detail.duplicate(true)

func stop_workspaces() -> void:
	for worker in workspaces:
		if is_instance_valid(worker):
			worker.stop()
			worker.queue_free()
	workspaces.clear()

func present_stats() -> Dictionary:
	var ordered := present_intervals.duplicate()
	ordered.sort()
	var total := 0.0
	for x in ordered: total += x
	var refresh_interval := 1000.0 / 60.0
	var refresh_sized := 0
	var multi_refresh := 0
	var over_threshold := 0
	for interval in ordered:
		if interval > 16.667: over_threshold += 1
		if interval <= refresh_interval * 1.5: refresh_sized += 1
		else: multi_refresh += 1
	var mixed := refresh_sized > 0 and multi_refresh > 0
	var interval_stats := metric_stats(ordered)
	return {"samples":ordered.size(),"fps":1000.0/(total/ordered.size()) if not ordered.is_empty() and total > 0.0 else 0.0,
		"frame_interval_ms":{"p50":interval_stats.p50,"p95":interval_stats.p95,"p99":interval_stats.p99,"samples":interval_stats.samples,"over_16_667_ms":over_threshold},
		"interval_population":"RenderingServer.frame_post_draw to frame_post_draw CPU-observed intervals",
		"refresh_target_ms":refresh_interval,"refresh_sized_intervals":refresh_sized,"multi_refresh_intervals_over_25ms":multi_refresh,
		"mixed_interval_flag":mixed,"mixed_interval_definition":"both <=25ms and >25ms intervals occurred in the post-draw sample",
		"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"fps_cap":Engine.max_fps,"vsync_mode":DisplayServer.window_get_vsync_mode()}

func metric_stats(values: Array[float]) -> Dictionary:
	var ordered := values.duplicate()
	ordered.sort()
	var exceeds := 0
	for value in ordered:
		if value > 16.667: exceeds += 1
	return {"samples":ordered.size(),"p50":percentile(ordered,0.50),"p95":percentile(ordered,0.95),"p99":percentile(ordered,0.99),"over_16_667_ms":exceeds}

func write_present_jsonl(path: String, rows: Array[Dictionary], summary: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("cannot write " + path)
		return
	for row in rows: file.store_line(JSON.stringify(row))
	var sum := summary.duplicate(true)
	sum["kind"] = "present_summary"
	file.store_line(JSON.stringify(sum))
	file.close()

func percentile(sorted_values: Array, p: float) -> float:
	if sorted_values.is_empty(): return -1.0
	return float(sorted_values[mini(sorted_values.size() - 1, int(ceil(sorted_values.size() * p)))])

func distinct_source_ticks(rows: Array[Dictionary]) -> int:
	var stamps := {}
	for row in rows:
		if not bool(row.get("receipt", false)) or float(row.get("source_tick", -1.0)) < 0.0: continue
		stamps[str(row.get("source_tick", ""))] = true
	return stamps.size()

func mean_field(rows: Array[Dictionary], key: String, divisor: float) -> float:
	var total := 0.0
	var found := 0
	for row in rows:
		if row.has(key): total += float(row[key]); found += 1
	return total / found / divisor if found > 0 else -1.0

func write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("cannot write " + path)
		return
	file.store_string(JSON.stringify(value, "\t") + "\n")
	file.close()

func write_jsonl(path: String, frames: Array[Dictionary], inputs: Array[Dictionary], summary: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("cannot write " + path)
		return
	for row in frames: file.store_line(JSON.stringify(row))
	for row in inputs: file.store_line(JSON.stringify(row))
	var sum := summary.duplicate(true)
	sum["kind"] = "summary"
	file.store_line(JSON.stringify(sum))
	file.close()

func option(args: Array, key: String, fallback := "") -> String:
	var i := args.find(key)
	return str(args[i + 1]) if i >= 0 and i + 1 < args.size() else fallback
