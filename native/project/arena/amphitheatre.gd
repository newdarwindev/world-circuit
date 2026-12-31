extends Node3D
## Sculpted rear and end galleries for the Windowball soundstage.
## Every mesh remains behind the glazed court or beyond its side rails.

const CROWD_SHADER := preload("res://arena/amphitheatre-crowd.gdshader")
const FABRIC_SHADER := preload("res://arena/amphitheatre-fabric.gdshader")
const SIDES: Array[float] = [-1.0, 1.0]

var kit
var _low := false
var _venue := -1
var _crowd_material: ShaderMaterial
var _fabric_material: ShaderMaterial
var _celebration := 0.0
var _clock := 0.0
var _draws := 0
var _triangles := 0
var _rng := RandomNumberGenerator.new()

var _stone := Color("37293e")
var _seat := Color("623e59")
var _gold := Color("edc47e")
var _ivory := Color("f6dfad")
var _accent := Color("6fada2")
var _deep := Color("241d32")


func setup(host: Node, low: bool) -> void:
	kit = host
	_low = low
	_build(0)


func advance(t: float, venue: int, celebration: float) -> void:
	_clock = t
	_celebration = clampf(celebration, 0.0, 1.0)
	var next_venue := posmod(venue, 3)
	if next_venue != _venue:
		_build(next_venue)
	if _crowd_material:
		_crowd_material.set_shader_parameter("amphitheatre_clock", _clock)
		_crowd_material.set_shader_parameter("amphitheatre_celebration", _celebration)
		_crowd_material.set_shader_parameter("amphitheatre_reduced", _low)
	if _fabric_material:
		_fabric_material.set_shader_parameter("amphitheatre_clock", _clock)
		_fabric_material.set_shader_parameter("amphitheatre_celebration", _celebration)
		_fabric_material.set_shader_parameter("amphitheatre_reduced", _low)


func _palette(index: int) -> void:
	match index:
		0:
			_stone = Color("38283f")
			_seat = Color("71435a")
			_gold = Color("f0c676")
			_ivory = Color("ffe7bd")
			_accent = Color("79b3a8")
			_deep = Color("211a31")
		1:
			_stone = Color("263b41")
			_seat = Color("36616a")
			_gold = Color("f2c77f")
			_ivory = Color("ffe4c2")
			_accent = Color("e89073")
			_deep = Color("19282e")
		_:
			_stone = Color("302b50")
			_seat = Color("5a4b7d")
			_gold = Color("e8c58e")
			_ivory = Color("e8ddff")
			_accent = Color("94cdd2")
			_deep = Color("201d3b")


func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _vertex(st: SurfaceTool, point: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(point)


func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_vertex(st,a,color)
	_vertex(st,b,color)
	_vertex(st,c,color)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(st,a,b,c,color)
	_triangle(st,a,c,d,color)


func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color, facets := true) -> void:
	var h := size*.5
	var p := [center+Vector3(-h.x,-h.y,-h.z),center+Vector3(h.x,-h.y,-h.z),center+Vector3(h.x,h.y,-h.z),center+Vector3(-h.x,h.y,-h.z),center+Vector3(-h.x,-h.y,h.z),center+Vector3(h.x,-h.y,h.z),center+Vector3(h.x,h.y,h.z),center+Vector3(-h.x,h.y,h.z)]
	var c0 := color.darkened(.11 if facets else .03)
	var c1 := color.lightened(.05 if facets else .02)
	_quad(st,p[0],p[3],p[2],p[1],c0)
	_quad(st,p[4],p[5],p[6],p[7],c1)
	_quad(st,p[0],p[1],p[5],p[4],color.darkened(.07))
	_quad(st,p[3],p[7],p[6],p[2],color.lightened(.07))
	_quad(st,p[0],p[4],p[7],p[3],c0)
	_quad(st,p[1],p[2],p[6],p[5],c1)


func _beam(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, sides := 8) -> void:
	var axis := (b-a).normalized()
	if axis.length_squared()<.00001:return
	var seed := Vector3.UP if absf(axis.dot(Vector3.UP))<.9 else Vector3.RIGHT
	var u := axis.cross(seed).normalized()
	var v := axis.cross(u).normalized()
	for i in sides:
		var a0 := TAU*float(i)/float(sides)
		var a1 := TAU*float(i+1)/float(sides)
		var r0 := u*cos(a0)*radius+v*sin(a0)*radius
		var r1 := u*cos(a1)*radius+v*sin(a1)*radius
		var shade := color.lightened(.07 if i%3==0 else 0.0)
		_quad(st,a+r0,a+r1,b+r1,b+r0,shade)
		_triangle(st,a,a+r1,a+r0,color.darkened(.1))
		_triangle(st,b,b+r0,b+r1,color.lightened(.04))


