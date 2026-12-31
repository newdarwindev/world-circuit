extends RefCounted
## Additive art direction over the authored clip. Compute in skeleton space.
## No spring state, RNG, or incremental offsets are carried between frames.
const EXPRESSIONS := ["neutral","focus","delight","concern"]
const POSES := ["idle","point","settle"]
const PROFILES := {
	"wing": ["owl","eagle"],
	"paw": ["bear","otter","panda"],
	"tail": ["cat","lion","leopard","tiger"],
	"twilight":["bat","fox","wolf"],
	"garden":["frog","beetle"],
	"scribe":["ganesha"]
}
var actor := ""
var family := ""
var rig: Skeleton3D
var bones := {}
var rest: Array[Transform3D] = []
var expression := "neutral"
var weight := 0.0
var pose_name := "idle"
var reach := 0.0
var gaze := Vector2.ZERO
var triggered := 0
var response := "focus"
var held_focus := false
var observation := {}
var tracking := Vector2.ZERO
var gesture := Vector3.ZERO

func follow(shot: Dictionary, dt: float) -> void:
	# This filter belongs to live performance only. Recorded takes retain
	# their exact keyed pose, even immediately after closing a game.
	observation = shot
	if shot.is_empty():
		tracking = Vector2.ZERO
		gesture = Vector3.ZERO
		return
	var target := Vector2.ZERO
	var p: Variant = shot.get("point")
	if p is Array and p.size()==2:
		target = (Vector2(float(p[0]),float(p[1]))-Vector2(.5,.5))*Vector2(14.0,12.0)
	var tilt_goal := 0.0
	var lift_goal := 0.0
	var turn_goal := 0.0
	match str(shot.get("pose","")):
		"wave":
			lift_goal = .36
			tilt_goal = 2.5
		"reach": lift_goal = .52
		"present": lift_goal = .43
		"celebrate":
			lift_goal = .64
			tilt_goal = -4.3
		"think":
			tilt_goal = -3.1
			turn_goal = 1.8
		"mimic":
			tilt_goal = 3.3*sin(float(shot.tick)*0.047)
			lift_goal = 0.3+0.11*cos(float(shot.tick)*0.047)
	var m := clampf(dt,0,.08)
	tracking = tracking.lerp(target,1.0-exp(-9.0*m))
	gesture = gesture.lerp(Vector3(turn_goal,lift_goal,tilt_goal),1.0-exp(-6.2*m))

func bind(id: String, target: Skeleton3D) -> void:
	rig = target
	actor = id
	rest.clear()
	bones.clear()
	triggered = 0
	follow({},0.0)
	for group in PROFILES:
		if id in PROFILES[group]: family = group
	if not rig: return
	for i in rig.get_bone_count():
		bones[rig.get_bone_name(i).to_lower()] = i
		rest.append(rig.get_bone_pose(i))

func reset() -> void:
	if not rig: return
	for i in rest.size():
		rig.set_bone_pose(i,rest[i])

func turn(name: String, angles: Vector3) -> void:
	if not bones.has(name) or angles.length_squared() < 0.00000001: return
	var i: int = bones[name]
	var parent := rig.get_bone_parent(i)
	var axis := Quaternion.IDENTITY
	if parent >= 0: axis = rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var world := Quaternion.from_euler(angles*PI/180.0)
	var local := axis.inverse()*world*axis
	rig.set_bone_pose_rotation(i,(local*rig.get_bone_pose_rotation(i)).normalized())

func cue(name: String) -> void:
	response = name if name in EXPRESSIONS else "focus"
	triggered = Time.get_ticks_msec()

static func ramp(f: float, frames: int = 8) -> float:
	return smoothstep(0.0,maxf(1.0,float(frames)),f)

