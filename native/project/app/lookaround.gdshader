shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D panorama : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform mat3 orientation;
uniform vec2 half_view;
void fragment() {
	vec2 p = (UV * 2. - 1.) * half_view;
	vec3 d = normalize(orientation * vec3(p.x,-p.y,-1.));
	vec2 uv = vec2(.5 + atan(d.x,-d.z)/TAU, .5 - asin(clamp(d.y,-1.,1.))/PI);
	// Wrap derivatives too. The back seam should keep the same mip.
	vec2 dx=dFdx(uv);
	vec2 dy=dFdy(uv);
	dx.x-=round(dx.x);
	dy.x-=round(dy.x);
	uv.y=clamp(uv.y,.00025,.99975);
	COLOR=textureGrad(panorama,uv,dx,dy);
	COLOR.a=1.;
}