func _ellipsoid(st: SurfaceTool, center: Vector3, radius: Vector3, color: Color, segments := 7, rings := 5) -> void:
	for y in rings:
		var v0 := PI*float(y)/float(rings)
		var v1 := PI*float(y+1)/float(rings)
		for x in segments:
			var u0 := TAU*float(x)/float(segments)
			var u1 := TAU*float(x+1)/float(segments)
			var a := center+Vector3(sin(v0)*cos(u0)*radius.x,cos(v0)*radius.y,sin(v0)*sin(u0)*radius.z)
			var b := center+Vector3(sin(v0)*cos(u1)*radius.x,cos(v0)*radius.y,sin(v0)*sin(u1)*radius.z)
			var c := center+Vector3(sin(v1)*cos(u1)*radius.x,cos(v1)*radius.y,sin(v1)*sin(u1)*radius.z)
			var d := center+Vector3(sin(v1)*cos(u0)*radius.x,cos(v1)*radius.y,sin(v1)*sin(u0)*radius.z)
			_quad(st,a,b,c,d,color.lightened(.035 if (x+y)%3==0 else 0.0))


func _mesh_node(label: String, st: SurfaceTool, shader_material: ShaderMaterial = null, roughness := .56, metallic := .12) -> MeshInstance3D:
	st.generate_normals()
	var mesh := st.commit()
	var mat: Material = shader_material
	if mat == null:
		var pbr := StandardMaterial3D.new()
		pbr.resource_name = "Amphitheatre · " + label
		pbr.vertex_color_use_as_albedo = true
		pbr.vertex_color_is_srgb = true
		pbr.roughness = roughness
		pbr.metallic = metallic
		pbr.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat = pbr
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	_draws += 1
	if mesh.get_surface_count()>0:
		var arrays := mesh.surface_get_arrays(0)
		_triangles += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()/3
	return node


func _build(venue: int) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_venue = venue
	_palette(venue)
	_draws = 0
	_triangles = 0
	_rng.seed = 83931 + venue*913 + int(_low)*391
	_crowd_material = ShaderMaterial.new()
	_crowd_material.shader = CROWD_SHADER
	_fabric_material = ShaderMaterial.new()
	_fabric_material.shader = FABRIC_SHADER
	_crowd_material.set_shader_parameter("amphitheatre_clock",_clock)
	_crowd_material.set_shader_parameter("amphitheatre_celebration",_celebration)
	_crowd_material.set_shader_parameter("amphitheatre_reduced",_low)
	_fabric_material.set_shader_parameter("amphitheatre_clock",_clock)
	_fabric_material.set_shader_parameter("amphitheatre_celebration",_celebration)
	_fabric_material.set_shader_parameter("amphitheatre_reduced",_low)
	_fabric_material.set_shader_parameter("amphitheatre_tint",_accent)
	_build_architecture()
	_build_seats()
	_build_crowd()
	_build_velarium()
	_build_ornaments()
	set_meta("draws",_draws)
	set_meta("triangles",_triangles)
	set_meta("venue",_venue)
	set_meta("low",_low)


func _build_architecture() -> void:
	var st := _tool()
	# Low retaining courses and corner bastions remain behind/outboard of court.
	_box(st,Vector3(0,.36,-4.26),Vector3(19.2,.72,.46),_deep)
	_box(st,Vector3(0,.79,-4.08),Vector3(19.15,.09,.16),_gold)
	for side: float in SIDES:
		_box(st,Vector3(side*10.34,.40,-7.1),Vector3(.55,.80,6.1),_deep)
		_box(st,Vector3(side*10.05,.83,-7.1),Vector3(.16,.11,6.2),_gold)
		for side_pier in 5 if _low else 8:
			var z := -4.48-float(side_pier)*.92
			var h := 1.12+float(side_pier%3)*.10
			_box(st,Vector3(side*(10.44+float(side_pier%2)*.44),h*.5,z),Vector3(.33,h,.26),_stone)
			_box(st,Vector3(side*(10.44+float(side_pier%2)*.44),h+.02,z),Vector3(.37,.07,.30),_gold.darkened(.13))
	# A rear gallery of tall faceted piers with shallow, sculpted arches.
	var arch_count := 6 if _low else 10
	for arch_idx in arch_count+1:
		var x := lerpf(-9.5,9.5,float(arch_idx)/float(arch_count))
		var z := -10.42
		var height := 4.80 + .26*cos(x*.42)
		_box(st,Vector3(x,2.10,z),Vector3(.28,4.20,.52),_stone)
		_box(st,Vector3(x,4.30,z+.12),Vector3(.39,.12,.62),_gold.darkened(.17))
		if arch_idx<arch_count:
			var x2 := lerpf(-9.5,9.5,float(arch_idx+1)/float(arch_count))
			for segment in 8 if _low else 12:
				var u0 := float(segment)/float(8 if _low else 12)
				var u1 := float(segment+1)/float(8 if _low else 12)
				var px0 := lerpf(x,x2,u0)
				var px1 := lerpf(x,x2,u1)
				var py0 := height+.42*sin(PI*u0)
				var py1 := height+.42*sin(PI*u1)
				_beam(st,Vector3(px0,py0,z),Vector3(px1,py1,z),.095,_stone.darkened(.05),7)
		# Layered crown band catches the warm stage key.
		_box(st,Vector3(x,height+.52,z),Vector3(.52,.15,.72),_gold.darkened(.10))
	# A high, broken cornice and distant skyline make the bowl feel enormous.
	for tower_idx in 12 if _low else 22:
		var x := lerpf(-13.6,13.6,float(tower_idx)/float(11 if _low else 21))
		var tower_h := .45+float((tower_idx*7)%5)*.22
		var z := -13.18
		_box(st,Vector3(x,4.72+tower_h*.5,z),Vector3(.54+float(tower_idx%3)*.14,tower_h,.50),_stone.darkened(.09 if tower_idx%2==0 else 0.0))
		_box(st,Vector3(x,4.72+tower_h,z),Vector3(.65,.09,.58),_accent.darkened(.23),false)
	_mesh_node("Rear arcade and outer bastions",st,null,.59,.26)


