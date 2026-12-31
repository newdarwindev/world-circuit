extends Node3D
## Reusable sculpted soundstage scenery. All props are static and grouped into
## a few vertex-colour meshes so changing arena replaces only this collection.

const FLOOR_Y := -0.34
const SIDES: Array[float] = [-1.0, 1.0]

var _arena := -1
var _low := false
var _draws := 0
var _triangles := 0


func configure(arena: int, low: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_arena = posmod(arena, 3)
	_low = low
	_draws = 0
	_triangles = 0
	if _arena == 0:
		_apricot_ridge()
	elif _arena == 1:
		_mint_lagoon()
	else:
		_lilac_orbit()
	set_meta("arena", _arena)
	set_meta("reduced", _low)
	set_meta("draws", _draws)
	set_meta("triangles", _triangles)


func _surface(label: String) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _finish(label: String, tool: SurfaceTool, roughness := 0.55, metallic := 0.08) -> void:
	tool.generate_normals()
	var arrays := tool.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Wings · " + label
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = roughness
	mat.metallic = metallic
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(item)
	_draws += 1
	_triangles += vertices.size() / 3


func _v(tool: SurfaceTool, point: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(point)


func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_v(tool, a, color)
	_v(tool, b, color)
	_v(tool, c, color)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(tool, a, b, c, color)
	_tri(tool, a, c, d, color)


func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color, light := 0.1) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x,-h.y,-h.z), center + Vector3(h.x,-h.y,-h.z),
		center + Vector3(h.x,h.y,-h.z), center + Vector3(-h.x,h.y,-h.z),
		center + Vector3(-h.x,-h.y,h.z), center + Vector3(h.x,-h.y,h.z),
		center + Vector3(h.x,h.y,h.z), center + Vector3(-h.x,h.y,h.z)]
	var shades := [color.darkened(light), color, color.lightened(light), color.lightened(light * 0.6), color.darkened(light * 0.35), color.lightened(light * 0.35)]
	_quad(tool,p[0],p[3],p[2],p[1],shades[0])
	_quad(tool,p[4],p[5],p[6],p[7],shades[1])
	_quad(tool,p[0],p[1],p[5],p[4],shades[2])
	_quad(tool,p[3],p[7],p[6],p[2],shades[3])
	_quad(tool,p[0],p[4],p[7],p[3],shades[4])
	_quad(tool,p[1],p[2],p[6],p[5],shades[5])


func _beam(tool: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, sides := 7) -> void:
	var axis := (b - a).normalized()
	if axis.length_squared() < 0.0001:
		return
	var seed := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.91 else Vector3.RIGHT
	var u := axis.cross(seed).normalized()
	var v := axis.cross(u).normalized()
	for i in sides:
		var t0 := TAU * float(i) / float(sides)
		var t1 := TAU * float(i + 1) / float(sides)
		var r0 := u * cos(t0) * radius + v * sin(t0) * radius
		var r1 := u * cos(t1) * radius + v * sin(t1) * radius
		var shade := color.lightened(0.09 if i % 3 == 0 else 0.0)
		_quad(tool, a+r0, a+r1, b+r1, b+r0, shade)
		_tri(tool, a, a+r1, a+r0, color.darkened(0.12))
		_tri(tool, b, b+r0, b+r1, color.lightened(0.06))


func _sphere(tool: SurfaceTool, center: Vector3, radius: float, color: Color, segments := 9, rings := 6, scale := Vector3.ONE) -> void:
	for y in rings:
		var v0 := PI * float(y) / float(rings)
		var v1 := PI * float(y+1) / float(rings)
		for x in segments:
			var u0 := TAU * float(x) / float(segments)
			var u1 := TAU * float(x+1) / float(segments)
			var a := _sphere_point(center,radius,scale,u0,v0)
			var b := _sphere_point(center,radius,scale,u1,v0)
			var c := _sphere_point(center,radius,scale,u1,v1)
			var d := _sphere_point(center,radius,scale,u0,v1)
			var shade := color.lightened(0.08 if (x+y)%4==0 else 0.0).darkened(0.035 if y%3==2 else 0.0)
			_quad(tool,a,b,c,d,shade)


func _sphere_point(center: Vector3, radius: float, scale: Vector3, u: float, v: float) -> Vector3:
	return center + Vector3(sin(v)*cos(u)*scale.x, cos(v)*scale.y, sin(v)*sin(u)*scale.z) * radius


