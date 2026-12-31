extends Node
## Self-contained live portrait feed for projected meeting screens.
## Owns its SubViewport and World3D; it does not touch the host viewport or globals.

const Acting=preload("res://floor/line_acting.gd")
var line_speaker:=-1
var line_side:=0
var line_pose:=Vector4.ZERO
var line_progress:=0.
var _mouth_edited:=false

const Runner := preload("res://arena/runner.gd")
const Catalog := preload("res://app/catalog.gd")

var viewport: SubViewport
var world: World3D
var camera: Camera3D
var actor_root: Node3D
var actor_name := ""
var runner: Node3D
var low_detail := false
var sequence := 0
var cue_sequence := 0
var cue_name := ""
var last_cue := ""
var last_cue_accepted := false
var cue_start := 0.0
var cue_duration := 0.85
var cue_strength := 1.0
var elapsed := 0.0
var last_action := "room"
var was_speaking := false
var rig: Dictionary = {}
var mesh_count := 0
var triangle_count := 0

const MAT := {
	"wall": Color("263740"), "trim": Color("986333"), "gold": Color("d8ae68"),
	"dark": Color("242127"), "lion": Color("c78043"), "mane": Color("75412e"),
	"cream": Color("e5c995"), "muzzle": Color("f0d7b0"), "eagle": Color("704a38"),
	"feather": Color("b27645"), "beak": Color("e1a84b"), "iris": Color("76583b"),
	"eye": Color("f5eee0"), "pupil": Color("17171a"), "teal": Color("477277"),
	"shirt": Color("3b4d57"), "blush": Color("bd7554")
}

func setup(actor: String, low: bool, width: int = 512, height: int = 288) -> void:
	low_detail = low
	viewport = SubViewport.new()
	viewport.name = "PartnerFeedViewport"
	viewport.size = Vector2i(maxi(width, 64), maxi(height, 64))
	viewport.disable_3d = false
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world = World3D.new()
	viewport.world_3d = world
	add_child(viewport)
	_build_scene()
	switch_actor(actor)

## Queue a short room-directed beat. Supported cues: greet, listen_turn,
## react, present, pass_out, pass_in (pass aliases to pass_out). The bool is
## suitable for immediate room-control feedback; cue_status exposes the event id.
func cue(name: String, strength: float = 1.0, duration: float = 0.85) -> bool:
	var normalized := name.to_lower().strip_edges().replace("-", "_")
	if normalized == "pass": normalized = "pass_out"
	if normalized not in ["greet", "listen_turn", "listen_left", "listen_right", "react", "present", "pass_out", "pass_in"]:
		last_cue_accepted = false
		return false
	cue_name = normalized
	last_cue = normalized
	cue_start = elapsed
	cue_duration = clampf(duration, 0.22, 3.0)
	cue_strength = clampf(strength, 0.15, 1.0)
	cue_sequence += 1
	last_cue_accepted = true
	return true

func cue_status() -> Dictionary:
	return {"accepted": last_cue_accepted, "active": cue_name, "last": last_cue, "sequence": cue_sequence}

func _cue_state(t: float) -> Dictionary:
	if cue_name.is_empty(): return {}
	var progress := (t - cue_start) / maxf(0.01, cue_duration)
	if progress >= 1.0:
		cue_name = ""
		return {}
	progress = clampf(progress, 0.0, 1.0)
	var envelope := smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.78, 1.0, progress))
	return {"name": cue_name, "progress": progress, "weight": cue_strength * envelope}