static func sample_expression(sheet: Array, f: int) -> Dictionary:
	var cue_row: Dictionary = sheet[f]
	var weight_now := float(cue_row.intensity)
	var name := str(cue_row.emotion)
	var duration := int(cue_row.get("blend_frames",8))
	var start := f
	while start>0 and f-start<duration:
		var before: Dictionary = sheet[start-1]
		if before.emotion != name or not is_equal_approx(before.intensity,weight_now): break
		start -= 1
	if start>0 and f-start<duration:
		var old: Dictionary = sheet[start-1]
		var p := ramp(f-start,duration)
		if name=="neutral":
			name = old.emotion
			weight_now = float(old.intensity)*(1.0-p)
		else:
			weight_now = lerpf(float(old.intensity) if old.emotion==name else 0.0,weight_now,p)
	return {"emotion":name,"weight":weight_now}

func perform(sheet: Array, f: int, director: bool, pose_override: String, mood_override: String, intensity: float) -> void:
	if not rig: return
	var row: Dictionary = sheet[f]
	var mood := sample_expression(sheet,f)
	expression = mood.emotion
	weight = mood.weight
	pose_name = row.pose
	if pose_name == "point":
		var left := f
		var right := f
		for i in 13:
			if left > 0 and sheet[left-1].pose=="point": left-=1
			if right+1 < sheet.size() and sheet[right+1].pose=="point": right+=1
		reach = ramp(f-left,12)*ramp(right-f,12)
	else: reach = 0.0
	if not director and not observation.is_empty():
		var mood_id := str(observation.get("mood",""))
		expression = {"happy":"delight","delighted":"delight","concerned":"concern"}.get(mood_id,"focus")
		weight = .82 if mood_id!="curious" else .38
		reach = gesture.y
	if pose_override in POSES:
		pose_name = pose_override
		reach = 1.0 if pose_name=="point" else 0.0
	var beat := 0.0
	if not director and triggered>0:
		var elapsed := (Time.get_ticks_msec()-triggered)*0.001
		if elapsed>=0.0 and elapsed<2.4:
			beat = smoothstep(0.0,0.24,elapsed)*(1.0-smoothstep(1.33,2.4,elapsed))
			if beat>0.001:
				expression = response
				weight = maxf(beat,weight if response=="focus" else 0.0)
	if mood_override in EXPRESSIONS:
		expression = mood_override
		weight = clampf(intensity,0,1) if mood_override!="neutral" else 0.0
	weight = clampf(weight,0.0,1.0)
	var theta := TAU*f/192.0
	var focus := weight if expression=="focus" else 0.0
	var delight := weight if expression=="delight" else 0.0
	var worry := weight if expression=="concern" else 0.0
	expression_rig(theta,focus,delight,worry)
	var attention := maxf(reach*0.51,maxf(focus,0.75 if held_focus and not director else 0.0))
	var lift := 0.64*reach+0.36*beat
	var bow := 4.0*focus-6.5*delight+2.0*worry
	var nod := sin(theta*4.0)*0.76+0.57*sin(theta)
	var tilt := -5.6*worry+3.45*delight-1.8*attention+1.5*sin(theta*2.0)
	gaze = Vector2(attention*16.0+2.1*sin(theta),bow+nod)
	if director:
		match row.get("eye_target","eyes"):
			"card": gaze += Vector2(8.0,4.5)
			"desk": gaze += Vector2(2.0,11.0)
	if actor=="ganesha":
		# Keep the pencil chain close to the physical writing surface.
		gaze *= 0.07
		tilt *= 0.1
	elif family=="wing":
		gaze.x *= 1.25
	elif actor=="cat" or actor=="leopard":
		gaze *= Vector2(0.63,0.64)
	if not director and not observation.is_empty():
		var limit := .1 if actor=="ganesha" else .68 if actor in ["cat","leopard"] else 1.0
		gaze += Vector2(tracking.x,tracking.y+gesture.x)*limit
		tilt += gesture.z * limit
	# Return from working in profile to checking in with the audience.
	if not director and family=="paw":
		var checking:=smoothstep(0.,48.,f)*(1.-smoothstep(121.,173.,f))
		gaze+=Vector2(4.+10.*checking,-2.+4.*checking)
		tilt+=(-7. if actor=="panda" else 4.)*(.4+checking*.6)
	if not director and family=="twilight":
		var glance:=smoothstep(3.,48.,f)*(1.-smoothstep(126.,179.,f))
		gaze+=Vector2((9.+9.*glance) if actor=="bat" else (6.+11.*glance),1.+2.*glance)
		tilt+=(1.7-4.*glance)
	if not director and family=="tail":
		var reading:=smoothstep(0.,38.,f)*(1.-smoothstep(125.,177.,f))
		var lead:=.57 if actor in ["cat","leopard"] else 1.
		gaze+=Vector2(9.+15.0*reading,1.+3.3*reading)*lead
		tilt+=(-1.8+3.*reading)*lead
	var angle := Vector3(gaze.y,gaze.x,tilt)
	if pose_name=="settle": angle += Vector3(2.0,-1.0,0.6)*sin(theta*2.0)
	if bones.has("neck"):
		turn("neck",angle*0.24)
		turn("head",angle*0.76)
	else: turn("head",angle)
	for side in [".l",".r"]:
		var sign_x := -1.0 if side==".l" else 1.0
		var ear := sin(theta*5.0+sign_x)*2.7
		turn("ear"+side,Vector3(7.0*worry-3.0*delight,0,(ear+4.5*worry-5.4*delight)*-sign_x))
		turn("antenna"+side,Vector3(8*focus-12*delight,2*ear,(ear+6*worry)*sign_x))
		turn("lid"+side,Vector3(2.8*focus-1.0*delight,0,-sign_x*(4.2*focus-3.4*worry)))
		turn("lid.upper"+side,Vector3(4.8*focus,0,-sign_x*(4.2*focus-3.4*worry)))
		turn("eye"+side,Vector3(0.0 if director else tracking.y*.31,2.2*attention+(0.0 if director else tracking.x*.4),sign_x*(-2.0*focus+3.0*worry)))
		turn("brow"+side,Vector3(2.5*worry,0,sign_x*(3.6*focus-7.5*worry-2.1*delight)))
	turn("jaw",Vector3(5.0*delight+2.5*worry,0,0))
	match family:
		"wing":
			turn("bill",Vector3(9.0*delight+3.6*worry+1.5*lift,0,0))
			turn("wing.r",Vector3(-1.5*lift,2.0*lift,10.0*lift+3.5*delight))
			turn("wingtip.r",Vector3(0.0,-2.0*lift,6.0*lift))
		"paw":
			turn("armfore.r",Vector3(-5*lift,0,5.2*lift))
			turn("hand.r",Vector3(-3.8*lift,0.0,3.4*delight))
		"tail","twilight","garden":
			turn("hand.r",Vector3(-4*lift,6*lift,3*lift))
			turn("tail.01",Vector3(0,3*delight,0))
			if actor in ["cat","leopard"]: support_chin()
			if actor in ["lion","tiger"] or family in ["twilight","paw"]: plant_paw("l")
			if actor in ["lion","cat","leopard"]: plant_paw("r")
		"scribe":
			turn("hand.l",Vector3(0,4*lift,0))

