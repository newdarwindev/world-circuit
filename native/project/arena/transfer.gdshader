shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint:source_color;
uniform float clock=0.;
uniform float contact=0.;
uniform float wave=0.;
uniform bool quiet=false;
void fragment(){
	vec2 p=UV*vec2(6.3,2.85);
	vec2 q=abs(UV*2.-1.);
	float edge=max(q.x,q.y);
	float wire=pow(max(0.,edge-.006),33.);
	float pulses=quiet?0.:.35+.65*pow(.5+.5*cos(p.x*3.+clock*2.-p.y*1.33),5.);
	float d=length(p-vec2(contact,2.1));
	float ring=(1.-smoothstep(.02,.10,abs(d-(1.-wave)*2.95)))*wave;
	float fill=.012+.026*wave;
	float g=.11*wire+.2*pulses*wire+.47*ring+fill;
	ALBEDO=tint.rgb;
	ALPHA=clamp(g,0.,.8);
}
