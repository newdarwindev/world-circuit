shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.12, 0.20, 0.42, 1.0);
uniform vec4 edge_color : source_color = vec4(0.85, 0.68, 0.34, 1.0);
uniform float glow : hint_range(0.0, 1.0) = 0.08;

void fragment() {
	vec2 uv = UV;
	float grain = sin(uv.y * 142.0 + sin(uv.x * 17.0) * 2.4) * 0.026;
	float thread = sin(uv.x * 88.0 + cos(uv.y * 19.0)) * 0.012;
	float page_band = smoothstep(0.74, 0.77, uv.y) * (1.0 - smoothstep(0.88, 0.91, uv.y));
	float gilt = step(0.985, uv.x) + step(0.985, uv.y) + step(uv.x, 0.015);
	vec3 cover = base_color.rgb * (0.90 + grain + thread);
	vec3 pages = mix(base_color.rgb, vec3(0.83, 0.78, 0.63), 0.72 + grain);
	ALBEDO = mix(cover, pages, page_band);
	ALBEDO = mix(ALBEDO, edge_color.rgb, clamp(gilt, 0.0, 1.0) * 0.42);
	METALLIC = 0.18;
	ROUGHNESS = 0.47 + abs(thread) * 1.8;
	EMISSION = base_color.rgb * glow * (0.82 + 0.18 * sin(uv.x * 9.0 + uv.y * 13.0));
}
