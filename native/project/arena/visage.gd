extends Node3D
## Small, rig-attached finishing layer for performer faces. The underlying cast
## meshes remain the source of each animal's silhouette, markings and expression.

var _performer: Node3D
var _skeleton: Skeleton3D
var _head: BoneAttachment3D
var _eyes: Array[MeshInstance3D] = []
var _eye_home: Array[Vector3] = []
var _kind := ""
var _bound := false
var _clock := 0.0

func bind(performer: Node3D) -> bool:
	if _bound or not is_instance_valid(performer):
		return false
	_performer = performer
	_skeleton = performer.get("rig") as Skeleton3D
	if _skeleton == null:
		return false
	var head_index := _find_head()
	if head_index < 0:
		return false
	_kind = str(performer.get("artist")).to_lower()
	if _kind.is_empty():
		_kind = str(performer.name).to_lower()
	_head = BoneAttachment3D.new()
	_head.name = "VisageAttachment"
	_head.bone_name = _skeleton.get_bone_name(head_index)
	_head.override_pose = false
	_skeleton.add_child(_head)
	_polish_materials()
	if _kind in ["fox", "lion", "bear", "wolf"]:
		_add_warm_irises(head_index)
	_add_eye_catchlights(head_index)
	if not _has_authored_whiskers():
		_add_whiskers(head_index)
	_bound = true
	return true

func animate(t: float, action: String) -> void:
	if not _bound:
		return
	_clock = t
	# Catchlights follow the face with a restrained living glimmer. They stay
	# attached to the head bone while the performer runs, turns and gestures.
	var amp := 0.18 if action.to_lower() in ["idle", "listen", "think", "talk"] else 0.07
	for i in _eyes.size():
		var node := _eyes[i]
		if is_instance_valid(node):
			var p := _eye_home[i]
			p.y += sin(t * 2.15 + float(i) * 1.7) * amp * 0.0018
			node.position = p

func _find_head() -> int:
	for i in _skeleton.get_bone_count():
		var n := _skeleton.get_bone_name(i).to_lower()
		if n == "head" or n.ends_with("_head") or n.contains("head"):
			return i
	return -1

func _polish_materials() -> void:
	for mesh in _performer.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for si in mesh.mesh.get_surface_count():
			var source: Material = mesh.get_active_material(si)
			if _kind == "bear" and source is ShaderMaterial:
				var points: PackedVector3Array = mesh.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				if not points.is_empty():
					var box := AABB(points[0], Vector3.ZERO)
					for point in points: box = box.expand(point)
					if box.position.y > 1.30 and box.position.y < 1.52 and box.size.x > 0.52 and box.size.y < 0.24:
						var clear_frame := StandardMaterial3D.new()
						clear_frame.resource_name = "Visage omitted non-reference spectacles"
						clear_frame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						clear_frame.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
						clear_frame.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
						mesh.set_surface_override_material(si, clear_frame)
						continue
			if not source is StandardMaterial3D:
				continue
			var label := source.resource_name.to_lower()
			if label.contains("spectacle") or label.contains("glasses"):
				# Bear's reference has no spectacles, and the authored frame is its
				# own material surface, so it can be omitted cleanly at runtime.
				var clear_frame := StandardMaterial3D.new()
				clear_frame.resource_name = "Visage omitted non-reference spectacles"
				clear_frame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				clear_frame.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
				clear_frame.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				mesh.set_surface_override_material(si, clear_frame)
				continue
			if not (label.contains("facial fur") or label.contains("cornea") or label.contains("iris")):
				continue
			var material := source.duplicate() as StandardMaterial3D
			if label.contains("cornea") or label.contains("iris"):
				material.roughness = minf(material.roughness, 0.24)
				material.clearcoat_enabled = true
				material.clearcoat = 0.22
				if _kind in ["fox", "lion", "bear", "wolf"]:
					# Owner portraits show warm amber irises for these performers.
					material.albedo_color = material.albedo_color * Color(1.0, 0.78, 0.48, 1.0)
			else:
				material.roughness = maxf(material.roughness, 0.62)
				material.clearcoat_enabled = true
				material.clearcoat = 0.08
			mesh.set_surface_override_material(si, material)

