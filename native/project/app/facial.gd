extends Node3D
## The animated shells follow each head. The unmodified source rigs can be
## inspected separately, including their original lid and glint transforms.
const PROFILES := {
	# Horizontal separation / 2, height, front, horizontal and vertical
	# radius, recession at the eye socket, pigment, blink contact frames.
	"eagle":  [.132,1.486,.458,.059,.060,.065,"e8d8bb",[26,97,155]],
	"owl":    [.146,1.489,.464,.091,.087,.081,"9e6537",[26,97,155]],
	"cat":    [.126,1.495,.313,.091,.052,.075,"878284",[25,79,143]],
	"lion":   [.126,1.495,.313,.091,.052,.075,"be8139",[25,79,143]],
	"leopard":[.126,1.495,.313,.091,.052,.075,"b58452",[25,79,143]],
	"tiger":  [.126,1.495,.313,.091,.052,.075,"ca7934",[25,79,143]],
	"fox":    [.126,1.455,.313,.091,.052,.075,"b7472b",[26,109,155]],
	"bat":    [.126,1.455,.313,.091,.052,.075,"514257",[26,109,155]],
	"wolf":   [.126,1.455,.313,.091,.052,.075,"7a8498",[26,109,155]],
	"ganesha":[.155,1.535,.324,.098,.069,.076,"cc8871",[36,101,161]],
	"frog":   [.205,1.600,.249,.103,.116,.119,"79a535",[23,95,167]],
	"beetle": [.195,1.455,.323,.102,.103,.108,"218678",[23,95,167]],
	"panda":  [.126,1.495,.313,.091,.052,.075,"27212a",[35,89,143]],
	"otter":  [.126,1.495,.313,.091,.052,.075,"6e3720",[35,89,143]],
	"bear":   [.126,1.495,.313,.091,.052,.075,"683826",[35,89,143]]
}
var ocular:=preload("res://app/ocular.gd").new()
var skeleton: Skeleton3D
var head := -1
var ident := ""
var centers := []
var amount := 0.
var skins: Array[ShaderMaterial] = []
var rest := Transform3D()
var rest_inverse := Transform3D()
var points: Array[Vector3]=[]
var authored_lids: Array[int]=[]
var last_closed := -1
static var program: Shader
static var surface: ArrayMesh

static func cap() -> ArrayMesh:
	if surface: return surface
	var data:=[]
	var verts:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var n:=PackedVector3Array()
	var indices:=PackedInt32Array()
	const SECTIONS:=40
	const LAYERS:=11
	for i in LAYERS+1:
		var t: float=1.56*i/LAYERS
		for j in SECTIONS:
			var phase:=TAU*float(j)/SECTIONS
			var p:=Vector3(sin(t)*cos(phase),sin(t)*sin(phase),cos(t))
			verts.append(p)
			uv.append(Vector2(p.x,p.y)*.5+Vector2(.5,.5))
			n.append(p)
			if i==0: continue
			var a: int=(i-1)*SECTIONS+j
			var b: int=(i-1)*SECTIONS+posmod(j+1,SECTIONS)
			if i>1: indices.append_array(PackedInt32Array([a,b,b+SECTIONS]))
			indices.append_array(PackedInt32Array([a,b+SECTIONS,a+SECTIONS]))
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_TEX_UV]=uv
	data[Mesh.ARRAY_NORMAL]=n
	data[Mesh.ARRAY_INDEX]=indices
	surface=ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return surface

func setup(actor: String, rig: Skeleton3D) -> void:
	skeleton=rig
	ident=actor
	hide()
	if not rig: return
	for i in rig.get_bone_count():
		if str(rig.get_bone_name(i)).to_lower()=="head": head=i
	if head<0: return
	rest=rig.get_bone_global_rest(head)
	rest_inverse=rest.affine_inverse()
	if not actor in PROFILES: return
	if actor in ["owl","eagle"]:
		for side in ["L","R"]:
			var lid:=rig.find_bone("Lid."+side)
			if lid>=0: authored_lids.append(lid)
	var row: Array=PROFILES[actor]
	centers=row[7]
	for sign_x in [-1.,1.]:
		var eye:=Vector3(row[0]*sign_x,row[1],row[2]-row[5])
		points.append(Vector3(eye.x,eye.y,row[2]))
		if DisplayServer.get_name()=="headless": continue
		if program==null:
			program=Shader.new()
			program.code=FileAccess.get_file_as_string("res://app/lids.gdshader")
		var mat:=ShaderMaterial.new()
		mat.shader=program
		mat.set_shader_parameter("pigment",Color(row[6]))
		mat.set_shader_parameter("lash",Color("301723" if actor not in ["bat","panda"] else "100d15"))
		mat.set_shader_parameter("tilt",.09*sign_x)
		mat.set_shader_parameter("softness",0.05 if actor in ["beetle","frog","ganesha"] else .98)
		skins.append(mat)
		var c:=MeshInstance3D.new()
		c.mesh=cap()
		c.material_override=mat
		c.position=eye
		c.scale=Vector3(row[3],row[4],row[5])
		c.layers=4
		c.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)

func evaluate(seconds: float,motion=null) -> void:
	if head<0: return
	var f:=fposmod(seconds*24.,192.)
	amount=0.
	for peak in centers:
		var t:=float(f-peak)
		var lid:=smoothstep(-2.1,-.18,t)*(1.-smoothstep(.65,3.25,t))
		amount=maxf(amount,lid)
		if lid>.995: last_closed=peak
	if not ident in PROFILES: return
	# Use a closed curved lash instead of the raptors' original planar
	# cap, which slips off the eye in three-quarter views.
	for index in authored_lids:
		skeleton.set_bone_pose_scale(index,Vector3(.04,.015,.06))
	var now:=skeleton.get_bone_global_pose(head)*rest_inverse
	if not ocular.lenses.is_empty():
		ocular.pose(seconds,skeleton.global_transform*now,motion,amount)
	visible=amount>.013 and not ocular.painted
	if visible:
		# Our mesh sits in the unposed skeleton's metric coordinate system.
		transform=now
		for skin in skins: skin.set_shader_parameter("closure",amount)
