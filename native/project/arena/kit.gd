extends Node3D
## Shared stage, camera, cast and geometry. The game state stays in the simulation.
var lens:=Camera3D.new()
var environment:=Environment.new()
var canopy:=ProceduralSkyMaterial.new()
var sun:=DirectionalLight3D.new()
var rim:=DirectionalLight3D.new()
var shapes:={}
var colors:={}
var troupe:={}
var active:={}
var low:=false
var reduced:=false
var view_index:=0
var scene_time:=0.
var generation:=0
var absent:={}
var title_font:Font
var costumes:Node3D
var assembled:=false
const Catalog=preload("res://app/catalog.gd")

func start(lite:bool)->void:
	low=lite
	assembled=true
	title_font=Catalog.font_file(true)
	add_child(lens)
	lens.fov=42.
	lens.near=.07
	lens.far=185.
	lens.position=Vector3(0,6,11)
	lens.look_at(Vector3.ZERO)
	lens.current=true
	environment.background_mode=Environment.BG_SKY
	environment.sky=Sky.new()
	environment.sky.radiance_size=Sky.RADIANCE_SIZE_128
	environment.sky.sky_material=canopy
	canopy.sky_curve=.33
	canopy.ground_curve=.3
	canopy.sun_angle_max=12.
	canopy.sun_curve=.09
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy=.67
	environment.ambient_light_color=Color("e1edff")
	environment.tonemap_mode=Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure=.88
	environment.tonemap_white=5.8
	environment.glow_enabled=not low
	environment.glow_intensity=.25
	environment.glow_strength=.7
	environment.glow_bloom=.015
	environment.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.ssao_enabled=not low and RenderingServer.get_current_rendering_method()=="forward_plus"
	environment.ssao_radius=.66
	environment.ssao_intensity=1.1
	environment.ssao_power=1.22
	environment.ssao_sharpness=.93
	environment.fog_enabled=true
	environment.fog_density=.0045
	environment.fog_light_energy=.42
	environment.fog_aerial_perspective=.28
	environment.fog_sky_affect=.065
	sky(Color("1e2559"),Color("f2a16e"),Color("202637"))
	lens.environment=environment
	add_child(sun)
	sun.position=Vector3(-4.,7.,4.)
	sun.look_at(Vector3.ZERO)
	sun.light_color=Color("ffe2c0")
	sun.light_energy=1.65
	sun.light_angular_distance=1.05
	sun.shadow_opacity=.72
	sun.shadow_enabled=true
	sun.shadow_normal_bias=.85
	sun.shadow_bias=.030
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL if low else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance=32.
	sun.directional_shadow_split_1=.42
	sun.directional_shadow_blend_splits=true
	add_child(rim)
	rim.position=Vector3(3.,2.2,-4.)
	rim.look_at(Vector3.ZERO)
	rim.light_energy=.62
	rim.light_color=Color("97b4ff")
	costumes=Node3D.new()
	add_child(costumes)

func sky(top:Color,horizon:Color,ground:Color)->void:
	canopy.sky_top_color=top
	canopy.sky_horizon_color=horizon
	canopy.ground_bottom_color=ground
	canopy.ground_horizon_color=horizon.darkened(.2)
	environment.fog_light_color=horizon

func mat(color:Color,metal:=0.,glow:=0.)->StandardMaterial3D:
	var tag:="%s/%d/%d"%[color.to_html(),roundi(metal*100),roundi(glow*100)]
	if colors.has(tag):return colors[tag]
	var surface:=StandardMaterial3D.new()
	surface.albedo_color=color
	surface.metallic=clampf(metal,0.,1.)
	surface.metallic_specular=.38
	surface.roughness=.59-.26*metal
	if color.a<.999:
		surface.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	if glow>0.:
		surface.emission_enabled=true
		surface.emission=Color(color,1.)
		surface.emission_energy_multiplier=glow
	if colors.size()<480:colors[tag]=surface
	return surface

func install(parent:Node, mesh:Mesh, p:Vector3, material:Material)->MeshInstance3D:
	var piece:=MeshInstance3D.new()
	piece.mesh=mesh
	piece.material_override=material
	piece.position=p
	if material is StandardMaterial3D and material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece

func chamfer(dims:Vector3,b:float)->ArrayMesh:
	# Sample six faces of the inflated inner box with shared smooth bevel normals.
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h:=dims*.5
	var c:=h-Vector3.ONE*b
	for side in 3:
		var u:=(side+1)%3
		var v:=(side+2)%3
		var xx:=[-h[u],-c[u],c[u],h[u]]
		var yy:=[-h[v],-c[v],c[v],h[v]]
		for sign_c in [-1.,1.]:
			var corners:=[0,2,1,1,2,3] if sign_c>0. else [0,1,2,1,3,2]
			for i in 3:
				for j in 3:
					for k in corners:
						var at:=Vector3.ZERO
						at[side]=h[side]*sign_c
						at[u]=xx[i+(k%2)]
						at[v]=yy[j+int(k>=2)]
						var inner:=at.clamp(-c,c)
						var n:=(at-inner).normalized()
						mesh.set_normal(n)
						mesh.set_uv(Vector2(at[u],at[v]))
						mesh.add_vertex(inner+n*b)
	mesh.index()
	return mesh.commit()

