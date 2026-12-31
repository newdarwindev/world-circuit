extends Node3D
## Keep the active skeleton and Take. Exchange only lighting, lens and set.
const STAND:=8
const ACTOR:=4
const MOTION=preload("res://app/motion.gd")
const CATALOG=preload("res://app/catalog.gd")
const INKS:=["43344c","233347","0e2e33","443829"]
var yaw:=0.
var pitch:=.092
var zoom:=0.
var turning:=false
var mood:=""
var gesture:=""
var artist:=""
var rig:=Node3D.new()
var front:=SpotLight3D.new()
var edge:=DirectionalLight3D.new()
var soft:=DirectionalLight3D.new()
var tunic:=Environment.new()
var plinth:=Node3D.new()
var seat:=Node3D.new()
var seat_top:=0.
var sweep:=MeshInstance3D.new()
var paper:=ShaderMaterial.new()
var backdrop:=0
var spin_held:=false

func _ready()->void:
	visible=false
	position=Vector3(-.64,0.,0.)
	add_child(rig)
	for lamp in [front,edge,soft]:
		rig.add_child(lamp)
		lamp.layers=STAND
		lamp.light_cull_mask=STAND|ACTOR
		lamp.light_specular=.48
	front.light_color=Color("ffebd1")
	front.light_energy=3.55
	front.spot_range=7.
	front.spot_angle=39.
	front.spot_angle_attenuation=.8
	front.shadow_enabled=true
	front.shadow_bias=.024
	front.shadow_normal_bias=.38
	front.shadow_blur=1.9
	front.shadow_opacity=.75
	front.light_size=.17
	front.position=Vector3(-1.32,2.94,1.9)
	front.look_at(to_global(Vector3(0.,1.08,.12)))
	edge.light_color=Color("ffc08b")
	edge.light_energy=1.95
	edge.rotation_degrees=Vector3(-20.,128.,0.)
	soft.light_color=Color("cddafa")
	soft.light_energy=.72
	soft.rotation_degrees=Vector3(-11.,41.,0.)
	tunic.background_mode=Environment.BG_COLOR
	tunic.background_color=Color("15121f")
	tunic.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	tunic.ambient_light_color=Color("f7eafa")
	tunic.ambient_light_energy=.32
	tunic.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	tunic.tonemap_mode=Environment.TONE_MAPPER_ACES
	tunic.tonemap_exposure=1.02
	tunic.tonemap_white=5.8
	add_child(plinth)
	add_child(seat)
	ring(.886,.121,-.073,"241924",.21)
	ring(.89,.014,-.048,"deaf6c",.68)
	ring(.863,.012,-.012,"eec17d",.63)
	ring(.839,.012,-.006,"292135",.08)
	sweep.layers=STAND
	sweep.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	sweep.mesh=quad
	paper.shader=Shader.new()
	paper.shader.code=FileAccess.get_file_as_string("res://app/exhibit.gdshader")
	sweep.material_override=paper
	add_child(sweep)

func ring(radius:float,height:float,y:float,color:String,metal:float)->void:
	var base:=MeshInstance3D.new()
	var shape:=CylinderMesh.new()
	shape.top_radius=radius
	shape.bottom_radius=radius
	shape.height=height
	shape.rings=1
	shape.radial_segments=96
	var velvet:=StandardMaterial3D.new()
	velvet.albedo_color=Color(color)
	velvet.metallic=metal
	velvet.roughness=.51
	shape.material=velvet
	base.layers=STAND
	base.mesh=shape
	base.position.y=y
	plinth.add_child(base)

func present(who:String)->void:
	visible=true
	if who==artist:return
	artist=who
	var feline:=who in ["lion","tiger","cat","leopard"]
	var round_coat:=who in ["bear","otter","panda"]
	var bird:=who in ["owl","eagle"]
	plinth.position.y=.035 if feline else .01 if round_coat or bird else .04 if who=="ganesha" else 0.
	seat_top=0. if bird else .1046 if feline else .1277 if round_coat else .25 if who in ["beetle","frog"] else .2806 if who=="ganesha" else .2803
	fit_seat()
	paper.set_shader_parameter("glaze",Color(CATALOG.SETS[artist][2]))

