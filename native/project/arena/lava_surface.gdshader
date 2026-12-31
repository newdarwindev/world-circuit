shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform float lava_time = 0.0;
varying vec3 lava_position;

void vertex() {
    lava_position = VERTEX;
    float wave_a = sin(VERTEX.x * 2.1 + lava_time * 1.4);
    float wave_b = sin(VERTEX.z * 2.8 - lava_time * 1.1);
    VERTEX.y += 0.045 * wave_a + 0.028 * wave_b;
}

void fragment() {
    vec2 flow = UV * vec2(9.0, 4.8) + vec2(lava_time * 0.08, -lava_time * 0.045);
    float seam_a = sin(flow.x * 5.4 + sin(flow.y * 3.1 + lava_time * 0.7));
    float seam_b = cos(flow.y * 6.0 - flow.x * 2.2 - lava_time * 0.55);
    float molten = smoothstep(0.48, 0.92, seam_a * seam_b * 0.5 + 0.5);
    float crest = smoothstep(0.71, 0.97, sin(flow.x * 2.8 + flow.y * 1.6 + lava_time * 0.9) * 0.5 + 0.5);
    vec3 deep = vec3(0.29, 0.035, 0.075);
    vec3 red = vec3(0.94, 0.12, 0.055);
    vec3 gold = vec3(1.0, 0.55, 0.11);
    vec3 core = vec3(1.0, 0.86, 0.38);
    vec3 color = mix(deep, red, smoothstep(0.08, 0.95, molten + crest * 0.28));
    color = mix(color, gold, molten * 0.42 + crest * 0.26);
    color = mix(color, core, crest * molten * 0.42);
    ALBEDO = color;
    EMISSION = color * (0.65 + crest * 1.25 + molten * 0.35);
    METALLIC = 0.08;
    ROUGHNESS = 0.23;
}
