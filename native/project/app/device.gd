extends Node3D
## Display plane and pointer ray use identical physical dimensions at every angle.
const Catalog = preload("res://app/catalog.gd")
const SCREEN_LAYER := 2
const INVALID := Vector2(-1,-1)
var holder := Node3D.new()
var panel := MeshInstance3D.new()
var display := StandardMaterial3D.new()
var extent := Vector2(1.16,0.6525)
var kind := "notebook"
var body: StandardMaterial3D
var trim: StandardMaterial3D
var glass: StandardMaterial3D
var steel: StandardMaterial3D
var sensor: StandardMaterial3D
var accent: StandardMaterial3D
var active: Texture2D
var source_aspect := 16.0/9.0
var image_fit := Vector2.ONE

func material(hex: String, metal := 0.0, rough := 0.52, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.metallic = metal
	mat.roughness = rough
	if glow > 0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = glow
	return mat

# Extruded rounded rectangle with a bevel on both rims.
func case_mesh(dim: Vector3, radius: float, lip: float, steps := 5) -> ArrayMesh:
	var half := dim*0.5
	var r := minf(radius,minf(half.x,half.y)*0.998)
	var b := minf(minf(half.z*0.996,r*0.99),lip)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := (steps+1)*4
	var center := Vector2(half.x-r,half.y-r)
	var arc := [Vector3(r-b,-half.z,-PI/2),Vector3(r-b*0.295,-half.z+b*0.295,-PI/4),Vector3(r,-half.z+b,0.0),Vector3(r,half.z-b,0.0),Vector3(r-b*0.295,half.z-b*0.295,PI/4),Vector3(r-b,half.z,PI/2)]
	for ring in arc.size():
		var a: Vector3 = arc[ring]
		for corner in 4:
			var pivot: Vector2 = center * [Vector2(1,1),Vector2(-1,1),Vector2(-1,-1),Vector2(1,-1)][corner]
			for i in steps+1:
				var angle := (float(i)/steps+corner)*PI/2.0
				var v := Vector2.from_angle(angle)
				points.append(Vector3(pivot.x+v.x*a.x,pivot.y+v.y*a.x,a.y))
				normals.append(Vector3(v.x*cos(a.z),v.y*cos(a.z),sin(a.z)))
		if ring:
			for i in n:
				var lo := n*(ring-1)
				var j := (i+1)%n
				idx.append_array(PackedInt32Array([lo+i,lo+i+n,lo+j,lo+j,lo+i+n,lo+j+n]))
	var end := (arc.size()-1)*n
	for i in range(1,n-1):
		idx.append_array(PackedInt32Array([0,i,i+1,end,end+i+1,end+i]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return m

func shape(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = mat
	parent.add_child(node)
	return node

func panel_box(parent: Node3D, dim: Vector3, pos: Vector3, rad: float, mat: Material, bevel := 0.004) -> MeshInstance3D:
	return shape(parent, case_mesh(dim,rad,bevel),pos,mat)

func disk(parent: Node3D, pos: Vector3, radius: float, depth: float, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.radial_segments = 28
	m.rings = 1
	m.top_radius = radius*0.94
	m.bottom_radius = radius
	m.height = depth
	var node := shape(parent,m,pos,mat)
	node.rotation.x = PI*0.5
	return node

func copies(parent: Node3D, m: Mesh, items: Array, mat: Material) -> void:
	var node := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = m
	batch.instance_count = items.size()
	for i in items.size(): batch.set_instance_transform(i,Transform3D(Basis(),items[i]))
	node.multimesh = batch
	node.material_override = mat
	parent.add_child(node)

func build(artist: String, texture: Texture2D) -> void:
	kind = Catalog.SETS[artist][1]
	body = material("242136", 0.58, 0.29)
	trim = material("bb8754", 0.76, 0.24)
	glass = material("100f19", 0.16, 0.20)
	steel = material("5c5665", 0.64, 0.28)
	sensor = material("2e6079", 0.52, 0.16)
	accent = material(Catalog.SETS[artist][2],0.23,0.45,1.5)
	add_child(holder)
	holder.rotation_degrees = Vector3(-6.5,-10.0,0)
	var rad := 0.029
	var border := Vector2(0.026,0.032)
	match kind:
		"notebook":
			holder.position = Vector3(0.433,1.177,0.44)
			if artist in ["lion","eagle","cat"]: body = material("51515b",0.72,0.24)
			keyboard()
		"phone":
			extent = Vector2(0.478,0.478*940.0/540.0)
			rad = 0.043
			border = Vector2(0.018,0.031)
			holder.position = Vector3(0.415 if artist=="fox" else 0.399,1.246,0.59)
			if artist=="otter": holder.position=Vector3(.235,1.233,.456)
			if artist=="frog": holder.position=Vector3(.235,1.231,.501)
			holder.rotation_degrees = Vector3(-6.0,-8.0,-2.45)
			stand()
		"handheld":
			extent = Vector2(0.88,0.495)
			border = Vector2(0.031,0.041)
			holder.position = Vector3(0.361 if artist=="bear" else 0.346,1.165,0.536)
			if artist=="wolf": holder.position=Vector3(.358,1.206,.535)
			handset(artist)
			stand()
		"tablet":
			# The scribe writes directly on this plane. The glass is 2.2 mm
			# above the holder and the desk is at 0.780 m.
			extent = Vector2(0.820,0.46125)
			holder.position = Vector3(-0.648,0.8278,0.820)
			holder.rotation_degrees = Vector3(-90,0,0)
			panel_box(holder,Vector3(0.79,0.43,0.007),Vector3(0,0,-0.0445),0.026,glass)
		"wall":
			extent = Vector2(1.40,0.7875)
			holder.position = Vector3(0.592,1.302,0.124)
			holder.rotation_degrees = Vector3(0,-11,0)
			stand()
	var w := extent.x+border.x*2
	var h := extent.y+border.y*2
	panel_box(holder,Vector3(w,h,0.039),Vector3(0,0,-0.024),rad,body,0.008)
	panel_box(holder,Vector3(w-0.009,h-0.009,0.006),Vector3(0,0,-0.005),rad*0.9,trim if kind == "phone" else steel)
	panel_box(holder,Vector3(w-0.015,h-0.015,0.005),Vector3(0,0,-0.003),rad*0.85,glass)
	disk(holder,Vector3(0,h*0.5-0.0175,0.0003),0.008,0.003,steel)
	disk(holder,Vector3(0,h*0.5-0.0175,0.002),0.0056,0.002,sensor)
	disk(holder,Vector3(0.017,h*0.5-0.0175,0.001),0.0024,0.002,accent)
	panel_box(holder,Vector3(0.070,0.004,0.002),Vector3(0,-h*0.5+0.017,0.001),0.002,steel)
	panel.mesh = QuadMesh.new()
	bind_material()
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.layers = SCREEN_LAYER
	panel.position.z = 0.0022
	holder.add_child(panel)
	# Exclude the whole device from the actor-only camera. Excluding just
	# the lit pixels leaves a blank slab crossing the companion portrait.
	for part in find_children("*","GeometryInstance3D",true,false):
		part.layers=SCREEN_LAYER
	project(texture, Vector2(texture.get_size()))

func bind_material()->void:
	display.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	display.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	display.texture_repeat=false
	panel.material_override=display

func rebind(texture:Texture2D)->void:
	display=StandardMaterial3D.new()
	bind_material()
	project(texture,texture.get_size())

func project(texture: Texture2D, source_size: Vector2) -> void:
	active = texture
	source_aspect = source_size.aspect()
	image_fit = Vector2(minf(1.0,source_aspect/extent.aspect()),minf(1.0,extent.aspect()/source_aspect))
	(panel.mesh as QuadMesh).size = extent*image_fit
	display.albedo_texture = texture

func hit(cam: Camera3D, screen: Vector2, clamp_edge := false) -> Vector2:
	var inv := panel.global_transform.affine_inverse()
	var ray := inv.basis*cam.project_ray_normal(screen)
	if ray.z > -0.00001: return INVALID
	var origin := inv*cam.project_ray_origin(screen)
	if origin.z < 0.0: return INVALID
	var p := origin - (origin.z/ray.z)*ray
	var uv := Vector2(0.5,0.5)+Vector2(p.x,-p.y)/(extent*image_fit)
	if clamp_edge: return uv.clamp(Vector2.ZERO,Vector2.ONE)
	return uv if uv.x>=0.0 and uv.y>=0.0 and uv.x<=1.0 and uv.y<=1.0 else INVALID

func position_on_screen(cam: Camera3D, uv: Vector2) -> Vector2:
	var p := (uv-Vector2(0.5,0.5))*extent*image_fit
	return cam.unproject_position(panel.to_global(Vector3(p.x,-p.y,0)))

static var legends: Texture2D
func legend_mask(deck: Node3D) -> void:
	if DisplayServer.get_name()=="headless": return
	if not legends:
		var mask:=Image.new()
		var keycaps:="res://assets/keycaps.png"
		if FileAccess.file_exists(keycaps) and mask.load_png_from_buffer(FileAccess.get_file_as_bytes(keycaps))==OK:
			mask.generate_mipmaps()
			legends=ImageTexture.create_from_image(mask)
		elif ResourceLoader.exists(keycaps):
			legends=load(keycaps) as Texture2D
		if not legends:return
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=legends
	mat.albedo_color=Color("e2e5ed")
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_repeat=false
	var chart:=QuadMesh.new()
	chart.size=Vector2(.063*16,.064*5)
	var item:=shape(deck,chart,Vector3(0.,.089,.03544),mat)
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func keyboard() -> void:
	var deck := Node3D.new()
	add_child(deck)
	deck.position = Vector3(0.375,0.798,0.763)
	deck.rotation_degrees = Vector3(-90,-10,0)
	panel_box(deck,Vector3(1.225,0.62,0.035),Vector3.ZERO,0.034,body,0.012)
	panel_box(deck,Vector3(1.21,0.60,0.006),Vector3(0,0,0.016),0.030,steel)
	panel_box(deck,Vector3(1.024,0.334,0.007),Vector3(0,0.088,0.019),0.017,glass)
	panel_box(deck,Vector3(0.41,0.175,0.004),Vector3(0,-0.182,0.020),0.015,glass)
	panel_box(deck,Vector3(0.404,0.169,0.003),Vector3(0,-0.182,0.022),0.014,body)
	var caps := []
	var dots := []
	for row in 5:
		for col in 16:
			if row == 0 and col in range(5,11): continue
			caps.append(Vector3((float(col)-7.5)*0.063,row*0.064-0.039,0.027))
	for i in [-1,1]:
		for j in 19:
			for col in 5:
				dots.append(Vector3(i*(0.530+0.011*col),0.24-0.017*j,0.020))
		panel_box(deck,Vector3(0.214,0.041,0.041),Vector3(i*0.407,0.291,0.030),0.016,body,0.014)
	copies(deck,case_mesh(Vector3(0.059,0.060,0.005),0.008,0.002,2),caps,accent)
	var tops := []
	for p in caps: tops.append(p+Vector3(0,0,0.004))
	copies(deck,case_mesh(Vector3(0.056,0.057,0.008),0.008,0.003,2),tops,glass)
	copies(deck,case_mesh(Vector3(0.005,0.006,0.002),0.0024,0.0005,1),dots,glass)
	panel_box(deck,Vector3(0.371,0.058,0.008),Vector3(0,-0.039,0.031),0.007,glass)
	legend_mask(deck)

func handset(artist: String) -> void:
	for side in [-1,1]:
		var x: float = side*0.543
		var grip := body
		if artist == "beetle": grip = material("2cdbc8" if side == -1 else "fd624c",0.18,0.35)
		panel_box(holder,Vector3(0.189,0.575,0.112),Vector3(x,0,-0.039),0.080,grip,0.027)
		var y: float = -side*0.093
		disk(holder,Vector3(x,y,0.022),0.068,0.026,glass)
		disk(holder,Vector3(x,y,0.041),0.054,0.024,steel)
		disk(holder,Vector3(x,y,0.056),0.047,0.015,glass)
		for i in 4:
			var a := Vector2.from_angle(i*PI/2)*0.043
			disk(holder,Vector3(x+a.x,-y+a.y,0.023),0.023,0.026,glass)
			disk(holder,Vector3(x+a.x,-y+a.y,0.037),0.006,0.003,accent)
		panel_box(holder,Vector3(0.047,0.013,0.012),Vector3(x,0.202,0.019),0.006,steel)

func stand() -> void:
	var p := holder.position
	panel_box(self,Vector3(0.13,p.y-0.78,0.053),Vector3(p.x,(p.y+0.78)*0.5,p.z-0.10),0.019,body)
	panel_box(self,Vector3(0.43,0.027,0.183),Vector3(p.x,0.795,p.z-0.069),0.013,steel)