func _build_scene() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("312a30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c5a889")
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	var room := Node3D.new()
	room.name = "Room"
	viewport.add_child(room)
	_box(room, Vector3(0, 1.85, -1.55), Vector3(6.4, 3.7, .16), MAT.wall)
	_box(room, Vector3(0, .06, -.45), Vector3(6.4, .12, 3.5), Color("302722"))
	# Framed warm window and a lamp establish a readable room at this small scale.
	_box(room, Vector3(-1.83, 2.03, -1.44), Vector3(1.22, 1.67, .05), Color("536b79"))
	_box(room, Vector3(-1.83, 2.03, -1.39), Vector3(1.30, .07, .09), MAT.trim)
	_box(room, Vector3(-1.83, 2.03, -1.39), Vector3(.07, 1.75, .09), MAT.trim)
	_box(room, Vector3(-1.83, 2.03, -1.34), Vector3(.035, 1.57, .035), MAT.gold)
	_box(room, Vector3(-1.83, 2.03, -1.34), Vector3(1.10, .035, .035), MAT.gold)
	_box(room, Vector3(1.76, 1.91, -1.42), Vector3(.82, 1.37, .06), Color("34464c"))
	_box(room, Vector3(1.76, 2.63, -1.37), Vector3(.72, .05, .035), MAT.gold)
	_box(room, Vector3(2.20, 1.94, -1.39), Vector3(.07, 1.38, .05), MAT.trim)
	var lamp := _sphere(room, Vector3(1.13, 2.48, -1.34), Vector3(.12, .20, .12), Color("edbd74"), 10)
	_box(room, Vector3(1.13, 2.18, -1.34), Vector3(.035, .43, .035), MAT.gold)
	for i in 3:
		_box(room, Vector3(-.42 + i * .42, .82, -1.38), Vector3(.34, .67 + .09 * float(i % 2), .12), [Color("527176"), Color("9c6646"), Color("b18c5d")][i])
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-26, -18, 0)
	key.light_color = Color("ffe2bb")
	key.light_energy = 1.65
	key.shadow_enabled = false
	room.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.2, 2.55, 1.0)
	fill.light_color = Color("e0c9a5")
	fill.light_energy = 1.15
	fill.omni_range = 7.0
	room.add_child(fill)
	var bounce := OmniLight3D.new()
	bounce.position = Vector3(-2.2, 1.75, 1.2)
	bounce.light_color = Color("b1c6cf")
	bounce.light_energy = .68
	bounce.omni_range = 5.2
	room.add_child(bounce)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.83, 3.53 if not low_detail else 5.0)
	camera.fov = 34.0
	room.add_child(camera)
	camera.look_at(Vector3(-.08 if not low_detail else 0., 1.64 if not low_detail else 1.39, 0), Vector3.UP)
	camera.current = true

func _clear_actor() -> void:
	if is_instance_valid(actor_root):
		actor_root.free()
	actor_root = null
	runner = null
	rig.clear()
	mesh_count = 0
	triangle_count = 0

func switch_actor(actor: String) -> void:
	var next := actor.to_lower()
	if next not in Catalog.ARTISTS: next = "lion"
	if next == actor_name and is_instance_valid(actor_root): return
	actor_name = next
	_clear_actor()
	actor_root = Node3D.new()
	actor_root.name = "Participant_" + actor_name
	viewport.add_child(actor_root)
	if not low_detail:
		runner = Runner.new()
		runner.name = "ReferenceCast_" + actor_name
		actor_root.add_child(runner)
		if runner.prepare(actor_name, true):
			_mouth_edited=false
			runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, "idle", 0.0, 0.28)
			var stats: Dictionary = runner.unit.stats.get("cast", {})
			mesh_count = int(stats.get("meshes", 0))
			triangle_count = int(stats.get("triangles", 0))
			if actor_name == "ganesha": _hide_writing_tools()
			return
		actor_root.remove_child(runner)
		runner.free()
		runner = null
	# Asset failure and explicit low-detail mode retain small procedural portraits.
	_build_body()
	if actor_name == "lion": _build_lion()
	elif actor_name == "eagle": _build_eagle()
	else: _build_generic()

func _build_generic() -> void:
	var tint := Color("8499a6")
	if actor_name in ["fox", "wolf", "bat"]: tint = Color("79616a")
	elif actor_name in ["cat", "tiger", "leopard"]: tint = Color("c58854")
	elif actor_name == "ganesha": tint = Color("b88c98")
	var head := _sphere(actor_root, Vector3(0, 1.63, .04), Vector3(.52, .55, .40), tint, 12)
	rig["head"] = head
	for side in [-1.0, 1.0]:
		_sphere(actor_root, Vector3(side * .22, 1.76, .37), Vector3(.105, .10, .07), MAT.eye, 8)
		var pupil := _sphere(actor_root, Vector3(side * .22, 1.77, .42), Vector3(.045, .055, .03), MAT.pupil, 6)
		var lid := _sphere(actor_root, Vector3(side * .22, 1.79, .45), Vector3(.11, .012, .025), tint, 6)
		if side < 0: rig["pupil_l"] = pupil; rig["lid_l"] = lid
		else: rig["pupil_r"] = pupil; rig["lid_r"] = lid
	var jaw := _sphere(actor_root, Vector3(0, 1.38, .40), Vector3(.25, .10, .15), MAT.muzzle, 8)
	rig["jaw"] = jaw

func _hide_writing_tools() -> void:
	if not is_instance_valid(runner) or not runner.unit.puppet: return
	for item in runner.unit.puppet.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		var name_id := mesh.name.to_lower()
		if name_id in ["graphite writing point", "slim writing pencil"] or name_id.contains("writinggrip"):
			mesh.hide()

