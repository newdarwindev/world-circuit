shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 stain : source_color;
varying vec3 grain;
void vertex() {
    grain = VERTEX;
}
void fragment() {
    vec2 p = grain.xy;
    float curl = sin(17.*p.y+2.*cos(10.*p.x))*.70 + .3*cos(p.y*29.);
    float ring = .5+.5*sin(76.*p.x + curl + 8.*p.y);
    float pore = .5+.5*sin(175.*p.x + 1.8*curl + 22.*p.y);
    ALBEDO = stain.rgb * (.70+.14*ring+.056*pore);
    ROUGHNESS = .36 + .07*pore;
    METALLIC = .055;
    // Transmission from the garden at the far edges of the inset.
    EMISSION = stain.rgb * (.050 + .025*ring);
}
