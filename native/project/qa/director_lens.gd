extends SceneTree
## Numerically qualify the three Director lens compositions without opening a window.
const SoundStage = preload("res://plinth/soundstage.gd")
const SAFE := Rect2(0.035, 0.035, 0.93, 0.93)
var failures: Array[String] = []
var checks: Array[Dictionary] = []

func check(name: String, ok: bool, evidence: Dictionary = {}) -> void:
	checks.append({"name":name,"passed":ok,"evidence":evidence})
	if not ok: failures.append(name)

func projected_actor_bounds(stage, id: String) -> Rect2:
	var person: Node3D = stage.players[id]
	var extent: Vector3 = person.size_ref * person.scale
	var local := AABB(-extent * 0.5, extent)
	var result := Rect2()
	var first := true
	for x in [local.position.x, local.end.x]:
		for y in [local.position.y, local.end.y]:
			for z in [local.position.z, local.end.z]:
				var pixel: Vector2 = stage.lens.unproject_position(person.to_global(Vector3(x,y,z)))
				var uv := pixel / Vector2(stage.size)
				if first:
					result=Rect2(uv,Vector2.ZERO)
					first=false
				else:
					result=result.expand(uv)
	return result

func pose_snapshot(stage) -> Array[Transform3D]:
	var result: Array[Transform3D]=[]
	for id in ["fox","cat"]:
		var person: Node3D=stage.players[id]
		for bone in person.rig.get_bone_count():result.append(person.rig.get_bone_pose(bone))
	return result

func max_pose_delta(a: Array[Transform3D], b: Array[Transform3D]) -> Dictionary:
	if a.size()!=b.size():return {"position":INF,"angle_degrees":INF}
	var max_pos:=0.
	var max_angle:=0.
	for i in a.size():
		max_pos=maxf(max_pos,a[i].origin.distance_to(b[i].origin))
		max_angle=maxf(max_angle,a[i].basis.get_rotation_quaternion().angle_to(b[i].basis.get_rotation_quaternion())*180./PI)
	return {"position":max_pos,"angle_degrees":max_angle}

func run() -> void:
	var stage=SoundStage.new()
	root.add_child(stage)
	stage.mount(true)
	var cue={"actors":["fox","cat"],"arena":1,"lead":0,"actor":1,"action":2,"tight":false,
		"ms":480,"span":1200,"index":4,"reduced":true,"mimic":false}
	var observations: Array[Dictionary]=[]
	var poses: Array[Transform3D]=[]
	for view_angle in range(3):
		stage.angle=view_angle
		check("present-angle-%d"%view_angle,stage.present(cue),{"angle":view_angle})
		for i in 2:await process_frame
		var fox: Rect2=projected_actor_bounds(stage,"fox")
		var cat: Rect2=projected_actor_bounds(stage,"cat")
		var actor_safe=SAFE.encloses(fox) and SAFE.encloses(cat)
		var floor_uv: Vector2=stage.lens.unproject_position(Vector3(0.,-.30,0.))/Vector2(stage.size)
		var floor_visible=Rect2(Vector2.ZERO,Vector2.ONE).has_point(floor_uv)
		var background_left: Vector2=stage.lens.unproject_position(Vector3(-3.5,.44,-5.15))/Vector2(stage.size)
		var background_right: Vector2=stage.lens.unproject_position(Vector3(3.5,.44,-5.15))/Vector2(stage.size)
		observations.append({"angle":view_angle,"camera_position":stage.lens.position,"look_target":stage.last_camera_target,
			"fov_degrees":stage.lens.fov,"fox_bounds_uv":fox,"cat_bounds_uv":cat,"actor_bounds_inside_safe_frame":actor_safe,
			"floor_uv":floor_uv,"floor_visible":floor_visible,"background_left_uv":background_left,"background_right_uv":background_right})
		poses.append_array(pose_snapshot(stage))
		check("actors-and-floor-fit-angle-%d"%view_angle,actor_safe and floor_visible,observations.back())
	var baseline_position: Vector3=observations[0].camera_position
	var baseline_pose: Array[Transform3D]=[]
	var actor_bones: int=stage.players.fox.rig.get_bone_count()+stage.players.cat.rig.get_bone_count()
	for i in actor_bones:baseline_pose.append(poses[i])
	var pose_deltas=[]
	for view_angle in [1,2]:
		var sample: Array[Transform3D]=[]
		for i in range(view_angle*actor_bones,(view_angle+1)*actor_bones):sample.append(poses[i])
		var delta:=max_pose_delta(baseline_pose,sample)
		pose_deltas.append({"angle":view_angle,"delta":delta})
		check("pose-unchanged-angle-%d"%view_angle,float(delta.position)<=0.000001 and float(delta.angle_degrees)<=0.05,delta)
	var parallax=[]
	for view_angle in [1,2]:
		var shift: float=observations[view_angle].background_left_uv.distance_to(observations[0].background_left_uv)
		parallax.append({"angle":view_angle,"left_landmark_shift_uv":shift})
		check("background-parallax-angle-%d"%view_angle,shift>.008,{"shift_uv":shift})
	check("baseline-camera-preserved",baseline_position.is_equal_approx(Vector3(0.,1.63,5.54)) and is_equal_approx(float(observations[0].fov_degrees),32.25),{"position":baseline_position,"fov":observations[0].fov_degrees})
	check("alternate-lenses-are-distinct",observations[0].camera_position!=observations[1].camera_position and observations[1].camera_position!=observations[2].camera_position,{"positions":[observations[0].camera_position,observations[1].camera_position,observations[2].camera_position]})
	var tight_observations=[]
	var tight_cue: Dictionary=cue.duplicate(true)
	tight_cue["tight"]=true
	for view_angle in range(3):
		stage.angle=view_angle
		stage.present(tight_cue)
		for i in 2:await process_frame
		var fox_tight: Rect2=projected_actor_bounds(stage,"fox")
		var cat_tight: Rect2=projected_actor_bounds(stage,"cat")
		var safe_tight=SAFE.encloses(fox_tight) and SAFE.encloses(cat_tight)
		tight_observations.append({"angle":view_angle,"camera_position":stage.lens.position,"fov_degrees":stage.lens.fov,
			"fox_bounds_uv":fox_tight,"cat_bounds_uv":cat_tight,"inside_safe_frame":safe_tight})
		if view_angle==0:
			var legacy_position: Vector3=Vector3(-.98,1.45,3.74)
			var legacy_closeup=stage.lens.position.is_equal_approx(legacy_position) and is_equal_approx(stage.lens.fov,34.)
			check("legacy-tight-angle-0-preserved",legacy_closeup,tight_observations.back())
		else:
			check("tight-actors-fit-angle-%d"%view_angle,safe_tight,tight_observations.back())
	var cue_preserved: bool=stage.last_state.get("actor",-1)==cue.actor and stage.last_state.get("action",-1)==cue.action and stage.last_state.get("ms",-1)==cue.ms
	check("cue-and-score-independent",cue_preserved and stage.angle==2,{"gameplay_cue_unchanged":cue_preserved,"angles_rendered":3})
	print("DIRECTOR_LENS_QA ",JSON.stringify({"checks":checks,"failures":failures,"observations":observations,"tight_observations":tight_observations,"pose_deltas":pose_deltas,"parallax":parallax}))
	stage.stop()
	stage.queue_free()
	quit(0 if failures.is_empty() else 1)

func _initialize() -> void:
	run.call_deferred()
