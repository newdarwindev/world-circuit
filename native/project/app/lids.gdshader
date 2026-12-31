shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float closure;
uniform vec4 pigment : source_color;
uniform vec4 lash : source_color;
uniform float tilt;
uniform float softness;
uniform float warm;
void fragment() {
	vec2 p=UV*2.-1.;
	float span=sqrt(clamp(1.-p.x*p.x,0.,1.));
	float line=(-.24+.26*p.x*p.x+tilt*p.x)*span;
	float cap=mix(span,line,closure);
	float bottom=mix(-span,line,closure);
	if (p.y<cap && p.y>bottom) { discard; }
	float edge=min(abs(p.y-cap),abs(p.y-bottom));
	float rim=smoothstep(.01,.065+softness*.024,edge);
	float ray=sin(p.x*127.+p.y*5.+p.y*p.y*7.);
	float speck=cos(p.x*353.+p.y*12.+sin(p.y*6.));
	float details=1.+softness*(.035*ray+.038*speck);
	vec3 grain=pigment.rgb*details*(.80+.19*span+.085*p.y);
	ALBEDO=mix(lash.rgb,grain,rim);
	ROUGHNESS=.71+softness*.06;
	SPECULAR=.24;
	RIM=.12+softness*.05;
	RIM_TINT=.92;
	AO=.75+.20*rim;
}
