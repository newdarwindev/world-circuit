shader_type spatial;
uniform vec4 varnish:source_color = vec4(1.,.85,.42,1.);
uniform float strength=0.;
varying vec3 q;
void vertex(){q=VERTEX;}
void fragment(){
	vec3 p=normalize(q);
	float rib=abs(p.x-.38*sin(p.y*4.+p.z*2.));
	float inner=abs(abs(p.z)-.63+.12*cos(p.x*3.+p.y*2.));
	float ink=1.-smoothstep(.038,.059,min(inner,rib));
	float glow=1.-smoothstep(.007,.031,abs(inner-.083));
	ALBEDO=mix(varnish.rgb,vec3(.054,.016,.011),ink);
	METALLIC=.10+ink*.48;
	SPECULAR=.43;
	ROUGHNESS=.32;
	EMISSION=varnish.rgb*(.17+strength*.43+glow*.48);
}
