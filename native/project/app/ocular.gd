extends RefCounted
## Eye details are separate skinned surfaces. Translate only the optical parts.
## Raptor irises already have independent bone tracks and radial mesh detail.
const TAILS=["cat","leopard","lion","tiger"]
const TWILIGHT=["fox","bat","wolf"]
const ROUND=["bear","otter","panda"]
var lenses: Array[ShaderMaterial]=[]
var travel:=Vector3.ZERO
var capacity:=Vector2.ZERO
static var recipe:Shader
static var optics: Shader
var painted := false

func bind(artist: String, model: Node3D) -> void:
	if DisplayServer.get_name()=="headless" or artist in ["owl","eagle"]: return
	var profile:=Vector4.ZERO
	if artist in TAILS:
		profile=Vector4(.148,1.486,.010,.044)
		capacity=Vector2(.0125,.0046)
	elif artist in TWILIGHT:
		profile=Vector4(.145,1.455,.005,.037)
		capacity=Vector2(.007 if artist=="bat" else .010,.0048)
	elif artist in ROUND:
		profile=Vector4(.170,1.490,0.,.029)
		capacity=Vector2(.009,.0047)
	elif artist=="ganesha":
		profile=Vector4(.140,1.52,0.,.036)
		capacity=Vector2(.011,.006)
	elif artist=="beetle":
		profile=Vector4(.187,1.451,0.,.063)
		capacity=Vector2(.013,.010)
	elif artist=="frog":
		profile=Vector4(.205,1.603,0.,.046)
		capacity=Vector2(.009,.009)
	if profile==Vector4.ZERO: return
	if not recipe:
		recipe=Shader.new()
		recipe.code=FileAccess.get_file_as_string("res://app/eyes.gdshader")
	for obj in model.find_children("*","MeshInstance3D",true,false):
		var node:=obj as MeshInstance3D
		for i in node.mesh.get_surface_count():
			var current:=node.mesh.surface_get_material(i) as BaseMaterial3D
			if not current: continue
			if current.albedo_texture:
				if current.resource_name.to_lower().contains("painted cornea"):
					if not optics:
						optics=Shader.new()
						optics.code=FileAccess.get_file_as_string("res://app/cornea.gdshader")
					var curved:=ShaderMaterial.new()
					curved.shader=optics
					curved.set_shader_parameter("painted_eye",current.albedo_texture)
					var fur: String={"cat":"8d7a73","tiger":"d87b37","lion":"cb7c38","leopard":"cc874a","wolf":"736661","bat":"482939","fox":"b64223","bear":"85412A","panda":"28212a","otter":"713c1b"}[artist]
					curved.set_shader_parameter("pigment",Color(fur))
					node.set_surface_override_material(i,curved)
					lenses.append(curved)
					painted=true
				continue
			var label:=current.resource_name.to_lower()
			var kind:=-1
			if label.contains("iris"): kind=0
			if label.contains("pupil"): kind=1
			if label.contains("catchlight") or label.contains("eye glint"): kind=2
			if kind<0: continue
			var layer:=ShaderMaterial.new()
			layer.shader=recipe
			layer.set_shader_parameter("tint",current.albedo_color)
			layer.set_shader_parameter("anchor",profile)
			layer.set_shader_parameter("lens_piece",kind)
			node.set_surface_override_material(i,layer)
			lenses.append(layer)

func pose(seconds:float, head:Transform3D, motion, closure:float) -> void:
	if lenses.is_empty(): return
	var f:=fposmod(seconds*24.,192.)
	# Targets change on a slower beat than a blink. Small eye movements
	# precede a nod, then return continuously to the same loop boundary.
	var shift:=Vector2.ZERO
	var iris:=1.
	if motion:
		shift=Vector2(motion.gaze.x/22.,-motion.gaze.y/16.)
		if motion.expression=="concern":
			shift.x-=.40*motion.weight
			iris+=.10*motion.weight
		if motion.expression=="delight": iris+=.13*motion.weight
		if motion.expression=="focus": iris-=.085*motion.weight
	var scan:=(smoothstep(19.,21.,f)-smoothstep(67.,70.,f))*.26-(smoothstep(119.,122.,f)-smoothstep(151.,154.,f))*.28
	shift+=Vector2(scan+.046*sin(.16362462*f),.068*sin(TAU*3.*f/192.))
	shift=shift.limit_length(1.)*capacity*(1.-closure*.68)
	travel=Vector3(shift.x,shift.y,iris)
	var inverse:=head.affine_inverse()
	for lens in lenses:
		lens.set_shader_parameter("head_home",head)
		lens.set_shader_parameter("home_head",inverse)
		lens.set_shader_parameter("action",travel)
		if painted: lens.set_shader_parameter("blink",closure)
