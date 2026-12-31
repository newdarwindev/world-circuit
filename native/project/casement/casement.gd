extends RefCounted
## Optional, additive 3D miniature vista for the upper-right bookshelf window bay.
## Procedural opaque meshes only; no textures, time shaders, or external resources.

const BAY_CENTER := Vector3(1.42, 1.67, -.76)
const SPECS := {
	"owl":{"sky0":"161a3b","sky1":"63529a","far":"586088","near":"252f55","wood":"322442","trim":"d6b178","glow":"ffd989","kind":"pine","disc":"f3d9a4"},
	"cat":{"sky0":"284b62","sky1":"86a9b7","far":"648890","near":"314b52","wood":"344b43","trim":"d8bd83","glow":"ffc979","kind":"city","disc":"e8d3ad"},
	"beetle":{"sky0":"252a56","sky1":"9477a9","far":"657c77","near":"314e49","wood":"394439","trim":"c8a36f","glow":"f2d27f","kind":"garden","disc":"e8c6a4"},
	"eagle":{"sky0":"285580","sky1":"a2d0e5","far":"7b9db1","near":"416e80","wood":"334b5a","trim":"d5c18e","glow":"fff0b8","kind":"mountain","disc":"fff0c5"},
	"ganesha":{"sky0":"59374f","sky1":"e3a776","far":"98798c","near":"57645e","wood":"574034","trim":"deb466","glow":"ffdc9c","kind":"garden","disc":"ffe0a1"},
	"lion":{"sky0":"78444a","sky1":"eab474","far":"788495","near":"485a69","wood":"614137","trim":"e2b66f","glow":"ffd287","kind":"city","disc":"ffe0a5"},
	"bear":{"sky0":"344c52","sky1":"d0a17c","far":"71877b","near":"3d5b50","wood":"4e3c30","trim":"ca9a5c","glow":"ffd08d","kind":"pine","disc":"f5d5a1"},
	"frog":{"sky0":"4e7772","sky1":"c3ddbb","far":"8aaa8e","near":"52775e","wood":"526344","trim":"d6c081","glow":"fff0b1","kind":"garden","disc":"fff1ca"},
	"panda":{"sky0":"5e6487","sky1":"d7c8aa","far":"91a98e","near":"5d7a62","wood":"66543e","trim":"e2c98c","glow":"ffe4a5","kind":"garden","disc":"fff0c9"},
	"otter":{"sky0":"294a68","sky1":"9ac2c0","far":"638f98","near":"37666b","wood":"4a4b40","trim":"dbb67a","glow":"ffdc9b","kind":"river","disc":"f8e5b3"},
	"tiger":{"sky0":"593c43","sky1":"d99459","far":"887771","near":"54473e","wood":"5e4030","trim":"dda765","glow":"ffd18a","kind":"city","disc":"ffe0a0"},
	"bat":{"sky0":"101329","sky1":"423d78","far":"4c557b","near":"252b4a","wood":"29233c","trim":"917cc2","glow":"cab8ff","kind":"sea","disc":"ddd7ff"},
	"wolf":{"sky0":"20324d","sky1":"7989a0","far":"64758a","near":"304a55","wood":"354052","trim":"c7aa79","glow":"f8c98b","kind":"pine","disc":"e1d6be"},
	"fox":{"sky0":"59405d","sky1":"d49577","far":"927988","near":"53545b","wood":"563c43","trim":"d6a673","glow":"ffd291","kind":"garden","disc":"ffdfa6"},
	"leopard":{"sky0":"214e4d","sky1":"96c0a2","far":"788e82","near":"3f6253","wood":"3d5144","trim":"d1b77d","glow":"ffe09a","kind":"city","disc":"f4e3ba"},
}