func _ring(tool: SurfaceTool, center: Vector3, normal: Vector3, major: float, tube: float, color: Color, segments := 36, sides := 7) -> void:
	var n := normal.normalized()
	var seed := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.88 else Vector3.RIGHT
	var u := n.cross(seed).normalized()
	var v := n.cross(u).normalized()
	for i in segments:
		var a0 := TAU*float(i)/float(segments)
		var a1 := TAU*float(i+1)/float(segments)
		for j in sides:
			var b0 := TAU*float(j)/float(sides)
			var b1 := TAU*float(j+1)/float(sides)
			var p0 := center + (u*cos(a0)+v*sin(a0))*(major+tube*cos(b0)) + n*tube*sin(b0)
			var p1 := center + (u*cos(a1)+v*sin(a1))*(major+tube*cos(b0)) + n*tube*sin(b0)
			var p2 := center + (u*cos(a1)+v*sin(a1))*(major+tube*cos(b1)) + n*tube*sin(b1)
			var p3 := center + (u*cos(a0)+v*sin(a0))*(major+tube*cos(b1)) + n*tube*sin(b1)
			_quad(tool,p0,p1,p2,p3,color.lightened(0.06 if j%3==0 else 0.0))


func _terrain(color: Color, accent: Color, depth := 1.0) -> void:
	var st := _surface("terrain")
	for side: float in SIDES:
		var count := 4 if _low else 6
		for i in count:
			var x := side * (2.95 + float(i%3)*0.35)
			var z := -0.90 - float(i/3)*0.43
			var h := 0.20 + float((i*3)%4)*0.045
			var w := 0.48 + float(i%2)*0.11
			var stone := color.lerp(accent, float(i%3)*0.11)
			_box(st,Vector3(x,FLOOR_Y+h*0.5,z),Vector3(w,h,0.40*depth),stone,0.13)
			# Thin ledges and cap stones break the stepped silhouette.
			_box(st,Vector3(x+side*0.02,FLOOR_Y+h+0.018,z),Vector3(w*0.91,0.035,0.43*depth),accent.darkened(0.25),0.08)
	_finish("Faceted ground and ledges",st,.76,.06)


func _apricot_ridge() -> void:
	var stone := Color("6c493f")
	var terracotta := Color("a95e49")
	var bark := Color("59372e")
	var leaf := Color("bd815e")
	var blossom := Color("f2aa78")
	var gold := Color("e8c17b")
	_terrain(stone,terracotta)
	var wood := _surface("wood")
	var crown := _surface("crown")
	var detail := _surface("details")
	var tree_xs := [2.90,3.40]
	for side: float in SIDES:
		for index in tree_xs.size():
			var x:float=tree_xs[index]*side
			var z := -1.18 - float(index%2)*0.58
			var height := 2.35 - float(index)*0.18
			var base := Vector3(x,FLOOR_Y+0.03,z)
			var fork := Vector3(x+side*0.06,FLOOR_Y+height*0.48,z)
			var top := Vector3(x-side*0.03,FLOOR_Y+height,z)
			_beam(wood,base,fork,0.095,bark,8)
			_beam(wood,fork,top,0.061,bark.lightened(0.09),8)
			for branch_i in 3:
				var up := 0.42+float(branch_i)*0.27
				var start := Vector3(x,FLOOR_Y+height*up,z)
				var end := Vector3(x+side*(0.38+float(branch_i%2)*0.11),start.y+0.34,z+0.08*float(branch_i-1))
				_beam(wood,start,end,0.043,bark.lightened(0.08),6)
			# Faceted blossoms are clustered toward the outside of each side.
			var crown_center := Vector3(x+side*0.25,FLOOR_Y+height+0.12,z)
			var cluster_count := 3 if _low else 5
			for j in cluster_count:
				var angle := TAU*float(j)/float(cluster_count)+float(index)*0.7
				var offset := Vector3(cos(angle)*0.24,sin(angle)*0.20,sin(angle*1.6)*0.22)
				var petal := blossom.lerp(leaf,float(j%3)*0.2)
				_sphere(crown,crown_center+offset,0.21 if not _low else 0.25,petal,8 if _low else 10,5 if _low else 7,Vector3(1.08,.90,1.0))
			var fruit_count := 2 if _low else 5
			for j in fruit_count:
				var angle := TAU*float(j)/float(maxi(1,fruit_count))
				var fruit_pos := crown_center+Vector3(cos(angle)*0.28,-0.10+sin(angle)*0.18,0.31)
				_sphere(detail,fruit_pos,0.060,gold if j%2==0 else Color("de8459"),7,5)
				_beam(detail,fruit_pos+Vector3(0,.035,0),fruit_pos+Vector3(0,.105,0),.010,bark,5)
		# Small lanterns and brass seed heads on the terrace.
		for i in 2:
			var px := side*(2.80+float(i)*0.66)
			var pz := -1.10-float(i%2)*0.68
			_beam(detail,Vector3(px,FLOOR_Y,pz),Vector3(px,FLOOR_Y+.40,pz),.025,gold,6)
			_sphere(detail,Vector3(px,FLOOR_Y+.43,pz),.075,blossom,8,5)
	_finish("Apricot tree limbs",wood,.71,.04)
	_finish("Apricot blossom canopy",crown,.82,.01)
	_finish("Apricot fruit and lanterns",detail,.30,.42)


