shader_type canvas_item;
render_mode unshaded;
uniform mat3 screen_from_plate;
uniform sampler2D feed : source_color, filter_linear, repeat_disable;
uniform vec2 fit;
uniform vec2 mask_points[64];
uniform vec4 mask_box;
uniform int boundary;
uniform int count;
uniform float roundness;
uniform float shape_aspect;

bool inside(vec2 uv, int start, int end) {
	bool odd = false;
	int j=end-1;
	for(int i=start;i<end;i++) {
		vec2 a = mask_points[i];
		vec2 b = mask_points[j];
		if((a.y > uv.y) != (b.y > uv.y)){
			if(uv.x < a.x+(uv.y-a.y)*(b.x-a.x)/(b.y-a.y)) {odd=!odd;}
		}
		j=i;
	}
	return odd;
}

void fragment() {
	vec3 p=screen_from_plate*vec3(UV,1.0);
	vec2 u=p.xy/p.z;
	if(p.z<=0.0 || min(u.x,u.y)<0.0 || max(u.x,u.y)>1.0) {discard;}
	if(count>2 && all(greaterThanEqual(UV,mask_box.xy)) && all(lessThanEqual(UV,mask_box.zw))) {
		if(inside(UV,0,boundary) || (boundary<count && inside(UV,boundary,count))) {discard;}
	}
	vec2 box=vec2(shape_aspect,1.0);
	vec2 edge=abs(u-0.5)*box-(box*0.5-roundness);
	float distance=length(max(edge,vec2(0.0)))+min(max(edge.x,edge.y),0.0)-roundness;
	float coverage=1.0-smoothstep(-0.003,0.0,distance);
	vec2 q=(u-0.5)/fit+0.5;
	vec3 rgb=texture(feed,q).rgb;
	if(min(q.x,q.y)<0.0 || max(q.x,q.y)>1.0){rgb=vec3(0.043,0.038,0.073);}
	vec3 glare=vec3(0.65,0.69,1.0)*0.04*pow(1.0-u.x,3.0)*(1.0-u.y);
	COLOR=vec4(rgb+glare,coverage);
}
