shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 zenith:source_color;
uniform vec4 ember:source_color;
uniform vec4 setting:source_color;
uniform vec4 ridge:source_color;
uniform int scene=0;
uniform float seconds=0.;
uniform bool reduced=false;

float seed(vec2 p){
	vec3 z=fract(p.xyx*vec3(.103,.109,.137));
	z+=dot(z,z.yzx+19.19);
	return fract((z.x+z.y)*z.z);
}
float flow(vec2 p){
	vec2 j=floor(p);
	vec2 a=fract(p); a=a*a*(3.-2.*a);
	return mix(mix(seed(j),seed(j+vec2(1,0)),a.x),
		mix(seed(j+vec2(0,1)),seed(j+vec2(1)),a.x),a.y);
}
float roll(vec2 p){
	return .54*flow(p)+.27*flow(1.97*p+12.5)+.14*flow(3.92*p-9.2)+.05*flow(10.12*p);
}
float crown(float x,float k) {
	float m=roll(vec2(x*9.,k));
	return .75+.037*k-.31*m+.032*sin(x*29.+7.*k)+.023*cos(x*62.+13.*k);
}
void fragment(){
	vec2 q=UV;
	float t=reduced?0.:seconds;
	float vert=smoothstep(.094,.74,q.y);
	vec3 sky=mix(zenith.rgb,ember.rgb,vert*.95);
	sky=mix(sky,setting.rgb,smoothstep(.41,.75,q.y)*.74);
	vec2 s=(q-vec2(.501,.455))*vec2(1.8,1.);
	float d=length(s);
	vec3 light=setting.rgb*1.3+vec3(.11,.06,.032);
	sky+=light*.20/(1.+23.*d*d);
	float sun=smoothstep(.133,.131,d);
	sky+=light*(.31*exp(-d*8.4)+.40*exp(-abs(d-.125)*36.));
	sky=mix(sky,light*1.8,sun*.87);
	if(scene==2){
		vec2 ring=mat2(vec2(.975,.221),vec2(-.221,.975))*s;
		float v=length(ring*vec2(1.,4.92));
		float orbits=exp(-abs(v-.193)*135.)+.57*exp(-abs(v-.181)*430.);
		sky+=setting.rgb*orbits*float(ring.y>0.||d>.13)*1.55;
	}
	if(!reduced){
		float beam=.55+.45*sin(28.*atan(s.x,s.y)+.079*t);
		sky+=light*.034*beam*exp(-d*3.8);
	}
	vec2 points=vec2(q.x*88.,q.y*49.);
	float z=seed(floor(points));
	vec2 ray=(fract(points)-.5)*vec2(1.,1.04);
	float sparkle=.4+.6*pow(.5+.5*cos(z*17.+t*1.47),2.);
	float spike=exp(-length(ray*vec2(14.,64.)))+exp(-length(ray*vec2(80.,13.)));
	sky+=vec3(1.,.85,.7)*step(.93,z)*spike*1.8*sparkle*(1.-smoothstep(.38,.69,q.y))*(1.-sun);
	float cloud=roll(vec2(q.x*5.6+t*.009,q.y*16.9+cos(q.x*6.)*.41));
	float haze=smoothstep(.52,.76,cloud)*smoothstep(.16,.55,q.y);
	sky=mix(sky,light*1.28,haze*.42);
	for(int i=0;i<3;i++){
		float v=float(i);
		float top=crown(q.x,1.15*v);
		float f=smoothstep(top-.0018,top+.0018,q.y);
		vec3 color=mix(ridge.rgb,ember.rgb,.42-v*.12);
		sky=mix(sky,color,f);
	}
	if(scene==1 && q.y>.705){
		float shimmer=pow(flow(vec2(q.x*42.,q.y*303.+t*1.25)),2.);
		sky=mix(sky,mix(ridge.rgb,ember.rgb,shimmer+.22)+exp(-abs(s.x)*7.)*vec3(.37,.24,.12)*shimmer,.92);
	}
	ALBEDO=sky*(.74-.21*length(q-.5));
}
