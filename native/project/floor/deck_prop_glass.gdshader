shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform float clock = 0.0;

void fragment() {
	float diagonal = UV.x * 0.78 + UV.y * 0.22;
	float sweep_center = 0.18 + 0.64 * fract(clock * 0.025);
	float streak = 1.0 - smoothstep(0.0, 0.055, abs(diagonal - sweep_center));
	ALBEDO = vec3(0.55, 0.78, 0.88);
	EMISSION = vec3(0.11, 0.18, 0.24) * streak;
	ALPHA = 0.022 + 0.070 * streak;
}
