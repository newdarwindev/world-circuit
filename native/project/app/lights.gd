extends Node3D
## Warm desk key and cool skylight. Color and contrast are tied to the room.
var energy := 1.0
var cinematic := true
var environment := Environment.new()
var sunlight: DirectionalLight3D
var key: SpotLight3D
var rim: OmniLight3D
var practical: OmniLight3D
var screen: OmniLight3D

func setup(lite: bool) -> void:
	cinematic = not lite and RenderingServer.get_current_rendering_method() == "forward_plus"
	var world := WorldEnvironment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("241b3d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c5c8ff")
	environment.ambient_light_energy = 0.32
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.045
	environment.tonemap_white = 5.8
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.055
	environment.adjustment_saturation = 1.025
	if cinematic:
		var probe:=Sky.new()
		probe.process_mode=Sky.PROCESS_MODE_QUALITY
		probe.radiance_size=Sky.RADIANCE_SIZE_128
		var shade:=ShaderMaterial.new()
		shade.shader=Shader.new()
		shade.shader.code=FileAccess.get_file_as_string("res://app/softbox.gdshader")
		probe.sky_material=shade
		environment.sky=probe
		environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		environment.ssao_enabled = true
		environment.ssao_radius = 0.23
		environment.ssao_intensity = 2.8
		environment.ssao_light_affect = 0.58
		environment.glow_enabled = true
		environment.glow_hdr_threshold = 1.18
		environment.glow_intensity = 0.18
		environment.glow_strength = 0.73
		environment.glow_bloom = 0.0
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	world.environment = environment
	add_child(world)
	sunlight = DirectionalLight3D.new()
	add_child(sunlight)
	sunlight.look_at(Vector3(-1.7,-2.1,0.46))
	sunlight.light_angular_distance = 1.75
	sunlight.light_energy = 0.74
	sunlight.shadow_enabled = false
	key = SpotLight3D.new()
	add_child(key)
	key.position = Vector3(-1.91, 2.29, 1.33)
	key.look_at(Vector3(-0.43, 1.13, 0.07))
	key.spot_angle = 42.5
	key.spot_angle_attenuation = 1.16
	key.spot_range = 5.5
	key.light_color = Color("ffddae")
	key.light_energy = 2.55
	key.light_size = 0.135 if cinematic else 0.0
	key.light_specular = 0.55
	key.shadow_enabled = true
	key.shadow_blur = 1.55
	key.shadow_bias = 0.025
	key.shadow_normal_bias = 0.56
	key.shadow_opacity = 0.82
	rim = point(Vector3(0.06, 1.96, -0.71), Color("c8baff"), 2.0, 2.65)
	practical = point(Vector3(-1.18, 1.30, -0.5), Color("ff9542"), 1.3, 2.7)
	screen = point(Vector3(-0.11, 1.08, 0.70), Color("8fbaff"), 0.19, 1.32)
	screen.light_cull_mask = 4

func point(pos: Vector3, color: Color, power: float, spread: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	add_child(light)
	light.position = pos
	light.light_color = color
	light.light_energy = power
	light.omni_range = spread
	light.light_specular = 0.13
	light.light_size = 0.048 if cinematic else 0.0
	return light

func relight(artist: String) -> void:
	var evening := artist in ["owl","bat","leopard","wolf","cat"]
	var golden := artist in ["lion","ganesha","otter","fox","bear"]
	sunlight.light_color = Color("a39bff") if evening else Color("ffdeac") if golden else Color("ffe8ca")
	sunlight.light_energy = 0.23 if evening else 0.38 if golden else 0.54
	practical.light_energy = 0.31 if evening else 0.24
	rim.light_color = Color("9870ff") if evening else Color("ffb25e") if golden else Color("a6e1ff")
	rim.light_energy = 0.93 if evening else 0.71
	key.light_color = Color("ffc798") if evening else Color("ffdaae")
	screen.light_energy = 0.052 if evening else 0.042
	environment.ambient_light_color=Color("a795ed") if evening else Color("b4c7ff")
	environment.ambient_light_energy=.23 if evening else .265
	# Present the dark coat with a soft, cool edge from the projected wall.
	if artist=="bat":
		screen.light_energy=.31
		rim.light_energy=1.61
		environment.ambient_light_energy=.34