func _mint_lagoon() -> void:
	var rock := Color("315c59")
	var jade := Color("4b9382")
	var water := Color("3aa99b")
	var wood_color := Color("805f43")
	var brass := Color("dfbd77")
	var frond := Color("67b99a")
	_terrain(rock,jade)
	var structure := _surface("structure")
	var leaves := _surface("leaves")
	var details := _surface("details")
	for side: float in SIDES:
		# Curved footbridges sweep through the deep midground on both sides.
		var bridge_count := 1 if _low else 2
		for bridge_i in bridge_count:
			var x := side*(3.0+float(bridge_i)*0.42)
			var z0 := -2.03+float(bridge_i)*0.72
			var steps := 5 if _low else 9
			for i in steps:
				var t0 := float(i)/float(steps)
				var t1 := float(i+1)/float(steps)
				var z_a := lerpf(z0,z0+0.82,t0)
				var z_b := lerpf(z0,z0+0.82,t1)
				var y_a := FLOOR_Y+0.25+sin(t0*PI)*0.20
				var y_b := FLOOR_Y+0.25+sin(t1*PI)*0.20
				_quad(structure,Vector3(x-.29,y_a,z_a),Vector3(x+.29,y_a,z_a),Vector3(x+.29,y_b,z_b),Vector3(x-.29,y_b,z_b),wood_color.lightened(0.12 if i%2==0 else 0.0))
				for edge in [-1.0,1.0]:
					_beam(structure,Vector3(x+edge*.31,y_a+.11,z_a),Vector3(x+edge*.31,y_b+.11,z_b),.035,brass,6)
				if i%2==0:
					_beam(structure,Vector3(x-.31,FLOOR_Y,z_a),Vector3(x-.31,y_a+.1,z_a),.025,wood_color,5)
					_beam(structure,Vector3(x+.31,FLOOR_Y,z_a),Vector3(x+.31,y_a+.1,z_a),.025,wood_color,5)
		# Sculpted palm stems, fronds and tall reeds.
		var palms := 1 if _low else 2
		for i in palms:
			var px := side*(3.12+float(i)*0.46)
			var pz := -1.10-float(i)*0.56
			var crown := Vector3(px+side*.10,FLOOR_Y+2.12-float(i)*.17,pz)
			var prev := Vector3(px,FLOOR_Y,pz)
			for s in 1 if _low else 3:
				var t := float(s+1)/float(2 if _low else 4)
				var next := Vector3(lerpf(px,crown.x,t),lerpf(FLOOR_Y,crown.y,t),pz)
				_beam(structure,prev,next,lerpf(.075,.035,t),wood_color,6)
				prev=next
			var count := 5 if _low else 8
			for j in count:
				var a := TAU*float(j)/float(count)
				var reach := Vector3(cos(a)*.45, -.22-absf(sin(a))*.11, sin(a)*.38)
				var tip := crown+reach+Vector3(side*.06,.05,0)
				var tangent := Vector3(-sin(a),.06,cos(a))*.065
				var mid := crown+reach*.52+Vector3(0,.14,0)
				_tri(leaves,crown,mid+tangent,mid-tangent,frond.lightened(.10))
				_tri(leaves,mid+tangent,tip,mid-tangent,frond.darkened(.06 if j%2==0 else .16))
				_beam(leaves,crown,tip,.012,brass.darkened(.08),5)
			# Reed bundles frame the waterline without reaching into the play area.
		for j in 5 if not _low else 3:
			var rx := side*(2.72+float(j%3)*.24)
			var rz := -1.02-float(j/3)*.82
			var height := .40+float(j%3)*.10
			_beam(leaves,Vector3(rx,FLOOR_Y,rz),Vector3(rx+side*.05,FLOOR_Y+height,rz),.022,frond.darkened(.14),5)
			_sphere(details,Vector3(rx+side*.05,FLOOR_Y+height,rz),.035,brass,7,5,Vector3(.9,1.5,.9))
		# Layered lily pads float as raised enamel facets near each bank.
		var lily_count := 2 if _low else 5
		for j in lily_count:
			var p := Vector3(side*(2.84+float(j%3)*.35),FLOOR_Y+.05,-.96-float(j/3)*.82)
			_sphere(details,p,.16,water.lightened(.08 if j%2==0 else 0.0),10,3,Vector3(1,.18,.76))
			_sphere(details,p+Vector3(side*.035,.035,0),.045,brass,7,4,Vector3(1,.55,1))
	_finish("Curved jade bridges",structure,.36,.36)
	_finish("Palm fronds and reeds",leaves,.52,.10)
	_finish("Lagoon lilies and brass seeds",details,.29,.34)