static func performance_time(id: String, seconds: float) -> float:
	# Brake the quick wing or tail arcs into the cyclic editorial seam.
	# Both value and slope meet the original key timing at the inner edges.
	if id not in ["bat","fox","wolf"]: return seconds
	var t:=fposmod(seconds,8.)
	var edge:=minf(t,8.-t)
	if edge>=.34: return seconds
	var u:=edge/.34
	var eased:=edge*u*(2.-u)
	return eased if t<4. else 8.-eased

func support_chin() -> void:
	# The wrist follows the cheek, not a stationary point in the image.
	# Align the forearm in rig space and keep its original length.
	if not (bones.has("head") and bones.has("arm.fore.l") and bones.has("hand.l")): return
	var fore: int=bones["arm.fore.l"]
	var parent:=rig.get_bone_parent(fore)
	var origin:=rig.get_bone_global_pose(fore).origin
	var wrist:=rig.get_bone_global_pose(bones["hand.l"]).origin
	var head_id:int=bones["head"]
	var shift:=rig.get_bone_global_pose(head_id)*rig.get_bone_global_rest(head_id).affine_inverse()
	var target:=shift*Vector3(-.212,1.225,.302)
	var delta:=Quaternion((wrist-origin).normalized(),(target-origin).normalized())
	var basis:=rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(fore,(basis.inverse()*delta*basis*rig.get_bone_pose_rotation(fore)).normalized())
	turn("hand.l",Vector3(-15,12,4))