func _build_seats() -> void:
	var st := _tool()
	var rows := 5 if _low else 8
	var seats_per_row := 28 if _low else 44
	for row in rows:
		var y := .94+float(row)*.39
		var row_back := -4.22-float(row)*.55
		for i in seats_per_row:
			var x := lerpf(-9.35,9.35,float(i)/float(seats_per_row-1))
			var curve := pow(absf(x)/9.35,2.0)*.92
			var z := row_back-curve
			var shade := _seat.darkened(.05 if row%2==0 else .15)
			# Deep sculpted seat cushion, curved fascia and gold edge bead.
			_box(st,Vector3(x,y,z-.18),Vector3(.36,.17,.42),shade,false)
			_box(st,Vector3(x,y+.13,z+.035),Vector3(.36,.13,.12),shade.lightened(.08),true)
			_box(st,Vector3(x,y-.11,z+.044),Vector3(.31,.027,.034),_gold.darkened(.16),false)
	# Side galleries wrap the two ends but remain wholly beyond x=9.9.
	for side: float in SIDES:
		for side_row in 5 if _low else 8:
			var x := side*(10.28+float(side_row)*.47)
			var y := .94+float(side_row)*.39
			for side_seat in 6 if _low else 12:
				var z := lerpf(-4.55,-10.85,float(side_seat)/float(5 if _low else 11))
				_box(st,Vector3(x,y,z),Vector3(.42,.17,.35),_seat.darkened(.06 if (side_row+side_seat)%2==0 else .15),false)
				_box(st,Vector3(x-side*.22,y+.12,z),Vector3(.10,.12,.34),_seat.lightened(.04),false)
	_mesh_node("Velvet horseshoe seating",st,null,.83,.04)


func _build_crowd() -> void:
	var bodies := _tool()
	var heads := _tool()
	var rows := 5 if _low else 8
	var seat_count := 28 if _low else 44
	var fill_rate := .58 if _low else .70
	var wardrobe := [Color("d8a369"),Color("e8c88f"),Color("78a9a1"),Color("bb7890"),Color("8c8bb6"),Color("d8835d"),Color("dee0c7")]
	for row in rows:
		var y := 1.03+float(row)*.39
		var row_back := -4.22-float(row)*.55
		for i in seat_count:
			if _rng.randf()>fill_rate:continue
			var x := lerpf(-9.35,9.35,float(i)/float(seat_count-1))
			var z := row_back-pow(absf(x)/9.35,2.0)*.92-.18
			_add_spectator(bodies,heads,Vector3(x,y,z),wardrobe[_rng.randi_range(0,wardrobe.size()-1)],_low)
		for side: float in SIDES:
			var count := 6 if _low else 12
			for side_seat_index in count:
				if _rng.randf()>.68:continue
				var z := lerpf(-4.55,-10.85,float(side_seat_index)/float(count-1))
				var x := side*(10.28+float(row)*.47)
				_add_spectator(bodies,heads,Vector3(x,.99+float(row)*.39,z),wardrobe[_rng.randi_range(0,wardrobe.size()-1)],_low,true)
	_mesh_node("Living crowd silhouettes",bodies,_crowd_material,.72,.03)
	_mesh_node("Crowd and lantern crowns",heads,_crowd_material,.58,.10)


