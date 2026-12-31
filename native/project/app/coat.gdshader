shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 fur_normal;
void vertex() {
	fur_normal=MODELVIEW_NORMAL_MATRIX*NORMAL;
}
void fragment() {
	NORMAL=normalize(fur_normal);
	// Normals point away from the parent skin on both sides of each fibre.
	vec3 dye = pow(COLOR.rgb,vec3(2.2));
	ALBEDO = dye * (0.69 + 0.52 * UV.y);
	ROUGHNESS = 0.84;
	SPECULAR = 0.22;
	RIM = 0.23 * smoothstep(0.0,1.0,UV.y);
	RIM_TINT = 0.82;
}
