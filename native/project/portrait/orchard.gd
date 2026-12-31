extends RefCounted
## Additive, actor-specific portrait window and architectural backdrop.
## All geometry is generated from analytic meshes; no images or external assets.

const ROOMS := {
	"owl": {"wall":"34264c","trim":"d4a35b","sky":"372b63","far":"514c77","near":"203a42","leaf":"628755","flower":"e49ab7","lamp":"ffd18a","view":"moon_garden"},
	"lion": {"wall":"56342e","trim":"dda65d","sky":"e7a365","far":"677a96","near":"354b62","leaf":"628151","flower":"e9bd80","lamp":"ffcf85","view":"sunset_mountain"},
	"bat": {"wall":"322447","trim":"c88de0","sky":"292d5d","far":"3e4e7b","near":"1d3651","leaf":"4b7357","flower":"b777ca","lamp":"f7b9f2","view":"moon_sea"},
	"cat": {"wall":"354c43","trim":"d5b47a","sky":"647f92","far":"596c7d","near":"34444b","leaf":"4b7757","flower":"d996aa","lamp":"ffcd8a","view":"rain_city"},
	"fox": {"wall":"512f40","trim":"d6a36f","sky":"896188","far":"655278","near":"433e58","leaf":"556a4c","flower":"d98ab5","lamp":"ffd68d","view":"twilight_garden"},
	"frog": {"wall":"4b6440","trim":"ddb96b","sky":"9ec2a1","far":"8cb28a","near":"567d58","leaf":"579153","flower":"f2c774","lamp":"ffe2a2","view":"sunroom"},
	"panda": {"wall":"735a7d","trim":"dec58d","sky":"a9c8b1","far":"88b28d","near":"55765d","leaf":"5c8b61","flower":"edb5bb","lamp":"ffe0ae","view":"spring_garden"},
	"eagle": {"wall":"334d60","trim":"cfb77c","sky":"8bb7dc","far":"8cabc5","near":"476675","leaf":"526c52","flower":"e7d18e","lamp":"ffe2bb","view":"alpine_lake"},
	"tiger": {"wall":"633a2d","trim":"dda75b","sky":"d68d53","far":"77717a","near":"493b35","leaf":"627447","flower":"e5b363","lamp":"ffd28a","view":"warm_city"},
	"bear": {"wall":"553b2e","trim":"c89152","sky":"d8a777","far":"697a6e","near":"3e5148","leaf":"56734a","flower":"d89783","lamp":"ffd297","view":"pine_lake"},
	"wolf": {"wall":"2e3b50","trim":"c59b65","sky":"7188a7","far":"667990","near":"34485b","leaf":"4c6958","flower":"c7a4bd","lamp":"ffd092","view":"dusk_mountain"},
	"ganesha": {"wall":"573833","trim":"d8a756","sky":"dc8b67","far":"89707d","near":"4e655d","leaf":"607f55","flower":"e9a1a3","lamp":"ffcf82","view":"lotus_dawn"},
}

