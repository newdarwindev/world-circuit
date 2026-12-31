extends SceneTree
## Independent inspection of the exact compressed streams used by the renderer.
const Groom=preload("res://app/groom.gd")
var issues:Array[String]=[]
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_absolute_path(): quit(2);return
	var report:={"schema":"wc-coat-check/1","coats":{},"errors":[]}
	var sheet:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/coats/index.json"))
	for artist in sheet.records:
		var row:Dictionary=sheet.records[artist]
		var asset:=Groom.load_asset(artist)
		if asset.is_empty() or asset.vertices!=row.triangles*3:
			issues.append(artist+" unreadable");continue
		if FileAccess.get_sha256("res://assets/coats/%s.coat"%artist)!=row.sha256:
			issues.append(artist+" digest");continue
		var gltf:=GLTFDocument.new()
		var state:=GLTFState.new()
		if gltf.append_from_file("res://cast/%s.glb"%artist,state)!=OK:
			issues.append(artist+" cast");continue
		var puppet:=gltf.generate_scene(state,24.,false,false)
		var skin:Skin
		for part in puppet.find_children("*","MeshInstance3D",true,false):
			if part.skin: skin=part.skin;break
		if not skin: issues.append(artist+" no skin");puppet.free();continue
		var a:Array=asset.arrays
		var xyz:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
		var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
		var max_err:=.0
		var max_len:=.0
		var degenerate:=0
		var unbound:=0
		var invalid:=0
		for j in xyz.size():
			var b:=4*j
			if not xyz[j].is_finite() or not n[j].is_finite() or absf(n[j].length()-1.)>.001: invalid+=1
			max_err=maxf(max_err,absf(w[b]+w[b+1]+w[b+2]+w[b+3]-1.))
			for i in 4:
				if not is_finite(w[b+i]) or w[b+i]<0 or w[b+i]>1.: invalid+=1
				if w[b+i]>.0 and (bones[b+i]>=skin.get_bind_count() or bones[b+i]<0): unbound+=1
			if j%3==0:
				var a1:=xyz[j+1]-xyz[j]
				var a2:=xyz[j+2]-xyz[j]
				if a1.cross(a2).length()<2.e-12: degenerate+=1
				max_len=maxf(max_len,a2.length())
		if max_err>.0001 or max_len>.05 or degenerate+invalid+unbound>0: issues.append(artist+" geometry")
		report.coats[artist]={"vertices":xyz.size(),"sha256":row.sha256,"bind_count":skin.get_bind_count(),"worst_weight_error":max_err,"max_length_m":max_len,"degenerate":degenerate,"invalid":invalid,"unbound":unbound}
		puppet.free()
	if report.coats.size()!=10: issues.append("coat count")
	report.errors=issues
	var dest:=FileAccess.open(args[0],FileAccess.WRITE)
	dest.store_string(JSON.stringify(report,"\t",true,true))
	dest.close()
	print("WC_COATS ",report.coats.size()," ",issues)
	quit(0 if issues.is_empty() else 1)