func _add_spectator(bodies: SurfaceTool, heads: SurfaceTool, seat: Vector3, cloth: Color, low: bool, side_view := false) -> void:
	var toward := -1.0 if side_view else 1.0
	var torso := seat+Vector3(0,.29,0)
	_ellipsoid(bodies,torso,Vector3(.13,.22,.12),cloth,5,4)
	var shoulder := torso+Vector3(0,.10,toward*.025)
	_ellipsoid(bodies,shoulder,Vector3(.20,.105,.11),cloth.lightened(.08),5,4)
	var head_color := Color("e3b88b").lerp(Color("8b5c48"),_rng.randf()*.52)
	var head_center := seat+Vector3(0,.60,toward*.025)
	_ellipsoid(heads,head_center,Vector3(.115,.128,.11),head_color,5 if low else 6,4)
	# A hair/cap facet adds silhouette variety without individual draw calls.
	var cap := cloth.darkened(.22) if _rng.randf()<.58 else _gold
	_ellipsoid(heads,head_center+Vector3(0,.078,-.004),Vector3(.119,.055,.113),cap,5 if low else 6,3)


func _build_velarium() -> void:
	var st := _tool()
	var panels := 4 if _low else 7
	# Suspended fabric pennants sit behind the upper gallery; no cloth crosses play.
	for i in panels:
		var x0 := lerpf(-9.0,8.5,float(i)/float(panels))
		var x1 := x0+1.22
		var z := -10.72
		var y_top := 5.62+sin(float(i)*.78)*.12
		var y_bottom := 4.22
		var color := _seat.lightened(.10 if i%2==0 else .0)
		var points := 7 if _low else 11
		for j in points:
			var u0 := float(j)/float(points-1)
			var u1 := float(j+1)/float(points-1)
			if j==points-1:continue
			var xa := lerpf(x0,x1,u0)
			var xb := lerpf(x0,x1,u1)
			var sag_a := sin(PI*u0)*.11
			var sag_b := sin(PI*u1)*.11
			var top_a := Vector3(xa,y_top-sag_a,z)
			var top_b := Vector3(xb,y_top-sag_b,z)
			var low_a := Vector3(xa,y_bottom+sag_a*.55,z+.06)
			var low_b := Vector3(xb,y_bottom+sag_b*.55,z+.06)
			var tint := color.lightened(.12 if j%3==0 else 0.0)
			_quad(st,top_a,top_b,low_b,low_a,tint)
		# pointed swallowtail hem
		_triangle(st,Vector3(x0,y_bottom,z+.06),Vector3(x1,y_bottom,z+.06),Vector3((x0+x1)*.5,y_bottom-.36,z+.06),color.darkened(.12))
	var material := _fabric_material
	material.set_shader_parameter("amphitheatre_tint",_accent)
	_mesh_node("Sunset velarium pennants",st,material,.64,.07)


func _build_ornaments() -> void:
	var st := _tool()
	# Central abstract sun medallion and finely spaced galleries of warm points.
	var center := Vector3(0,5.28,-10.98)
	for ray_idx in 32 if _low else 56:
		var count := 32 if _low else 56
		var angle := TAU*float(ray_idx)/float(count)
		var inner := .69 if ray_idx%2==0 else .83
		var outer := 1.15 if ray_idx%2==0 else .90
		var a := center+Vector3(cos(angle)*inner,sin(angle)*inner,0)
		var b := center+Vector3(cos(angle)*outer,sin(angle)*outer,0)
		_beam(st,a,b,.035 if not _low else .045,_gold,5)
	for ring_idx in 2:
		var radius := .62+float(ring_idx)*.55
		var segments := 42 if _low else 72
		for segment_idx in segments:
			var a0 := TAU*float(segment_idx)/float(segments)
			var a1 := TAU*float(segment_idx+1)/float(segments)
			var p0 := center+Vector3(cos(a0)*radius,sin(a0)*radius,0)
			var p1 := center+Vector3(cos(a1)*radius,sin(a1)*radius,0)
			_beam(st,p0,p1,.022,_accent if ring_idx==0 else _gold.darkened(.08),5)
	# Tall lantern pins in a repeating rhythm along the side galleries.
	for side: float in SIDES:
		for light_idx in 7 if _low else 13:
			var z := lerpf(-4.65,-11.1,float(light_idx)/float(6 if _low else 12))
			var x := side*10.02
			var point := Vector3(x,1.48,z)
			_beam(st,point+Vector3(0,-.38,0),point+Vector3(0,.30,0),.025,_gold,6)
			_ellipsoid(st,point+Vector3(0,.40,0),Vector3(.105,.15,.105),_ivory,7 if not _low else 5,5 if not _low else 4)
	_mesh_node("Gilt sunburst and aisle lights",st,null,.34,.68)

