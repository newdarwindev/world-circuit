extends SceneTree
## Isolated, headless validation and frame-cost evidence for floor/partner_feed.gd.

const Feed := preload("res://floor/partner.gd")
var errors: Array[String] = []
var rows: Array[Dictionary] = []
var output_dir := ""

func _pose_snapshot(person: Node3D) -> Array[Quaternion]:
	var poses: Array[Quaternion] = []
	if not is_instance_valid(person) or not person.rig: return poses
	for bone in person.rig.get_bone_count(): poses.append(person.rig.get_bone_pose_rotation(bone))
	return poses

func _pose_delta(a: Array[Quaternion], b: Array[Quaternion]) -> float:
	var amount := 0.0
	for i in mini(a.size(), b.size()): amount += a[i].angle_to(b[i])
	return amount

func _bone_delta(person: Node3D, a: Array[Quaternion], b: Array[Quaternion], names: Array[String]) -> float:
	for name_id in names:
		var index := int(person.aim.bones.get(name_id, -1))
		if index >= 0 and index < mini(a.size(), b.size()): return a[index].angle_to(b[index])
	return 0.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	output_dir = OS.get_environment("PARTNER_EVIDENCE_DIR")
	if output_dir.is_empty(): output_dir = ProjectSettings.globalize_path("res://../../out/partner")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var feeds: Array = []
	for actor in ["lion", "eagle"]:
		var feed := Feed.new()
		root.add_child(feed)
		feed.setup(actor, false, 512, 288)
		feeds.append(feed)
	for i in 12: await process_frame
	if feeds[0].world == feeds[1].world: errors.append("feeds shared a World3D")
	for feed_i in feeds.size():
		var feed = feeds[feed_i]
		var actor := "lion" if feed_i == 0 else "eagle"
		if not is_instance_valid(feed.runner) or feed.runner.artist != actor:
			errors.append(actor + " did not load the reference Runner cast")
		var start := Time.get_ticks_usec()
		for frame in 120:
			feed.advance(frame / 24.0, "room" if frame % 48 < 24 else "listen", frame % 24 < 12, true)
			await process_frame
		var elapsed := Time.get_ticks_usec() - start
		var texture: Texture2D = feed.texture()
		var valid_texture: bool = texture != null and Vector2i(texture.get_size()) == Vector2i(512, 288)
		if feed.sequence != 120: errors.append(actor + " sequence did not count 120 distinct advances")
		if not valid_texture: errors.append(actor + " texture size was not 512x288")
		var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var primitives: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var runner_stats: Dictionary = feed.runner.unit.stats.get("cast", {}) if is_instance_valid(feed.runner) else {}
		rows.append({"actor": actor, "frames": feed.sequence, "hold_animated": true,
			"texture_size": [texture.get_width(), texture.get_height()] if texture else [0, 0],
			"elapsed_ms": elapsed / 1000.0,
			"mean_frame_step_ms_including_process_frame_wait": elapsed / 120000.0,
			"runner_artist": feed.runner.artist if is_instance_valid(feed.runner) else "fallback",
			"cast_meshes": int(runner_stats.get("meshes", feed.mesh_count)),
			"cast_triangles": int(runner_stats.get("triangles", feed.triangle_count)),
			"whole_frame_draw_calls_last_frame": draw_calls,
			"whole_frame_primitives_last_frame": primitives})
	# Speaking must move the cast arm, jaw/bill, and head on the same timebase.
	var lion = feeds[0]
	lion.advance(2.7, "room", false, true)
	var neutral_pose := _pose_snapshot(lion.runner)
	lion.advance(2.7, "room", true, true)
	var speaking_pose := _pose_snapshot(lion.runner)
	var speech_motion := _pose_delta(neutral_pose, speaking_pose)
	var jaw_motion := _bone_delta(lion.runner, neutral_pose, speaking_pose, ["jaw", "face.chin", "bill"])
	var speech_head_motion := _bone_delta(lion.runner, neutral_pose, speaking_pose, ["head"])
	if speech_motion < 0.08: errors.append("speaking cue did not create visible articulated cast motion")
	if jaw_motion < 0.025: errors.append("speaking did not animate the jaw")
	if speech_head_motion < 0.006: errors.append("speaking did not time head motion with the voice beat")
	var syllable_pose := _pose_snapshot(lion.runner)
	lion.advance(2.81, "room", true, true)
	var next_syllable_pose := _pose_snapshot(lion.runner)
	var syllable_motion := _bone_delta(lion.runner, syllable_pose, next_syllable_pose, ["jaw", "face.chin", "bill"])
	if syllable_motion < 0.01: errors.append("mouth motion was not time-varying with speech")
	# Cue rejection and acceptance provide immediate room-control feedback.
	if lion.cue("unknown_cue"): errors.append("unknown room cue was reported accepted")
	if bool(lion.cue_status().get("accepted", true)): errors.append("rejected room cue reported success")
	lion.advance(6.0, "room", false, true)
	var target_pass_time := 6.28
	lion.runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, "idle", target_pass_time, 0.30)
	var idle_at_pass := _pose_snapshot(lion.runner)
	var pass_ok: bool = lion.cue("pass_out", 1.0, 0.85)
	if not pass_ok: errors.append("pass_out cue was rejected")
	lion.advance(target_pass_time, "room", false, true)
	var pass_pose := _pose_snapshot(lion.runner)
	var pass_motion := _pose_delta(idle_at_pass, pass_pose)
	if pass_motion < 0.08: errors.append("pass_out cue did not produce articulated motion")
	var cue_state: Dictionary = lion.cue_status()
	if int(cue_state.get("sequence", 0)) < 1 or str(cue_state.get("last", "")) != "pass_out":
		errors.append("cue feedback did not identify pass_out")
	lion.advance(7.0, "room", false, true)
	lion.runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, "idle", 7.3, 0.30)
	var idle_at_react := _pose_snapshot(lion.runner)
	if not lion.cue("react", .8, .75): errors.append("react cue was rejected")
	lion.advance(7.3, "room", false, true)
	var reaction_motion := _pose_delta(idle_at_react, _pose_snapshot(lion.runner))
	if reaction_motion < 0.06: errors.append("react cue did not produce articulated motion")
	# Receiver side of the pass and a listen turn stay independently addressable.
	var eagle = feeds[1]
	eagle.advance(6.0, "room", false, true)
	eagle.runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, "idle", target_pass_time, 0.30)
	var eagle_idle_at_pass := _pose_snapshot(eagle.runner)
	if not eagle.cue("pass_in", .9, .85): errors.append("pass_in cue was rejected")
	eagle.advance(target_pass_time, "room", false, true)
	var eagle_pass_pose := _pose_snapshot(eagle.runner)
	var eagle_pass_motion := _pose_delta(eagle_idle_at_pass, eagle_pass_pose)
	if eagle_pass_motion < 0.07: errors.append("pass_in cue did not produce articulated motion")
	var pass_in_active := str(eagle.cue_status().get("active", "")) == "pass_in"
	if not pass_in_active: errors.append("pass_in cue was not active")
	eagle.advance(6.4, "room", false, true)
	eagle.runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, "idle", 6.65, 0.30)
	var eagle_listen_before := _pose_snapshot(eagle.runner)
	if not eagle.cue("listen_left"): errors.append("listen_left cue was rejected")
	eagle.advance(6.65, "room", false, true)
	var eagle_listen_after := _pose_snapshot(eagle.runner)
	var listen_motion := _pose_delta(eagle_listen_before, eagle_listen_after)
	if listen_motion < 0.04: errors.append("listening turn did not rotate the cast")
	rows.append({"actor": "lion", "speaking_articulated_delta": speech_motion,
		"speaking_jaw_delta": jaw_motion, "syllable_jaw_delta": syllable_motion,
		"speaking_head_delta": speech_head_motion, "pass_out_pose_delta": pass_motion,
		"react_pose_delta": reaction_motion, "cue_feedback": cue_state})
	rows.append({"actor": "eagle", "pass_in_active": pass_in_active,
		"listen_turn_pose_delta": listen_motion, "pass_in_pose_delta": eagle_pass_motion})
	# Switching a live feed must replace its subject and keep advancing its private render target.
	var first = feeds[0]
	var old_world: World3D = first.world
	var sequence_before_switch: int = first.sequence
	var previous_runner: Node3D = first.runner
	first.switch_actor("lion")
	if first.runner != previous_runner: errors.append("same-actor switch unnecessarily reloaded the Runner")
	first.switch_actor("eagle")
	first.advance(8.2, "projected", true, true)
	await process_frame
	if first.actor_name != "eagle": errors.append("switch_actor failed to select eagle")
	if first.world != old_world: errors.append("switch_actor replaced the owned world")
	if first.runner.artist != "eagle": errors.append("switch_actor did not load Eagle's reference Runner")
	if is_instance_valid(previous_runner): errors.append("actor switch retained the previous Runner instance")
	if first.sequence != sequence_before_switch + 1: errors.append("sequence did not continue after actor switch")
	first.switch_actor("ganesha")
	if not is_instance_valid(first.runner) or first.runner.artist != "ganesha":
		errors.append("Ganesha did not load the reference Runner avatar")
	else:
		var expected_scale := 2.48 / maxf(.01, first.runner.size_ref.y)
		if not is_equal_approx(first.runner.unit.scale.y, expected_scale):
			errors.append("Ganesha portrait did not retain Runner's avatar bounds scale")
		var hidden_writing_tools := 0
		for item in first.runner.unit.puppet.find_children("*", "MeshInstance3D", true, false):
			var node := item as MeshInstance3D
			var name_id := node.name.to_lower()
			if name_id in ["graphite writing point", "slim writing pencil"] or name_id.contains("writinggrip"):
				if not node.visible: hidden_writing_tools += 1
				else: errors.append("Ganesha portrait left a writing tool visible")
		rows.append({"actor": "ganesha", "runner_artist": first.runner.artist,
			"avatar_height": first.runner.size_ref.y, "runner_scale": first.runner.unit.scale.y,
			"hidden_writing_tools": hidden_writing_tools})
	var lite := Feed.new()
	root.add_child(lite)
	lite.setup("lion", true, 512, 288)
	lite.advance(0.2, "listen", false, true)
	await process_frame
	if is_instance_valid(lite.runner): errors.append("lightweight fallback unexpectedly loaded a Runner")
	if lite.sequence != 1: errors.append("lightweight fallback did not animate")
	if lite.triangle_count >= int(feeds[0].runner.unit.stats.get("cast", {}).get("triangles", 0)):
		errors.append("lightweight fallback was not lower-poly than the reference cast")
	var low_hand: Node3D = lite.rig.get("hand_r")
	var resting_hand := low_hand.position if low_hand else Vector3.ZERO
	if not lite.cue("pass_in"): errors.append("low-detail pass cue was rejected")
	lite.advance(0.55, "listen", false, true)
	if low_hand and low_hand.position.distance_to(resting_hand) < 0.08:
		errors.append("low-detail pass cue did not move its visible hand")
	if is_equal_approx(float(feeds[0].runner.unit.scale.y), 1.0):
		errors.append("reference actor did not apply portrait-height scaling")
	var final_sequence: int = first.sequence
	rows.append({"actor": "lion", "mode": "lightweight fallback", "frames": lite.sequence,
		"actor_meshes": lite.mesh_count, "actor_estimated_triangles": lite.triangle_count})
	lite.close(); lite.free()
	for feed in feeds: feed.close(); feed.free()
	var evidence := {"schema": "world-circuit.partner-feed-qa.v1", "engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(), "headless": DisplayServer.get_name() == "headless", "size": [512, 288],
		"measurement_count": rows.size(), "measurements": rows,
		"room_cue_api": {"accepted_cues": ["greet", "listen_turn", "listen_left", "listen_right", "react", "present", "pass_out", "pass_in"], "pass_alias": "pass_out", "feedback": "cue() bool and cue_status()"},
		"render_counter_scope": "headless engine frame; renderer counters are unavailable and read as zero",
		"render_metrics_available": DisplayServer.get_name() != "headless",
		"switch": {"actor": "eagle", "sequence": final_sequence, "world_retained": true}, "errors": errors}
	var file := FileAccess.open(output_dir.path_join("partner-feed.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(evidence, "\t") + "\n")
		file.close()
	else:
		errors.append("could not write partner-feed.json")
	print("PARTNER_FEED_DONE checks=", rows.size(), " errors=", errors.size(), " evidence=", output_dir.path_join("partner-feed.json"))
	quit(0 if errors.is_empty() else 1)
