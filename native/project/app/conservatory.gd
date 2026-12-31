extends MeshInstance3D
## Trailing plants follow the window rails, in metres. Arced stalks, a
## folded lamina with a rolled tip, curved ribs and individual blossoms.
## Each room gets one indexed mesh and one opaque material.
const ROOMS := {
	"owl":     [1,[-1.61,-.22,1.50],"dcb0ff"],
	"eagle":   [0,[-1.58,-1.02,-.22,1.43],"f6ebbc"],
	"tiger":   [0,[-1.54,-.43,.96,1.41],"ffb640"],
	"ganesha": [2,[-1.58,.49],"ffce62"],
	"bear":    [0,[-1.66,-.83,-.27,1.39],"f49348"],
	"otter":   [3,[-1.56,-.03,1.35],"ffdbad"],
	"cat":     [1,[-1.56,-.16,.96,1.56],"b6bcf4"],
	"leopard": [1,[-1.55,-.04,1.45],"aec7a0"],
	"wolf":    [1,[-1.53,-.16,1.34],"e0d9bf"],
	"lion":    [3,[-1.47,-.24,1.58],"ffd56e"],
	"bat":     [1,[-1.59,-.28,1.02,1.56],"b886fb"],
	"beetle":  [0,[-1.55,-.64,-.25,.92,1.53],"ffbd28"],
	"panda":   [0,[-1.55,-1.20,-.31,1.03,1.56],"fffced"],
	"frog":    [0,[-1.58,-1.20,-.32,.13,1.02,1.48],"ffe7bf"],
	"fox":     [0,[-1.55,-1.05,-.24,.95,1.50],"e577ae"]
}
const COLOURS := [
	["17462e","3e6521","618127","8fae39","89a046"],
	["102534","125245","2e5835","536d45","586446"],
	["41361c","804820","ce821c","dca326","ffbf52"],
	["38352b","874a26","9a6121","df8b29","dcad46"]]
var verts:=PackedVector3Array()
var normals:=PackedVector3Array()
var uv:=PackedVector2Array()
var cols:=PackedColorArray()
var index:=PackedInt32Array()
var rng:=RandomNumberGenerator.new()
var palette: Array
var flower: Color
var crest: float
var style: int
var leaves := 0
static var ornament: ShaderMaterial

func vertex(p: Vector3, n: Vector3, k: Color, tex: Vector2) -> void:
	verts.append(p)
	normals.append(n)
	cols.append(k)
	uv.append(tex)

func quad(i: int, stride: int) -> void:
	index.append_array(PackedInt32Array([i,i+1,i+stride,i+1,i+stride+1,i+stride]))

func wood(a: Vector3, b: Vector3, radius: float, ink: Color) -> void:
	var direction:=(b-a).normalized()
	var side:=direction.cross(Vector3.BACK).normalized()
	if side.length_squared()<.1: side=Vector3.RIGHT
	var edge:=verts.size()
	for end in 2:
		for i in 6:
			var n:=side.rotated(direction,TAU*float(i)/5.)
			var center:=a.lerp(b,float(end))
			vertex(center+radius*n,n,ink,Vector2(-1.,0.))
	for i in 5: quad(edge+i,6)

func blade(a: Vector3, length: float, width: float, axis: Vector3, rotation0: float, ink: Color, bud:=false) -> void:
	var side:=axis.cross(Vector3.BACK).normalized().rotated(axis,rotation0)
	var back:=side.cross(axis).normalized()
	var start:=verts.size()
	var curve:=rng.randf_range(.19,.40)
	var segments:=4 if bud else 7
	for i in segments+1:
		var t:=float(i)/segments
		var camber:=(curve*t*t-.08*sin(PI*t)) if not bud else .33*sin(PI*t)
		var roll:=rotation0*(t-.38)*.65
		var right:=side.rotated(axis,roll)
		var facing:=back.rotated(axis,roll)
		var h:=sin(PI*pow(t,.72 if not bud else 1.3))
		var span:=width*(.009+pow(maxf(0.,h),.74))
		var shade:=.73+.27*t
		var c:=Color(ink.r*shade,ink.g*shade,ink.b*shade)
		for j: int in [-1,0,1]:
			var offset:=right*span*j+facing*(length*camber+span*absf(j)*.34)
			var n:=(facing-right*j*.31-axis*(curve*2.*t-.23*cos(PI*t))).normalized()
			vertex(a+axis*(length*t)+offset,n,c,Vector2(j*.5+.5,t+float(bud)*2.))
		if i>0:
			quad(start+(i-1)*3,3)
			quad(start+(i-1)*3+1,3)
	if not bud: leaves+=1

