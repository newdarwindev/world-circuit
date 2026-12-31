shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 timber : source_color;
uniform vec4 metal : source_color;
uniform float radius=3.4;
uniform float phase=0.;
uniform int venue=0;
varying vec3 point;
void vertex(){
	point=VERTEX;
}
float rand(float n){
	return fract(sin(n*13.9)*36523.37);
}
void fragment(){
	vec2 p=point.xz;
	float r=length(p);
	vec2 wood=mat2(vec2(.817,.576),vec2(-.576,.817))*p;
	float at=wood.y*4.7;
	float k=floor(at);
	float w=wood.x+3.*rand(k);
	float seam=1.-smoothstep(.003,.008,min(abs(fract(at)-.5)*.21,abs(fract(w*.415)-.5)*2.42));
	float grain=.5+.5*sin(wood.y*203.+sin(wood.x*2.1+24.*wood.y)+.37*sin(w*5.+wood.y*52.));
	float board=.83+.12*rand(floor(w*.415)+k*10.)+.07*grain;
	float v=pow(abs(sin(atan(p.x,p.y)*16.)),8.);
	float line=1.-smoothstep(.004,.013,min(abs(r-radius*.797),abs(r-radius*.948)));
	float orbit=1.-smoothstep(.001,.009,abs(r-radius*.90+.03*v));
	float star=1.-smoothstep(.004,.015,abs(r-(.42+.36*pow(abs(cos(atan(p.x,p.y)*4.)),6.))));
	float g=clamp(line+orbit+star*.84,0.,1.);
	ALBEDO=mix(timber.rgb*(board-seam*.17),metal.rgb,g)*(.79+.17*cos(r*.71));
	ROUGHNESS=.44+.11*grain-.08*g;
	METALLIC=.15+.58*g;
	SPECULAR=.26;
	EMISSION=metal.rgb*.14*g;
}
