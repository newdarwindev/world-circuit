extends Node3D
## The shared meeting salon: a warm, lived-in walnut studio at blue hour.
## Local Y is up and +Z faces the cast and camera.

var kit: Node
var low := false
var practicals: Array[OmniLight3D] = []
var lamp_glass: Array[MeshInstance3D] = []
var time_phase := 0.0
var batch_static := true
var batch_stats: Dictionary = {}
var _static_mesh_rows: Array[Dictionary] = []

const WALNUT := Color("4c291c")
const WALNUT_L := Color("73432a")
const WALNUT_H := Color("a56537")
const GOLD := Color("d69a4b")
const IVORY := Color("f1d7a3")
const TEAL := Color("315b61")
const NIGHT := Color("18243b")
const STATIC_CLUSTER := Vector3(4.5, 3.5, 4.5)

func setup(host:Node, lite:bool, batch_fixed_geometry:bool=true) -> void:
	kit = host
	low = lite
	batch_static = batch_fixed_geometry
	_static_mesh_rows.clear()
	batch_stats = {"enabled": batch_static, "queued_instances": 0, "material_groups": 0, "saved_draw_surfaces": 0}
	_build_room()

func advance(time:float, kind:int, hold:bool) -> void:
	time_phase = time
	var flutter := 0.94 + 0.06 * sin(time * 2.1) + 0.018 * sin(time * 5.3)
	for light in practicals:
		light.light_energy = (1.45 if not low else 1.15) * flutter
	for glass in lamp_glass:
		if glass.material_override is StandardMaterial3D:
			glass.material_override.emission_energy_multiplier = 1.25 * flutter


func _box(p:Vector3, size:Vector3, color:Color, metal:=0.0, glow:=0.0, bevel:=0.025, fixed:=true) -> MeshInstance3D:
	if batch_static and fixed:
		var dims := size.abs().max(Vector3.ONE * .0008)
		var edge := minf(bevel, .45 * minf(dims.x, minf(dims.y, dims.z)))
		var shape: Mesh
		var transform := Transform3D(Basis.IDENTITY, p)
		if edge < .002 or (low and edge < .015):
			if not kit.shapes.has("unit"): kit.shapes.unit = BoxMesh.new()
			shape = kit.shapes.unit
			transform.basis = Basis.IDENTITY.scaled(dims)
		else:
			var key := str(dims.snapped(Vector3.ONE * .0001)) + "/" + str(snappedf(edge, .0001))
			if not kit.shapes.has(key): kit.shapes[key] = kit.chamfer(dims, edge)
			shape = kit.shapes[key]
		_queue_static_mesh(shape, transform, color, metal, glow)
		return null
	return kit.box(self,p,size,color,metal,glow,bevel)

func _bar(a:Vector3,b:Vector3,r:float,color:Color,metal:=0.0) -> MeshInstance3D:
	if batch_static:
		var axis := b - a
		if not kit.shapes.has("cylinder"):
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = .5
			cylinder.bottom_radius = .5
			cylinder.height = 1.0
			cylinder.radial_segments = 16 if low else 28
			kit.shapes.cylinder = cylinder
		var basis := Basis.IDENTITY.scaled(Vector3(2.0 * r, maxf(axis.length(), .0001), 2.0 * r))
		if axis.length_squared() > .00000001: basis = Basis(Quaternion(Vector3.UP, axis.normalized())) * basis
		_queue_static_mesh(kit.shapes.cylinder, Transform3D(basis, (a + b) * .5), color, metal, 0.0)
		return null
	return kit.bar(self,a,b,r,color,metal)

func _ellipsoid(p:Vector3,size:Vector3,color:Color,metal:=0.0,glow:=0.0,fixed:=true) -> MeshInstance3D:
	if batch_static and fixed:
		if not kit.shapes.has("sphere"):
			var sphere := SphereMesh.new()
			sphere.radius = .5
			sphere.height = 1.0
			sphere.radial_segments = 18 if low else 30
			sphere.rings = 9 if low else 15
			kit.shapes.sphere = sphere
		_queue_static_mesh(kit.shapes.sphere, Transform3D(Basis.IDENTITY.scaled(size), p), color, metal, glow)
		return null
	return kit.orb(self,p,size,color,metal,glow)