func blossom(loc: Vector3, radius: float) -> void:
	var theta:=rng.randf_range(0.,TAU)
	var normal:=(Vector3.BACK+Vector3.UP*rng.randf_range(-.5,.15)).normalized()
	var d:=Vector3.RIGHT.rotated(normal,theta)
	for i in 5:
		var axis:=(d.rotated(normal,i*TAU/5.)+normal*.185).normalized()
		blade(loc,radius,.42*radius,axis,.12,flower,true)
	wood(loc,loc+normal*radius*.27,radius*.205,Color("ffa216"))

func cluster(center: Vector3, side: int, span: float, d: float) -> void:
	var stem:=Color("465029" if style!=2 else "745420")
	var lanes:=3 if style!=2 else 2
	for limb in lanes:
		var a:=center+Vector3(0.,.04,-.022*limb)
		var drop:=span*(1.-limb*.31)
		var intervals:=maxi(4,roundi(drop/.065))
		var ph:=rng.randf_range(0.,6.28)
		var drift:=float(side)*(.045-.123*limb)
		for j in intervals:
			var t:=float(j+1)/intervals
			var x:=drift*t + sin(ph+5.*t)*.063
			var b:=center+Vector3(x,-drop*t,d*t+.046*cos(t*6.+ph))
			wood(a,b,.0048-.0028*t,stem)
			var along:=a.lerp(b,.61)
			var length:=(.152-.065*t)*rng.randf_range(.58,1.3)
			if style==2: length*=.72
			var orient:=-1. if j%2==0 else 1.
			var dir:=Vector3(orient*rng.randf_range(.3,1.),rng.randf_range(-1.,.2),rng.randf_range(.03,.59)).normalized()
			var branch:=along+dir*.026
			wood(along,branch,.0015,stem)
			if t>.39 and rng.randf()<(.24 if style==0 or style==2 else .09):
				blossom(branch,.041*rng.randf_range(.55,1.24))
			else:
				var tint:=Color(palette[rng.randi_range(0,4)])
				blade(branch,length,length*rng.randf_range(.23,.46),dir,rng.randf_range(-1.1,.9),tint)
			a=b

func arrange(actor: String) -> Dictionary:
	var r: Array=ROOMS[actor]
	style=r[0]
	palette=COLOURS[style]
	flower=Color(r[2])
	rng.seed=734+actor.hash()
	crest=2.28 if style!=2 else 2.18
	for x in r[1]:
		var top:=Vector3(x,crest,-.795+rng.randf_range(-.038,.044))
		var length:float=rng.randf_range(.75,1.24) if absf(x)>1.2 else rng.randf_range(.385,.655)
		if style==2: length*=.80
		if actor=="ganesha": top.x-=.14
		var side:=1 if x>0. else -1
		wood(top,Vector3(x,2.54,-1.15),.009,Color("735835"))
		cluster(top,side,length,.06)
	var buffer:=[]
	buffer.resize(Mesh.ARRAY_MAX)
	buffer[Mesh.ARRAY_VERTEX]=verts
	buffer[Mesh.ARRAY_NORMAL]=normals
	buffer[Mesh.ARRAY_TEX_UV]=uv
	buffer[Mesh.ARRAY_COLOR]=cols
	buffer[Mesh.ARRAY_INDEX]=index
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffer)
	mesh=m
	if ornament==null:
		ornament=ShaderMaterial.new()
		var program:=Shader.new()
		program.code=FileAccess.get_file_as_string("res://app/botany.gdshader")
		ornament.shader=program
	material_override=ornament
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var record:={"triangles":index.size()/3,"leaf_count":leaves,"materials":1}
	verts.clear()
	index.clear()
	normals.clear()
	uv.clear()
	cols.clear()
	return record
