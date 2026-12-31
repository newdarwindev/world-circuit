extends Node3D
## A shared physical turntable. The rotating model is separate from the
## brass pedestal, engraved meridian dial and ball on the outer rail.
const Atlas = preload("res://circuit/atlas.gd")
var lens := Camera3D.new()
var speaker := Node3D.new()
var spindle := Node3D.new()
var dial := Node3D.new()
var path := Node3D.new()
var light := OmniLight3D.new()
var luminous: StandardMaterial3D
var golden: StandardMaterial3D
var enamel: StandardMaterial3D
var reflected: StandardMaterial3D
var ink: StandardMaterial3D
var bead: MeshInstance3D
var world: Node3D
var gears := preload("res://circuit/mechanism.gd").new()
var rigged := false
var world_index := -1
var requested := -1
var missed := ""
var change := 1.0
var direction := 1.0
var reduced := false
var twist := 0.0
var lean := 0.0
var time := 0.0
var drag_velocity := 0.0
var held := false
var compact := false
var active := false
var loaded := 0

func lacquer(value: String, metal: float, rough: float, glow := 0.0) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = Color(value)
	s.metallic = metal
	s.roughness = rough
	s.emission_enabled = glow > 0.0
	s.emission = Color(value)
	s.emission_energy_multiplier = glow
	return s

func manufactured(parent: Node, object: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = object
	m.material_override = mat
	m.position = at
	parent.add_child(m)
	return m

func disk(parent: Node, r: float, top: float, y: float, h: float, mat: Material) -> void:
	var shape := CylinderMesh.new()
	shape.height = h
	shape.bottom_radius = r
	shape.top_radius = top
	shape.radial_segments = 96
	shape.rings=1
	manufactured(parent,shape,mat,Vector3(0,y,0))

func band(parent: Node, radius: float, width: float, y: float, mat: Material) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius-width*.5
	shape.outer_radius = radius+width*.5
	shape.rings = 144
	shape.ring_segments = 8
	return manufactured(parent,shape,mat,Vector3(0,y,0))

func marks(parent: Node, count: int, size_x: float, length: float, radius: float, height: float, offset: float, mat: Material) -> void:
	var strip := BoxMesh.new()
	strip.size = Vector3(size_x,.006,length)
	strip.material = mat
	var array := MultiMesh.new()
	array.transform_format = MultiMesh.TRANSFORM_3D
	array.mesh = strip
	array.instance_count = count
	for i in count:
		var a := TAU*i/count + offset
		array.set_instance_transform(i,Transform3D(Basis(Vector3.UP,a),Vector3(sin(a)*radius,height,cos(a)*radius)))
	var unit := MultiMeshInstance3D.new()
	unit.multimesh = array
	parent.add_child(unit)

func build(lite: bool) -> void:
	compact=lite
	add_child(speaker)
	speaker.add_child(spindle)
	speaker.add_child(dial)
	speaker.add_child(path)
	golden = lacquer("db9651",.78,.28,.035)
	reflected = lacquer("ffdb94",.53,.25,.15)
	ink = lacquer("18203b",.54,.32)
	enamel = lacquer("116065",.36,.24)
	luminous = lacquer("5ff8cc",.08,.34,1.44)
	disk(speaker,.887,1.045,-.337,.145,ink)
	disk(speaker,.90,.945,-.393,.046,golden)
	disk(speaker,.938,.97,-.361,.012,luminous)
	disk(speaker,1.046,1.165,-.264,.066,golden)
	disk(speaker,1.165,1.163,-.226,.049,enamel)
	disk(speaker,1.165,1.155,-.193,.036,ink)
	disk(speaker,1.058,1.042,-.153,.064,golden)
	disk(speaker,1.037,1.027,-.106,.037,ink)
	band(speaker,1.158,.016,-.205,reflected)
	band(speaker,1.163,.018,-.248,reflected)
	band(speaker,1.141,.012,-.17,reflected)
	band(speaker,1.058,.009,-.172,reflected)
	band(speaker,1.028,.012,-.111,luminous)
	band(speaker,1.214,.013,-.269,golden)
	band(speaker,1.272,.006,-.271,reflected)
	marks(dial,120,.006,.044,1.1,-.174,0,golden)
	marks(dial,24,.014,.069,1.1,-.172,0,reflected)
	marks(dial,8,.029,.054,1.095,-.168,0,luminous)
	var pearl:=SphereMesh.new()
	pearl.radius=.056
	pearl.height=.112
	pearl.radial_segments=24
	pearl.rings=12
	bead = manufactured(path,pearl,reflected,Vector3(0,-.215,1.244))
	var rim:=band(bead,.054,.011,0,luminous)
	rim.rotation_degrees.x=17
	add_child(lens)
	lens.current=true
	lens.near=.035
	lens.far=16.0
	lens.position=Vector3(0,2.68,4.07)
	lens.look_at(Vector3(0,.255,0))
	lens.fov=36.9
	lighting()

func lighting() -> void:
	var w := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0,0,0,0)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("d0d7ff")
	env.ambient_light_energy=.43
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.885
	env.tonemap_white=5.
	if not compact and RenderingServer.get_current_rendering_method()=="forward_plus":
		env.ssao_enabled=true
		env.ssao_light_affect=.55
		env.ssao_intensity=2.4
		env.ssao_radius=.105
	w.environment=env
	add_child(w)
	var sun:=DirectionalLight3D.new()
	add_child(sun)
	sun.light_color=Color("ffe4ba")
	sun.light_energy=1.28
	sun.shadow_enabled=not compact
	sun.directional_shadow_max_distance=7.
	sun.shadow_bias=.021
	sun.shadow_normal_bias=.48
	sun.shadow_opacity=.65
	sun.shadow_blur=1.3
	sun.rotation_degrees=Vector3(-42,-31,0)
	var rim:=DirectionalLight3D.new()
	add_child(rim)
	rim.light_color=Color("ff9c61")
	rim.light_energy=1.55
	rim.rotation_degrees=Vector3(-21,146,0)
	add_child(light)
	light.position=Vector3(1.56,1.72,.54)
	light.light_energy=2.2
	light.omni_range=3.25
	light.light_specular=.65
	var bounce:=OmniLight3D.new()
	add_child(bounce)
	bounce.position=Vector3(-1.3,-.04,1.09)
	bounce.light_color=Color("ffe3ac")
	bounce.light_energy=.65
	bounce.omni_range=2.6
	bounce.light_specular=.38

