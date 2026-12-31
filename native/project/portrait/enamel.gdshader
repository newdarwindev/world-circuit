shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform vec3 pigment : source_color = vec3(1.);
uniform vec3 radiance : source_color = vec3(0.);
uniform vec4 finish = vec4(.6,0.,.4,0.);
void fragment() {
	ALBEDO=pigment;
	ROUGHNESS=finish.x;
	METALLIC=finish.y;
	SPECULAR=finish.z;
	EMISSION=radiance*finish.w;
}