func fit_seat()->void:
	for item in seat.get_children():item.free()
	seat.visible=seat_top>0.
	if not seat.visible:return
	seat.position=Vector3(0.,seat_top,-.13)
	seat.scale=Vector3(1.,1.,.194/.343)
	# A shallow upholstered cushion, brass foot and turned stool column.
	var high:=seat_top-plinth.position.y
	var trim:=Color("d3a566")
	var cushion:=Color(CATALOG.SETS[artist][2]).darkened(.53)
	for tier in [[.235,.013,-high+.0065,trim,.66],[.125,high-.040,-high*.5,Color("442836"),.13],
			[.19,.012,-high+.018,Color("915b3c"),.4],[.197,.012,-.044,trim,.52],
			[.343,.047,-.0235,cushion,.06],[.344,.004,-.013,trim,.6],[.34,.005,-.048,trim,.51]]:
		var shape:=CylinderMesh.new()
		shape.radial_segments=72
		shape.rings=1
		shape.top_radius=tier[0]
		shape.bottom_radius=tier[0]
		shape.height=tier[1]
		var fabric:=StandardMaterial3D.new()
		fabric.albedo_color=tier[3]
		fabric.metallic=tier[4]
		fabric.roughness=.63 if tier[4]<.1 else .33
		shape.material=fabric
		var piece:=MeshInstance3D.new()
		piece.layers=STAND
		piece.mesh=shape
		piece.position.y=tier[2]
		seat.add_child(piece)

func reset()->void:
	yaw=0.
	pitch=.092
	zoom=0.
	turning=false
	spin_held=false
	gesture=""
	mood=""

func finish(camera:Camera3D)->void:
	camera.environment=null
	visible=false
	spin_held=false

func aim(camera:Camera3D,rect:Rect2,delta:float,paused:bool)->void:
	if turning and not paused and not spin_held:
		yaw=wrapf(yaw+delta*.55,-PI,PI)
	rig.rotation.y=yaw
	var window:=camera.get_viewport().get_visible_rect().size
	var ratio:=rect.size.y/window.y
	var framing:=lerpf(2.565,1.035,zoom)/maxf(ratio,.25)
	framing*=maxf(1.,1.02/rect.size.aspect())
	var forward:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var target:=global_position+Vector3(0.,lerpf(.90,1.39,zoom),lerpf(.01,.097,zoom))
	var distance:=lerpf(4.91,3.72,zoom)
	camera.position=target+forward*distance
	camera.look_at(target)
	camera.fov=rad_to_deg(2.*atan2(framing*.5,distance))
	camera.cull_mask=ACTOR|STAND
	camera.environment=tunic
	var extension:=(distance+3.)/distance
	sweep.global_transform=Transform3D(camera.global_basis,target-forward*3.)
	sweep.scale=Vector3(framing*extension*window.aspect()*1.025,framing*extension*1.025,1.)
	paper.set_shader_parameter("proportions",window.aspect())
	paper.set_shader_parameter("ink",Color(INKS[backdrop]))

func move(delta:Vector2)->void:
	turning=false
	yaw=wrapf(yaw-delta.x*.009,-PI,PI)
	pitch=clampf(pitch+delta.y*.005,-.07,.43)

func handle(id:String)->void:
	match id:
		"home": reset()
		"spin": turning=not turning
		"wide": zoom=0.
		"close": zoom=1.
		"color": backdrop=(backdrop+1)%INKS.size()
		"front","side","back":
			turning=false
			pitch=.092
			yaw={"front":0.,"side":PI*.5,"back":PI}[id]
		_:
			if id in MOTION.EXPRESSIONS: mood="" if mood==id else id
			elif id in MOTION.POSES: gesture="" if gesture==id else id