func aim_joint(joint:int,child:int,target:Vector3) -> void:
	var origin:=rig.get_bone_global_pose(joint).origin
	var actual:=rig.get_bone_global_pose(child).origin-origin
	if actual.length_squared()<.00001 or origin.distance_squared_to(target)<.00001: return
	var q:=Quaternion(actual.normalized(),(target-origin).normalized())
	var basis:=rig.get_bone_global_pose(rig.get_bone_parent(joint)).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(joint,(basis.inverse()*q*basis*rig.get_bone_pose_rotation(joint)).normalized())

func plant_paw(side:String) -> void:
	# Rest heights use each sculpt's compressed palm pad.
	# Solve the elbow in the plane of the authored bend, then restore the
	# wrist orientation so the digits do not tip up when the shoulders turn.
	var upper:int=bones[("armupper." if family=="paw" else ("shoulder." if family=="twilight" else "arm.upper."))+side]
	var fore:int=bones[("armfore." if family=="paw" else ("forearm." if family=="twilight" else "arm.fore."))+side]
	var palm:int=bones["hand."+side]
	var rest_hand:=rig.get_bone_global_rest(palm)
	var target:=rest_hand.origin
	target.y=.849 if family=="paw" else (.841 if family=="twilight" else .84178)
	var a:=rig.get_bone_global_pose(upper).origin
	var b:=rig.get_bone_global_pose(fore).origin
	var c:=rig.get_bone_global_pose(palm).origin
	var length1:=a.distance_to(b)
	var length2:=b.distance_to(c)
	var axis:=(target-a).normalized()
	var d:=clampf(target.distance_to(a),absf(length1-length2)+.0001,length1+length2-.0001)
	var reach:=(d*d+length1*length1-length2*length2)/(2.*d)
	var perpendicular:=(b-a).slide(axis).normalized()
	var elbow:=a+axis*reach+perpendicular*sqrt(maxf(.0,length1*length1-reach*reach))
	aim_joint(upper,fore,elbow)
	aim_joint(fore,palm,target)
	var q:=rig.get_bone_global_pose(fore).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(palm,(q.inverse()*rest_hand.basis.get_rotation_quaternion()).normalized())


func offset_feature(key:String, delta:Vector3) -> void:
	# delta is in head-local rest coordinates (x right, y up, z towards lens).
	var i:int=bones[key]
	var parent:=rig.get_bone_parent(i)
	var head_basis:=rig.get_bone_global_rest(parent).basis.orthonormalized()
	var bind:=rig.get_bone_rest(i).origin
	rig.set_bone_pose_position(i,bind+head_basis.inverse()*delta)

func expression_rig(theta:float,focus:float,joy:float,concern:float) -> void:
	if not bones.has("face.chin"): return
	# Eight controls respond independently to a cue. Motion is evaluated from
	# the frame number, never from the previous deformation.
	var accent:=sin(3.*theta-.2)*.5+.5
	var breath:=sin(theta*2.)*.0015
	var smile:=joy*.026-concern*.020-focus*.0055
	var flare:=.004*joy-.002*focus+.001*concern
	var upper:=.009*joy-.0125*focus+.016*concern
	var open:=joy*(.014+.009*accent)+concern*.004-focus*.002
	for side in [".l",".r"]:
		var sign_x:float=-1. if side==".l" else 1.
		var lift:=breath+upper+sign_x*(.0040*concern-.002*focus+.002*joy*accent)
		offset_feature("face.brow"+side,Vector3(sign_x*(.005*joy-.008*focus-.006*concern),lift,.003*focus))
		offset_feature("face.cheek"+side,Vector3(sign_x*flare,.011*joy-.004*concern,.004*joy))
		offset_feature("face.corner"+side,Vector3(sign_x*(.014*joy-.011*concern),smile+sign_x*joy*.003,.001*concern))
	offset_feature("face.snout",Vector3(0.,.004*joy+.002*focus,.0014*accent+.002*concern))
	offset_feature("face.chin",Vector3(0.,-open-.2*breath,-.28*open))
