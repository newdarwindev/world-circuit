shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Painted sclera and iris are UV-registered on a curved eye patch.
uniform sampler2D painted_eye : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 pigment : source_color;
uniform mat4 home_head;
uniform mat4 head_home;
uniform vec3 action;
uniform float blink;
varying float side;
void vertex() {
	vec3 p=(home_head*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	side=sign(p.x);
	vec2 d=(UV-.5)*vec2(1.,-1.);
	float amp=max(0.,1.-length(d*vec2(2.65,4.85)));
	p.z+=blink*amp*.0027;
	VERTEX=(inverse(MODEL_MATRIX)*head_home*vec4(p,1.)).xyz;
}
void fragment() {
	vec2 d = (UV-.5)*vec2(.2,-.2);
	float x = d.x*side/.074;
	float q = d.y-.16*d.x*side;
	float v = q/((q>0.0 ? .041 : .034)*(1.-.25*x*x));
	float edge=sqrt(max(.0001,1.-x*x));
	float shut=(-.245+.27*x*x)*edge;
	float high=mix(edge,shut,blink);
	float low=mix(-edge,shut,blink);
	float gap = min(high-v,v-low);
	float open = smoothstep(.005,.060,gap);
	if (blink>.998) open=0.;
	vec2 uv=UV-.5-action.xy*vec2(5.,-5.);
	float r=length(uv);
	uv/=mix(max(.83,action.z),1.,smoothstep(.048,.18,r));
	vec3 eye=texture(painted_eye,uv+.5).rgb;
	float lit=1.-.37*smoothstep(.05,.96,v);
	float glint=1.-smoothstep(.025,.07,length(uv-vec2(-.081,-.078)));
	eye=eye*lit+vec3(.13,.089,.047)*glint;
	vec3 fur=pigment.rgb*(.70+.145*edge+.095*v+.025*sin(146.*x+v*9.));
	float line=smoothstep(-.132,-.028,gap);
	vec3 lid=mix(fur,vec3(.036,.012,.009),line);
	ALBEDO=mix(lid,eye,open);
	ROUGHNESS=mix(.78,.235,open);
	SPECULAR=mix(.15,.27,open);
	EMISSION=open*(.4*smoothstep(.73,.9,eye.r)*smoothstep(.74,.97,eye.b)*eye+.06*eye);
}
