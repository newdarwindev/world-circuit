extends RefCounted
## Wardrobe palette from the twelve S3 portraits. Other roles retain R1 costumes.
# Coat, piping, hood lining, toggle, hand, three stones.
const COLORS := {
	"bat":["9249a2","8ae8df","612b7a","feb4c0","49303e","ef86bc","c997e8","85dfce"],
	"bear":["508dc3","edbaf2","2e5381","91f7ed","733917","96eff3","9ed4f5","bf95f2"],
	"cat":["ef8698","e6a8f3","7d4073","75dfcd","d6b59d","ef8ba6","bd94ea","94e3de"],
	"eagle":["ffce51","b0df75","8d9637","e9952f","884222","f8c764","f4a02e","beef82"],
	"fox":["d43329","ffb340","8a262a","8fd0e3","5c2816","53c2cb","ffbe39","fb4a2e"],
	"frog":["97ba22","69eca8","307251","ffd441","99b622","00b38c","9fcc27","ffcd15"],
	"ganesha":["f77a0d","37dcd2","8c380c","f04e56","a5a4b3","04bebe","fc5356","ffc33f"],
	"lion":["7352b4","ffb446","482c89","7ec0f4","cf8436","edab59","b991f7","7ca7f5"],
	"owl":["459960","fe8abd","256240","0b5262","875729","ef729b","68c687","005566"],
	"panda":["a164b0","ffd68c","58317b","81d5aa","352831","eac689","bb7bca","76ddb0"],
	"tiger":["ea4f11","ffce31","9d3310","5ae1a1","df7825","f5b228","46dca6","fa6721"],
	"wolf":["439ab1","9485e3","255481","7d74da","959296","7585f2","54cced","7f72c5"],
}
const Surfaces = preload("res://app/surfaces.gd")
static func tones(who: String) -> Dictionary:
	var p: Array=COLORS[who]
	var wool:=Color(p[0])
	var paw:=Color(p[4])
	return {
		"Coat":wool,"Shade":wool.darkened(.22),"Light":wool.lightened(.15),
		"Lining":Color(p[2]),"Trim":Color(p[1]),"Cord":Color(p[1]).lightened(.17),
		"Toggle":Color(p[3]),"Brass":Color("d99a46"),"Thread":Color(p[1]).lightened(.28),
		"Paw":paw,"PawLight":paw.lightened(.27),"PawDark":paw.darkened(.27),
		"Pad":Color("b06c67"),"Claw":Color("eed7ac")
	}

static func path(who: String,part: String) -> String:
	var prefix: String={"owl":"owl-","eagle":"eagle-","frog":"frog-","ganesha":"elephant-"}.get(who,"")
	return "res://assets/regalia/"+("" if part=="coat" else prefix)+part+".glb"

static var double_faced:Shader
static func textile(mat:ShaderMaterial,quill:bool=false) -> void:
	if not double_faced:
		double_faced=Shader.new()
		var code:=FileAccess.get_file_as_string("res://app/finish.gdshader")
		double_faced.code=code.replace("render_mode diffuse_burley","render_mode cull_disabled, diffuse_burley")
	mat.shader=double_faced
	mat.set_shader_parameter("static_mapping",true)
	mat.set_shader_parameter("secondary_uv",false)
	if quill: mat.set_shader_parameter("scale_uv",Vector2(3.,2.3))

static func costume(unit, part: String) -> Node3D:
	var file:=path(unit.artist,part)
	if not FileAccess.file_exists(file): return null
	var outfit: Node3D=unit.import_glb(file,unit.ACTOR_LAYER,"wardrobe_"+part)
	if not outfit: return null
	var p:=tones(unit.artist)
	for obj in outfit.find_children("*","MeshInstance3D",true,false):
		for i in obj.mesh.get_surface_count():
			var source:Material=obj.mesh.surface_get_material(i)
			var key:String=source.resource_name.get_slice(".",0)
			if not p.has(key):
				if "feather" in key.to_lower() and obj.get_surface_override_material(i) is ShaderMaterial:
					var feather:ShaderMaterial=obj.get_surface_override_material(i)
					textile(feather,true)
					if unit.artist=="owl":
						var tone:=Color("8f6342") if "deep" in key else Color("c79a65") if "barbule" in key else Color("f6e1b5")
						feather.set_shader_parameter("base_colour",tone)
				continue
			var tint:=source.duplicate() as BaseMaterial3D
			tint.albedo_color=p[key]
			var skin:=key in ["Paw","PawLight","PawDark","Pad","Claw"]
			if skin:
				tint.resource_name="paw fur "+key if not unit.artist in ["frog","ganesha"] else "pond"
			elif key in ["Toggle","Brass"]: tint.resource_name="brass "+key
			else: tint.resource_name="tailored cloth "+key
			var surface:Material=Surfaces.adopt(tint,true,false) if unit.detail_level==0 and DisplayServer.get_name()!="headless" else null
			if surface is ShaderMaterial: textile(surface)
			obj.set_surface_override_material(i,surface if surface else tint)
	return outfit

## Keep one explicit program across viewport changes for opaque surfaces
## without maps. Colors and surface values still come from the GLB.
static var enamel:Shader
static func bind_solids(unit) -> int:
	if DisplayServer.get_name()=="headless": return 0
	if not enamel:
		enamel=Shader.new()
		enamel.code=FileAccess.get_file_as_string("res://portrait/enamel.gdshader")
	var converted:=0
	for obj in unit.find_children("*","MeshInstance3D",true,false):
		var node:=obj as MeshInstance3D
		if not node.mesh or node.material_override: continue
		for i in node.mesh.get_surface_count():
			var m:=node.get_active_material(i) as BaseMaterial3D
			if not m or m.albedo_texture or m.vertex_color_use_as_albedo or m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
			var mat:=ShaderMaterial.new()
			mat.shader=enamel
			mat.set_shader_parameter("pigment",m.albedo_color)
			mat.set_shader_parameter("radiance",m.emission)
			mat.set_shader_parameter("finish",Vector4(m.roughness,m.metallic,m.metallic_specular,m.emission_energy_multiplier if m.emission_enabled else 0.))
			node.set_surface_override_material(i,mat)
			converted+=1
	return converted