func _has_authored_whiskers() -> bool:
	for mesh in _performer.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for si in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(si)
			if material and material.resource_name.to_lower().contains("whisker"):
				return true
	return false

func _face_surfaces() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mesh in _performer.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for si in mesh.mesh.get_surface_count():
			var mat: Material = mesh.get_active_material(si)
			var label: String = (mat.resource_name if mat else "").to_lower()
			if not (label.contains("cornea") or label.contains("iris") or label.contains("eye glint") or label.contains("painted eye")):
				continue
			var arrays: Array = mesh.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var mesh_to_rig: Transform3D = _skeleton.global_transform.affine_inverse() * mesh.global_transform
			var left := AABB()
			var right := AABB()
			var has_l := false
			var has_r := false
			for v in verts:
				var q: Vector3 = mesh_to_rig * v
				if q.x < 0.0:
					left = left.expand(q) if has_l else AABB(q, Vector3.ZERO)
					has_l = true
				else:
					right = right.expand(q) if has_r else AABB(q, Vector3.ZERO)
					has_r = true
			if has_l and has_r:
				result.append({"left": left, "right": right, "head_index": _find_head()})
	return result

func _add_eye_catchlights(head_index: int) -> void:
	var head_origin := _skeleton.get_bone_global_rest(head_index).origin
	var surfaces := _face_surfaces()
	if surfaces.is_empty():
		return
	var pair: Dictionary = surfaces[0]
	var white := StandardMaterial3D.new()
	white.resource_name = "Visage soft eye catchlight"
	white.albedo_color = Color(1.0, 0.98, 0.85, 1.0)
	white.roughness = 0.16
	white.metallic = 0.0
	white.emission_enabled = true
	white.emission = Color(0.72, 0.67, 0.48)
	white.emission_energy_multiplier = 0.12
	for side in ["left", "right"]:
		var bounds: AABB = pair[side]
		if bounds.size.length() < 0.001:
			continue
		var eye := MeshInstance3D.new()
		eye.name = "Catchlight_" + side
		var ball := SphereMesh.new()
		ball.radius = 0.0105
		ball.height = 0.021
		ball.radial_segments = 12
		ball.rings = 8
		eye.mesh = ball
		eye.material_override = white
		var eye_center := bounds.get_center()
		var head_rest := _skeleton.get_bone_global_rest(head_index)
		# A small high-front highlight, sized from the visible cornea rather than
		# the whole skull. Coordinate conversion preserves the imported rig pose.
		var radius := clampf(minf(bounds.size.x, bounds.size.y) * 0.14, 0.006, 0.012)
		ball.radius = radius
		ball.height = radius * 2.0
		var sign_x := -1.0 if side == "left" else 1.0
		eye.position = eye_center - head_origin + Vector3(sign_x * radius * 0.58, radius * 0.52, bounds.size.z * 0.5 + radius * 0.40)
		_head.add_child(eye)
		_eyes.append(eye)
		_eye_home.append(eye.position)