static func build(who: String, lite: bool = false) -> Node3D:
	if not SPECS.has(who): return null
	var spec: Dictionary = SPECS[who]
	var root := Node3D.new()
	root.name = "Casement miniature · " + who
	root.position = BAY_CENTER
	root.scale = Vector3(.78,.82,1.0)
	root.set_meta("casement_actor", who)
	root.set_meta("casement_lite", lite)
	var sky0 := Color(spec.sky0)
	var sky1 := Color(spec.sky1)
	var far_color := Color(spec.far)
	var near_color := Color(spec.near)
	var wood := Color(spec.wood)
	var trim := Color(spec.trim)
	var glow := Color(spec.glow)
	var gradient_mat := _mat("Casement · atmospheric sky", Color.WHITE, true, .12)
	gradient_mat.vertex_color_use_as_albedo = true
	if lite:
		_add_gradient(root, gradient_mat, sky1, sky0)
	else:
		var weather:=ShaderMaterial.new()
		weather.shader=preload("res://portrait/atmosphere.gdshader")
		weather.set_shader_parameter("zenith",sky0)
		weather.set_shader_parameter("veil",sky1)
		weather.set_shader_parameter("gleam",glow)
		weather.set_shader_parameter("night",1. if who in ["owl","wolf","bat","beetle"] else 0.)
		weather.set_shader_parameter("shower",1. if who in ["cat","otter"] else 0.)
		_add_gradient(root, weather, sky1, sky0)
		root.set_meta("weather",weather)
	if lite:
		_add_prism(root, "Casement · lite far terrain", _ridge(spec.kind, false), .060, .002, _mat("Casement · lite distant", far_color, true))
		_add_prism(root, "Casement · lite near terrain", _ridge(spec.kind, true), .105, .002, _mat("Casement · lite foreground", near_color, true))
		_add_frame(root, wood.srgb_to_linear(), trim.srgb_to_linear())
		root.set_meta("casement_draws", _draws(root))
		root.set_meta("casement_triangles", _triangles(root))
		return root

	var far_mat := _mat("Casement · distant terrain", far_color, true)
	var near_mat := _mat("Casement · near terrain", near_color, true)
	var glow_mat := _mat("Casement · celestial and lamps", Color(spec.disc), true, .70)
	far_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	near_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_prism(root, "Casement · far ridgeline", _ridge(spec.kind, false), .055, .010, far_mat)
	_add_prism(root, "Casement · layered foreground", _ridge(spec.kind, true), .105, .016, near_mat)
	var detail := _mat("Casement · stars and warm windows", Color.WHITE, true, .28)
	detail.vertex_color_use_as_albedo = true
	_add_details(root, spec.kind, glow, sky1, near_color, detail)
	_add_disc(root, spec.disc, glow_mat, spec.kind)
	_add_frame(root, wood.srgb_to_linear(), trim.srgb_to_linear())
	root.set_meta("casement_draws", _draws(root))
	root.set_meta("casement_triangles", _triangles(root))
	root.set_meta("casement_bounds", [Vector3(1.03,1.092,-.76), Vector3(1.81,2.248,-.51)])
	return root

