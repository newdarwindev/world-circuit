extends SubViewport
## Real-time, perspective foreground keyed to the game director's shot track.
const Performer=preload("res://plinth/performer.gd")
const PALETTES:=[
	["704688","ff8b7b","ffe397","5a2b52","9a4644","efbb68"],
	["13426d","53c2bf","ffe9aa","0a3f59","246569","f6cc76"],
	["171642","8246b0","ffb977","382755","513775","e7b0ff"]
]
var lens:=Camera3D.new()
var set_pieces:=Node3D.new()
var wings:=preload("res://plinth/wings.gd").new()
var players:={}
var selected:=-1
var horizon:=ShaderMaterial.new()
var grain:=ShaderMaterial.new()
var rig_light:=OmniLight3D.new()
var reduced:=false
var last_state:={}
var active:=false
var shadows:=[]
var last_age:=-1.
var assembled:=false
## Director lens: 0 is the original fit, 1 is a low left three-quarter, 2 a high right three-quarter.
var angle:=0
var last_camera_target:=Vector3.ZERO
var last_camera_position:=Vector3.ZERO

func porcelain(col:Color,metal:float,roughness:float,emission:=0.)->StandardMaterial3D:
	var surface:=StandardMaterial3D.new()
	surface.albedo_color=col
	surface.metallic=metal
	surface.roughness=roughness
	if emission>0.:
		surface.emission_enabled=true
		surface.emission=col
		surface.emission_energy_multiplier=emission
	return surface

func item(mesh:Mesh,surface:Material,at:Vector3)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.position=at
	node.material_override=surface
	set_pieces.add_child(node)
	return node

func plinth(radius:float,height:float,y:float,coat:Material)->void:
	var circle:=CylinderMesh.new()
	circle.top_radius=radius
	circle.bottom_radius=radius+.02
	circle.height=height
	circle.radial_segments=80 if reduced else 144
	var pad:=item(circle,coat,Vector3(0,y,0))
	pad.scale.z=.68

func lamps()->void:
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("261637")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("d7e5ff")
	sky.ambient_light_energy=.57
	sky.tonemap_mode=Environment.TONE_MAPPER_ACES
	sky.tonemap_exposure=.69
	sky.glow_enabled=not reduced
	sky.glow_intensity=.088
	sky.glow_strength=.65
	sky.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	lens.environment=sky
	var key:=DirectionalLight3D.new()
	add_child(key)
	key.position=Vector3(-3.,4.1,3.4)
	key.look_at(Vector3(0,.82,0))
	key.light_color=Color("ffe7ca")
	key.light_energy=1.57
	key.light_angular_distance=1.3
	key.shadow_enabled=not reduced
	key.shadow_opacity=.54
	key.shadow_normal_bias=.52
	key.shadow_bias=.037
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance=13.
	add_child(rig_light)
	rig_light.position=Vector3(.2,2.85,-1.23)
	rig_light.omni_range=6.3
	rig_light.light_energy=2.26
	var fill:=OmniLight3D.new()
	add_child(fill)
	fill.position=Vector3(2.7,2.,2.9)
	fill.omni_range=6.8
	fill.light_color=Color("accaff")
	fill.light_energy=1.04

func mount(low:bool)->void:
	reduced=low
	size=Vector2i(648,360) if low else Vector2i(1260,700)
	world_3d=World3D.new()
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	msaa_3d=Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
	screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	add_child(lens)
	add_child(set_pieces)
	add_child(wings)
	lens.current=true
	lens.near=.08
	lens.far=40.
	lens.fov=33.5
	lamps()
	var screen:=QuadMesh.new()
	screen.size=Vector2(13.9,7.72)
	horizon.shader=preload("res://plinth/horizon.gdshader")
	var globe:=item(screen,horizon,Vector3(0,.44,-5.15))
	globe.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grain.shader=preload("res://plinth/parquet.gdshader")
	grain.set_shader_parameter("radius",3.55)
	plinth(3.55,.14,-.07,grain)
	var band:=porcelain(Color("cf9144"),.76,.37,.077)
	var patina:=porcelain(Color("342238"),.22,.57)
	plinth(3.59,.052,-.16,band)
	plinth(3.56,.11,-.24,patina)
	plinth(3.60,.032,-.304,band)
	var pool:=PlaneMesh.new()
	pool.size=Vector2(16.,12.)
	item(pool,porcelain(Color("30253b"),.47,.53),Vector3(0,-.347,-1.3))
	for i in 2:
		var foot:=CylinderMesh.new()
		foot.top_radius=.54
		foot.bottom_radius=.54
		foot.height=.004
		foot.radial_segments=40
		var wash:=porcelain(Color("24142477"),0.,.76)
		wash.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		var shadow:=item(foot,wash,Vector3(0,.003,0))
		shadow.scale.z=.72
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadows.append(shadow)
	assembled=true

