shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// Thin weather layers beyond the modeled window. Take phase drives all motion
// including the 8-second seam, so a reverse seek gives the same sky.
uniform vec4 zenith : source_color;
uniform vec4 veil : source_color;
uniform vec4 gleam : source_color;
uniform float night = 0.0;
uniform float shower = 0.0;
uniform float phase = 0.0;

float seed(vec2 p) {
    vec3 s = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
    s += dot(s, s.yzx + 31.71);
    return fract((s.x + s.y) * s.z);
}
float haze(vec2 p) {
    vec2 k = floor(p);
    vec2 f = fract(p);
    f = f*f*(3.-2.*f);
    return mix(mix(seed(k),seed(k+vec2(1.,0.)),f.x),
               mix(seed(k+vec2(0.,1.)),seed(k+vec2(1.)),f.x),f.y);
}
void fragment() {
    vec2 uv = UV;
    vec2 sky = vec2(uv.x * 1.96,1.-uv.y);
    vec2 drift = vec2(.21*sin(phase),.065*cos(phase));
    float bank = .65*haze(sky*vec2(3.4,9.)+drift)
               + .25*haze(sky*vec2(8.5,26.)+1.8*drift)
               + .10*haze(sky*vec2(21.,48.)+3.*drift);
    vec3 low = mix(veil.rgb,gleam.rgb,mix(.43,.11,night));
    vec3 col = mix(low,zenith.rgb*.62,smoothstep(.04,.9,sky.y));
    col += mix(vec3(.40,.36,.32), vec3(.04,.062,.123),night) * smoothstep(.42,.84,bank);
    vec2 cluster = sky*36.;
    vec2 patch = floor(cluster);
    float salt = seed(patch);
    vec2 centre = vec2(.18)+.64*vec2(seed(patch.yx+1.),seed(patch+8.));
    float radius = length(fract(cluster)-centre);
    float star = step(.90,salt) * (.76+.24*sin(phase*2. + 425.*salt));
    col += night*star*(1.-smoothstep(.010,.083,radius))*vec3(1.4,1.20,1.02);
    vec2 rain = vec2(sky.x - .11*sky.y,sky.y)*vec2(75.,9.);
    float ripple = seed(vec2(floor(rain.x),.3));
    float streak = abs(fract(rain.y+phase*.63661977236+ripple)-.5);
    col += shower*step(.48,ripple)*.19*(1.-smoothstep(.0,.17,streak))*(1.-smoothstep(.0,.06,abs(fract(rain.x)-.5)));
    ALBEDO = col;
}
