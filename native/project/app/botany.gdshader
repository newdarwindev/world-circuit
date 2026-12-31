shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

void fragment() {
	vec3 base = pow(max(COLOR.rgb,vec3(.0)),vec3(2.15));
	bool petal = UV.y>1.5;
	float lateral = abs(UV.x-.5)*2.;
	float t = fract(UV.y);
	float vein = .0;
	if (UV.x>=0.) {
		float crest = smoothstep(.48,.50,abs(fract((t-.25*lateral+.05*lateral*lateral)*7.)-.5));
		vein = petal?.15*sin(lateral*27.) : (.065*crest+.5*(1.-smoothstep(.008,.035,lateral)));
		base *= .69+.28*t+.12*sin(3.14159*lateral);
		base += (.3*base+vec3(.11,.13,.02))*vein;
	}
	ALBEDO = base;
	ROUGHNESS = petal?.73:.46;
	SPECULAR = .28;
	RIM = .24;
	RIM_TINT = .55;
	EMISSION = base*(petal?.19:.035);
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
