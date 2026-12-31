extends Node3D
## A restrained, physical hardwood proscenium around the plinth board.
## Call configure() after adding this node under the rotating deck.

const OUTER_EXTRA := .39
const INNER_CLEARANCE := .16

var _extent := Vector2.ZERO
var _accent := Color("d6a35f")
var _low := false


func configure(extent: Vector2, accent: Color, low: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_extent = extent
	_accent = accent
	_low = low
	if not extent.is_finite() or extent.x <= 0.0 or extent.y <= 0.0:
		return
	_build()


func _build() -> void:
	var hx := _extent.x * .5
	var hy := _extent.y * .5
	var ox := hx + OUTER_EXTRA
	var oy := hy + OUTER_EXTRA
	var ix := hx + INNER_CLEARANCE
	var iy := hy + INNER_CLEARANCE
	var wood := _material("Cabinet · hand-rubbed walnut", Color("442b28"), .32, .16)
	var veneer := _material("Cabinet · figured amber veneer", Color("99603c"), .34, .12)
	var brass := _material("Cabinet · brushed brass chamfer", _accent.lightened(.08), .27, .72)
	var enamel := _material("Cabinet · inset midnight enamel", Color("112b3a").lerp(_accent.darkened(.55), .18), .23, .42)
	var perforation := _material("Cabinet · smoked perforated bronze", Color("241e22"), .44, .55)
	var jewels := _material("Cabinet · practical jewel lamps", _accent.lightened(.28), .19, .48)
	var rivets := _material("Cabinet · polished pin heads", Color("e1bd7a").lerp(_accent, .24), .22, .74)

	_add_rounded_ring("Layered hardwood shell", ox, oy, .12, ix, iy, .012, -.068, -.195, .024, 10, wood)
	_add_rounded_ring("Outer veneer bead", ox-.035, oy-.035, .105, ox-.064, oy-.064, .086, -.031, -.053, .006, 8, veneer)
	_add_rounded_ring("Inner brass hairline", ix+.025, iy+.025, .086, ix+.009, iy+.009, .077, -.025, -.045, .0035, 8, brass)
	_add_enamel_insets(hx, hy, enamel)
	_add_perforations(hx, hy, perforation, _low)
	_add_jewels(hx, hy, jewels, _low)
	if not _low:
		_add_rivets(hx, hy, rivets, _low)
	set_meta("proscenium_extent", _extent)
	set_meta("proscenium_inner_extra", INNER_CLEARANCE)
	set_meta("proscenium_outer_extra", OUTER_EXTRA)
	set_meta("proscenium_draws", find_children("*", "MeshInstance3D", true, false).size())
	set_meta("proscenium_lite", _low)


func _material(label: String, color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = label
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _mesh(label: String, surface: SurfaceTool, material: Material) -> MeshInstance3D:
	surface.generate_normals()
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = surface.commit()
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item


func _rounded_points(hx: float, hy: float, radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	var centers := [Vector2(hx-radius,hy-radius), Vector2(-hx+radius,hy-radius),
		Vector2(-hx+radius,-hy+radius), Vector2(hx-radius,-hy+radius)]
	var starts := [0.0, 90.0, 180.0, 270.0]
	for corner in 4:
		for step in range(segments+1):
			var angle := deg_to_rad(starts[corner] + 90.0 * float(step) / float(segments))
			points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * radius)
	return points


func _add_rounded_ring(label: String, ox: float, oy: float, oradius: float,
		ix: float, iy: float, iradius: float, front_z: float, back_z: float,
		bevel: float, segments: int, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zlayers := [front_z, front_z-bevel, back_z+bevel, back_z]
	var outer_insets := [bevel, 0.0, 0.0, bevel]
	var inner_expands := [bevel, 0.0, 0.0, bevel]
	var outer_layers: Array = []
	var inner_layers: Array = []
	for layer in 4:
		outer_layers.append(_rounded_points(ox-outer_insets[layer], oy-outer_insets[layer], maxf(.01,oradius-outer_insets[layer]), segments))
		inner_layers.append(_rounded_points(ix+inner_expands[layer], iy+inner_expands[layer], maxf(.008,iradius+inner_expands[layer]), segments))
	var count: int = outer_layers[0].size()
	# Chamfered outside and inside walls, physically joined through the full depth.
	for layer in 3:
		for i in count:
			var j := (i+1)%count
			_append_quad(st, Vector3(outer_layers[layer][i].x,outer_layers[layer][i].y,zlayers[layer]),
				Vector3(outer_layers[layer][j].x,outer_layers[layer][j].y,zlayers[layer]),
				Vector3(outer_layers[layer+1][j].x,outer_layers[layer+1][j].y,zlayers[layer+1]),
				Vector3(outer_layers[layer+1][i].x,outer_layers[layer+1][i].y,zlayers[layer+1]))
			_append_quad(st, Vector3(inner_layers[layer][j].x,inner_layers[layer][j].y,zlayers[layer]),
				Vector3(inner_layers[layer][i].x,inner_layers[layer][i].y,zlayers[layer]),
				Vector3(inner_layers[layer+1][i].x,inner_layers[layer+1][i].y,zlayers[layer+1]),
				Vector3(inner_layers[layer+1][j].x,inner_layers[layer+1][j].y,zlayers[layer+1]))
	# Front and back annular faces.
	for i in count:
		var j := (i+1)%count
		_append_quad(st, Vector3(outer_layers[0][i].x,outer_layers[0][i].y,zlayers[0]),
			Vector3(outer_layers[0][j].x,outer_layers[0][j].y,zlayers[0]),
			Vector3(inner_layers[0][j].x,inner_layers[0][j].y,zlayers[0]),
			Vector3(inner_layers[0][i].x,inner_layers[0][i].y,zlayers[0]))
		_append_quad(st, Vector3(inner_layers[3][i].x,inner_layers[3][i].y,zlayers[3]),
			Vector3(inner_layers[3][j].x,inner_layers[3][j].y,zlayers[3]),
			Vector3(outer_layers[3][j].x,outer_layers[3][j].y,zlayers[3]),
			Vector3(outer_layers[3][i].x,outer_layers[3][i].y,zlayers[3]))
	_mesh(label, st, material)


func _append_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)


func _add_enamel_insets(hx: float, hy: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var panel_z := -.020
	var panel_depth := .028
	# Four separate inset enamel pads sit wholly outside the game and gauge rings.
	for sign in [-1.0, 1.0]:
		_append_beveled_box(st, Vector3(0.0,sign*(hy+.265),panel_z-panel_depth*.5),
			Vector3(maxf(.25,2.0*(hx+.23)),.064,panel_depth), .012)
		_append_beveled_box(st, Vector3(sign*(hx+.265),0.0,panel_z-panel_depth*.5),
			Vector3(.064,maxf(.25,2.0*(hy+.23)),panel_depth), .012)
	_mesh("Inset enamel rails",st,material)


func _add_perforations(hx: float, hy: float, material: Material, low: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 5 if low else 11
	var holes := 7 if low else 17
	for side in [-1.0,1.0]:
		for i in holes:
			var x := lerpf(-hx*.78,hx*.78,float(i)/float(maxi(1,holes-1)))
			_append_capsule(st,Vector3(x,side*(hy+.265),-.010),.026,.008)
		# End-grain vent slots on each side cheek.
		for i in count:
			var y := lerpf(-hy*.58,hy*.58,float(i)/float(maxi(1,count-1)))
			_append_capsule(st,Vector3(side*(hx+.265),y,-.010),.018,.006)
	_mesh("Perforated bronze grilles",st,material)


func _append_capsule(st: SurfaceTool, center: Vector3, half_length: float, half_width: float) -> void:
	var points := PackedVector2Array()
	for i in 5:
		var a := -PI*.5 + PI*float(i)/4.0
		points.append(Vector2(half_length-half_width + cos(a)*half_width, sin(a)*half_width))
	for i in 5:
		var a := PI*.5 + PI*float(i)/4.0
		points.append(Vector2(-half_length+half_width + cos(a)*half_width, sin(a)*half_width))
	for i in points.size():
		var j := (i+1)%points.size()
		st.add_vertex(Vector3(center.x+points[i].x,center.y+points[i].y,center.z))
		st.add_vertex(Vector3(center.x+points[j].x,center.y+points[j].y,center.z))
		st.add_vertex(Vector3(center.x,center.y,center.z))


func _add_jewels(hx: float, hy: float, material: Material, low: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := .042 if low else .051
	var samples := 8 if low else 12
	for xsign in [-1.0,1.0]:
		for ysign in [-1.0,1.0]:
			var center := Vector3(xsign*(hx+.265),ysign*(hy+.265),-.050)
			_append_sphere(st,center,radius,.44,samples)
	_mesh("Practical jewel lamps",st,material)


func _add_rivets(hx: float, hy: float, material: Material, low: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := .018 if low else .022
	var stride := 8 if low else 5
	for sign in [-1.0,1.0]:
		for i in range(3,12,stride):
			var x := lerpf(-hx*.74,hx*.74,float(i)/15.0)
			_append_sphere(st,Vector3(x,sign*(hy+.265),-.036),radius,.22,8)
			var y := lerpf(-hy*.55,hy*.55,float(i)/15.0)
			_append_sphere(st,Vector3(sign*(hx+.265),y,-.036),radius,.22,8)
	_mesh("Hand-set brass pins",st,material)


func _append_beveled_box(st: SurfaceTool, center: Vector3, dims: Vector3, bevel: float) -> void:
	var hx := dims.x*.5
	var hy := dims.y*.5
	var hz := dims.z*.5
	var rings: Array = []
	var zlevels := [-hz,-hz+bevel,hz-bevel,hz]
	var inset := [bevel,0.0,0.0,bevel]
	for layer in 4:
		var b:float=inset[layer]
		var local := [Vector2(-hx+b,-hy),Vector2(hx-b,-hy),Vector2(hx,-hy+b),Vector2(hx,hy-b),
			Vector2(hx-b,hy),Vector2(-hx+b,hy),Vector2(-hx,hy-b),Vector2(-hx,-hy+b)]
		var ring:Array=[]
		for point in local: ring.append(center+Vector3(point.x,point.y,zlevels[layer]))
		rings.append(ring)
	for layer in 3:
		for i in 8:
			var j:=(i+1)%8
			_append_quad(st,rings[layer][i],rings[layer][j],rings[layer+1][j],rings[layer+1][i])
	for i in 8:
		var j := (i+1)%8
		st.add_vertex(center+Vector3(0.0,0.0,zlevels[0]))
		st.add_vertex(rings[0][j])
		st.add_vertex(rings[0][i])
		st.add_vertex(center+Vector3(0.0,0.0,zlevels[3]))
		st.add_vertex(rings[3][i])
		st.add_vertex(rings[3][j])


func _append_sphere(st: SurfaceTool, center: Vector3, radius: float, zscale: float, segments: int) -> void:
	var rings := 6 if segments < 10 else 8
	for y in rings:
		var v0 := PI*float(y)/float(rings)
		var v1 := PI*float(y+1)/float(rings)
		for x in segments:
			var u0 := TAU*float(x)/float(segments)
			var u1 := TAU*float(x+1)/float(segments)
			var a := _sphere_point(center,radius,zscale,u0,v0)
			var b := _sphere_point(center,radius,zscale,u1,v0)
			var c := _sphere_point(center,radius,zscale,u1,v1)
			var d := _sphere_point(center,radius,zscale,u0,v1)
			_append_quad(st,a,b,c,d)


func _sphere_point(center: Vector3, radius: float, zscale: float, u: float, v: float) -> Vector3:
	return center + Vector3(radius*sin(v)*cos(u),radius*sin(v)*sin(u),radius*zscale*cos(v))
