shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

uniform float motion : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV;
	float phase = TIME * motion;
	float veil = smoothstep(0.04, 0.68, 1.0 - abs(p.y - 0.46) * 1.7);
	float spine_a = exp(-abs(p.x - (0.28 + 0.035 * sin(phase * 0.16))) * 25.0);
	float spine_b = exp(-abs(p.x - (0.72 - 0.026 * sin(phase * 0.13 + 1.4))) * 31.0);
	float arc = 0.5 + 0.5 * sin(p.x * 19.0 + p.y * 8.0 + phase * 0.21);
	float glimmer = pow(max(arc, 0.0), 12.0) * smoothstep(0.08, 0.42, p.y) * (1.0 - smoothstep(0.52, 0.95, p.y));
	float haze = clamp(veil * 0.055 + spine_a * 0.16 + spine_b * 0.12 + glimmer * 0.045, 0.0, 0.22);
	vec3 color = mix(vec3(0.26, 0.18, 0.48), vec3(0.30, 0.78, 0.76), clamp(spine_b + glimmer, 0.0, 1.0));
	color = mix(color, vec3(0.95, 0.65, 0.40), clamp(spine_a, 0.0, 0.72));
	ALBEDO = color;
	ALPHA = haze;
}
