shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 pigment : source_color;
uniform float glow = 0.;
void fragment() {
    ALBEDO = pigment;
    EMISSION = pigment * glow;
}
