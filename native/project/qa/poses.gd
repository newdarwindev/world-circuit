extends SceneTree

const StageScript = preload("res://app/stage.gd")
const Catalog = preload("res://app/catalog.gd")
const MotionScript = preload("res://app/motion.gd")
const EMOTIONS := ["neutral", "focus", "delight", "concern"]
const POSES := ["idle", "point", "settle"]
const SAMPLE_FRAME := 24
const POSITION_TOLERANCE := 0.001
const ANGLE_TOLERANCE_DEGREES := 0.1

var stage: Node
var report := {"schema":"wc-pose-qualification/1", "checks":[], "failures":[], "pose_matrix":[], "playback":{}}
var out_dir := ""

func _initialize() -> void:
	run.call_deferred()

func check(name: String, passed: bool, evidence: Dictionary = {}) -> void:
	report.checks.append({"name":name,"passed":passed,"evidence":evidence})
	if not passed: report.failures.append(name)

func args_value(label: String, fallback := "") -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(label)
	return args[at+1] if at >= 0 and at+1 < args.size() else fallback

func snapshot() -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if not stage.unit or not stage.unit.rig: return result
	for i in stage.unit.rig.get_bone_count(): result.append(stage.unit.rig.get_bone_pose(i))
	return result

func delta_between(a: Array, b: Array) -> Dictionary:
	var moved := 0
	var max_position := 0.0
	var max_angle := 0.0
	var max_scale := 0.0
	if a.size()!=b.size(): return {"moved":maxi(a.size(),b.size()),"position":INF,"angle_degrees":INF,"scale":INF}
	for i in a.size():
		var ta: Transform3D = a[i]
		var tb: Transform3D = b[i]
		var pos := ta.origin.distance_to(tb.origin)
		var angle := ta.basis.get_rotation_quaternion().angle_to(tb.basis.get_rotation_quaternion())*180.0/PI
		var scale := maxf(absf(ta.basis.x.length()-tb.basis.x.length()),maxf(absf(ta.basis.y.length()-tb.basis.y.length()),absf(ta.basis.z.length()-tb.basis.z.length())))
		max_position=maxf(max_position,pos)
		max_angle=maxf(max_angle,angle)
		max_scale=maxf(max_scale,scale)
		if pos>0.000001 or angle>0.0001 or scale>0.000001: moved+=1
	return {"moved":moved,"position":max_position,"angle_degrees":max_angle,"scale":max_scale}

func digest(sample: Array) -> String:
	var pieces := PackedStringArray()
	for t in sample: pieces.append(str(t))
	return "|".join(pieces).sha256_text()

func frame_at(frame: int) -> void:
	stage.clock = float(frame)/24.0
	stage.update_take()