func change_set(which:int)->void:
	if which==selected:return
	selected=which
	var paint:Array=PALETTES[which]
	for k in 4:
		horizon.set_shader_parameter(["zenith","ember","setting","ridge"][k],Color(paint[k]))
	horizon.set_shader_parameter("scene",which)
	grain.set_shader_parameter("timber",Color(paint[4]))
	grain.set_shader_parameter("metal",Color(paint[5]))
	grain.set_shader_parameter("venue",which)
	rig_light.light_color=Color(["ffc284","84edff","fe87e1"][which])
	wings.configure(which,reduced)

func actor(id:String)->Performer:
	if players.has(id):return players[id]
	if id not in ["fox","cat","beetle"]:return null
	var person:=Performer.new()
	add_child(person)
	if not person.prepare(id):
		person.queue_free()
		return null
	players[id]=person
	return person

func stop()->void:
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	active=false
	last_age=-1.

func present(cue:Dictionary)->bool:
	if not assembled or cue.is_empty():return false
	var cast:Array=cue.get("actors",[])
	var venue:=int(cue.get("arena",-1))
	if cast.size()!=2 or cast[0]==cast[1] or venue<0 or venue>2:return false
	var lead:=clampi(int(cue.lead),0,1)
	var who:=int(cue.actor)
	var action:=int(cue.action)
	var tight:=bool(cue.tight)
	var sec:=float(cue.ms)*.001
	var duration:=maxf(float(cue.span)*.001,.001)
	var ratio:=clampf(sec/duration,0.,1.)
	var age:=float(cue.index)*1.6+sec
	var still:=bool(cue.reduced)
	change_set(venue)
	horizon.set_shader_parameter("reduced",still or reduced)
	horizon.set_shader_parameter("seconds",age)
	for key in players:players[key].visible=false
	for seat in 2:
		var player:=actor(cast[seat])
		if not player:return false
		var active_cast:=seat==who and action>=0
		var sign_x:=float(seat)*2.-1.
		var hop:=(.16 if still else .40)*sin(ratio*PI) if active_cast and action==1 else 0.
		var h:=1.84 if cast[seat]!="beetle" else 1.71
		var mag:=h/player.size_ref.y
		player.scale=Vector3.ONE*mag
		player.visible=true
		player.position=Vector3(1.08*sign_x,h*.5+.015+hop,.05 if seat==lead else -.15)
		player.rotation.y=-sign_x*(.335 if seat!=lead else .09)
		player.cue(action if active_cast else -1,ratio,cue.mimic)
		player.act(age+seat*.37,Vector2(-sign_x*.42,hop*.9),active_cast)
		var foot:MeshInstance3D=shadows[seat]
		foot.position=Vector3(player.position.x,.003,player.position.z)
		foot.scale=Vector3(.94-hop*.6,1.,.69-hop*.6)
	var lean:=float(lead)*2.-1.
	var pan:=0. if still else .095*sin(age*.62)
	var target:=Vector3(lean*.73 if tight else 0.,1.105 if tight else .965,0)
	match clampi(angle,0,2):
		0:
			# Keep the shipped fit composition byte-for-byte in its original camera geometry.
			lens.position=Vector3(lean*.98+pan,1.45,3.74) if tight else Vector3(pan,1.63,5.54)
			lens.fov=34. if tight else 32.25
		1:
			# A modest left shoulder offset gives the far wing a distinct parallax layer.
			lens.position=Vector3(-.43+pan,1.56 if not tight else 1.47,5.55 if not tight else 4.88)
			target=Vector3(-.08,1.015 if not tight else 1.09,0.)
			lens.fov=36. if not tight else 39.
		2:
			# Elevated right-side view reveals the parquet ellipse without cropping either performer.
			lens.position=Vector3(.52+pan,2.10 if not tight else 1.92,5.90 if not tight else 5.20)
			target=Vector3(.03,.99 if not tight else 1.06,0.)
			lens.fov=37. if not tight else 40.
	lens.look_at(target)
	last_camera_target=target
	last_camera_position=lens.position
	render_target_update_mode=SubViewport.UPDATE_ONCE
	last_state=cue
	last_age=age
	active=true
	return true