func _hoop(p:Vector3, radius:float, tube:float, color:Color, metal:=0.0) -> void:
	if not batch_static:
		kit.hoop(self, p, radius, tube, color, metal)
		return
	var key := "hoop-%f/%f" % [radius, tube]
	if not kit.shapes.has(key):
		var shape := TorusMesh.new()
		shape.inner_radius = maxf(.001, radius - tube)
		shape.outer_radius = radius + tube
		shape.rings = (24 if low else 48) if radius < 1.0 else (40 if low else 72)
		shape.ring_segments = 6 if low else 9
		kit.shapes[key] = shape
	_queue_static_mesh(kit.shapes[key], Transform3D(Basis.IDENTITY, p), color, metal, 0.0)

func _queue_static_mesh(shape:Mesh, transform:Transform3D, color:Color, metal:float, glow:float) -> void:
	_static_mesh_rows.append({"mesh": shape, "transform": transform, "color": color, "metal": metal, "glow": glow})

func _woodgrain() -> ShaderMaterial:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 wood_dark : source_color = vec4(0.105, 0.045, 0.024, 1.0);
uniform vec4 wood_light : source_color = vec4(0.40, 0.20, 0.092, 1.0);
uniform float scale = 20.0;
void fragment() {
	vec3 p = VERTEX;
	float bands = sin((p.x * 1.7 + sin(p.y * 5.0) * 0.08) * scale + sin(p.z * 3.0) * 0.55);
	float pores = sin(p.x * 96.0 + sin(p.z * 27.0) * 1.1) * 0.018;
	float grain = smoothstep(-0.68, 0.50, bands) * 0.12 + pores;
	ALBEDO = mix(wood_dark.rgb, wood_light.rgb, clamp(0.40 + grain, 0.0, 1.0));
	ROUGHNESS = 0.34;
	METALLIC = 0.04;
}
"""
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func _build_room() -> void:
	# A deep blue-green plaster shell sets off the warm joinery.
	_box(Vector3(0,2.45,-2.28),Vector3(9.8,5.1,.20),Color("253342"),0,0,.04)
	_box(Vector3(0,-.11,-.76),Vector3(10.0,.22,6.6),Color("302522"),0,0,.03)
	# Broad inset floorboards: dark seams, changing tones, fine brass pin heads.
	var floor_items:Array[Dictionary] = []
	for row in 7:
		var z := -3.70 + row * .56
		for plank in 5:
			var x := -3.95 + plank * 1.62 + (0.36 if row % 2 else 0.0)
			if x > 4.25: continue
			floor_items.append({"p":Vector3(x,-.018,z),"s":Vector3(1.58,.12,.52),"c":[WALNUT,WALNUT_L,Color("603523")][(row+plank)%3]})
	_batch_boxes(floor_items,0.42)
	# A polished, broad walnut table; the exact top is y=1.00, with a bullnose edge.
	var top := _box(Vector3(0,.90,1.46),Vector3(6.48,.20,1.02),WALNUT_H,0.08,0,.06,false)
	top.material_override = _woodgrain()
	_box(Vector3(0,.782,1.46),Vector3(6.22,.12,.82),WALNUT,0.0,0,.035)
	_box(Vector3(0,.76,1.46),Vector3(6.34,.055,.90),GOLD,.72,0,.018)
	_box(Vector3(0,.715,1.46),Vector3(6.18,.055,.80),WALNUT_L,0.12,0,.03)
	for x in [-2.93,2.93]:
		for z in [1.07,1.85]:
			_box(Vector3(x,.38,z),Vector3(.17,.66,.17),WALNUT,0,0,.04)
			_box(Vector3(x,.68,z),Vector3(.23,.09,.23),GOLD,.55,0,.025)
	# Fine marquetry and delicate inlaid brass studs near the edge, clear of working space.
	var book_items:Array[Dictionary] = []
	var gilt_items:Array[Dictionary] = []
	for side in [-1.0,1.0]:
		_bar(Vector3(side*2.80,.999,.96),Vector3(side*2.80,.999,1.91),.009,Color("e2b466"),.72)
		for i in 6:
			_ellipsoid(Vector3(side*(2.60+i*.07),1.005,.94),Vector3(.022,.009,.022),GOLD,.76)
	# Rear wall panels and a substantial carved frame around the unfilled projection aperture.
	for x in [-4.25,-1.90,1.90,4.25]:
		_box(Vector3(x,2.35,-2.13),Vector3(.075,4.15,.16),WALNUT_L,0,0,.024)
		_box(Vector3(x+.045,2.35,-2.025),Vector3(.018,3.90,.018),GOLD,.62,0,.008)
	# screen opening x +/-1.62, y 1.068..2.892; keep the full interior untouched.
	var frame_z := -1.40
	for x in [-1.76,1.76]:
		_box(Vector3(x,1.98,frame_z),Vector3(.27,2.12,.20),WALNUT,0,0,.075)
		_box(Vector3(x,1.98,frame_z+.111),Vector3(.055,1.91,.018),GOLD,.74,0,.012)
	for y in [ .94,3.02 ]:
		_box(Vector3(0,y,frame_z),Vector3(3.78,.25,.20),WALNUT_L,0,0,.07)
		_box(Vector3(0,y,frame_z+.112),Vector3(3.38,.055,.018),GOLD,.78,0,.014)
	# Small rosette carvings at corners: carved rings and a copper center.
	for x in [-1.76,1.76]:
		for y in [.94,3.02]:
			_hoop(Vector3(x,y,-1.263),.061,.010,GOLD,.64)
			_ellipsoid(Vector3(x,y,-1.254),Vector3(.04,.04,.018),Color("bd6943"),.38)
	if low:
		_build_low_sides()
		_flush_static()
		return
	# Tall, fitted bookcases flank the aperture. Individual spines, gilt rules and shelf lips.
	for side in [-1.0,1.0]:
		var sx:float = side*2.57
		_box(Vector3(sx,2.25,-2.00),Vector3(1.35,3.45,.26),Color("263943"),0,0,.045)
		for edge in [-.63,.63]:
			_box(Vector3(sx+edge,2.25,-1.80),Vector3(.075,3.48,.23),WALNUT_L,0,0,.024)
		for shelf in range(4):
			var y := .87 + shelf*.86
			_box(Vector3(sx,y,-1.77),Vector3(1.30,.11,.36),WALNUT_H,0.04,0,.028)
			_box(Vector3(sx,y+.065,-1.57),Vector3(1.25,.035,.026),GOLD,.64,0,.008)
			var n := 6 if low else 7
			for i in n:
				var width := .115 + float((i*7+shelf*3)%4)*.018
				var xx:float = sx-.54 + i*.126
				var hh := .48 + float((i*11+shelf*5)%5)*.055
				var book_color:Color = [Color("375b61"),Color("803f35"),Color("c28544"),Color("302f4d"),Color("6f5636")][(i*3+shelf*2+int(side>0))%5]
				book_items.append({"p":Vector3(xx,y+.08+hh*.5,-1.91),"s":Vector3(width,hh,.23),"c":book_color})
				gilt_items.append({"p":Vector3(xx,y+.08+hh*.5,-1.778),"s":Vector3(width*.78,.018,.012),"c":GOLD})
				if i%3==0:
					gilt_items.append({"p":Vector3(xx,y+.16,-1.768),"s":Vector3(width*.62,.012,.012),"c":IVORY})
		# Decorative ceramic urn and a little leaf spray on the top of each case.
		_ellipsoid(Vector3(sx-.34,4.08,-1.79),Vector3(.28,.34,.23),Color("d5b47d"),.08)
		_ellipsoid(Vector3(sx-.34,4.25,-1.79),Vector3(.19,.12,.17),Color("315b61"),.06)
		for i in 4:
			var a := float(i)*1.57
			_bar(Vector3(sx-.34,4.28,-1.79),Vector3(sx-.34+cos(a)*.23,4.55+sin(a)*.04,-1.79),.018,Color("416348"))
			_ellipsoid(Vector3(sx-.34+cos(a)*.23,4.56+sin(a)*.04,-1.79),Vector3(.13,.065,.055),Color("66763d"))
	_batch_boxes(book_items,0.38)
	_batch_boxes(gilt_items,0.32)
	# Side arched windows and layered painterly autumn / alpine view beyond the timber mullions.
	var ridge_items:Array[Dictionary] = []
	var town_items:Array[Dictionary] = []
	for side in [-1.0,1.0]:
		var cx:float = side*3.93
		# deep inset, twilight glazing and landscape panels
		_box(Vector3(cx,2.38,-2.08),Vector3(1.63,2.87,.10),Color("293b55"),.08,0,.02)
		_box(Vector3(cx,2.35,-2.004),Vector3(1.43,2.61,.025),Color("344b69"),.05,.04,.006)
		# distant ridges and foothills layered in front of the blue glazed backing.
		for layer in 3:
			var base_y := .95 + layer*.29
			for peak in 3:
				var px:float = cx-.61+peak*.48 + .07*layer
				var py:float = base_y + .43 + .12*((peak*5+layer*3)%4)
				var col:Color = [Color("435578"),Color("384b59"),Color("24454b")][layer]
				ridge_items.append({"a":Vector3(px-.39,base_y,-1.986),"b":Vector3(px,py,-1.985),"c":Vector3(px+.39,base_y,-1.986),"color":col})
		# small warm town lights through the dusk.
		for i in 9:
			var xx:float = cx-.58 + fmod(float(i)*.137,.99)
			var yy:float = 1.05 + fmod(float(i)*.173,.45)
			town_items.append({"p":Vector3(xx,yy,-1.96),"s":Vector3(.035,.045,.018),"c":Color("efae64")})
		# Outer casing, central crossbars, and a gently rounded arch crown.
		for dx in [-.80,.80]:
			_box(Vector3(cx+dx,2.35,-1.90),Vector3(.14,2.95,.24),WALNUT_L,0,0,.045)
			_box(Vector3(cx+dx*.84,2.35,-1.755),Vector3(.026,2.75,.016),GOLD,.64,0,.006)
		for yy in [1.00,2.20,3.55]:
			_box(Vector3(cx,yy,-1.89),Vector3(1.72,.14,.22),WALNUT_L,0,0,.04)
		for dx in [-.27,.27]: _box(Vector3(cx+dx,2.35,-1.86),Vector3(.055,2.52,.14),WALNUT_H,0,0,.018)
		# Brass escutcheon above the window and a dark teal velvet reveal.
		_hoop(Vector3(cx,3.92,-1.80),.18,.022,GOLD,.72)
		_ellipsoid(Vector3(cx,3.92,-1.78),Vector3(.11,.11,.03),Color("bd6943"),.4)
	_batch_triangles(ridge_items)
	_batch_orbs(town_items,.7)
	# Art-nouveau ceiling cove and small pendant practicals, kept above actor silhouettes.
	_box(Vector3(0,4.88,-1.73),Vector3(9.25,.18,.48),WALNUT,0,0,.07)
	_box(Vector3(0,4.76,-1.53),Vector3(8.72,.055,.055),GOLD,.68,0,.018)
	for x in [-3.30,3.30]:
		_bar(Vector3(x,4.55,-1.71),Vector3(x,3.73,-1.71),.014,GOLD,.75)
		_ellipsoid(Vector3(x,3.66,-1.71),Vector3(.25,.17,.25),Color("e7a75b"),.18,.8)
		var bulb := _ellipsoid(Vector3(x,3.74,-1.71),Vector3(.11,.10,.11),IVORY,.02,1.2,false)
		lamp_glass.append(bulb)
		var l:OmniLight3D = kit.light(self,Vector3(x,3.61,-1.58),Color("ffb45f"),1.45 if not low else 1.15,4.8)
		practicals.append(l)
	# A restrained constellation of brass star screws in the upper plaster, outside projection.
	var star_items:Array[Dictionary] = []
	for i in 18:
		var x:float = -4.20 + float(i%9)*1.05
		var y:float = 3.50 + floor(float(i)/9.0)*.63
		if absf(x)<1.98: continue
		star_items.append({"p":Vector3(x,y,-2.155),"s":Vector3(.024,.024,.018),"c":GOLD})
	_batch_orbs(star_items,.3,.6)
	# A trailing amber-leaf vine breaks the severe symmetry near each high shelf edge.
	var vine_items:Array[Dictionary] = []
	for side in [-1.0,1.0]:
		for i in 6:
			var xx:float = side*(2.92 + .06*sin(float(i)*.8))
			var yy:float = 3.82 - float(i)*.19
			_bar(Vector3(side*2.91,4.02,-1.76),Vector3(xx,yy,-1.72),.014,Color("536c43"))
			vine_items.append({"p":Vector3(xx+side*.10,yy,-1.71),"s":Vector3(.17,.075,.052),"c":Color("73884b" if i%2 else "bd7548")})
	_batch_orbs(vine_items,.76)
	# Deep side returns with framed botanical art; kept beyond the projection and actor corridor.
	var wall_leaf_items:Array[Dictionary] = []
	for side in [-1.0,1.0]:
		var ax:float = side*4.45
		_box(Vector3(ax,2.25,-1.92),Vector3(.42,3.35,.13),Color("b49770"),.04,0,.03)
		_box(Vector3(ax,2.25,-1.83),Vector3(.34,3.22,.05),Color("36505b"),.08,0,.018)
		for k in 5:
			var yy := 1.05 + k*.47
			_bar(Vector3(ax,yy,-1.79),Vector3(ax+side*.13,yy+.22,-1.78),.018,Color("79905d"))
			wall_leaf_items.append({"p":Vector3(ax+side*.12,yy+.23,-1.77),"s":Vector3(.14,.07,.04),"c":Color("d28855" if k%2 else "738347")})
	_batch_orbs(wall_leaf_items,.75)
	_flush_static()

func _flush_static() -> void:
	if _static_mesh_rows.is_empty(): return
	var groups: Dictionary = {}
	for row in _static_mesh_rows:
		var color: Color = row.color
		var metal: float = row.metal
		var glow: float = row.glow
		var color_key := color.to_html(true)
		var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if color.a < .999 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var cell := Vector3i(floori(row.transform.origin.x / STATIC_CLUSTER.x), floori(row.transform.origin.y / STATIC_CLUSTER.y), floori(row.transform.origin.z / STATIC_CLUSTER.z))
		var cluster_origin := Vector3(cell.x * STATIC_CLUSTER.x, cell.y * STATIC_CLUSTER.y, cell.z * STATIC_CLUSTER.z)
		var key := "%d,%d,%d/%s/%.4f/%.4f/shadow-%d" % [cell.x, cell.y, cell.z, color_key, metal, glow, shadow_mode]
		if not groups.has(key):
			groups[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array(), "indices": PackedInt32Array(), "color": color, "metal": metal, "glow": glow, "shadow": shadow_mode, "origin": cluster_origin}
		var group: Dictionary = groups[key]
		var source: Mesh = row.mesh
		var transform: Transform3D = row.transform
		transform.origin -= cluster_origin
		for surface_index in source.get_surface_count():
			var arrays: Array = source.surface_get_arrays(surface_index)
			var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var source_normals := PackedVector3Array()
			var source_uvs := PackedVector2Array()
			var source_indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: source_normals = arrays[Mesh.ARRAY_NORMAL]
			if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array: source_uvs = arrays[Mesh.ARRAY_TEX_UV]
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: source_indices = arrays[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = group.vertices
			var normals: PackedVector3Array = group.normals
			var uvs: PackedVector2Array = group.uvs
			var indices: PackedInt32Array = group.indices
			var offset := vertices.size()
			var normal_basis := transform.basis.inverse().transposed()
			for vertex_index in source_vertices.size():
				vertices.append(transform * source_vertices[vertex_index])
				if vertex_index < source_normals.size(): normals.append((normal_basis * source_normals[vertex_index]).normalized())
				else: normals.append(Vector3.UP)
				if vertex_index < source_uvs.size(): uvs.append(source_uvs[vertex_index])
				else: uvs.append(Vector2.ZERO)
			if source_indices.is_empty():
				for vertex_index in source_vertices.size(): indices.append(offset + vertex_index)
			else:
				for source_index in source_indices: indices.append(offset + source_index)
			group.vertices = vertices
			group.normals = normals
			group.uvs = uvs
			group.indices = indices
		groups[key] = group
	var total_vertices := 0
	for key in groups:
		var group: Dictionary = groups[key]
		var merged := ArrayMesh.new()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group.vertices
		arrays[Mesh.ARRAY_NORMAL] = group.normals
		arrays[Mesh.ARRAY_TEX_UV] = group.uvs
		arrays[Mesh.ARRAY_INDEX] = group.indices
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		merged.surface_set_material(merged.get_surface_count() - 1, kit.mat(group.color, float(group.metal), float(group.glow)))
		var instance := MeshInstance3D.new()
		instance.name = "Merged Salon Cluster " + str(key)
		instance.mesh = merged
		instance.position = group.origin
		instance.cast_shadow = int(group.shadow)
		add_child(instance)
		total_vertices += merged.surface_get_array_len(0)
	batch_stats.queued_instances = _static_mesh_rows.size()
	batch_stats.material_groups = groups.size()
	batch_stats.saved_draw_surfaces = maxi(0, _static_mesh_rows.size() - groups.size())
	batch_stats.merged_vertices = total_vertices
	_static_mesh_rows.clear()

func _build_low_sides() -> void:
	var compact_books:Array[Dictionary] = []
	for side in [-1.0,1.0]:
		var sx:float = side*2.57
		_box(Vector3(sx,2.22,-2.00),Vector3(1.30,3.35,.24),Color("263943"),0,0,.035)
		for y in [.98,1.90,2.82,3.70]:
			_box(Vector3(sx,y,-1.78),Vector3(1.27,.10,.32),WALNUT_H,0,0,.025)
			for i in 4:
				var xx:float = sx-.42+i*.28
				compact_books.append({"p":Vector3(xx,y+.23,-1.90),"s":Vector3(.18,.36,.22),"c":[Color("375b61"),Color("803f35"),Color("c28544"),Color("302f4d")][(i+int(side>0))%4]})
		var cx:float = side*3.93
		_box(Vector3(cx,2.35,-2.08),Vector3(1.58,2.85,.10),Color("344b69"),.05,0,.02)
		for dx in [-.76,.76]:
			_box(Vector3(cx+dx,2.35,-1.89),Vector3(.13,2.94,.22),WALNUT_L,0,0,.035)
		for y in [1.00,2.20,3.55]:
			_box(Vector3(cx,y,-1.88),Vector3(1.68,.13,.21),WALNUT_L,0,0,.035)
		for dx in [-.27,.27]: _box(Vector3(cx+dx,2.35,-1.86),Vector3(.05,2.50,.12),WALNUT_H,0,0,.015)
		_hoop(Vector3(cx,3.92,-1.80),.15,.018,GOLD,.65)
	_batch_boxes(compact_books,.43)
	_box(Vector3(0,4.84,-1.73),Vector3(9.1,.16,.42),WALNUT,0,0,.06)
	for x in [-3.30,3.30]:
		_bar(Vector3(x,4.60,-1.71),Vector3(x,3.73,-1.71),.012,GOLD,.7)
		_ellipsoid(Vector3(x,3.66,-1.71),Vector3(.21,.14,.21),Color("e7a75b"),.15,.65)
		var bulb := _ellipsoid(Vector3(x,3.73,-1.71),Vector3(.10,.09,.10),IVORY,.02,1.0,false)
		lamp_glass.append(bulb)
		var l:OmniLight3D = kit.light(self,Vector3(x,3.61,-1.58),Color("ffb45f"),1.1,4.0)
		practicals.append(l)

func _batch_triangles(items:Array[Dictionary]) -> void:
	if items.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for row in items:
		var color:Color = row.color
		for p:Vector3 in [row.a,row.b,row.c]:
			vertices.append(p)
			normals.append(Vector3.FORWARD)
			colors.append(color)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.roughness = .9
	piece.material_override = material
	add_child(piece)

func _batch_orbs(items:Array[Dictionary],rough:float,metal:=0.0) -> void:
	if items.is_empty(): return
	var shape := SphereMesh.new()
	shape.radius = .5
	shape.height = 1.0
	shape.radial_segments = 12 if low else 18
	shape.rings = 6 if low else 10
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.albedo_color = Color.WHITE
	surface.roughness = rough
	surface.metallic = metal
	shape.material = surface
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = shape
	multi.instance_count = items.size()
	for i in items.size():
		var row:Dictionary = items[i]
		var size:Vector3 = row.s
		multi.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(size),row.p))
		multi.set_instance_color(i,row.c)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)

func _batch_boxes(items:Array[Dictionary],rough:float) -> void:
	if items.is_empty(): return
	var shape := BoxMesh.new()
	shape.size = Vector3.ONE
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.albedo_color = Color.WHITE
	surface.roughness = rough
	surface.metallic = 0.10 if rough < .35 else 0.0
	shape.material = surface
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = shape
	multi.instance_count = items.size()
	for i in items.size():
		var row:Dictionary = items[i]
		var size:Vector3 = row.s
		multi.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(size),row.p))
		multi.set_instance_color(i,row.c)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)
