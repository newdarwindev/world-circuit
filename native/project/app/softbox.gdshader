shader_type sky;

// A small, static studio probe for curved glass, brass, lacquer and eyes.
// Visible walls and windows remain modeled; there is no background plate.
void sky() {
	vec3 d = EYEDIR;
	vec3 light = mix(vec3(.071,.049,.043),vec3(.17,.203,.27),smoothstep(-.21,.67,d.y));
	float left = dot(d,normalize(vec3(-1.0,1.30,.51)));
	float back = dot(d,normalize(vec3(.45,.51,-1.0)));
	float front = dot(d,normalize(vec3(.82,.7,.74)));
	light += vec3(1.50,1.05,.69)*smoothstep(.90,.932,left);
	light += vec3(.44,.69,1.)*smoothstep(.82,.88,back);
	light += vec3(.3,.21,.14)*smoothstep(.94,.959,front);
	COLOR = light;
}
