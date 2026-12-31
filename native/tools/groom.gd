extends SceneTree
## Offline distribution of skinned guard hairs. One additional draw per visible coat.
## No run-time random number generation or simulation. Godot 4.5.1 stores arrays.
const ACTORS := ["lion","tiger","cat","leopard","bat","wolf","fox","panda","bear","otter"]
const TARGET := 23800
const COAT_VERSION := "wc-coat/1"
var rng := RandomNumberGenerator.new()
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var texcoords := PackedVector2Array()
var joints := PackedInt32Array()
var weights := PackedFloat32Array()
var out := ""

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.is_empty(): quit(2);return
	out = args[0]
	var actors: Array = ACTORS if args.size()==1 else Array(args.slice(1))
	var index := {"schema":COAT_VERSION,"engine":"4.5.1","records":{}}
	for actor in actors:
		var record := bake(actor)
		if record.is_empty(): quit(3);return
		index.records[actor]=record
	var f := FileAccess.open(out.path_join("index.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(index,"\t",true)+"\n")
	f.close()
	quit(0)

func density(label: String) -> float:
	if label.contains("mane"): return 0.63
	if label.contains("tailor") or label.contains("coat tail") or label.contains("paw pad"): return 0.
	if label.contains("tail ") or label.contains("paw fur"): return 0.30
	for w in ["fur","ruff","muzzle","short plush","cream cheek","markings","rosette"]:
		if label.contains(w): return 1.0
	return 0.

func prepare(original: MeshInstance3D) -> Array:
	var total := 0.
	var parts := []
	for i in original.mesh.get_surface_count():
		var mat := original.mesh.surface_get_material(i) as StandardMaterial3D
		if not mat: continue
		var label := mat.resource_name.to_lower()
		var cover := density(label)
		if cover<=0: continue
		var arrays := original.mesh.surface_get_arrays(i)
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var xyz: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_BONES]==null or xyz.size()*4!=arrays[Mesh.ARRAY_BONES].size(): continue
		var patch := PackedFloat64Array()
		var start := total
		for k in range(0,ids.size(),3):
			var a:=xyz[ids[k]]
			var b:=xyz[ids[k+1]]
			var c:=xyz[ids[k+2]]
			var area:=(b-a).cross(c-a).length()*0.5
			total+=area*cover*(1.0 if a.y>1.09 else 0.33)
			patch.append(total)
		if total<=start: continue
		var image: Image
		if mat.albedo_texture:
			image=mat.albedo_texture.get_image()
			if image.is_compressed(): image.decompress()
		parts.append({"label":label,"lo":start,"hi":total,"arr":arrays,"steps":patch,"image":image,"base":mat.albedo_color.srgb_to_linear()})
	return parts

func bake(actor: String) -> Dictionary:
	var source := "res://cast/"+actor+".glb"
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(source,state)!=OK: return {}
	var puppet:=doc.generate_scene(state,24.,false,false)
	var original: MeshInstance3D
	for candidate in puppet.find_children("*","MeshInstance3D",true,false):
		if candidate.skin: original=candidate; break
	if not original: printerr("Missing skin ",actor);puppet.free();return {}
	var groups := prepare(original)
	if groups.is_empty(): printerr("No covered surfaces ",actor);puppet.free();return {}
	rng.seed=0xC0A718+actor.hash()
	vertices.clear();normals.clear();texcoords.clear();joints.clear();weights.clear();colors.clear()
	var total: float = groups[-1].hi
	var tally := {}
	for g in groups:
		var n:=roundi(TARGET*(g.hi-g.lo)/total)
		var before := vertices.size()
		for _i in n: strand(g,actor)
		tally[g.label]=(vertices.size()-before)/3
	var stream := []
	stream.resize(Mesh.ARRAY_MAX)
	stream[Mesh.ARRAY_VERTEX]=vertices
	stream[Mesh.ARRAY_NORMAL]=normals
	stream[Mesh.ARRAY_TEX_UV]=texcoords
	stream[Mesh.ARRAY_COLOR]=colors
	stream[Mesh.ARRAY_BONES]=joints
	stream[Mesh.ARRAY_WEIGHTS]=weights
	var parent:=FileAccess.get_sha256(source)
	var file:=out.path_join(actor+".coat")
	var dest:=FileAccess.open_compressed(file,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if not dest: puppet.free();return {}
	dest.store_var({"version":COAT_VERSION,"parent":parent,"vertices":vertices.size(),"arrays":stream},false)
	dest.close()
	var result:={"parent":parent,"sha256":FileAccess.get_sha256(file),"triangles":vertices.size()/3,"groups":tally}
	print(actor," ",result.triangles," ",tally)
	puppet.free()
	return result

func strand(g: Dictionary, actor: String):
	var a: Array=g.arr
	var t:=rng.randf_range(g.lo,g.hi)
	var k:=mini(g.steps.bsearch(t),g.steps.size()-1)*3
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var i:=indices[k]
	var j:=indices[k+1]
	var l:=indices[k+2]
	var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var face:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var s:=sqrt(rng.randf())
	var u:=1.-s
	var v:=s*rng.randf()
	var w:=1.-u-v
	var xyz: Vector3=pos[i]*u+pos[j]*v+pos[l]*w
	var norm:Vector3=(face[i]*u+face[j]*v+face[l]*w).normalized()
	if norm.length_squared()<.9: return
	# Comb the brow upwards and away from the eye, cheeks out and back.
	# The reference unit is metres. Short facial down blends into the ruff.
	var facial: bool=xyz.z>.145 and xyz.y>1.2 and xyz.y<1.73 and abs(xyz.x)<.30
	var upper:=smoothstep(1.51,1.68,xyz.y)
	var chin:=smoothstep(1.30,1.42,xyz.y)
	var flow:=Vector3(xyz.x*2.3*(1.0-.76*upper),-1.+.8*chin+1.3*upper,-.69)
	if g.label.contains("mane"): flow=Vector3(xyz.x*.82,-.92,-.51)
	if g.label.contains("muzzle"): flow.y=-.15
	flow+=Vector3(rng.randf_range(-.22,.22),rng.randf_range(-.15,.15),rng.randf_range(-.17,.17))
	flow=flow.slide(norm)
	if flow.length_squared()<.0002: return
	flow=flow.normalized()
	var lateral:=flow.cross(norm).normalized()
	var size:=rng.randf_range(.0105,.025) * (.55 if facial else 1.)
	if g.label.contains("mane") or g.label.contains("ruff"): size*=1.24
	if actor in ["bat","otter"]: size*=.76
	if xyz.y<1.10: size*=.52
	if facial and absf(absf(xyz.x)-.15)<.095 and absf(xyz.y-1.485)<.063: size*=.41
	var half_width:=rng.randf_range(.00062,.00148)*(.74 if facial else 1.)
	var base:=xyz-norm*minf(.0012,size*.104)
	var end:=xyz+(flow+norm*rng.randf_range(.28,.64))*size
	var shade:Color=g.base
	var img:Image=g.image
	if img!=null:
		var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		var coord:Vector2=uv[i]*u+uv[j]*v+uv[l]*w
		shade*=img.get_pixel(floori(fposmod(coord.x,1.)*img.get_width()),floori(fposmod(coord.y,1.)*img.get_height())).srgb_to_linear()
	shade*=rng.randf_range(.60,1.37)
	shade.a=1.0
	shade=shade.linear_to_srgb()
	# Select the closest corner's full normalized skin. A triangle cannot
	# detach from itself during a gesture, and weights stay bounded to four.
	var corner:=i if u>=maxf(v,w) else (j if v>w else l)
	var b: PackedInt32Array=a[Mesh.ARRAY_BONES]
	var f: PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	var sum:=f[4*corner]+f[4*corner+1]+f[4*corner+2]+f[4*corner+3]
	if sum<=.01: return
	vertices.append(base-lateral*half_width)
	vertices.append(base+lateral*half_width)
	vertices.append(end)
	texcoords.append(Vector2(0,0));texcoords.append(Vector2(1,0));texcoords.append(Vector2(.5,1))
	for m in 3:
		colors.append(shade)
		normals.append(norm)
		for h in 4:
			joints.append(b[4*corner+h]);weights.append(f[4*corner+h]/sum)
