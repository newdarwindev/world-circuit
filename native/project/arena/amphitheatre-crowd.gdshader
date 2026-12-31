shader_type spatial;
render_mode cull_disabled;

uniform float amphitheatre_clock = 0.0;
uniform float amphitheatre_celebration = 0.0;
uniform bool amphitheatre_reduced = false;

void vertex() {
	if (!amphitheatre_reduced && amphitheatre_celebration > 0.001) {
		float wave = sin(amphitheatre_clock * 2.1 + VERTEX.x * 2.3 + VERTEX.z * 1.7);
		VERTEX.y += wave * amphitheatre_celebration * 0.038;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.68;
	METALLIC = 0.02;
}
