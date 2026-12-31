extends Node3D
## A fixed-length strand in local metres. The loop has a single grip point,
## lagging lower half and a free-hanging silk tassel. Evaluate in phase
## space, so seeking to a frame does not accumulate an integrator error.
const COUNT:=16
const GRASP:=Vector3(-.438,1.345,.408)
var stones:MultiMesh
var silk:MultiMesh
var collars:MultiMesh
var tail:=Node3D.new()
# The headless dummy renderer drops instance writes. Retain each exact
# submitted transform for deterministic geometry checks without a GPU.
var poses:Array[Transform3D]=[]
var rest:=PackedVector3Array()
var last_tilt:=0.
var anchor:=Vector3.ZERO
var checksum:=0.0

static var recipe:Shader
static func lacquer(albedo:Color,metal:float,rough:float,variable:=false) -> ShaderMaterial:
	if not recipe:
		recipe=Shader.new()
		recipe.code=FileAccess.get_file_as_string("res://portrait/lacquer.gdshader")
	var surface:=ShaderMaterial.new()
	surface.shader=recipe
	surface.set_shader_parameter("dye",albedo)
	surface.set_shader_parameter("rough",rough)
	surface.set_shader_parameter("metallic",metal)
	surface.set_shader_parameter("variable_tint",variable)
	return surface

func batch(shape:Mesh, num:int, mat:ShaderMaterial) -> MultiMesh:
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_colors=true
	m.mesh=shape
	m.instance_count=num
	var object:=MultiMeshInstance3D.new()
	object.multimesh=m
	object.material_override=mat
	object.layers=4
	add_child(object)
	for n in num: m.set_instance_color(n, Color.WHITE)
	return m

func ornament(mesh:Mesh, xyz:Vector3, surface:Material) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	tail.add_child(n)
	n.position=xyz
	n.mesh=mesh
	n.material_override=surface
	n.layers=4
	return n

func tuft(dye:Color,gold:Material) -> void:
	add_child(tail)
	var clasp:=CylinderMesh.new()
	clasp.top_radius=.012
	clasp.bottom_radius=.022
	clasp.height=.047
	clasp.radial_segments=20
	clasp.rings=1
	ornament(clasp,Vector3.DOWN*.048,gold)
	var ring:=TorusMesh.new()
	ring.inner_radius=.017
	ring.outer_radius=.024
	ring.rings=18
	ring.ring_segments=6
	for z in [.066,.058,.051]:
		ornament(ring,Vector3.DOWN*z,gold)
	var tassel:=SurfaceTool.new()
	tassel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat:=lacquer(Color.WHITE,.09,.54,true)
	var fibers:=64
	for i in fibers:
		var a:=TAU*i/fibers
		var radial:=Vector3(cos(a),0,sin(a))
		var tint:=dye.lerp(Color("fff1ab"),.24+.21*sin(40*a))
		var h:=.111+.009*sin(7*a)+.003*sin(15*a)
		for s in 5:
			var t:=float(s)/5
			var w:=.00088+t*.0019
			for vertex in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
				var v:float=t+vertex.y/5.
				var radius:=.017+.023*v*v+.002*sin(v*4+a*12)*v
				var point:=radial*radius+Vector3.DOWN*(.066+v*h)
				tassel.set_normal((radial+Vector3.UP*.3).normalized())
				tassel.set_color(tint*(.76+.21*v))
				tassel.add_vertex(point+radial.cross(Vector3.UP)*w*(1.-2.*vertex.x))
	ornament(tassel.commit(),Vector3.ZERO,mat)

func prepare(p:Array) -> void:
	var bead:=SphereMesh.new()
	bead.radius=.032
	bead.height=.064
	bead.radial_segments=24
	bead.rings=12
	var cord:=CylinderMesh.new()
	cord.top_radius=.006
	cord.bottom_radius=.006
	cord.radial_segments=10
	cord.height=1
	cord.rings=1
	var ring:=CylinderMesh.new()
	ring.top_radius=.012
	ring.bottom_radius=.012
	ring.radial_segments=16
	ring.height=.008
	ring.rings=1
	stones=batch(bead,COUNT,lacquer(Color.WHITE,.12,.195,true))
	silk=batch(cord,COUNT,lacquer(Color("85411b"),.24,.51))
	collars=batch(ring,COUNT,lacquer(Color("ebb253"),.76,.23))
	# Arc-length sampling prevents the top and bottom beads bunching.
	var path:=PackedVector3Array()
	var lengths:=PackedFloat32Array()
	var distance:=0.
	for n in 513:
		var a:=TAU*n/512
		var xyz:=Vector3(.139*sin(a)*(1.-.09*cos(a)),.203*(cos(a)-1.),.038*sin(a))
		if n: distance+=xyz.distance_to(path[n-1])
		path.append(xyz)
		lengths.append(distance)
	for n in COUNT:
		var s:=distance*n/COUNT
		var k:=maxi(1,lengths.bsearch(s))
		poses.append(Transform3D.IDENTITY)
		rest.append(path[k-1].lerp(path[k],inverse_lerp(lengths[k-1],lengths[k],s)))
		var dye:=Color(p[5+n%3])
		stones.set_instance_color(n,dye)
	tuft(Color(p[6]),lacquer(Color("ebb253"),.75,.25))

func sample(grip:Vector3,t:float,tilt:float) -> void:
	anchor=grip
	var swing:=.069*sin(4*t-.76)+.035*cos(5*t+.64)+tilt
	var rot:=Basis.from_euler(Vector3(-.078+.022*sin(3*t),.24*sin(2*t-.42),swing))
	last_tilt=swing
	var lower:=rest[COUNT/2]
	tail.position=anchor+rot*lower
	tail.rotation=Vector3(.021*cos(3*t),.23*sin(2*t),.16*sin(4*t-1.24)+.06*sin(7*t)+tilt)
	for n in COUNT:
		var a:=anchor+rot*rest[n]
		var b:=anchor+rot*rest[(n+1)%COUNT]
		var axis:=Basis(Quaternion(Vector3.UP,a.direction_to(b)))
		var frame:=Transform3D(axis,(a+b)*.5)
		silk.set_instance_transform(n,Transform3D(axis.scaled_local(Vector3(1,a.distance_to(b),1)),frame.origin))
		collars.set_instance_transform(n,frame)
		poses[n]=Transform3D(rot,a)
		stones.set_instance_transform(n,poses[n])