static func build(booth: SubViewport, who: String, lite: bool = false) -> Node3D:
	if not ROOMS.has(who): return null
	var spec: Dictionary = ROOMS[who]
	var root := Node3D.new()
	root.name = "Orchard portrait backdrop · " + who
	# The booth rear plaster sits at z≈-1.5. Keep this shallow insert in front
	# of that wall but behind the existing bookcases and the actor silhouette.
	root.position.z = 1.30
	booth.add_child(root)
	root.set_meta("orchard_actor", who)
	var wall := _material("orchard wall", spec.wall, .77)
	var trim:=ShaderMaterial.new()
	trim.shader=preload("res://portrait/timber.gdshader")
	trim.set_shader_parameter("stain",Color(spec.trim))
	var sky:=ShaderMaterial.new()
	sky.shader=preload("res://portrait/atmosphere.gdshader")
	sky.set_shader_parameter("zenith",Color(spec.sky))
	sky.set_shader_parameter("veil",Color(spec.far))
	sky.set_shader_parameter("gleam",Color(spec.lamp))
	sky.set_shader_parameter("night",1. if who in ["bat","owl","wolf"] else 0.)
	sky.set_shader_parameter("shower",1. if spec.view=="rain_city" else 0.)
	root.set_meta("weather",sky)
	var far := _material("orchard distant view", spec.far, .92, true)
	var near := _material("orchard near view", spec.near, .86, true)
	var flower := _material("orchard flowers", spec.flower, .44, true)
	var lamp := _material("orchard window glow", spec.lamp, .32, true, .40)

	# The whole insert sits behind the portrait and existing shelves. The actor
	# continues to occlude the middle; vista details remain clear at both edges.
	_batch_boxes(root,"plaster return",[[Vector3(0,1.66,-2.73),Vector3(4.45,3.28,.14),0.0]],wall)
	_batch_boxes(root,"architectural rails",[[Vector3(0,3.19,-2.58),Vector3(4.12,.15,.20),0.0],[Vector3(0,.92,-2.56),Vector3(4.12,.09,.17),0.0]],trim)
	_batch_boxes(root,"fine gilt picture rail",[[Vector3(0,1.00,-2.45),Vector3(4.08,.022,.045),0.0]],lamp)
	# Broad arched window behind the upper silhouette, with a continuous sky field.
	_box(root,"arched window recess",Vector3(0,1.98,-2.62),Vector3(3.55,1.88,.08),near)
	_box(root,"window sky field",Vector3(0,2.00,-2.55),Vector3(3.34,1.70,.025),sky)
	_build_vista(root,spec,far,near,lamp)
	# Layered landscape or city, each band a single indexed analytic surface.
	_add_ridge(root,"distant silhouette",-2.51,1.16,_view_points(spec.view,0),far)
	_add_ridge(root,"near silhouette",-2.47,1.10,_view_points(spec.view,1),near)
	# Sturdy window jambs, mullions, sill, arch, and transom.
	var frame_parts: Array=[]
	var bead_parts: Array=[]
	for x in [-1.78,1.78]:
		frame_parts.append([Vector3(x,1.98,-2.40),Vector3(.105,1.91,.16),0.0])
		bead_parts.append([Vector3(x-signf(x)*.11,1.98,-2.34),Vector3(.025,1.78,.045),0.0])
	frame_parts.append([Vector3(0,1.09,-2.36),Vector3(3.72,.12,.28),0.0])
	bead_parts.append([Vector3(0,1.16,-2.21),Vector3(3.54,.025,.035),0.0])
	frame_parts.append([Vector3(0,2.88,-2.40),Vector3(3.65,.095,.16),0.0])
	for x in [-.88,0,.88]:
		frame_parts.append([Vector3(x,2.00,-2.37),Vector3(.045,1.63,.08),0.0])
	frame_parts.append([Vector3(0,1.72,-2.35),Vector3(3.42,.045,.08),0.0])
	_batch_boxes(root,"carved window frame",frame_parts,trim)
	_batch_boxes(root,"fine brass frame inlay",bead_parts,lamp)
	# Faceted arch follows a shallow, elegant semicircle instead of a flat portal.
	var arch_parts: Array=[]
	if spec.view=="moon_sea":
		arch_parts.append(_beam_spec(Vector2(-1.78,2.74),Vector2(0,3.15),.095,.12))
		arch_parts.append(_beam_spec(Vector2(0,3.15),Vector2(1.78,2.74),.095,.12))
	else:
		var prev := Vector2(-1.78,2.74)
		for i in range(1,9):
			var a := PI - PI * float(i) / 8.0
			var next := Vector2(1.78*cos(a),2.74 + .37*sin(a))
			arch_parts.append(_beam_spec(prev,next,.085,.12))
			prev=next
	_batch_boxes(root,"window archivolt",arch_parts,trim)
	# The existing booth conservatory supplies foliage. This layer only adds
	# small fixed flowers and scenery beyond the outer window mullions.
	_add_theme_marks(root,spec,trim,lamp,flower)
	# Subtle bounce uses no shadows and sits outside the eye/skin centerline.
	if not lite:
		var fill := OmniLight3D.new()
		fill.name = "Window color bounce"
		fill.position = Vector3(-1.35,2.15,-2.20)
		fill.light_color = Color(spec.lamp)
		fill.light_energy = .12
		fill.omni_range = 2.8
		fill.shadow_enabled = false
		root.add_child(fill)
	var instance_count := root.find_children("*","MeshInstance3D",true,false).size()
	root.set_meta("orchard_mesh_instances",instance_count)
	root.set_meta("orchard_draw_budget",52)
	if instance_count>64: push_warning("Orchard backdrop exceeds planned draw budget: "+str(instance_count))
	return root

