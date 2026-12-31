extends SceneTree

## Samples only the imported, rigged glTF Take through Production.pose().
## No Studio motion cues or pose overlays are applied during the samples.
const ACTORS := ["owl","cat","beetle","eagle","ganesha","lion","bear","frog","panda","otter","tiger","bat","wolf","fox","leopard"]
const POSITION_TOLERANCE := 0.001
const ANGLE_TOLERANCE_DEGREES := 0.1
const SCALE_TOLERANCE := 0.001
const FRAMES := 192
const PASSES := 3

var out_dir := ""
var report := {"schema":"wc-take-motion-audit/1", "actors":[], "failures":[]}
var actor_player: AnimationPlayer
var actor_rig: Skeleton3D
var actor_root: Node3D
var clip_name: StringName

func _initialize() -> void:
	start.call_deferred()

func arg_value(label: String, fallback := "") -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(label)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback

func snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	if not actor_rig:
		return poses
	for i in actor_rig.get_bone_count():
		poses.append(actor_rig.get_bone_global_pose(i))
	return poses

func local_snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	if not actor_rig:
		return poses
	for i in actor_rig.get_bone_count():
		poses.append(actor_rig.get_bone_pose(i))
	return poses

func delta_between(a: Array, b: Array) -> Dictionary:
	var max_position := 0.0
	var max_angle := 0.0
	var max_scale := 0.0
	var moved := 0
	if a.size() != b.size():
		return {"bones_a":a.size(),"bones_b":b.size(),"position_m":INF,"angle_degrees":INF,"scale":INF,"moved_bones":maxi(a.size(),b.size())}
	for i in a.size():
		var ta: Transform3D = a[i]
		var tb: Transform3D = b[i]
		var dp := ta.origin.distance_to(tb.origin)
		var da := ta.basis.get_rotation_quaternion().angle_to(tb.basis.get_rotation_quaternion()) * 180.0 / PI
		var ds := maxf(absf(ta.basis.x.length()-tb.basis.x.length()),
			maxf(absf(ta.basis.y.length()-tb.basis.y.length()),absf(ta.basis.z.length()-tb.basis.z.length())))
		max_position=maxf(max_position,dp)
		max_angle=maxf(max_angle,da)
		max_scale=maxf(max_scale,ds)
		if dp > 0.000001 or da > 0.0001 or ds > 0.000001: moved += 1
	return {"position_m":max_position,"angle_degrees":max_angle,"scale":max_scale,"moved_bones":moved}

func digest(poses: Array) -> String:
	var text := PackedStringArray()
	for transform in poses: text.append(str(transform))
	return "|".join(text).sha256_text()

func per_bone_delta(a: Array, b: Array, names: Array[String]) -> Array:
	var values := []
	for i in mini(a.size(),b.size()):
		var ta: Transform3D=a[i]
		var tb: Transform3D=b[i]
		var delta := {"bone":names[i],"position_m":ta.origin.distance_to(tb.origin),
			"angle_degrees":ta.basis.get_rotation_quaternion().angle_to(tb.basis.get_rotation_quaternion())*180.0/PI}
		values.append(delta)
	values.sort_custom(func(x: Dictionary,y: Dictionary) -> bool: return float(x.angle_degrees)>float(y.angle_degrees))
	if values.size()>6: values.resize(6)
	return values

func pose_at(frame: int) -> void:
	# Seek the imported GLB Take directly. Frame 192 is the unwrapped 8-second
	# source endpoint because looping is disabled for this measurement.
	actor_player.seek(float(frame) / 24.0, true)

func approx_equal(delta: Dictionary) -> bool:
	return float(delta.position_m) <= POSITION_TOLERANCE and float(delta.angle_degrees) <= ANGLE_TOLERANCE_DEGREES and float(delta.scale) <= SCALE_TOLERANCE

