shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Pixel centres in a right-handed Godot frame. Forward is -Z at u=.5.
// The cube meets itself within the guard band, before the last texel.
uniform sampler2D north : source_color, filter_linear, repeat_disable;
uniform sampler2D east : source_color, filter_linear, repeat_disable;
uniform sampler2D south : source_color, filter_linear, repeat_disable;
uniform sampler2D west : source_color, filter_linear, repeat_disable;
uniform sampler2D top : source_color, filter_linear, repeat_disable;
uniform sampler2D bottom : source_color, filter_linear, repeat_disable;
uniform float scale = 1.0;

void fragment() {
	float yaw = (UV.x-.5)*TAU;
	float pitch = (.5-UV.y)*PI;
	vec3 dir = vec3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch));
	vec3 axis = abs(dir);
	vec2 p;
	if (axis.y>=max(axis.x,axis.z)) {
		if (dir.y>0.) {
			p = vec2(dir.x,-dir.z);
			COLOR = texture(top, .5 + scale*.5*p/axis.y);
		} else {
			p = vec2(dir.x,dir.z);
			COLOR = texture(bottom, .5 + scale*.5*p/axis.y);
		}
	} else if (axis.x>=axis.z) {
		if (dir.x>0.) {
			p = vec2(dir.z,-dir.y);
			COLOR = texture(east, .5 + scale*.5*p/axis.x);
		} else {
			p = vec2(-dir.z,-dir.y);
			COLOR = texture(west, .5 + scale*.5*p/axis.x);
		}
	} else {
		if (dir.z<0.) {
			p = vec2(dir.x,-dir.y);
			COLOR = texture(north, .5 + scale*.5*p/axis.z);
		} else {
			p = vec2(-dir.x,-dir.y);
			COLOR = texture(south, .5 + scale*.5*p/axis.z);
		}
	}
	COLOR.a=1.;
}
