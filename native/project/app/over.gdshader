shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D under : hint_screen_texture, filter_nearest, repeat_disable;
uniform float opacity;
uniform vec4 crop = vec4(0.0,0.0,1.0,1.0);
uniform bool premultiplied = false;

vec3 decode_rgb(vec3 rgb) {
	return mix(rgb/12.92,pow((rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),rgb));
}
vec3 display_rgb(vec3 rgb) {
	return mix(12.92*rgb,1.055*pow(max(vec3(0.0),rgb),vec3(1.0/2.4))-0.055,step(vec3(0.0031308),rgb));
}
void fragment() {
	vec4 source=texture(TEXTURE,UV*crop.zw+crop.xy);
	float a=source.a*opacity;
	if (a<0.00001){discard;}
	vec3 base=textureLod(under,SCREEN_UV,0.0).rgb;
	vec3 color=source.rgb;
	if(premultiplied){color=clamp(color/max(source.a,0.0001),vec3(0.),vec3(1.));}
	vec3 lin=mix(decode_rgb(base),decode_rgb(color),a);
	COLOR=vec4(display_rgb(lin),1.0);
}