func run_actor(actor: String) -> Dictionary:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := "res://cast/%s.glb" % actor
	var error := doc.append_from_file(path,state)
	if error != OK: return {"actor":actor,"status":"FAIL","reason":"GLB load: "+error_string(error)}
	actor_root = doc.generate_scene(state,24.0,false,false) as Node3D
	if not actor_root: return {"actor":actor,"status":"FAIL","reason":"GLB scene generation failed"}
	root.add_child(actor_root)
	var players := actor_root.find_children("*","AnimationPlayer",true,false)
	var rigs := actor_root.find_children("*","Skeleton3D",true,false)
	if players.is_empty() or rigs.is_empty():
		actor_root.queue_free()
		return {"actor":actor,"status":"FAIL","reason":"missing AnimationPlayer or Skeleton3D"}
	actor_player = players[0] as AnimationPlayer
	actor_rig = rigs[0] as Skeleton3D
	clip_name = &""
	for candidate in actor_player.get_animation_list():
		if candidate != &"RESET":
			clip_name = candidate
			break
	if clip_name.is_empty():
		actor_root.queue_free()
		return {"actor":actor,"status":"FAIL","reason":"missing imported Take"}
	actor_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var animation: Animation = actor_player.get_animation(clip_name)
	animation.loop_mode = Animation.LOOP_NONE
	actor_player.play(clip_name)
	var bone_names: Array[String] = []
	var relevant_bones := {"eyelid":[],"eye":[],"gaze":[],"hand":[],"wrist":[],"finger":[]}
	for i in actor_rig.get_bone_count():
		var name := String(actor_rig.get_bone_name(i))
		bone_names.append(name)
		var lower := name.to_lower()
		for key in relevant_bones:
			if (key == "eyelid" and lower.contains("lid")) or (key != "eyelid" and lower.contains(key)):
				relevant_bones[key].append(i)
	var take_tracks: Array[Dictionary] = []
	for i in animation.get_track_count():
		take_tracks.append({"path":str(animation.track_get_path(i)),"type":animation.track_get_type(i),"keys":animation.track_get_key_count(i)})
	var passes: Array = []
	var first_local: Array = []
	var first_global: Array = []
	var first_digests: Array[String] = []
	var local_ranges: Array = []
	var global_ranges: Array = []
	for i in actor_rig.get_bone_count():
		local_ranges.append({"origin_min":[INF,INF,INF],"origin_max":[-INF,-INF,-INF],"max_angle_from_frame0_degrees":0.0,"max_scale_delta_from_frame0":0.0})
		global_ranges.append({"origin_min":[INF,INF,INF],"origin_max":[-INF,-INF,-INF]})
	for pass_index in PASSES:
		var local_frames: Array = []
		var global_frames: Array = []
		var hashes: Array[String] = []
		for frame in FRAMES + 1:
			pose_at(frame)
			var local := local_snapshot()
			var global := snapshot()
			local_frames.append(local)
			global_frames.append(global)
			hashes.append(digest(local))
			if pass_index == 0:
				if frame == 0:
					first_local = local.duplicate()
					first_global = global.duplicate()
				first_digests.append(hashes[frame])
			else:
				first_digests.append(hashes[frame])
			if pass_index == 0 and frame > 0 and frame < FRAMES:
				for bone_index in actor_rig.get_bone_count():
					var transform: Transform3D = local[bone_index]
					var range: Dictionary = local_ranges[bone_index]
					for axis in 3:
						range.origin_min[axis]=minf(float(range.origin_min[axis]),transform.origin[axis])
						range.origin_max[axis]=maxf(float(range.origin_max[axis]),transform.origin[axis])
					var reference: Transform3D = first_local[bone_index]
					var angle := reference.basis.get_rotation_quaternion().angle_to(transform.basis.get_rotation_quaternion())*180.0/PI
					var scale_delta := maxf(absf(reference.basis.x.length()-transform.basis.x.length()),
						maxf(absf(reference.basis.y.length()-transform.basis.y.length()),absf(reference.basis.z.length()-transform.basis.z.length())))
					range.max_angle_from_frame0_degrees=maxf(float(range.max_angle_from_frame0_degrees),angle)
					range.max_scale_delta_from_frame0=maxf(float(range.max_scale_delta_from_frame0),scale_delta)
					local_ranges[bone_index]=range
					var gt: Transform3D = global[bone_index]
					var gr: Dictionary = global_ranges[bone_index]
					for axis in 3:
						gr.origin_min[axis]=minf(float(gr.origin_min[axis]),gt.origin[axis])
						gr.origin_max[axis]=maxf(float(gr.origin_max[axis]),gt.origin[axis])
					global_ranges[bone_index]=gr
		var pass_digest := "|".join(hashes).sha256_text()
		passes.append({"index":pass_index+1,"sample_count":hashes.size(),"frame_digests":hashes,"sequence_digest":pass_digest,"frames":local_frames,"globals":global_frames})
	var closure_local := delta_between(passes[0].frames[0],passes[0].frames[FRAMES])
	var closure_global := delta_between(passes[0].globals[0],passes[0].globals[FRAMES])
	var last_vs_start := delta_between(passes[0].frames[0],passes[0].frames[FRAMES-1])
	var step_0_1 := delta_between(passes[0].frames[0],passes[0].frames[1])
	var step_190_191 := delta_between(passes[0].frames[190],passes[0].frames[191])
	var step_191_0 := delta_between(passes[0].frames[191],passes[0].frames[0])
	var max_step := {"angle_degrees":0.0,"position_m":0.0,"from_frame":-1,"to_frame":-1}
	for frame in range(1,FRAMES):
		var step := delta_between(passes[0].frames[frame-1],passes[0].frames[frame])
		if float(step.angle_degrees)>float(max_step.angle_degrees):
			max_step={"angle_degrees":step.angle_degrees,"position_m":step.position_m,"from_frame":frame-1,"to_frame":frame}
	var repeat_deltas := []
	var repeat_ok := true
	for p in range(1,PASSES):
		var worst := {"position_m":0.0,"angle_degrees":0.0,"scale":0.0}
		for f in FRAMES+1:
			var delta := delta_between(passes[0].frames[f],passes[p].frames[f])
			worst.position_m=maxf(float(worst.position_m),float(delta.position_m))
			worst.angle_degrees=maxf(float(worst.angle_degrees),float(delta.angle_degrees))
			worst.scale=maxf(float(worst.scale),float(delta.scale))
			if not approx_equal(delta): repeat_ok=false
		repeat_deltas.append({"pass":p+1,"worst":worst,"sequence_digest_equal":passes[0].sequence_digest==passes[p].sequence_digest})
	var track_hits := {"eyelid":[],"eye":[],"gaze":[],"hand":[],"wrist":[],"finger":[]}
	for track in take_tracks:
		var lower := str(track.path).to_lower()
		for key in track_hits:
			if (key == "eyelid" and lower.contains("lid")) or (key != "eyelid" and lower.contains(key)):
				track_hits[key].append(track)
	var bone_summary := []
	var eye_joint_motion := []
	var lid_joint_motion := []
	for i in actor_rig.get_bone_count():
		var summary := {"name":bone_names[i],"local_range":local_ranges[i],"global_origin_range":global_ranges[i]}
		bone_summary.append(summary)
		if "eye" in bone_names[i].to_lower(): eye_joint_motion.append(summary)
		if "lid" in bone_names[i].to_lower(): lid_joint_motion.append(summary)
	var closure_ok := approx_equal(closure_local) and approx_equal(closure_global)
	var complete: bool = passes.size()==PASSES and int(passes[0].sample_count)==FRAMES+1
	return {
		"actor":actor,"status":"PASS" if complete and repeat_ok and closure_ok else "FAIL","take":str(clip_name),
		"duration_seconds":animation.length,"tracks":take_tracks,"bone_count":actor_rig.get_bone_count(),"bones":bone_summary,
		"samples":{"frames_0_to_191":FRAMES,"unwrapped_source_endpoint_frame_192":true,"passes":PASSES,"take_only":true},
		"closure_0_vs_192":{"local":closure_local,"global":closure_global,"pass_at_studio_tolerances":closure_ok,
			"meaning":"frame 192 is an unwrapped source sample at t=8.0; frame 191→0 is the actual 24-fps cyclic jump",
			"frame_0_digest":passes[0].frame_digests[0],"frame_192_digest":passes[0].frame_digests[FRAMES],
			"frame_0_equals_frame_192_digest":passes[0].frame_digests[0]==passes[0].frame_digests[FRAMES],
			"source_frame_191_vs_192":delta_between(passes[0].frames[191],passes[0].frames[192]),
			"cyclic_jump_191_to_0":{"delta":step_191_0,"top_bone_rotation_deltas":per_bone_delta(passes[0].frames[191],passes[0].frames[0],bone_names)},
			"neighbor_step_0_to_1":step_0_1,"neighbor_step_190_to_191":step_190_191,"max_interior_step":max_step,
			"frame_191_vs_0":last_vs_start},
		"repeatability":{"pass":repeat_ok,"position_tolerance_m":POSITION_TOLERANCE,"angle_tolerance_degrees":ANGLE_TOLERANCE_DEGREES,
			"scale_tolerance":SCALE_TOLERANCE,"passes":repeat_deltas,"all_sequence_digests_equal":passes[0].sequence_digest==passes[1].sequence_digest and passes[1].sequence_digest==passes[2].sequence_digest},
		"eye_evidence":{"candidate_bones":{ "eyelid":relevant_bones.eyelid,"eye":relevant_bones.eye,"gaze":relevant_bones.gaze },
			"take_tracks":track_hits,"eyelid_joint_motion":lid_joint_motion,"eye_joint_motion":eye_joint_motion,
			"blink":"UNKNOWN","gaze":"UNKNOWN",
			"reason":"Some GLBs have animated lid or eye joints, but no eye geometry closure test, blink cue, or gaze target is encoded; joint articulation alone does not prove complete closure or pupil direction."},
		"desk_contact":{"candidate_bones":{"hand":relevant_bones.hand,"wrist":relevant_bones.wrist,"finger":relevant_bones.finger},
			"candidate_tracks":{"hand":track_hits.hand,"wrist":track_hits.wrist,"finger":track_hits.finger},"status":"UNKNOWN",
			"reason":"Take joint trajectories are recorded, but the GLB has no desk contact target/anchor or collision evidence; proximity cannot establish physical contact."},
		"passes":passes
	}