func _build_body() -> void:
	_sphere(actor_root, Vector3(0, .45, -.08), Vector3(.72, .64, .39), MAT.shirt, 20 if not low_detail else 12)
	_sphere(actor_root, Vector3(0, .79, -.03), Vector3(.35, .43, .31), MAT.cream, 16 if not low_detail else 10)
	for side in [-1.0, 1.0]:
		var hand := _sphere(actor_root, Vector3(side * .53, .70, .22), Vector3(.17, .13, .12), MAT.muzzle, 12 if not low_detail else 8)
		if side < 0: rig["hand_l"] = hand
		else: rig["hand_r"] = hand
	rig["torso"] = actor_root.get_child(0)
	rig["shoulders"] = actor_root.get_child(1)

func _build_lion() -> void:
	# Silhouette mane, cheek tufts, soft muzzle, nose and visible lower jaw.
	var head := _sphere(actor_root, Vector3(0, 1.63, .04), Vector3(.62, .53, .40), MAT.lion, 24 if not low_detail else 14)
	_sphere(actor_root, Vector3(0, 1.58, -.23), Vector3(.60, .68, .24), MAT.mane, 24 if not low_detail else 12)
	rig["face"] = head; rig["head"] = head
	for side in [-1.0, 1.0]:
		_sphere(actor_root, Vector3(side * .39, 1.62, -.01), Vector3(.24, .43, .34), MAT.mane, 16 if not low_detail else 8)
		_sphere(actor_root, Vector3(side * .48, 1.91, .00), Vector3(.15, .18, .15), MAT.mane, 12 if not low_detail else 8)
		_sphere(actor_root, Vector3(side * .48, 1.91, .12), Vector3(.075, .10, .075), MAT.blush, 10 if not low_detail else 6)
		_sphere(actor_root, Vector3(side * .24, 1.77, .376), Vector3(.135, .11, .08), MAT.cream, 12 if not low_detail else 8)
		_sphere(actor_root, Vector3(side * .24, 1.79, .425), Vector3(.084, .078, .05), MAT.eye, 12 if not low_detail else 8)
		var pupil := _sphere(actor_root, Vector3(side * .24, 1.79, .467), Vector3(.038, .052, .025), MAT.pupil, 10 if not low_detail else 6)
		_sphere(actor_root, Vector3(side * .24, 1.91, .42), Vector3(.16, .047, .075), Color("75462f"), 10 if not low_detail else 6)
		var lid := _sphere(actor_root, Vector3(side * .24, 1.80, .49), Vector3(.10, .012, .028), MAT.lion, 10 if not low_detail else 6)
		_sphere(actor_root, Vector3(side * .43, 1.48, .27), Vector3(.15, .25, .18), MAT.cream, 12 if not low_detail else 8)
		if side < 0: rig["pupil_l"] = pupil; rig["lid_l"] = lid
		else: rig["pupil_r"] = pupil; rig["lid_r"] = lid
	var jaw := _sphere(actor_root, Vector3(0, 1.37, .42), Vector3(.31, .095, .17), MAT.muzzle, 14 if not low_detail else 8)
	var muzzle := _sphere(actor_root, Vector3(0, 1.52, .42), Vector3(.34, .17, .18), MAT.muzzle, 16 if not low_detail else 10)
	_sphere(actor_root, Vector3(0, 1.60, .578), Vector3(.105, .065, .052), MAT.dark, 12 if not low_detail else 8)
	rig["jaw"] = jaw; rig["muzzle"] = muzzle

