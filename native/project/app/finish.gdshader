shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_colour : source_color = vec4(1.0);
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 finish = vec3(0.65, 0.0, 0.32);
uniform vec3 control = vec3(0.5, 0.0005, 0.0);
uniform vec2 scale_uv = vec2(1.0);
uniform int family = 0;
uniform bool static_mapping;
uniform bool secondary_uv;
uniform bool painted_skin;
uniform sampler2D dye : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 local_point;
varying vec3 local_normal;

void vertex() {
	local_point = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	// Small closed vanes use a dedicated UV island. In both cases the
	// high-frequency brush direction follows the animated mesh.
	vec2 uv = UV;
	if (static_mapping) {
		vec3 n = abs(normalize(local_normal));
		uv = (n.y > max(n.x, n.z)) ? local_point.xz :
			((n.z > n.x) ? local_point.xy : local_point.zy);
	}
	float tint = 1.0;
	float edge = 0.0;
	if (family == 3 && secondary_uv && uv.x > 1.8) {
		float rib = abs(uv.x-2.5)*2.0;
		float tip = 1.0-uv.y;
		uv.y += rib*(.075+.045*tip);
		uv.x = rib*.43+.05*tip;
		edge = smoothstep(.82,1.0,rib);
		float core = 1.0-smoothstep(.015,.06,rib);
		tint = .65+.33*smoothstep(.0,.86,tip)+.18*core-.19*edge;
	}
	vec3 texel = texture(detail,uv*(painted_skin ? vec2(5.1,1.5) : scale_uv)).rgb*2.0-1.0;
	float h = texel.g * control.y*(painted_skin ? .35 : 1.);
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec3 nx = cross(py,NORMAL), ny = cross(NORMAL,px);
	float det = dot(px,nx);
	vec3 gradient = (nx*dFdx(h) + ny*dFdy(h))*sign(det)/max(abs(det),0.00000001);
	NORMAL = normalize(NORMAL - clamp(gradient,vec3(-.42),vec3(.42)));

	// A softer lip on felt and feather edges, directional pores on walnut,
	// and minute variation in clear-coat roughness.
	float shade = max(.15, 1.0+control.x*texel.r);
	vec3 warmth = vec3(1.0,.97-.045*texel.r,.95-.08*texel.r);
	ALBEDO = base_colour.rgb * tint * shade * mix(vec3(1.),warmth,float(family==0 || family==3));
	if (painted_skin) {
		ALBEDO = texture(dye,UV).rgb*(.88+.21*texel.r);
	}
	ROUGHNESS = clamp(finish.x+.054*texel.b,0.1,1.0);
	METALLIC = finish.y;
	SPECULAR = finish.z;
	RIM = control.z*(.85+.15*texel.g);
	RIM_TINT = .72;
	AO = clamp(1.+texel.g*.18-edge*.06,.60,1.);
	AO_LIGHT_AFFECT = .56;
}