func start() -> void:
	out_dir = arg_value("--out")
	if out_dir.is_empty() or not out_dir.is_absolute_path():
		push_error("Use -- --qa --out <absolute directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	for actor in ACTORS:
		var entry := run_actor(actor)
		report.actors.append(entry)
		if entry.get("status") != "PASS": report.failures.append(str(actor)+" sample/repeatability failed")
		print("MOTION_AUDIT ",actor," ",entry.get("status")," ",entry.get("samples",{}))
		if actor_root: actor_root.queue_free()
		actor_root = null
		actor_player = null
		actor_rig = null
		await process_frame
	report["engine"]=Engine.get_version_info().string
	report["renderer"]=RenderingServer.get_current_rendering_method()
	report["actors_expected"]=15
	report["actors_sampled"]=report.actors.size()
	report["passed"]=report.failures.is_empty() and report.actors.size()==15
	report["failures"] = report.failures
	var output := FileAccess.open(out_dir.path_join("motion-audit.json"),FileAccess.WRITE)
	if output:
		output.store_string(JSON.stringify(report,"\t"))
		output.close()
	else:
		report.failures.append("could not write motion-audit.json")
	print("MOTION_AUDIT_DONE ",JSON.stringify({"actors":report.actors_sampled,"passed":report.passed,"failures":report.failures}))
	quit(0 if report.passed else 1)
