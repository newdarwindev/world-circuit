shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color;
uniform vec4 brass : source_color;
uniform vec2 pitch = vec2(12.,7.);
uniform float beat = 0.0;
// The projected feed is the image of this one offline game, never a capture
// of the operating system. Only the in-game rectangle is shown on the slab.
uniform bool routed=false;
uniform bool live_cast=false;
uniform sampler2D production : source_color, repeat_disable,filter_linear;
uniform sampler2D relay : source_color, repeat_disable,filter_linear;
uniform vec4 window = vec4(0.,0.,1.,1.);
float thread(vec2 p) {
	vec2 t=abs(fract(p-.5)-.5) / max(fwidth(p),vec2(.0001));
	return 1.-min(min(t.x,t.y),1.);
}
void fragment(){
	vec2 p = UV-.5;
	vec2 cells = p * pitch;
	float fleck = sin(43.*cells.x+sin(3.4*cells.y)+1.3*cos(cells.x*7.+cells.y*2.));
	float falloff = 1.1-.58*smoothstep(.01,.74,length(p));
	float seams = thread(cells*.5);
	float crosshair = 1.-smoothstep(.013,.035,length(fract(cells+.5)-.5));
	float side = min(.5-abs(p.x),(.5-abs(p.y))*pitch.y/pitch.x);
	float fillet = (1.-smoothstep(.0005,.0018,abs(side-.007))) + .41*(1.-smoothstep(.00045,.001,abs(side-.012)));
	float glow = .021 + .016*cos(beat+cells.x*.15+cells.y*.23);
	vec3 base=paint.rgb*(falloff+.018*fleck);
	vec2 q = window.xy+UV*window.zw;
	vec3 film=vec3(0.);
	float plate=1.;
	if (routed && all(greaterThanEqual(q,vec2(0.))) && all(lessThanEqual(q,vec2(1.)))) {
		plate=.31;
		film=texture(relay,q).rgb;
		// Lift the darks for the play surface and soften the peaks under the reliefs.
		film=pow(max(film,vec3(0.)),vec3(.81))*(.92-.52*smoothstep(.045,.72,length(p)));
	}
	if(live_cast){
		// The game owns the two cue strips, controls and credit tags.
		// The director's actual 3D lens fills the space between them.
		float rises=smoothstep(.117,.199,UV.y);
		float drops=1.-smoothstep(.825,.913,UV.y);
		float a=mix(1.,rises,1.-smoothstep(.24,.36,UV.x)+smoothstep(.52,.69,UV.x));
		float b=mix(1.,drops,1.-smoothstep(.21,.36,UV.x)+smoothstep(.64,.77,UV.x));
		float aperture=clamp(a*b,0.,1.);
		vec3 cast=texture(production,UV).rgb;
		film=mix(film,cast*.68,aperture);
		base*=.18;
	}
	ALBEDO=base*plate*.63;
	EMISSION=film+base*(.067+.16*plate)+brass.rgb*(fillet*.33+seams*.011+crosshair*glow*.62);
	ROUGHNESS=.67+.014*fleck;
	SPECULAR=.155;
	METALLIC=.085;
}
