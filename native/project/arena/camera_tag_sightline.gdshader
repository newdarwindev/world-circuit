shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 beam_color : source_color = vec4(0.34, 0.88, 0.92, 0.31);
uniform float clock = 0.0;

void fragment() {
	float pulse = 0.87 + 0.13 * sin(clock * 2.1);
	vec3 tint = beam_color.rgb * COLOR.rgb;
	ALBEDO = tint;
	EMISSION = tint * 0.62;
	ALPHA = beam_color.a * COLOR.a * pulse;
}
