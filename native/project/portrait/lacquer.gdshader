shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec3 dye : source_color=vec3(1.0);
uniform float rough=0.25;
uniform float metallic=0.1;
uniform bool variable_tint=true;
void fragment() {
	vec3 shell=variable_tint ? pow(COLOR.rgb,vec3(2.2)) : vec3(1.);
	ALBEDO=dye*shell;
	ROUGHNESS=rough;
	METALLIC=metallic;
	SPECULAR=.42;
	CLEARCOAT=rough<.3?.63:.12;
	CLEARCOAT_ROUGHNESS=.17;
	RIM=.21;
	RIM_TINT=.82;
}