func _lilac_orbit() -> void:
	var basalt := Color("3b3458")
	var mauve := Color("765c87")
	var lilac := Color("bd91d2")
	var silver := Color("d1c5e3")
	var gold := Color("e5c37e")
	_terrain(basalt,mauve)
	var armillary := _surface("armillary")
	var domes := _surface("domes")
	var stars := _surface("stars")
	for side: float in SIDES:
		var x := side*3.40
		var z := -1.52
		var center := Vector3(x,FLOOR_Y+1.55,z)
		# Three offset brass and silver circles create a small, readable armillary.
		_ring(armillary,center,Vector3(0,0,1),.70,.035,gold,32 if not _low else 22,6)
		_ring(armillary,center,Vector3(1,0,0),.58,.026,silver,30 if not _low else 20,6)
		_ring(armillary,center,Vector3(.25,1,.20),.49,.022,lilac.lightened(.12),28 if not _low else 18,6)
		_sphere(stars,center,.20,Color("9c81bc"),10 if not _low else 8,7 if not _low else 5)
		_beam(armillary,Vector3(x,FLOOR_Y,z),center+Vector3(0,-.34,0),.045,mauve,7)
		_beam(armillary,center+Vector3(-.38,-.77,0),center+Vector3(.38,-.77,0),.048,gold,7)
		# A faceted observatory dome, with ribs and a small brass meridian cap.
		var dome_center := Vector3(side*3.10,FLOOR_Y+.56,-2.08)
		var dome_r := .43
		var segments := 12 if _low else 18
		var rings := 4 if _low else 7
		for y in rings:
			var v0 := (PI*.5)*float(y)/float(rings)
			var v1 := (PI*.5)*float(y+1)/float(rings)
			for i in segments:
				var u0 := TAU*float(i)/float(segments)
				var u1 := TAU*float(i+1)/float(segments)
				var a := Vector3(cos(u0)*cos(v0),sin(v0),sin(u0)*cos(v0))*dome_r+dome_center
				var b := Vector3(cos(u1)*cos(v0),sin(v0),sin(u1)*cos(v0))*dome_r+dome_center
				var c := Vector3(cos(u1)*cos(v1),sin(v1),sin(u1)*cos(v1))*dome_r+dome_center
				var d := Vector3(cos(u0)*cos(v1),sin(v1),sin(u0)*cos(v1))*dome_r+dome_center
				_quad(domes,a,b,c,d,mauve.lightened(.08 if i%3==0 else 0.0))
		_ring(domes,dome_center+Vector3(0,.025,0),Vector3.UP,dome_r*.98,.027,gold,24 if not _low else 16,5)
		for i in 8 if not _low else 5:
			var angle := TAU*float(i)/float(8 if not _low else 5)
			var point := center+Vector3(cos(angle)*.70,sin(angle)*.70,0)
			_sphere(stars,point,.045 if not _low else .055,gold if i%2==0 else lilac,7,5)
			_beam(stars,point+Vector3(0,-.045,0),point+Vector3(0,.045,0),.009,silver,5)
			_beam(stars,point+Vector3(-.045,0,0),point+Vector3(.045,0,0),.009,silver,5)
	_finish("Lilac armillary instruments",armillary,.30,.62)
	_finish("Mauve observatory domes",domes,.58,.22)
	_finish("Orbit globes and star points",stars,.24,.48)
