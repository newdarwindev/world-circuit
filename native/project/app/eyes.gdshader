shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The real iris, pupil and catchlight meshes move together in head space.
// The authored sclera, brow and socket remain attached to the skull.
uniform mat4 head_home;
uniform mat4 home_head;
uniform vec4 tint : source_color;
uniform vec4 anchor; // half span, height, asymmetry, nominal radius
uniform vec3 action; // horizontal, vertical, dilation
uniform int lens_piece;
varying vec2 iris_uv;
varying float anatomical;

void vertex(){
	vec4 p = home_head * MODEL_MATRIX * vec4(VERTEX,1.);
	vec2 center = vec2(sign(p.x)*anchor.x + anchor.z,anchor.y);
	vec2 d = p.xy-center;
	iris_uv = d/anchor.w;
	float mask = step(length(d),anchor.w*2.0);
	anatomical=mask;
	if (mask>.5) {
		vec2 travel = action.xy;
		// Allow the specular bead to move more slowly than the iris.
		if (lens_piece==2) travel*=.64;
		if (lens_piece==1) p.xy+=d*(action.z-1.);
		p.xy += travel;
		p.z -= (dot(travel,travel)+1.1*dot(d,travel)) / max(.105,anchor.w*3.12);
		VERTEX = (inverse(MODEL_MATRIX) * head_home * p).xyz;
	}
}

void fragment(){
	vec3 colour = tint.rgb;
	if (lens_piece==0 && anatomical>.5) {
		float rad = length(iris_uv);
		float angle = atan(iris_uv.y,iris_uv.x);
		float lines = .16*sin(53.*angle+rad*4.) + .10*sin(97.*angle+rad);
		lines *= 1.-smoothstep(.06,.21,fwidth(angle));
		float limbus = 1.-.5*smoothstep(.78,1.06,rad);
		float glow = 1.-smoothstep(.34,.75,rad);
		colour *= (1.+lines+.34*glow)*limbus*(1.-.40*iris_uv.y);
		colour += vec3(.063,.038,.009)*glow;
	}
	if (lens_piece==1) colour=colour*.5 + vec3(.003,.003,.006);
	ALBEDO=colour;
	METALLIC=.02;
	SPECULAR=lens_piece==2?.46:.34;
	ROUGHNESS=lens_piece==0?.245:.18;
	if (lens_piece==2) EMISSION=tint.rgb*.7;
}