func _build_eagle() -> void:
	var head := _sphere(actor_root, Vector3(0, 1.64, .02), Vector3(.47, .52, .39), Color("ddd0b6"), 24 if not low_detail else 14)
	_sphere(actor_root, Vector3(0, 1.58, -.23), Vector3(.59, .66, .24), MAT.feather, 24 if not low_detail else 12)
	rig["face"] = head; rig["head"] = head
	for side in [-1.0, 1.0]:
		_sphere(actor_root, Vector3(side * .42, 1.87, .02), Vector3(.12, .29, .17), MAT.feather, 12 if not low_detail else 8)
		_sphere(actor_root, Vector3(side * .20, 1.75, .355), Vector3(.15, .13, .08), MAT.cream, 12 if not low_detail else 8)
		_sphere(actor_root, Vector3(side * .20, 1.77, .412), Vector3(.092, .085, .05), MAT.eye, 12 if not low_detail else 8)
		var pupil := _sphere(actor_root, Vector3(side * .20, 1.77, .455), Vector3(.042, .058, .026), MAT.pupil, 10 if not low_detail else 6)
		_sphere(actor_root, Vector3(side * .20, 1.90, .40), Vector3(.16, .043, .07), MAT.feather, 10 if not low_detail else 6)
		var lid := _sphere(actor_root, Vector3(side * .20, 1.78, .475), Vector3(.105, .012, .028), Color("ddd0b6"), 10 if not low_detail else 6)
		if side < 0: rig["pupil_l"] = pupil; rig["lid_l"] = lid
		else: rig["pupil_r"] = pupil; rig["lid_r"] = lid
	# Curved beak assembled from two small forms to read clearly at projection size.
	var beak := _sphere(actor_root, Vector3(0, 1.54, .41), Vector3(.16, .20, .19), MAT.beak, 16 if not low_detail else 10)
	_sphere(actor_root, Vector3(0, 1.43, .48), Vector3(.09, .12, .12), Color("b97832"), 12 if not low_detail else 8)
	var jaw := _sphere(actor_root, Vector3(0, 1.35, .36), Vector3(.19, .075, .13), MAT.dark, 12 if not low_detail else 8)
	rig["jaw"] = jaw; rig["beak"] = beak
	for i in 5:
		var feather := _sphere(actor_root, Vector3(-.36 + i * .18, 1.14 + .08 * float(i % 2), .23), Vector3(.075, .28, .09), Color("f0dfc2"), 10 if not low_detail else 6)
		feather.rotation.z = -.30 + i * .15

