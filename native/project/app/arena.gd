extends TextureRect
## Miniature 3D projection of a single observed point. No physics or goal
## detection. A missing location closes the display instead of dead reckoning.
var stage: SubViewport
var camera: Camera3D
var orb: Node3D
var pin: Node3D
var goal: Node3D
var kit: Array[StandardMaterial3D] = []
var track: Array[MeshInstance3D] = []
var history: Array[Vector3] = []
var mode := ""
var latest := -1
var previous_frame := -1
var seed := -1
var valid_count := 0
var ready_to_render := false
var last_observed := Vector2(-1,-1)

func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func enamel(color: String, emission := 0.0, metallic := 0.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.44
	mat.metallic = metallic
	mat.emission_enabled = emission>0
	mat.emission = Color(color)
	mat.emission_energy_multiplier = emission
	kit.append(mat)

func instance(parent: Node, mesh: Mesh, where: Vector3, shade: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = where
	node.material_override = kit[shade]
	parent.add_child(node)
	return node

func rail(parent: Node, dimensions: Vector3, where: Vector3, shade: int) -> MeshInstance3D:
	var cell := BoxMesh.new()
	cell.size = dimensions
	return instance(parent,cell,where,shade)

func globe(parent: Node, radius: float, where: Vector3, shade: int) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = 2*radius
	shape.radial_segments = 18
	shape.rings = 8
	return instance(parent,shape,where,shade)

func build() -> void:
	stage = SubViewport.new()
	stage.world_3d = World3D.new()
	camera = Camera3D.new()
	pin = Node3D.new()
	orb = Node3D.new()
	goal = Node3D.new()
	stage.size = Vector2i(480,208)
	stage.msaa_3d = Viewport.MSAA_2X
	stage.gui_disable_input = true
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("161723")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8ca8de")
	env.ambient_light_energy = .58
	stage.world_3d.environment = env
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 5.05
	camera.position = Vector3(0,3.9,3.47)
	camera.look_at(Vector3(0,.055,0))
	camera.current = true
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-44,-26,-8)
	sun.light_color = Color("ffd5ac")
	sun.light_energy = 1.85
	enamel("253250",.04,.15)
	enamel("a88258",.15,.35)
	enamel("74e8c9",.82)
	enamel("ef8b4a",.7)
	enamel("ffe1a3",.85,.22)
	enamel("152040",.08)
	enamel("bc90e5",.58)
	enamel("536682",.22)
	rail(stage,Vector3(4.66,.12,2.20),Vector3(0,-.106,0),5)
	rail(stage,Vector3(4.46,.075,2.01),Vector3(0,-.039,0),0)
	for sign_x in [-1.,1.]:
		rail(stage,Vector3(.054,.097,2.14),Vector3(2.261*sign_x,.011,0),1)
		rail(stage,Vector3(4.48,.06,.052),Vector3(0,.010,sign_x*1.049),1)
	stage.add_child(goal)
	for side in [-1,1]:
		for j in 4:
			rail(goal, Vector3(.021,.014,.14),Vector3(0,.006,side*(.148+j*.24)),7)
		var tint := 2 if side<0 else 3
		rail(goal,Vector3(.09,.21,.70),Vector3(side*2.19,.099,0.),tint)
	for j in 11:
		for y in [-1.,1.]:
			rail(stage,Vector3(.017,.014,.055),Vector3((j-5)*.4,.002,y*.936),7)
	stage.add_child(orb)
	stage.add_child(pin)
	globe(orb,.118,Vector3.ZERO,4)
	var ring := TorusMesh.new()
	ring.inner_radius=.105
	ring.outer_radius=.128
	ring.rings=24
	ring.ring_segments=6
	instance(orb,ring,Vector3.ZERO,6)
	var runner := globe(pin,.127,Vector3(0,.104,0),3)
	runner.scale=Vector3(1,.85,1)
	globe(pin,.095,Vector3(0,.22,0),4)
	for x in [-.065,.065]: globe(pin,.039,Vector3(x,.29,0),3)
	for i in 12:
		var item := globe(stage,.050-i*.0029,Vector3.ZERO,2)
		track.append(item)
		item.hide()
	ready_to_render=true

func clear() -> void:
	if not visible and mode.is_empty(): return
	history.clear()
	mode=""
	last_observed = Vector2(-1,-1)
	latest=-1
	seed=-1
	previous_frame=-1
	hide()
	texture = null
	if ready_to_render: stage.render_target_update_mode = SubViewport.UPDATE_DISABLED

func present(observation: Dictionary, box: Rect2) -> void:
	var point: Variant = observation.get("point")
	if not point is Array or point.size()!=2 or not observation.get("mode","") in ["camera-tag","windowball"]:
		clear()
		return
	var incoming := Vector2(point[0],point[1])
	if not incoming.is_finite() or incoming != incoming.clamp(Vector2.ZERO,Vector2.ONE):
		clear()
		return
	if not ready_to_render: build()
	if mode!=observation.mode or observation.visit!=previous_frame or observation.seed!=seed or int(observation.tick)<latest:
		clear()
		mode = observation.mode
		previous_frame = int(observation.visit)
		seed = int(observation.seed)
	position = box.position.round()
	size = box.size.round()
	if visible and int(observation.tick)==latest: return
	show()
	texture = stage.get_texture()
	last_observed = incoming
	var is_ball := mode=="windowball"
	var physical := Vector3((incoming.x-.5)*4.2,.129 if is_ball else .0,(incoming.y-.5)*1.81)
	goal.visible = is_ball
	orb.visible = is_ball
	pin.visible = not is_ball
	if is_ball:
		orb.position = physical
		orb.rotation = Vector3(physical.z/.118,0,-physical.x/.118)
	else: pin.position = physical
	if history.size()>0 and physical.distance_to(history[0])>1.12:
		history.clear()
	for i in track.size():
		track[i].visible = i<history.size()
		if track[i].visible:
			track[i].position = Vector3(history[i].x,.047,history[i].z)
	if history.size()==0 or physical.distance_to(history[0])>.024:
		history.push_front(physical)
		if history.size()>track.size(): history.pop_back()
	latest = int(observation.tick)
	valid_count+=1
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE
