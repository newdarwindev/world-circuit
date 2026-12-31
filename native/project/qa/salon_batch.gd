extends SceneTree

const Kit := preload("res://arena/kit.gd")
const Salon := preload("res://floor/salon.gd")

var failures: Array[String] = []
var rows: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for low in [false, true]:
		var baseline := await _build_case(low, false)
		var batched := await _build_case(low, true)
		rows.append({"quality": "low" if low else "full", "baseline": baseline, "batched": batched})
		if int(baseline.triangles) != int(batched.triangles):
			failures.append("triangle count changed for " + str(batched.quality))
		if not _aabb_equal(baseline.bounds, batched.bounds, .002):
			failures.append("static bounds changed for " + str(batched.quality))
		if int(batched.draw_surfaces) >= int(baseline.draw_surfaces):
			failures.append("draw surfaces did not decrease for " + str(batched.quality))
		if baseline.material_signatures != batched.material_signatures:
			failures.append("kit material or shadow signatures changed for " + str(batched.quality))
		if absf(float(baseline.light_energy) - float(batched.light_energy)) > .0001:
			failures.append("light energy changed for " + str(batched.quality))
		if int(baseline.glass_count) != int(batched.glass_count) or absf(float(baseline.glass_emission) - float(batched.glass_emission)) > .0001:
			failures.append("animated lamp glass changed for " + str(batched.quality))
	var out_dir := ProjectSettings.globalize_path("res://../../out/partner")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var report := {"schema": "world-circuit.salon-batch-qa.v1", "engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(), "headless": DisplayServer.get_name() == "headless",
		"rows": rows, "errors": failures}
	var file := FileAccess.open(out_dir.path_join("salon-batch.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	print("SALON_BATCH_DONE cases=", rows.size(), " errors=", failures.size(), " evidence=", out_dir.path_join("salon-batch.json"))
	quit(0 if failures.is_empty() else 1)

func _build_case(low: bool, batch: bool) -> Dictionary:
	var host: Node3D = Kit.new()
	root.add_child(host)
	host.start(low)
	var salon: Node3D = Salon.new()
	host.add_child(salon)
	salon.setup(host, low, batch)
	for i in 2: await process_frame
	var triangles := 0
	var draw_surfaces := 0
	var mesh_nodes := 0
	var bounds := AABB()
	var found := false
	var material_signatures: Dictionary = {}
	for object in salon.find_children("*", "GeometryInstance3D", true, false):
		var geometry := object as GeometryInstance3D
		if geometry is MeshInstance3D:
			var mesh := (geometry as MeshInstance3D).mesh
			if mesh:
				mesh_nodes += 1
				for surface_index in mesh.get_surface_count():
					var material := (geometry as MeshInstance3D).get_active_material(surface_index)
					material_signatures[_material_signature(material, int((geometry as MeshInstance3D).cast_shadow))] = true
				var xform: Transform3D = (geometry as MeshInstance3D).transform
				var amount := _mesh_triangles(mesh)
				triangles += amount
				draw_surfaces += mesh.get_surface_count()
				bounds = _include_aabb(bounds, mesh.get_aabb(), xform, found)
				found = true
		elif geometry is MultiMeshInstance3D:
			var multi := (geometry as MultiMeshInstance3D).multimesh
			if multi and multi.mesh:
				mesh_nodes += 1
				draw_surfaces += multi.mesh.get_surface_count()
				for surface_index in multi.mesh.get_surface_count():
					material_signatures[_material_signature(multi.mesh.surface_get_material(surface_index), int((geometry as MultiMeshInstance3D).cast_shadow))] = true
				var base_triangles := _mesh_triangles(multi.mesh)
				for instance_index in multi.instance_count:
					triangles += base_triangles
					var xform := (geometry as MultiMeshInstance3D).transform * multi.get_instance_transform(instance_index)
					bounds = _include_aabb(bounds, multi.mesh.get_aabb(), xform, found)
					found = true
	salon.advance(1.23, 0, true)
	var light_energy := float(salon.practicals[0].light_energy) if not salon.practicals.is_empty() else -1.0
	var glass_count: int = salon.lamp_glass.size()
	var glass_emission := float(salon.lamp_glass[0].material_override.emission_energy_multiplier) if glass_count > 0 and salon.lamp_glass[0].material_override is StandardMaterial3D else -1.0
	var signature_list: Array = material_signatures.keys()
	signature_list.sort()
	var row := {"quality": "low" if low else "full", "batch_enabled": batch,
		"mesh_nodes": mesh_nodes, "draw_surfaces": draw_surfaces, "triangles": triangles,
		"bounds": _aabb_dict(bounds), "queued_items": int(salon.batch_stats.get("queued_instances", 0)),
		"merged_material_groups": int(salon.batch_stats.get("material_groups", 0)),
		"saved_draw_surfaces": int(salon.batch_stats.get("saved_draw_surfaces", 0)),
		"material_signatures": signature_list,
		"light_energy": light_energy, "glass_count": glass_count, "glass_emission": glass_emission}
	host.queue_free()
	await process_frame
	return row

func _mesh_triangles(mesh: Mesh) -> int:
	var count := 0
	for surface_index in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface_index)
		var index_data: Variant = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index_count: int = index_data.size() if index_data is PackedInt32Array else 0
		count += int(index_count if index_count > 0 else vertices.size()) / 3
	return count

func _material_signature(source: Material, shadow: int) -> String:
	if source is StandardMaterial3D:
		var material := source as StandardMaterial3D
		return "standard|%s|%.5f|%.5f|%s|%.5f|%d" % [material.albedo_color.to_html(true), material.metallic, material.roughness, material.emission.to_html(true), material.emission_energy_multiplier, shadow]
	return "%s|%d" % [source.get_class() if source else "null", shadow]

func _include_aabb(bounds: AABB, local_box: AABB, transform: Transform3D, found: bool) -> AABB:
	var out := bounds
	for corner in 8:
		var point := transform * local_box.get_endpoint(corner)
		if found: out = out.expand(point)
		else:
			out = AABB(point, Vector3.ZERO)
			found = true
	return out

func _aabb_dict(bounds: AABB) -> Dictionary:
	return {"position": [bounds.position.x, bounds.position.y, bounds.position.z],
		"size": [bounds.size.x, bounds.size.y, bounds.size.z]}

func _aabb_equal(a: Dictionary, b: Dictionary, tolerance: float) -> bool:
	var pa: Array = a.get("position", [])
	var pb: Array = b.get("position", [])
	var sa: Array = a.get("size", [])
	var sb: Array = b.get("size", [])
	if pa.size() != 3 or pb.size() != 3 or sa.size() != 3 or sb.size() != 3: return false
	for i in 3:
		if absf(float(pa[i]) - float(pb[i])) > tolerance or absf(float(sa[i]) - float(sb[i])) > tolerance: return false
	return true
