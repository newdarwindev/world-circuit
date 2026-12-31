extends RefCounted
## Baked skinned coat, attached only to the master it came from.
static var shader: Shader

static func load_asset(actor: String) -> Dictionary:
	var path := "res://assets/coats/%s.coat"%actor
	if not FileAccess.file_exists(path): return {}
	var stream:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if not stream or stream.get_length()>8*1024*1024: return {}
	var payload: Variant=stream.get_var(false)
	stream.close()
	if not (payload is Dictionary) or payload.get("version")!="wc-coat/1": return {}
	if payload.get("parent")!=FileAccess.get_sha256("res://cast/%s.glb"%actor): return {}
	var n: int = payload.get("vertices",0)
	if n<=0 or n>75000 or n%3!=0: return {}
	var arr: Variant = payload.get("arrays")
	if not (arr is Array) or arr.size()!=Mesh.ARRAY_MAX: return {}
	if not arr[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arr[Mesh.ARRAY_NORMAL] is PackedVector3Array: return {}
	if not arr[Mesh.ARRAY_COLOR] is PackedColorArray or not arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array: return {}
	if not arr[Mesh.ARRAY_BONES] is PackedInt32Array or not arr[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return {}
	for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		if arr[channel].size() != n*(4 if channel in [Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS] else 1): return {}
	return payload

static func add_to(puppet: Node3D, artist: String) -> int:
	var data:=load_asset(artist)
	if data.is_empty(): return 0
	var origin: MeshInstance3D
	for part in puppet.find_children("*","MeshInstance3D",true,false):
		if part.skin: origin=part;break
	if not origin: return 0
	var m:=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.arrays)
	if m.get_surface_count()!=1: return 0
	var coat:=MeshInstance3D.new()
	coat.name="Guard hairs"
	coat.mesh=m
	coat.skin=origin.skin
	coat.skeleton=origin.skeleton
	coat.transform=origin.transform
	coat.layers=origin.layers
	coat.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	if not shader:
		shader=Shader.new()
		shader.code=FileAccess.get_file_as_string("res://app/coat.gdshader")
	mat.shader=shader
	coat.material_override=mat
	origin.get_parent().add_child(coat)
	return int(data.vertices/3)
