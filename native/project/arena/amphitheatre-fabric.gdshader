shader_type spatial;
render_mode cull_disabled;

uniform vec4 amphitheatre_tint : source_color = vec4(0.45, 0.67, 0.61, 1.0);
uniform float amphitheatre_clock = 0.0;
uniform float amphitheatre_celebration = 0.0;
uniform bool amphitheatre_reduced = false;

void vertex() {
	if (!amphitheatre_reduced) {
		float breath = sin(amphitheatre_clock * 0.63 + VERTEX.x * 0.58 + VERTEX.y * 0.34);
		VERTEX.z += breath * 0.024 + amphitheatre_celebration * breath * 0.020;
	}
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, amphitheatre_tint.rgb, 0.12 + amphitheatre_celebration * 0.04);
	ROUGHNESS = 0.62;
	METALLIC = 0.08;
}
