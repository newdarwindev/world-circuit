shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 tint : source_color = vec4(0.16, 0.32, 0.31, 1.0);
uniform float clock_seconds = 0.0;
uniform bool reduced = false;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(cell);
	float b = hash21(cell + vec2(1.0, 0.0));
	float c = hash21(cell + vec2(0.0, 1.0));
	float d = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0);
	return length(p - a - ab * h);
}

float hairline(float distance_to_line, float width) {
	return 1.0 - smoothstep(width, width * 1.8, distance_to_line);
}

void fragment() {
	vec2 p = UV;
	vec2 centered = p - vec2(0.5);
	float edge = length(centered * vec2(0.84, 1.02));
	float vignette = smoothstep(0.25, 0.79, edge);
	vec3 ink_deep = vec3(0.010, 0.024, 0.033);
	vec3 ink_green = vec3(0.026, 0.069, 0.067);
	vec3 color = mix(ink_green, ink_deep, vignette * 0.82);
	color = mix(color, tint.rgb * 0.27, 0.22);

	// A restrained, non-repeating pressed-fibre variation.
	float grain = value_noise(p * vec2(176.0, 104.0)) - 0.5;
	color += grain * 0.010;
	float brushed = sin(p.x * 57.0 + p.y * 13.0) * 0.0012;
	color += brushed;

	// Low-contrast elliptical tooling, kept out of the HUD margins.
	vec2 ellipse_point = vec2((p.x - 0.5) * 0.88, (p.y - 0.5) * 1.03);
	float radius = length(ellipse_point);
	float arc_outer = hairline(abs(radius - 0.413), 0.0010);
	float arc_inner = hairline(abs(radius - 0.438), 0.00065);
	float arc_mask = smoothstep(0.108, 0.132, p.y) * (1.0 - smoothstep(0.868, 0.892, p.y));
	float arcs = max(arc_outer, arc_inner) * arc_mask;

	// Short Deco rails and small engraved ticks, with generous spacing.
	float rail_top = hairline(abs(p.y - 0.151), 0.00085);
	float rail_bottom = hairline(abs(p.y - 0.849), 0.00085);
	float rail_mask = smoothstep(0.105, 0.128, p.y) * (1.0 - smoothstep(0.872, 0.895, p.y));
	float rails = max(rail_top, rail_bottom) * rail_mask;
	float tick_top = 0.0;
	float tick_bottom = 0.0;
	for (int i = 0; i < 7; i++) {
		float x = 0.20 + float(i) * 0.10;
		float dx = abs(p.x - x);
		tick_top = max(tick_top, hairline(dx, 0.0007) * hairline(abs(p.y - 0.151), 0.0040));
		tick_bottom = max(tick_bottom, hairline(dx, 0.0007) * hairline(abs(p.y - 0.849), 0.0040));
	}

	// Sparse four-point constellations near the shoulders of the cabinet.
	float stars = 0.0;
	float links = 0.0;
	vec2 a = vec2(0.102, 0.171);
	vec2 b = vec2(0.128, 0.157);
	vec2 c = vec2(0.157, 0.174);
	vec2 d = vec2(0.187, 0.160);
	vec2 points[8];
	points[0] = a;
	points[1] = b;
	points[2] = c;
	points[3] = d;
	points[4] = vec2(1.0-a.x, a.y);
	points[5] = vec2(1.0-b.x, b.y);
	points[6] = vec2(1.0-c.x, c.y);
	points[7] = vec2(1.0-d.x, d.y);
	for (int i = 0; i < 8; i++) {
		stars = max(stars, hairline(length(p - points[i]), 0.0017));
	}
	links = max(links, hairline(segment_distance(p, a, b), 0.00055));
	links = max(links, hairline(segment_distance(p, b, c), 0.00055));
	links = max(links, hairline(segment_distance(p, c, d), 0.00055));
	links = max(links, hairline(segment_distance(p, points[4], points[5]), 0.00055));
	links = max(links, hairline(segment_distance(p, points[5], points[6]), 0.00055));
	links = max(links, hairline(segment_distance(p, points[6], points[7]), 0.00055));
	float constellation_mask = smoothstep(0.115, 0.140, p.y) * (1.0 - smoothstep(0.190, 0.207, p.y));
	stars *= constellation_mask;
	links *= constellation_mask;

	// A single slow reflected glint; reduced mode is perfectly still.
	float glint = 0.0;
	if (!reduced) {
		float drift = sin(clock_seconds * 0.19) * 0.12;
		vec2 glint_point = vec2(0.53 + drift, 0.151);
		glint = exp(-dot((p - glint_point) * vec2(17.0, 118.0), (p - glint_point) * vec2(17.0, 118.0))) * 0.028;
		glint += exp(-dot((p - vec2(glint_point.x, 0.849)) * vec2(17.0, 118.0), (p - vec2(glint_point.x, 0.849)) * vec2(17.0, 118.0))) * 0.018;
	}

	vec3 brass = mix(vec3(0.28, 0.19, 0.10), tint.rgb, 0.38);
	color += brass * (arcs * 0.17 + rails * 0.22 + tick_top * 0.24 + tick_bottom * 0.24);
	color += brass * (links * 0.19 + stars * 0.36 + glint);
	ALBEDO = max(color, vec3(0.0));
}
