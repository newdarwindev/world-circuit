shader_type spatial;
render_mode cull_back;

uniform vec4 rubber_color : source_color = vec4(0.14, 0.19, 0.23, 1.0);
uniform float clock = 0.0;

void fragment() {
	vec2 p = UV * vec2(148.0, 226.0);
	float grain = sin(p.x + sin(p.y * 0.31)) * sin(p.y + p.x * 0.17);
	float dimples = step(0.42, fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453));
	float tone = 0.84 + 0.065 * grain + 0.045 * dimples;
	ALBEDO = rubber_color.rgb * tone;
	ROUGHNESS = 0.82;
	METALLIC = 0.025;
}
