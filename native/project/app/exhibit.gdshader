shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
uniform vec3 glaze : source_color;
uniform vec3 ink : source_color;
uniform float proportions;
void fragment(){
	vec2 p = (UV - vec2(.50,.44)) * vec2(proportions,1.);
	float radius=length(p);
	float center=exp(-5.3*dot(p,p));
	float ring=abs(radius-.372);
	float outer=abs(radius-.383);
	float aa=max(fwidth(radius),.0005);
	float emboss=1.-smoothstep(.00016,.0004+aa,ring);
	emboss+=.54*(1.-smoothstep(.0001,.00038+aa,outer));
	vec3 dye=mix(ink*.13,ink,center);
	dye+=glaze*(.05+.26*center)*(1.-smoothstep(.08,.82,UV.y));
	dye+=vec3(.162,.079,.031)*exp(-12.*dot(p+vec2(.19,.19),p+vec2(.19,.19)));
	float glint=mix(.03,.30,1.-smoothstep(-.45,.31,p.y+.53*p.x));
	dye+=vec3(.96,.68,.36)*emboss*glint;
	float dust=fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.78,48.21)))*27343.892);
	ALBEDO=max(dye*(.985+.03*dust),vec3(.0001));
}
