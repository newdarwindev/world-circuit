shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform vec4 team_a:source_color = vec4(.02,.58,.55,1.);
uniform vec4 team_b:source_color = vec4(.88,.32,.22,1.);
uniform vec4 gold:source_color = vec4(1.,.7,.28,1.);
uniform vec2 position;
uniform int zone=1;
uniform float energy=0.;
uniform float pulse=0.;
uniform bool circuit=false;
uniform vec4 location:source_color;
varying vec2 field;
void vertex(){ field=VERTEX.xz; }
float rule(float sd,float width) {
	float e=max(fwidth(sd)*.68,.002);
	return 1.-smoothstep(width-e,width+e,abs(sd));
}
float hash(vec2 p){
	vec3 z=fract(p.xyx*.1031);
	z+=dot(z,z.yxz+33.33);
	return fract((z.x+z.y)*z.z);
}
void fragment(){
	vec2 p=field;
	vec2 q=abs(p);
	float z=step(-3.,p.x)+step(3.,p.x);
	vec3 tint=z<.5 ? team_a.rgb : (z>1.5?team_b.rgb:gold.rgb);
	if(circuit)tint=location.rgb;
	float selected=1.-step(.49,abs(z-float(zone)));
	float band=floor(p.y*3.3);
	float s=p.x+1.78*hash(vec2(12.,band));
	vec2 wood=vec2(s/2.6,p.y*3.3);
	float tile=hash(floor(wood));
	float groove=min(abs(fract(wood.y)-.5)*.303,abs(fract(wood.x)-.5)*2.6);
	float grain=sin(192.*p.y+5.*sin(p.y*17.+sin(s*3.2)+tile)+2.*cos(s*3.));
	vec3 base=mix(vec3(.016,.041,.068),tint,.24+selected*.09);
	base*=1.08+.13*tile+.044*grain-.21*rule(groove,.005);
	float line=0.;
	line+=rule(q.x-8.83,.022)+rule(q.y-2.98,.022);
	line+=rule(q.x-8.72,.009)+rule(q.y-2.87,.009);
	float circle=length(p);
	line+=rule(circle-1.11,.027)+.55*rule(circle-1.21,.009);
	line+=rule(p.x,.016)*(1.-step(.45,fract(p.y*4.)));
	line+=rule(length(vec2(q.x-8.84,p.y))-2.21,.019);
	line+=rule(q.x-7.93,.018);
	line+=rule(q.x-3.,.023)*(.42+.58*step(.5,fract(p.y*3.)));
	float v=length(p-position);
	float stamp=smoothstep(.19,.32,v);
	float rim=rule(v-.38,.015);
	float chevron=rule(abs(p.x)-5.42-abs(p.y)*.65,.046)*(1.-smoothstep(.4,.61,q.y));
	float arrows=chevron+.6*rule(abs(p.x)-4.99-abs(p.y)*.65,.029)*(1.-smoothstep(.4,.56,q.y));
	float diamond=rule(q.x+q.y-.47,.042)+rule(q.x+q.y-.32,.013);
	float edge=rule(q.x-3.,.056);
	vec3 ink=mix(vec3(.57,.74,.77),tint,.34);
	vec3 surface=mix(base,ink,clamp(line*.77+arrows*.62+diamond*.84,0.,1.));
	ALBEDO=surface*(.63+.37*stamp);
	ROUGHNESS=.38+.08*tile+.04*grain;
	METALLIC=.22;
	SPECULAR=.30;
	EMISSION=tint*(.034+.3*edge+.18*arrows+.15*diamond+.35*energy*exp(-v*1.65))
			+vec3(1.,.82,.54)*rim*(.22+.25*pulse);
}
