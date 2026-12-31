extends RefCounted
## A shaped throat between the moving cranium and the hood. The lower fan
## narrows into a bib. Each tuft shares the base colour of its neighbours.
const Strand=preload("res://portrait/strand.gd")
const HUES={
	"bat":["371e2b","75404a","2a1b29"],"bear":["833d15","c77726","51280f"],
	"cat":["d6b28f","fee4ca","968374"],"eagle":["b76427","f7c75f","763310"],
	"fox":["e6a15c","ffe8c2","b4551e"],"frog":["b9bf4c","fbe4a2","709d1e"],
	"ganesha":["77707b","9994a8","4a3e51"],"lion":["8e4018","db7726","492616"],
	"owl":["b57345","f1deb7","593928"],"panda":["251e28","442c35","181421"],
	"tiger":["dd6c1c","ffe6c4","3e261a"],"wolf":["9e8c7b","ebe4d3","494554"]
}
static func build(who:String,lite:bool) -> Node3D:
	var mantle:=Node3D.new()
	var item:=MeshInstance3D.new()
	var form:=SphereMesh.new()
	form.radius=1
	form.height=2
	form.radial_segments=40
	form.rings=20
	item.mesh=form
	mantle.add_child(item)
	item.layers=4
	item.position=Vector3(0,1.147,.006)
	item.scale=Vector3(.226,.239,.187)
	var swatch:Array=HUES[who]
	var wool:=Strand.lacquer(Color(swatch[0]),.0,.87)
	item.material_override=wool
	if who in ["ganesha","frog"] or lite: return mantle
	var plumage:=MeshInstance3D.new()
	mantle.add_child(plumage)
	plumage.layers=4
	var comb:=SurfaceTool.new()
	comb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seed_value:=RandomNumberGenerator.new()
	seed_value.seed=72
	var vane:=who in ["owl","eagle"]
	var rings:=7
	var rows:=24 if vane else 37
	for r in rings:
		for j in rows:
			var a:float=-1.54+3.08*(j+.5*(r%2))/rows
			var dir:=Vector3(sin(a),0,cos(a))
			var side:=Vector3(cos(a),0,-sin(a))
			var h:=.96+.106*absf(sin(a))+.033*r
			var max_len:=.11 if vane else .094
			var len:=max_len*seed_value.randf_range(.78,1.26)
			var start:=dir*(.208+r*.0021)+Vector3.UP*(h+len)+Vector3.BACK*.022
			var shift:float=seed_value.randf_range(-.012,.012)
			var tone:=Color(swatch[0]).lerp(Color(swatch[1]),seed_value.randf_range(.12,.87))
			if seed_value.randf()<.12: tone=Color(swatch[2])
			for k in 4:
				for v in [Vector2(-1,0),Vector2(0,0),Vector2(-1,1),Vector2(0,0),Vector2(0,1),Vector2(-1,1),Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
					var t:float=(v.y+k)*.25
					var width:=.028 if vane else .016
					var w:=width*(1.-.11*t-.86*pow(t,3.))
					var point:Vector3=start+side*(w*v.x+shift*t)+Vector3.DOWN*(len*t)+dir*(.009*sin(t*PI)+.026*t-.006*absf(v.x))
					comb.set_color(tone.lerp(Color(swatch[2]),.24*absf(v.x)+.18*(1.-t)))
					comb.set_normal((dir+.36*side*v.x+.14*Vector3.UP).normalized())
					comb.add_vertex(point)
	var fibre:=Strand.lacquer(Color.WHITE,.0,.84,true)
	plumage.mesh=comb.commit()
	plumage.material_override=fibre
	return mantle