func choose(which: int, instant := false) -> void:
	which=posmod(which,8)
	if requested==which and not instant: return
	direction=1.0 if posmod(which-world_index,8)<=4 else -1.0
	requested=which
	missed=""
	held=false
	drag_velocity=0.0
	if reduced or instant or world_index<0:
		change=1.
		mount(which)
	else:
		change=0.

func mount(which: int) -> void:
	if world_index==which and world: return
	var asset: String="res://assets/islands/"+Atlas.id(which)+".glb"
	rigged=false
	if world:
		world.visible=false
		world.queue_free()
		world=null
	world_index=which
	twist=0.0
	lean=0.0
	loaded=0
	if not FileAccess.file_exists(asset):
		missed=asset
		return
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(asset,state)!=OK:
		missed=asset
		return
	var child:=doc.generate_scene(state,24,false,false) as Node3D
	if not child:
		missed=asset
		return
	world=child
	spindle.add_child(world)
	rigged=gears.bind(which,world)
	for obj in world.find_children("*","MeshInstance3D",true,false):
		var mesh: ArrayMesh=obj.mesh
		for i in mesh.get_surface_count():
			loaded+=mesh.surface_get_array_index_len(i)/3
	missed=""
	light.light_color=Atlas.color(which).lerp(Color.WHITE,.2)
	luminous.emission=Atlas.color(which)
	luminous.albedo_color=Atlas.color(which)

func turn(dx: Vector2, elapsed: float) -> void:
	twist=wrapf(twist+dx.x*.007,-PI,PI)
	lean=clampf(lean+dx.y*.005,-.29,.21)
	drag_velocity=clampf(dx.x*.005/maxf(.016,elapsed),-3.5,3.5)

func animate(delta: float) -> void:
	if not active: return
	if not reduced: time+=delta
	if rigged: gears.step(delta,reduced)
	if change<1.0:
		change=minf(1.0,change+delta*2.6) if not reduced else 1.
		if change>=.5 and world_index!=requested: mount(requested)
	var shifting := sin(PI*change)
	var launch := clampf(absf(change-.5)*2.,0.,1.)
	var stretch := 1.0-(1.-smoothstep(0.01,.98,launch))*.86
	var spin := direction*shifting*(1.0 if change<.5 else -1.0)
	var swing := .095*sin(time*.511) if not reduced and not held else 0.
	if not held and not reduced and absf(drag_velocity)>.004:
		twist+=drag_velocity*delta
		drag_velocity*=exp(-delta*5.5)
	spindle.rotation.y=twist+swing+spin*1.08
	spindle.position.y=-(1.-stretch)*.28
	spindle.scale=Vector3.ONE*maxf(.012,stretch)
	speaker.rotation.x=lean
	speaker.position.y=.012*sin(time*1.2) if not reduced else .0
	dial.rotation.y=-time*.06
	path.rotation.y=time*.64
	bead.rotation.x=-time*13.