func _add_warm_irises(head_index: int) -> void:
	var head_origin := _skeleton.get_bone_global_rest(head_index).origin
	var surfaces := _face_surfaces()
	if surfaces.is_empty():
		return
	var pair: Dictionary = surfaces[0]
	var amber := StandardMaterial3D.new()
	amber.resource_name = "Visage warm amber iris"
	amber.albedo_color = Color(0.43, 0.19, 0.045)
	amber.roughness = 0.32
	amber.metallic = 0.02
	amber.clearcoat_enabled = true
	amber.clearcoat = 0.32
	var pupil_mat := StandardMaterial3D.new()
	pupil_mat.resource_name = "Visage deep brown pupil"
	pupil_mat.albedo_color = Color(0.045, 0.025, 0.018)
	pupil_mat.roughness = 0.13
	for side in ["left", "right"]:
		var bounds: AABB = pair[side]
		if bounds.size.y < 0.012:
			continue
		var base := bounds.get_center() - head_origin + Vector3(0.0, 0.0, bounds.size.z * 0.5 + 0.002)
		var sclera := MeshInstance3D.new()
		sclera.name = "WarmEyeSclera_" + side
		var sclera_mesh := SphereMesh.new()
		sclera_mesh.radius = 1.0
		sclera_mesh.height = 2.0
		sclera.mesh = sclera_mesh
		sclera.scale = Vector3(bounds.size.x * 0.42, bounds.size.y * 0.41, 0.006)
		sclera.position = base
		var sclera_mat := StandardMaterial3D.new()
		sclera_mat.resource_name = "Visage warm ivory sclera"
		sclera_mat.albedo_color = Color(0.97, 0.88, 0.71)
		sclera_mat.roughness = 0.28
		sclera.material_override = sclera_mat
		_head.add_child(sclera)
		var radius := clampf(bounds.size.y * 0.34, 0.018, 0.028)
		base.z += 0.006
		var iris := MeshInstance3D.new()
		iris.name = "WarmIris_" + side
		var iris_mesh := SphereMesh.new()
		iris_mesh.radius = radius
		iris_mesh.height = radius * 2.0
		iris_mesh.radial_segments = 20
		iris_mesh.rings = 12
		iris.mesh = iris_mesh
		iris.scale = Vector3(1.0, 1.0, 0.28)
		iris.position = base
		iris.material_override = amber
		_head.add_child(iris)
		var pupil := MeshInstance3D.new()
		pupil.name = "WarmIrisPupil_" + side
		var pupil_mesh := SphereMesh.new()
		pupil_mesh.radius = radius * 0.34
		pupil_mesh.height = radius * 0.68
		pupil_mesh.radial_segments = 16
		pupil_mesh.rings = 10
		pupil.mesh = pupil_mesh
		pupil.scale = Vector3(1.0, 1.0, 0.48)
		pupil.position = base + Vector3(0.0, 0.0, radius * 0.28)
		pupil.material_override = pupil_mat
		_head.add_child(pupil)

func _add_whiskers(head_index: int) -> void:
	if not ["cat", "lion", "fox", "bear", "otter", "panda", "wolf", "tiger"].has(_kind):
		return
	var head_origin := _skeleton.get_bone_global_rest(head_index).origin
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Visage fine ivory vibrissae"
	mat.albedo_color = Color(0.88, 0.82, 0.68)
	mat.roughness = 0.47
	var face_y := 1.31
	var face_z := 0.35
	var scale_hint := 1.0
	if _kind == "fox":
		face_y = 1.37; face_z = 0.36; scale_hint = 0.92
	elif _kind == "lion":
		face_y = 1.31; face_z = 0.38; scale_hint = 0.92
	elif _kind in ["bear", "panda"]:
		face_y = 1.30; face_z = 0.38; scale_hint = 0.78
	elif _kind == "otter":
		face_y = 1.31; face_z = 0.37; scale_hint = 0.76
	for side in [-1.0, 1.0]:
		for strand in 3:
			var y0 := face_y + (float(strand) - 1.0) * 0.022
			var p0 := Vector3(side * 0.17, y0, face_z) - head_origin
			var p1 := Vector3(side * (0.245 + 0.012 * float(strand)), y0 + (float(strand) - 1.0) * 0.032, face_z + 0.028) - head_origin
			var p2 := Vector3(side * (0.31 + 0.016 * float(strand)), y0 + (float(strand) - 1.0) * 0.055, face_z + 0.012) - head_origin
			_add_tapered_whisker(p0, p1, p2, mat, scale_hint)

func _add_tapered_whisker(a: Vector3, b: Vector3, c: Vector3, mat: Material, scale_hint: float) -> void:
	for pair in [[a, b], [b, c]]:
		var p0: Vector3 = pair[0]
		var p1: Vector3 = pair[1]
		var delta := p1 - p0
		if delta.length() < 0.001:
			continue
		var strand := MeshInstance3D.new()
		strand.name = "FineVibrissa"
		var tube := CylinderMesh.new()
		tube.top_radius = 0.0008 * scale_hint
		tube.bottom_radius = 0.0020 * scale_hint
		tube.height = delta.length()
		tube.radial_segments = 5
		strand.mesh = tube
		strand.material_override = mat
		strand.position = (p0 + p1) * 0.5
		strand.quaternion = Quaternion(Vector3.UP, delta.normalized())
		_head.add_child(strand)