func run() -> void:
	out_dir = args_value("--out")
	if out_dir.is_empty() or not out_dir.is_absolute_path():
		push_error("Use -- --qa --out <absolute directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage = StageScript.new()
	root.add_child(stage)
	stage.testing = true
	stage.paused = true
	for i in 8: await process_frame
	check("stage_ready",stage.ready_for_stage,{"artist":stage.artist,"engine":Engine.get_version_info().string})
	if not stage.ready_for_stage:
		finish();return
	stage.change_view("director")
	stage.testing = true

	var actor_ids: Array = Catalog.ARTISTS.duplicate()
	var matrix_report := {"actors":actor_ids,"expressions":EMOTIONS,"poses":POSES,"sample_frame":SAMPLE_FRAME,"cases":[]}
	var matrix_ok := actor_ids.size()==15
	var unsupported := []
	for actor in actor_ids:
		if not stage.select_artist(str(actor)):
			matrix_ok=false
			unsupported.append({"actor":actor,"reason":stage.unit.last_error if stage.unit else "select failed"})
			continue
		stage.change_view("director")
		stage.clock=float(SAMPLE_FRAME)/24.0
		stage.pose="idle";stage.expression="neutral";stage.intensity=0.0
		stage.update_take()
		var neutral: Array[Transform3D] = snapshot()
		for pose_name in POSES:
			for emotion in EMOTIONS:
				stage.pose=pose_name
				stage.expression=emotion
				var requested_intensity: float = 0.0 if emotion=="neutral" else 1.0
				stage.intensity=requested_intensity
				frame_at(SAMPLE_FRAME)
				var first: Array[Transform3D]=snapshot()
				var first_state={"expression":stage.acting.expression,"weight":stage.acting.weight,"pose":stage.acting.pose_name,"reach":stage.acting.reach}
				frame_at(SAMPLE_FRAME)
				var repeated: Array[Transform3D]=snapshot()
				var live_delta := delta_between(neutral,first)
				var repeat_delta := delta_between(first,repeated)
				var returned_ok := true
				stage.pose="idle";stage.expression="neutral";stage.intensity=0.0
				frame_at(SAMPLE_FRAME)
				var returned: Array[Transform3D]=snapshot()
				var return_delta := delta_between(neutral,returned)
				returned_ok=return_delta.position<=0.000001 and return_delta.angle_degrees<=ANGLE_TOLERANCE_DEGREES and return_delta.scale<=0.000001
				var expected_changed: bool = pose_name!="idle" or emotion!="neutral"
				var changed_ok: bool = not expected_changed or int(live_delta.moved)>0
				var weight_expected := 0.0 if emotion=="neutral" else 1.0
				var weight_ok := is_equal_approx(float(first_state.weight),weight_expected)
				var repeat_ok: bool = float(repeat_delta.position)<=POSITION_TOLERANCE and float(repeat_delta.angle_degrees)<=ANGLE_TOLERANCE_DEGREES and float(repeat_delta.scale)<=0.001
				if not changed_ok or not returned_ok or not weight_ok or not repeat_ok: matrix_ok=false
				matrix_report.cases.append({"actor":actor,"pose":pose_name,"emotion":emotion,"input_intensity":requested_intensity,
					"live":first_state,"live_transform_digest":digest(first),"moved_bones_vs_neutral":live_delta.moved,
					"max_delta_vs_neutral":live_delta,"repeat_delta":repeat_delta,"neutral_return_delta":return_delta,
					"changed_expected":expected_changed,"changed_ok":changed_ok,"weight_ok":weight_ok,"repeat_ok":repeat_ok,"neutral_return_ok":returned_ok})
	matrix_report["count"]=matrix_report.cases.size()
	matrix_report["unavailable"]=unsupported
	report.pose_matrix=matrix_report
	check("15_by_4_by_3_live_pose_matrix",matrix_ok and matrix_report.count==180,{"count":matrix_report.count,"unavailable":unsupported,"position_tolerance_m":POSITION_TOLERANCE,"angle_tolerance_degrees":ANGLE_TOLERANCE_DEGREES})

	var cue_sheet: Array=stage.take.cues
	var repeat_weight_ok=true
	var max_weight_delta=0.0
	for f in cue_sheet.size():
		var a: Dictionary=MotionScript.sample_expression(cue_sheet,f)
		var b: Dictionary=MotionScript.sample_expression(cue_sheet,f)
		var err=absf(float(a.weight)-float(b.weight))
		max_weight_delta=maxf(max_weight_delta,err)
		if a.emotion!=b.emotion or err>0.001: repeat_weight_ok=false
	check("cue_weight_sampling_repeats_within_0_001",repeat_weight_ok,{"frames":cue_sheet.size(),"max_weight_delta":max_weight_delta})

	var blink_keys:=[]
	for cue in cue_sheet:
		for key in cue.keys():
			if str(key).to_lower().contains("blink"): blink_keys.append(str(key))
	var owl_lids:=[]
	var owl_lid_tracks:=[]
	if stage.select_artist("owl"):
		for i in stage.unit.rig.get_bone_count():
			var name=String(stage.unit.rig.get_bone_name(i))
			if name.to_lower().contains("lid"): owl_lids.append(name)
		for clip in stage.unit.mixer.get_animation_list():
			if clip==&"RESET": continue
			var anim=stage.unit.mixer.get_animation(clip)
			for i in anim.get_track_count():
				var path=String(anim.track_get_path(i))
				if path.to_lower().contains("lid"): owl_lid_tracks.append({"clip":String(clip),"path":path})
	report["blink"]={"status":"unknown","cue_fields":blink_keys,"owl_lid_bones":owl_lids,"owl_lid_tracks":owl_lid_tracks,
		"reason":"No explicit blink cue field was found. Eyelid bones/tracks alone do not establish a complete blink or eye-closure event; no threshold was supplied."}
	check("blink_status_reported_without_false_pass",report.blink.status=="unknown",{"blink":report.blink})

	var loop_snapshots: Array=[]
	var loop_digests: Array=[]
	var loops_ok=true
	var max_seek_position=0.0
	var max_seek_angle=0.0
	var max_seek_scale=0.0
	var max_reopen_position=0.0
	var max_reopen_angle=0.0
	var max_reopen_scale=0.0
	var seek_frames: Array[int]=[0,71,72,73,119,120,121,191]
	var cut_report=[]
	for pass_index in 3:
		if not stage.select_artist("owl"):
			loops_ok=false
			continue
		stage.change_view("director")
		stage.pose="";stage.expression="";stage.intensity=0.85
		stage.acting.triggered=0
		var snapshots: Array=[]
		var hashes := PackedStringArray()
		var camera_samples={}
		for f in 192:
			frame_at(f)
			snapshots.append(snapshot())
			hashes.append(digest(snapshots[f]))
			if f in [71,72,119,120]: camera_samples[str(f)]={"camera":stage.camera_id,"lens":stage.lens,"focus_m":stage.focus_m,"pose_digest":hashes[f]}
		loop_snapshots.append(snapshots)
		loop_digests.append("|".join(hashes).sha256_text())
		for f in seek_frames:
			frame_at(f)
			var seek_delta := delta_between(snapshots[f],snapshot())
			max_seek_position=maxf(max_seek_position,float(seek_delta.position))
			max_seek_angle=maxf(max_seek_angle,float(seek_delta.angle_degrees))
			max_seek_scale=maxf(max_seek_scale,float(seek_delta.scale))
			if seek_delta.position>POSITION_TOLERANCE or seek_delta.angle_degrees>ANGLE_TOLERANCE_DEGREES or seek_delta.scale>0.001: loops_ok=false
		if camera_samples["71"].camera!="A" or camera_samples["72"].camera!="B" or camera_samples["119"].camera!="B" or camera_samples["120"].camera!="A": loops_ok=false
		if absf(camera_samples["71"].lens-42.0)>0.001 or absf(camera_samples["72"].lens-70.0)>0.001 or absf(camera_samples["119"].lens-70.0)>0.001 or absf(camera_samples["120"].lens-42.0)>0.001: loops_ok=false
		if absf(camera_samples["71"].focus_m-2.52)>0.001 or absf(camera_samples["72"].focus_m-1.10)>0.001 or absf(camera_samples["119"].focus_m-0.85)>0.001 or absf(camera_samples["120"].focus_m-2.52)>0.001: loops_ok=false
		cut_report.append({"loop":pass_index+1,"frames":snapshots.size(),"digest":loop_digests[pass_index],"cuts":camera_samples,"seek_frames":seek_frames})
	if loop_snapshots.size()==3:
		for pass_index in [1,2]:
			for f in 192:
				var d := delta_between(loop_snapshots[0][f],loop_snapshots[pass_index][f])
				max_reopen_position=maxf(max_reopen_position,float(d.position))
				max_reopen_angle=maxf(max_reopen_angle,float(d.angle_degrees))
				max_reopen_scale=maxf(max_reopen_scale,float(d.scale))
				if d.position>POSITION_TOLERANCE or d.angle_degrees>ANGLE_TOLERANCE_DEGREES or d.scale>0.001: loops_ok=false
				if loop_digests[0]!=loop_digests[pass_index]: loops_ok=false
	report.playback={"loops":cut_report,"all_192_frame_digests_equal":loop_digests.size()==3 and loop_digests[0]==loop_digests[1] and loop_digests[1]==loop_digests[2],
		"reopened_before_each_loop":true,"position_tolerance_m":POSITION_TOLERANCE,"angle_tolerance_degrees":ANGLE_TOLERANCE_DEGREES,
		"max_seek_error":{"position_m":max_seek_position,"angle_degrees":max_seek_angle,"scale":max_seek_scale},
		"max_reopen_error":{"position_m":max_reopen_position,"angle_degrees":max_reopen_angle,"scale":max_reopen_scale},"cue_cuts":stage.take.cuts}
	check("owl_three_full_loops_seek_reopen_and_cuts",loops_ok and loop_snapshots.size()==3 and loop_digests.size()==3,{"playback":report.playback})
	check("no_game_or_external_bridge_started",not stage.gaming and stage.game.received==0,{"gaming":stage.gaming,"received":stage.game.received})
	finish()

func finish() -> void:
	report["engine"]=Engine.get_version_info().string
	report["total_checks"]=report.checks.size()
	report["passed"]=report.failures.is_empty()
	var path=out_dir.path_join("poses.json")
	var file=FileAccess.open(path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report,"\t"));file.close()
	else:
		report.failures.append("could not write output")
	print("POSES_QA ",JSON.stringify(report))
	quit(0 if report.failures.is_empty() else 1)
