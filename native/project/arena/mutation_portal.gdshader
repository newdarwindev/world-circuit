shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_prepass_alpha;

uniform vec4 accent : source_color = vec4(0.31, 0.91, 0.78, 1.0);
uniform float clock_seconds = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float swirl_a = sin(angle * 5.0 + radius * 18.0 - clock_seconds * 1.3);
	float swirl_b = cos(angle * 3.0 - radius * 27.0 + clock_seconds * 0.8);
	float band = exp(-abs(radius - 0.59 - swirl_a * 0.035) * 22.0);
	float inner = exp(-abs(radius - 0.30 - swirl_b * 0.025) * 18.0);
	float edge = 1.0 - smoothstep(0.79, 0.98, radius);
	float depth = 1.0 - smoothstep(0.18, 0.78, radius);
	vec3 ink = vec3(0.025, 0.035, 0.085);
	vec3 color = mix(ink, accent.rgb * (0.20 + band * 0.58 + inner * 0.28), edge);
	color += accent.rgb * max(band, inner) * 0.22;
	ALBEDO = color;
	EMISSION = accent.rgb * (band * 1.45 + inner * 0.86 + depth * 0.10);
	ALPHA = 1.0 - smoothstep(0.78, 0.98, radius);
	ROUGHNESS = 0.24;
}
