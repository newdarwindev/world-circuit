shader_type canvas_item;
render_mode unshaded;
uniform vec4 opening = vec4(0.,0.,1.,1.);
void fragment(){
	// Preserve the entire original UI outside the calibrated 3D aperture.
	vec2 q=(UV-opening.xy)/opening.zw;
	if(all(greaterThanEqual(q,vec2(0.))) && all(lessThan(q,vec2(1.)))) discard;
	COLOR=texture(TEXTURE,UV);
}