static func _mat(label: String, color: Color, unshaded: bool, emission: float = 0.0, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = label
	m.albedo_color = color
	m.roughness = .82 if unshaded else .44
	m.metallic = metallic
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

static func _mesh_item(parent: Node3D, label: String, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = st.commit()
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

static func _add_gradient(parent: Node3D, mat: Material, bottom: Color, top: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in [[Vector3(-.458,-.65,.018),bottom],[Vector3(.458,-.65,.018),bottom],[Vector3(.458,.65,.018),top],
		[Vector3(-.458,-.65,.018),bottom],[Vector3(.458,.65,.018),top],[Vector3(-.458,.65,.018),top]]:
		var v:Vector3=vertex[0]
		st.set_uv(Vector2(v.x/.916+.5,.5-v.y/1.30))
		st.set_color(vertex[1].srgb_to_linear()); st.add_vertex(v)
	var item:=_mesh_item(parent,"Casement · vertex gradient sky",st,mat)
	if mat is ShaderMaterial:
		item.rotation.y=PI
		item.position.z=.036

static func _ridge(kind: String, front: bool) -> PackedVector2Array:
	var ybase := -.62 if not front else -.61
	if kind == "city":
		var blocks: Array[Vector2]=[]
		for i in 7:
			var left := -.44+float(i)*.126
			var right := left+.092
			var height := .18+float((i*3+1)%5)*.055
			if front: height*=.78
			blocks.append(Vector2(left,ybase))
			blocks.append(Vector2(left,ybase+height))
			blocks.append(Vector2(right,ybase+height))
			blocks.append(Vector2(right,ybase))
		blocks.append(Vector2(.44,ybase))
		return PackedVector2Array(blocks)
	var pts: Array[Vector2] = [Vector2(-.44,ybase)]
	var profile: Array = []
	match kind:
		"mountain": profile=[-.12,.23,-.02,.34,-.09,.27,-.05,.18,-.16]
		"pine": profile=[-.17,.07,-.08,.16,-.11,.02,-.14,.11,-.19]
		"city": profile=[-.38,-.14,-.24,.10,-.31,.21,-.27,.04,-.34]
		"sea","river": profile=[-.42,-.35,-.39,-.32,-.40,-.34,-.38,-.31,-.42]
		"garden": profile=[-.26,.08,-.19,.18,-.27,.02,-.23,.15,-.30]
		_: profile=[-.25,.08,-.2,.15,-.28,.05,-.22,.11,-.31]
	if front:
		for i in profile.size(): profile[i] -= .10
	for i in profile.size():
		pts.append(Vector2(lerpf(-.44,.44,float(i+1)/float(profile.size()+1)), profile[i]))
	pts.append(Vector2(.44,ybase))
	return PackedVector2Array(pts)

static func _add_prism(parent: Node3D, label: String, outline: PackedVector2Array, front_z: float, depth: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := Geometry2D.triangulate_polygon(outline)
	for i in range(0,indices.size(),3):
		var a: Vector2=outline[indices[i]]; var b: Vector2=outline[indices[i+1]]; var c: Vector2=outline[indices[i+2]]
		st.add_vertex(Vector3(a.x,a.y,front_z)); st.add_vertex(Vector3(b.x,b.y,front_z)); st.add_vertex(Vector3(c.x,c.y,front_z))
		st.add_vertex(Vector3(c.x,c.y,front_z-depth)); st.add_vertex(Vector3(b.x,b.y,front_z-depth)); st.add_vertex(Vector3(a.x,a.y,front_z-depth))
	for i in outline.size():
		var j := (i+1)%outline.size()
		var a:Vector2=outline[i]; var b:Vector2=outline[j]
		var p=Vector3(a.x,a.y,front_z); var q=Vector3(b.x,b.y,front_z); var r=Vector3(b.x,b.y,front_z-depth); var s=Vector3(a.x,a.y,front_z-depth)
		st.add_vertex(p); st.add_vertex(q); st.add_vertex(r)
		st.add_vertex(p); st.add_vertex(r); st.add_vertex(s)
	_mesh_item(parent,label,st,mat)

static func _add_details(parent: Node3D, kind: String, glow: Color, cool: Color, dark: Color, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := [Vector2(-.36,.43),Vector2(-.24,.29),Vector2(-.08,.50),Vector2(.13,.39),Vector2(.31,.54),Vector2(.38,.25),
		Vector2(-.34,.15),Vector2(-.20,.22),Vector2(.04,.18),Vector2(.27,.12),Vector2(.16,.57),Vector2(-.02,.61)]
	for i in points.size():
		var p=points[i]; var radius=.010 if i%3==0 else .006
		st.set_color((glow if i%4==0 else cool).srgb_to_linear())
		st.add_vertex(Vector3(p.x-radius,p.y,.025)); st.add_vertex(Vector3(p.x+radius,p.y,.025)); st.add_vertex(Vector3(p.x,p.y+radius*1.7,.025))
	if kind=="city":
		for i in 7:
			var x := -.38+float(i)*.125
			var h := .12+float((i*7)%5)*.055
			var y := -.61+h
			for row in 2:
				for col in 2:
					var cx=x+float(col)*.022; var cy=y-.035-float(row)*.035
					st.set_color(glow)
					_add_quad(st,Vector2(cx-.006,cy-.008),Vector2(cx+.006,cy+.008),.03)
	if kind=="pine":
		for i in range(5):
			var x := -.37+float(i)*.18
			var y := -.45+float(i%2)*.055
			var h := .22+float(i%3)*.06
			st.set_color(dark)
			_add_triangle(st,Vector2(x-.055,y),Vector2(x+.055,y),Vector2(x,y+h),.018)
			_add_triangle(st,Vector2(x-.045,y+h*.34),Vector2(x+.045,y+h*.34),Vector2(x,y+h*1.20),.017)
	_mesh_item(parent,"Casement · stars, lamps and silhouettes",st,mat)

static func _add_quad(st: SurfaceTool, a: Vector2, b: Vector2, z: float) -> void:
	st.add_vertex(Vector3(a.x,a.y,z)); st.add_vertex(Vector3(b.x,a.y,z)); st.add_vertex(Vector3(b.x,b.y,z))
	st.add_vertex(Vector3(a.x,a.y,z)); st.add_vertex(Vector3(b.x,b.y,z)); st.add_vertex(Vector3(a.x,b.y,z))

static func _add_triangle(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, z: float) -> void:
	st.add_vertex(Vector3(a.x,a.y,z)); st.add_vertex(Vector3(b.x,b.y,z)); st.add_vertex(Vector3(c.x,c.y,z))

static func _add_disc(parent: Node3D, hex: String, mat: Material, kind: String) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = .082 if kind in ["sea","pine"] else .070
	sphere.height = sphere.radius*2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var item := MeshInstance3D.new()
	item.name = "Casement · small celestial disc"
	item.mesh = sphere
	item.material_override = mat
	item.position = Vector3(.275,.39,.032)
	item.scale = Vector3(1.0,1.0,.40)
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)

static func _add_frame(parent: Node3D, dark: Color, brass: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bars := [
		[Vector3(-.465,0,.212),Vector3(.060,1.39,.075)], [Vector3(.465,0,.212),Vector3(.060,1.39,.075)],
		[Vector3(0,-.675,.212),Vector3(.99,.060,.075)], [Vector3(0,.675,.212),Vector3(.99,.060,.075)],
		[Vector3(0,-.57,.206),Vector3(.88,.018,.045)], [Vector3(0,.57,.206),Vector3(.88,.018,.045)],
	]
	for index in bars.size():
		var part=bars[index]
		_append_bevel_box(st,part[0],part[1],dark if index<4 else brass,.009 if index<4 else .003)
	var frame_mat:=_mat("Casement · bevelled frame with brass vertex inlay",Color.WHITE,true)
	frame_mat.vertex_color_use_as_albedo=true
	_mesh_item(parent,"Casement · bevelled solid frame and inlay",st,frame_mat)

static func _append_bevel_box(st: SurfaceTool, center: Vector3, dims: Vector3, color: Color, bevel: float) -> void:
	var hx=dims.x*.5; var hy=dims.y*.5; var hz=dims.z*.5
	var rings: Array=[]
	for inset in [bevel,0.0,0.0,bevel]:
		var z=-hz if rings.is_empty() else 0.0
		if rings.size()==0: z=-hz
		elif rings.size()==1: z=-hz+bevel
		elif rings.size()==2: z=hz-bevel
		else: z=hz
		var ix=inset; var iy=inset
		var ring=[Vector2(-hx+ix,-hy),Vector2(hx-ix,-hy),Vector2(hx,-hy+iy),Vector2(hx,hy-iy),Vector2(hx-ix,hy),Vector2(-hx+ix,hy),Vector2(-hx,hy-iy),Vector2(-hx,-hy+iy)]
		var verts=[]
		for v in ring: verts.append(center+Vector3(v.x,v.y,z))
		rings.append(verts)
	for layer in range(rings.size()-1):
		for side in 8:
			var next=(side+1)%8
			var a:Vector3=rings[layer][side];var b:Vector3=rings[layer][next];var c:Vector3=rings[layer+1][next];var d:Vector3=rings[layer+1][side]
			st.set_color(color); st.add_vertex(a);st.add_vertex(b);st.add_vertex(c)
			st.set_color(color); st.add_vertex(a);st.add_vertex(c);st.add_vertex(d)
	for side in range(1,7):
		st.set_color(color);st.add_vertex(rings[0][0]);st.add_vertex(rings[0][side]);st.add_vertex(rings[0][side+1])
		st.set_color(color);st.add_vertex(rings[3][0]);st.add_vertex(rings[3][side+1]);st.add_vertex(rings[3][side])

static func _draws(root: Node3D) -> int:
	return root.find_children("*","MeshInstance3D",true,false).size()

static func _triangles(root: Node3D) -> int:
	var total:=0
	for obj in root.find_children("*","MeshInstance3D",true,false):
		if obj.mesh: total+=int(obj.mesh.get_faces().size()/3)
	return total