func box(parent:Node,p:Vector3,dims:Vector3,color:Color,metal:=0.,glow:=0.,bevel:=.035)->MeshInstance3D:
	var d:=dims.abs().max(Vector3.ONE*.0008)
	var b:=minf(bevel,.45*minf(d.x,minf(d.y,d.z)))
	if b<.002 or low and b<.015:
		if not shapes.has("unit"):shapes.unit=BoxMesh.new()
		var box_shape:=install(parent,shapes.unit,p,mat(color,metal,glow))
		box_shape.scale=d
		return box_shape
	var key:=str(d.snapped(Vector3.ONE*.0001))+"/"+str(snappedf(b,.0001))
	if not shapes.has(key):shapes[key]=chamfer(d,b)
	return install(parent,shapes[key],p,mat(color,metal,glow))

func orb(parent:Node,p:Vector3,dims:Vector3,color:Color,metal:=0.,glow:=0.)->MeshInstance3D:
	if not shapes.has("sphere"):
		var m:=SphereMesh.new()
		m.radius=.5
		m.height=1.
		m.radial_segments=18 if low else 30
		m.rings=9 if low else 15
		shapes.sphere=m
	var node:=install(parent,shapes.sphere,p,mat(color,metal,glow))
	node.scale=dims
	return node

func post(parent:Node,p:Vector3,radius:float,length:float,color:Color,metal:=0.,glow:=0.)->MeshInstance3D:
	if not shapes.has("cylinder"):
		var m:=CylinderMesh.new()
		m.top_radius=.5
		m.bottom_radius=.5
		m.height=1.
		m.radial_segments=16 if low else 28
		shapes.cylinder=m
	var node:=install(parent,shapes.cylinder,p,mat(color,metal,glow))
	node.scale=Vector3(2.*radius,length,2.*radius)
	return node

func bar(parent:Node,a:Vector3,b:Vector3,radius:float,color:Color,metal:=0.,glow:=0.)->MeshInstance3D:
	var axis:=b-a
	var node:=post(parent,(a+b)*.5,radius,maxf(axis.length(),.0001),color,metal,glow)
	if axis.length_squared()>.00000001:node.quaternion=Quaternion(Vector3.UP,axis.normalized())
	return node

func hoop(parent:Node,p:Vector3,radius:float,tube:float,color:Color,metal:=0.,glow:=0.)->MeshInstance3D:
	var key:="hoop-%f/%f"%[radius,tube]
	if not shapes.has(key):
		var m:=TorusMesh.new()
		m.inner_radius=maxf(.001,radius-tube)
		m.outer_radius=radius+tube
		m.rings=(24 if low else 48) if radius<1. else (40 if low else 72)
		m.ring_segments=6 if low else 9
		shapes[key]=m
	return install(parent,shapes[key],p,mat(color,metal,glow))

func signboard(parent:Node,p:Vector3,words:String,height:float,color:Color)->Label3D:
	var label:=Label3D.new()
	parent.add_child(label)
	label.position=p
	label.font=title_font
	label.text=words
	label.font_size=84
	label.outline_size=3
	label.outline_modulate=Color("0b0c1388")
	label.modulate=color
	label.pixel_size=height/69.
	label.shaded=false
	label.double_sided=false
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return label

func light(parent:Node,p:Vector3,color:Color,power:float,radius:float)->OmniLight3D:
	var l:=OmniLight3D.new()
	l.light_color=color
	l.light_energy=power
	l.omni_range=radius
	l.position=p
	parent.add_child(l)
	return l

func time_step(t:float)->void:
	scene_time=t
	generation+=1
	active.clear()

func finish()->void:
	for slot in troupe:
		if not active.has(slot):troupe[slot].visible=false

func actor(slot:String, name_id:String,feet:Vector3,facing:Vector3,height:float,action:String,t:float,strength:=1.)->Node3D:
	if name_id not in Catalog.ARTISTS:return null
	var tag:=slot+"/"+name_id
	if absent.has(tag):return null
	if not troupe.has(tag):
		if troupe.size()>=12:
			for item in troupe.keys():
				if active.has(item):continue
				troupe[item].queue_free()
				troupe.erase(item)
				break
		var body:Node3D=load("res://arena/runner.gd").new()
		costumes.add_child(body)
		if not body.prepare(name_id,low):
			absent[tag]=true
			body.queue_free()
			return null
		troupe[tag]=body
	var person:Node3D=troupe[tag]
	active[tag]=true
	person.visible=true
	person.perform(feet,facing,height,action,t,strength)
	return person

func intersect_y(uv:Vector2,y:float)->Vector3:
	var pixel:=uv*get_viewport().get_visible_rect().size
	var ray:=lens.project_ray_normal(pixel)
	var start:=lens.project_ray_origin(pixel)
	if absf(ray.y)<.000001:return Vector3.INF
	var distance:=(y-start.y)/ray.y
	return start+ray*distance if distance>=0. else Vector3.INF

func intersect_z(uv:Vector2,z:float)->Vector3:
	var pixel:=uv*get_viewport().get_visible_rect().size
	var ray:=lens.project_ray_normal(pixel)
	var start:=lens.project_ray_origin(pixel)
	if absf(ray.z)<.000001:return Vector3.INF
	var distance:=(z-start.z)/ray.z
	return start+ray*distance if distance>=0. else Vector3.INF
