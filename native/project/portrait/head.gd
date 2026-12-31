extends RefCounted

## The in-game portrait has its own costume. Retain the authorized skinned
## head, its descendants, eyelids and guard hairs. The original mesh buffers,
## animation tracks and materials in the live room remain untouched.
static func isolate(unit) -> Dictionary:
	var rig:Skeleton3D=unit.rig
	var kept:=0
	var removed:=0
	var head:int=rig.find_bone("head")
	if head==-1: head=rig.find_bone("Head")
	if head==-1: return {}
	for m in unit.puppet.find_children("*","MeshInstance3D",true,false):
		var obj:=m as MeshInstance3D
		if unit.lids.is_ancestor_of(obj): continue
		if not obj.skin:
			# Rigid bone attachments are used by the scribe.
			var details:=obj.name.to_lower()
			obj.visible=(details.ends_with("head") or details.contains("tilak")) and not details.contains("eyewear")
			if obj.visible:
				for n in obj.mesh.get_surface_count(): kept+=obj.mesh.surface_get_array_index_len(n)/3
			continue
		var binds:=PackedByteArray()
		var skin:=obj.skin
		for i in skin.get_bind_count():
			var id:=rig.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i)!=&"" else skin.get_bind_bone(i)
			var cranial:=false
			while id>=0:
				if id==head or (unit.artist=="bat" and str(rig.get_bone_name(id)).begins_with("wing.")):
					cranial=true
					break
				id=rig.get_bone_parent(id)
			binds.append(1 if cranial else 0)
		var dst:=ArrayMesh.new()
		var prev:=obj.mesh
		for i in prev.get_surface_count():
			if unit.artist=="bear" and prev.surface_get_material(i) and "Spectacle" in prev.surface_get_material(i).resource_name: continue
			var a:=prev.surface_get_arrays(i)
			if not a[Mesh.ARRAY_BONES] is PackedInt32Array: continue
			var count:int=a[Mesh.ARRAY_VERTEX].size()
			var joint:PackedInt32Array=a[Mesh.ARRAY_BONES]
			var weight:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			var stride:=int(joint.size()/count)
			var selected:=PackedByteArray()
			selected.resize(count)
			for v in count:
				var head_weight:=0.
				var j:=v*stride
				for k in range(j,j+stride):
					if weight[k]>.0001 and binds[joint[k]]: head_weight+=weight[k]
				selected[v]=1 if head_weight>.41 else 0
			var indices:=PackedInt32Array()
			if a[Mesh.ARRAY_INDEX] is PackedInt32Array:
				indices=a[Mesh.ARRAY_INDEX]
			else:
				indices.resize(count)
				for v in count: indices[v]=v
			var chosen:=PackedInt32Array()
			for j in range(0,indices.size(),3):
				if selected[indices[j]]+selected[indices[j+1]]+selected[indices[j+2]]<2: continue
				chosen.append(indices[j])
				chosen.append(indices[j+1])
				chosen.append(indices[j+2])
			removed+=(indices.size()-chosen.size())/3
			if chosen.is_empty(): continue
			kept+=chosen.size()/3
			a[Mesh.ARRAY_INDEX]=chosen
			var surface:=dst.get_surface_count()
			dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride==8 else 0)
			dst.surface_set_material(surface,obj.get_active_material(i))
		for i in prev.get_surface_count(): obj.set_surface_override_material(i,null)
		if dst.get_surface_count()==0: obj.hide()
		else: obj.mesh=dst
	return {"retained_triangles":kept,"removed_triangles":removed,"joint":head}
