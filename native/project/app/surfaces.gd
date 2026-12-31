extends RefCounted
## Six small, original data textures shared across the cast and set.
## Eye glints, glass, authored textures, emissions and transparencies retain
## their exact imported materials. Only opaque untextured surfaces are dressed.
const MAPS := ["walnut","twill","guard","down","leather","brass"]
const SETTINGS := [
	[0.32,0.00019,0.0,0.87,0.94],
	[0.274,0.00034,0.20,1.60,1.80],
	[0.44,0.00071,0.34,1.68,1.09],
	[0.44,0.00048,0.24,0.98,0.87],
	[0.27,0.00041,0.12,1.48,1.46],
	[0.16,0.00010,0.0,1.13,1.30]
]
static var program: Shader
static var images := {}

static func has_any(name: String, words: Array) -> bool:
	for word in words:
		if name.contains(word): return true
	return false

static func detect(name: String, cast: bool, bird: bool) -> int:
	if has_any(name,["pupil","eye","iris","sclera","glint","catchlight","glass","lens","nose","nail","bead","emiss","lip","obsidian","bill","honey","butter","golden","rind","amber","whisker"]): return -1
	if has_any(name,["bronze","gold","brass","button","metal","hardware","copper","gilt","trim"]): return 5
	if has_any(name,["book","leather","sofa","seat","hide","skin","elephant","pad","chair"]): return 4
	if not cast and has_any(name,["walnut","wood","mahog","desk","floor","timber","carved","oak","panel","rail"]): return 0
	if has_any(name,["suit","cotton","cloth","tweed","brocade","pocket","vest","indigo","silk","lining","satin","shirt","lapel","cuff","knit","velvet","wool","jacket","tailor","trouser","textile","rug","wall","fabric","curtain","carpet","linen","seam","sleeve","uniform"]): return 1
	if bird and cast: return 3
	if cast and has_any(name,["fur","hair","fluff","tuft","mane","whorl","muzzle","paw","mark","cheek","plush","tail","stripe","bib","ear","rosette","throat","ruff","down","coat"]): return 2
	return -1

static func image_for(family: int) -> Texture2D:
	if not images.has(family):
		var path := "res://assets/surfaces/%s.png" % MAPS[family]
		var pic := Image.new()
		if FileAccess.file_exists(path):
			if pic.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:return null
		elif ResourceLoader.exists(path):
			var baked := load(path) as Texture2D
			if baked:return baked
		if pic.is_empty(): return null
		pic.generate_mipmaps()
		images[family] = ImageTexture.create_from_image(pic)
	return images[family]

static func adopt(old: Material, actor: bool, bird: bool) -> Material:
	var original := old as BaseMaterial3D
	if not original: return null
	var coat_map := actor and old.resource_name.to_lower().contains("brushed facial fur")
	if (original.albedo_texture and not coat_map) or original.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or original.emission_enabled: return null
	var family := detect(old.resource_name.to_lower(),actor,bird)
	if family < 0: return null
	var detail := image_for(family)
	if not detail: return null
	if not program:
		program = Shader.new()
		program.code = FileAccess.get_file_as_string("res://app/finish.gdshader")
	var painted := ShaderMaterial.new()
	painted.shader = program
	var p: Array = SETTINGS[family]
	var matt := maxf(.72,original.roughness) if family in [1,2,3] else original.roughness
	if family==0: matt = minf(.54,matt)
	painted.set_shader_parameter("base_colour",original.albedo_color)
	if coat_map:
		painted.set_shader_parameter("painted_skin",true)
		painted.set_shader_parameter("dye",original.albedo_texture)
	painted.set_shader_parameter("detail",detail)
	painted.set_shader_parameter("finish",Vector3(matt,original.metallic,.22 if family in [1,2,3] else .40))
	painted.set_shader_parameter("control",Vector3(p[0],p[1],p[2]))
	painted.set_shader_parameter("scale_uv",Vector2(p[3],p[4]))
	painted.set_shader_parameter("family",family)
	painted.set_shader_parameter("static_mapping",not actor)
	painted.set_shader_parameter("secondary_uv",bird)
	return painted