func advance(t: float, act: String, speaking: bool, hold: bool) -> void:
	# hold marks a paused source elsewhere; participant breathing, blinking, and looking stay live.
	elapsed = t
	sequence += 1
	last_action = act.to_lower()
	was_speaking = speaking
	if not is_instance_valid(actor_root): return
	if is_instance_valid(runner) and bool(runner.get("prepared")):
		var event := _cue_state(t)
		var mode := "idle"
		var strength := 0.30
		var action_time := t
		if not event.is_empty():
			var cue_id := str(event.name)
			var envelope := float(event.weight)
			strength = envelope
			if cue_id == "greet": mode = "wave"
			elif cue_id == "present": mode = "reach"
			elif cue_id == "pass_out": mode = "throw"
			elif cue_id == "pass_in": mode = "catch"
			elif cue_id == "react": mode = "stagger"
			else: mode = "idle"
			if cue_id in ["pass_out", "pass_in"]: action_time = t - cue_start + 0.08
		elif act.to_lower() in ["wave", "greet"]:
			mode = "wave"
			strength = 0.72
		elif act.to_lower() in ["gesture", "present", "call"]:
			mode = "reach"
			strength = 0.54
		elif speaking:
			# A small palm-forward reach lands on alternating speech accents.
			var accent := maxf(0.0, sin(t * 2.8 + 0.35))
			if accent > 0.76:
				mode = "reach"
				strength = 0.30 + 0.24 * accent
		if _mouth_edited:Acting.reset_mouth(runner)
		_mouth_edited=speaking
		runner.perform(Vector3.ZERO, Vector3(0, 0, 1), 2.48, mode, action_time, strength)
		var glance_yaw := 0.0
		if act.to_lower() in ["guest", "listener", "listen"]: glance_yaw = -6.0
		elif act.to_lower() in ["screen", "projected"]: glance_yaw = 3.5
		if not event.is_empty():
			var cue_id := str(event.name)
			var envelope := float(event.weight)
			if cue_id == "listen_left": glance_yaw -= 12.0 * envelope
			elif cue_id == "listen_right": glance_yaw += 12.0 * envelope
			elif cue_id == "listen_turn": glance_yaw += 9.0 * envelope
			elif cue_id == "pass_out": glance_yaw += 5.0 * envelope
			elif cue_id == "pass_in": glance_yaw -= 5.0 * envelope
		runner.aim.turn("neck", Vector3(0.0, glance_yaw * .38, 0.0))
		var speech_nod := 0.0
		if speaking: speech_nod = 5.0 * maxf(0.0, sin(t * 3.4 + .1))
		var react_tilt := 0.0
		if not event.is_empty() and str(event.name) == "react": react_tilt = 3.2 * float(event.weight)
		runner.aim.turn("head", Vector3(-1.4 * sin(t * 1.1) + speech_nod - react_tilt, glance_yaw * .62, 1.2 * sin(t * .64)))
		if line_speaker>=0:
			Acting.apply(runner,line_pose,line_progress,line_speaker!=line_side,line_side,hold,act=="write")
		elif speaking:
			# Jaw and beak motion follows syllable-like peaks instead of opening continuously.
			var syllable := pow(maxf(0.0, sin(t * 7.4 + .2)), 1.4)
			var open := 2.0 + 12.0 * syllable
			runner.aim.turn("jaw", Vector3(open, 0, 0))
			runner.aim.turn("bill", Vector3(open * .84, 0, 0))
			runner.aim.turn("face.chin", Vector3(-open * .72, 0, 0))
			runner.aim.turn("face.snout", Vector3(-open * .25, 0, 0))
		runner.rig.force_update_all_bone_transforms()
		return
	var breath := sin(t * 2.2) * .018
	var talk := (0.055 + 0.025 * sin(t * 17.0)) if speaking else 0.0
	var event := _cue_state(t)
	var cue_id := str(event.get("name", ""))
	var cue_weight := float(event.get("weight", 0.0))
	var torso: Node3D = rig.get("torso")
	var shoulders: Node3D = rig.get("shoulders")
	var head: Node3D = rig.get("head")
	if torso: torso.scale.y = .64 + breath
	if shoulders: shoulders.position.y = .79 + breath * .45
	var gesture := (0.12 + 0.06 * maxf(0.0, sin(t * 2.8 + .35))) if speaking else (0.07 if act in ["guest", "listener", "listen"] else 0.025)
	gesture += cue_weight * (0.32 if cue_id in ["greet", "present", "pass_out", "pass_in"] else 0.20)
	for key in ["hand_l", "hand_r"]:
		var hand: Node3D = rig.get(key)
		if hand:
			var side := -1.0 if key == "hand_l" else 1.0
			var reach_out := cue_weight if (cue_id == "pass_out" and side > 0.0) or (cue_id == "pass_in") else 0.0
			var greet_lift := cue_weight if cue_id == "greet" and side > 0.0 else 0.0
			hand.position = Vector3(side * (.53 + gesture * .35 + reach_out * .22), .70 + gesture + greet_lift * .19 + .025 * sin(t * 2.2), .22 + gesture * .35 + reach_out * .20)
			hand.rotation.z = side * (gesture * 1.6)
	if head:
		var listening_turn := (-.12 if cue_id == "listen_left" else .12 if cue_id == "listen_right" else -.08 if act in ["listen", "listener"] else 0.0)
		var reaction_tilt := .10 * cue_weight if cue_id == "react" else 0.0
		head.rotation.z = .025 * sin(t * .7) + listening_turn * cue_weight + reaction_tilt
		head.position.y = (1.63 if actor_name == "lion" else 1.64) + breath * .35
	var jaw: Node3D = rig.get("jaw")
	if jaw:
		jaw.position.y = (1.38 if actor_name == "lion" else 1.35) - talk
		jaw.scale.y = (.095 if actor_name == "lion" else .075) + talk*.72
		jaw.scale.z = (.17 if actor_name == "lion" else .13) + talk*.28
	var blink_phase := fposmod(t + (0.0 if actor_name == "lion" else 1.3), 4.4)
	var blink := 0.18 if blink_phase < .17 else 1.0
	for key in ["lid_l", "lid_r"]:
		var lid: Node3D = rig.get(key)
		if lid: lid.scale.y = .124 if blink<.5 else .008
	var glance := Vector3.ZERO
	if act in ["screen", "projected"]: glance.x = .035
	elif act in ["guest", "listener", "listen"]: glance.x = -.065
	glance.x += .018 * sin(t * .9)
	glance.y = .012 * sin(t * 1.4)
	for key in ["pupil_l", "pupil_r"]:
		var pupil: Node3D = rig.get(key)
		var eye_x := .24 if actor_name == "lion" else .20
		var eye_z := .467 if actor_name == "lion" else .455
		if pupil: pupil.position = Vector3(-eye_x if key == "pupil_l" else eye_x, (1.79 if actor_name == "lion" else 1.77) + glance.y, eye_z) + Vector3(glance.x, 0, 0)

func texture() -> Texture2D:
	return viewport.get_texture() if is_instance_valid(viewport) else null

func close() -> void:
	if is_instance_valid(viewport):
		viewport.queue_free()
	viewport = null
	world = null
	camera = null
	actor_root = null
	rig.clear()

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = .78
	return material

func _sphere(parent: Node3D, pos: Vector3, scale: Vector3, color: Color, radial: int) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = radial
	mesh.rings = maxi(6, radial / 2)
	mesh.radius = 1.0
	mesh.height = 2.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.scale = scale
	node.material_override = _mat(color)
	parent.add_child(node)
	mesh_count += 1
	triangle_count += radial * (maxi(6, radial / 2) - 1) * 2
	return node

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = _mat(color)
	parent.add_child(node)
	mesh_count += 1
	triangle_count += 12
	return node
