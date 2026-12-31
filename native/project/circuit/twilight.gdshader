shader_type canvas_item;
render_mode unshaded;
uniform vec4 tint : source_color = vec4(0.17,0.44,0.43,1.);
uniform vec2 center = vec2(.28,.48);
uniform vec2 metric = vec2(1.75,1.);
uniform float phase;
float hash21(vec2 p) {
	vec3 g=fract(vec3(p.xyx)*vec3(.1031,.1099,.1137));
	g+=dot(g,g.yzx+33.33);
	return fract((g.x+g.y)*g.z);
}
float n2(vec2 p) {
	vec2 k=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(k),hash21(k+vec2(1.,0.)),f.x),
		mix(hash21(k+vec2(0.,1.)),hash21(k+vec2(1.)),f.x),f.y);
}
float pinpoints(vec2 p) {
	vec2 cell=floor(p);
	float seed=hash21(cell);
	vec2 at=vec2(seed,hash21(cell.yx-230.))*.7+.15;
	float size=.02+.066*seed;
	float gleam=1.0-smoothstep(0.,size,distance(fract(p),at));
	return step(.65,hash21(cell+44.))*gleam*(.58+.37*sin(phase+seed*46.));
}
void fragment() {
	vec2 p=(UV-center)*metric;
	float r=length(p);
	vec2 space=vec2(p.x*2.17,p.y*3.2)+vec2(10.1,7.1);
	float cloud=.60*n2(space)+.25*n2(space*2.1)+.12*n2(space*5.6)+.03*n2(space*16.);
	float halo=exp(-4.55*r*r);
	float high=clamp(1.0-UV.y*.9,0.,1.);
	vec3 sky=mix(vec3(.010,.012,.035),vec3(.052,.078,.182),high);
	sky+=halo*mix(vec3(.21,.083,.17),tint.rgb,.63) * (.22+.69*cloud);
	sky+=vec3(.09,.055,.172)*exp(-2.0*dot(p-vec2(.10,-.205),p-vec2(.10,-.205)))*cloud;
	sky+=vec3(.26,.136,.083)*pow(1.-abs(clamp(p.y-.10,-1.,1.)),6.)*halo;
	float dots=pinpoints(p*vec2(37.,37.))+.43*pinpoints(10.+p*69.);
	sky+=mix(vec3(.84,.77,.55),vec3(.47,.75,.85),cloud)*dots;
	sky*=mix(1.,.52,smoothstep(.43,.84,UV.x));
	sky*=1.-.82*smoothstep(.62,.99,UV.y);
	sky*=.62+.38*smoothstep(0.,.24,UV.y);
	sky+=(hash21(floor(FRAGCOORD.xy))-.5)*.013;
	COLOR=vec4(max(vec3(.001),sky),1.);
}