static func _material(label:String, hex:String, rough:float, unshaded:=false, emission:=0.0)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.resource_name=label
	if unshaded:
		m.shader=preload("res://portrait/horizon.gdshader")
		m.set_shader_parameter("glow",emission)
	else:
		m.shader=preload("res://portrait/enamel.gdshader")
		m.set_shader_parameter("radiance",Color(hex))
		m.set_shader_parameter("finish",Vector4(rough,.0,.35,.12))
	m.set_shader_parameter("pigment",Color(hex))
	return m

static func _box(parent: Node3D, label: String, at: Vector3, dims: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = material
	item.position = at
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

static func _beam_spec(a: Vector2, b: Vector2, width: float, depth: float) -> Array:
	var delta:=b-a
	return [Vector3((a.x+b.x)*.5,(a.y+b.y)*.5,-2.39),Vector3(delta.length(),width,depth),atan2(delta.y,delta.x)]

static func _batch_boxes(parent: Node3D, label: String, specs: Array, material: Material) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: Array=[[0,3,2,1],[4,5,6,7],[0,1,5,4],[3,7,6,2],[0,4,7,3],[1,2,6,5]]
	for spec in specs:
		var center:Vector3=spec[0]
		var dims:Vector3=spec[1]
		var ang:float=spec[2]
		var corners: Array=[]
		for i in range(8):
			var sx:float=-1.0 if i in [0,3,4,7] else 1.0
			var sy:float=-1.0 if i in [0,1,4,5] else 1.0
			var sz:float=-1.0 if i<4 else 1.0
			var local:=Vector3(sx*dims.x*.5,sy*dims.y*.5,sz*dims.z*.5)
			var v:=Vector2(local.x,local.y).rotated(ang)
			corners.append(center+Vector3(v.x,v.y,local.z))
		for face in faces:
			# Clockwise front faces in Godot. Give the six walls separate normals.
			st.set_smooth_group(4294967295)
			for index in [face[0],face[2],face[1],face[0],face[3],face[2]]:
				st.add_vertex(corners[index])
	st.generate_normals()
	var item:=MeshInstance3D.new()
	item.name=label
	item.mesh=st.commit()
	item.material_override=material
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

static func _add_ridge(parent: Node3D, label: String, depth: float, floor_y: float, points: PackedVector2Array, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(points.size()-1):
		var a := Vector3(points[i].x,floor_y,depth)
		var b := Vector3(points[i+1].x,floor_y,depth)
		var c := Vector3(points[i+1].x,points[i+1].y,depth)
		var d := Vector3(points[i].x,points[i].y,depth)
		st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
		st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
	st.generate_normals()
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = st.commit()
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)

static func _view_points(view: String, close: bool) -> PackedVector2Array:
	var p: Array
	match view:
		"moon_garden": p=[Vector2(-1.67,1.48),Vector2(-1.28,1.73),Vector2(-.92,1.51),Vector2(-.48,1.80),Vector2(-.1,1.57),Vector2(.36,1.78),Vector2(.78,1.53),Vector2(1.21,1.82),Vector2(1.67,1.56)]
		"sunset_mountain","alpine_lake","dusk_mountain","pine_lake": p=[Vector2(-1.67,1.43),Vector2(-1.30,1.86),Vector2(-.96,1.62),Vector2(-.57,2.03),Vector2(-.20,1.64),Vector2(.22,1.98),Vector2(.60,1.59),Vector2(1.02,1.88),Vector2(1.38,1.60),Vector2(1.67,1.80)]
		"moon_sea": p=[Vector2(-1.67,1.30),Vector2(-1.28,1.35),Vector2(-.88,1.31),Vector2(-.50,1.38),Vector2(-.1,1.31),Vector2(.30,1.37),Vector2(.70,1.31),Vector2(1.12,1.36),Vector2(1.67,1.32)]
		"rain_city","warm_city": p=[Vector2(-1.67,1.14),Vector2(-1.48,1.74),Vector2(-1.25,1.46),Vector2(-1.02,1.94),Vector2(-.78,1.53),Vector2(-.48,2.13),Vector2(-.22,1.55),Vector2(.08,1.84),Vector2(.34,1.50),Vector2(.63,2.01),Vector2(.88,1.48),Vector2(1.14,1.88),Vector2(1.39,1.49),Vector2(1.67,1.76)]
		"sunroom","spring_garden","twilight_garden","lotus_dawn": p=[Vector2(-1.67,1.42),Vector2(-1.35,1.83),Vector2(-1.04,1.52),Vector2(-.74,1.92),Vector2(-.42,1.48),Vector2(-.08,1.80),Vector2(.25,1.46),Vector2(.60,1.88),Vector2(.94,1.50),Vector2(1.27,1.82),Vector2(1.67,1.45)]
		_: p=[Vector2(-1.67,1.48),Vector2(-1.2,1.74),Vector2(-.6,1.51),Vector2(0,1.82),Vector2(.7,1.51),Vector2(1.2,1.76),Vector2(1.67,1.48)]
	if close:
		for i in p.size():
			var point:Vector2=p[i]
			point.y-=.18
			p[i]=point
	return PackedVector2Array(p)

static func _add_theme_marks(parent: Node3D, spec: Dictionary, trim: Material, lamp: Material, flower: Material) -> void:
	var view: String=spec.view
	if view in ["moon_garden","moon_sea"]:
		var orb:=SphereMesh.new(); orb.radius=.13; orb.height=.26; orb.radial_segments=20; orb.rings=10
		var moon:=MeshInstance3D.new(); moon.name="moon medallion"; moon.mesh=orb; moon.material_override=lamp
		moon.position=Vector3(1.30,2.10,-2.25); moon.scale=Vector3(1,.98,.18); moon.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(moon)
	if view=="alpine_lake":
		_batch_boxes(parent,"lake reflections",[[Vector3(0,1.29,-2.44),Vector3(3.12,.12,.025),0.0]],lamp)
		var glints:Array=[]
		for i in range(5): glints.append([Vector3(-1.15+i*.55,1.31,-2.40),Vector3(.26,.018,.022),0.0])
		_batch_boxes(parent,"fine water glints",glints,trim)
	if view in ["sunroom","spring_garden","twilight_garden","lotus_dawn","moon_garden"]:
		for x in [-1.32,1.32]:
			for i in range(3):
				var y:=1.48+i*.32
				var bud:=SphereMesh.new(); bud.radius=.045; bud.height=.09; bud.radial_segments=10; bud.rings=5
				var item:=MeshInstance3D.new(); item.name="garden flower head"; item.mesh=bud; item.material_override=flower
				item.position=Vector3(x,y,-2.34); item.scale=Vector3(1.2,.75,.46); item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; parent.add_child(item)
	if view=="moon_sea":
		var ripples:Array=[]
		for i in range(4): ripples.append([Vector3(-.72+i*.39,1.48+(i%2)*.055,-2.40),Vector3(.26,.016,.02),0.0])
		_batch_boxes(parent,"moonlit water ripples",ripples,lamp)

static func _build_vista(parent: Node3D, spec: Dictionary, far: Material, near: Material, lamp: Material) -> void:
	var view: String=spec.view
	# Painterly geography is modeled in two depth planes behind the muntins.
	if view in ["alpine_lake","sunset_mountain","dusk_mountain","pine_lake"]:
		_box(parent,"distant lake or valley",Vector3(0,1.28,-2.53),Vector3(3.25,.24,.018),far)
		_box(parent,"horizon reflection",Vector3(0,1.30,-2.48),Vector3(2.55,.035,.016),lamp)
	if view in ["rain_city","warm_city"]:
		var towers:Array=[]
		var lights:Array=[]
		for i in 16:
			var x:float=-1.545+i*.206
			var h:float=.55+float((i*7)%9)*.052
			towers.append([Vector3(x,1.15+h*.5,-2.445),Vector3(.176,h,.015),0.])
			towers.append([Vector3(x+.028,1.17+h,-2.445),Vector3(.064,.049,.014),0.])
			for row in range(1,int(h/.08)):
				for col in 3:
					if (i+3*row+col*2)%5<2: continue
					lights.append([Vector3(x+.047*(col-1),1.15+.08*row,-2.432),Vector3(.021,.034,.006),0.])
		_batch_boxes(parent,"far city towers",towers,far)
		_batch_boxes(parent,"distant city windows",lights,lamp)
	if view=="lotus_dawn":
		for i in range(5):
			var x:float=-.9+i*.45
			var pad:=SphereMesh.new(); pad.radius=.11; pad.height=.045; pad.radial_segments=12; pad.rings=5
			var p:=MeshInstance3D.new(); p.name="lotus garden pad"; p.mesh=pad; p.material_override=near
			p.position=Vector3(x,1.19+(i%2)*.05,-2.43); p.scale=Vector3(1.25,.65,.55); p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(p)
