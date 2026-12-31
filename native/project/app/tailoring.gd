extends Node3D
## Small full-detail tailoring accents. Call fit(unit) once, after Production.populate().
## All pieces are bone-relative and stay inside the garment silhouette.

const SUPPORTED := {
	"wolf": {"bone":"spine", "target":Vector3(0.15,0.88,0.36), "metal":Color("#c9a45a"), "enamel":Color("#586b82"), "motif":"chevron"},
	"fox": {"bone":"spine", "target":Vector3(0.16,0.89,0.36), "metal":Color("#e1b64e"), "enamel":Color("#b84a36"), "motif":"fox"},
	"cat": {"bone":"spine", "target":Vector3(-0.16,0.88,0.32), "metal":Color("#d8b46c"), "enamel":Color("#438875"), "motif":"crescent"},
	"leopard": {"bone":"spine", "target":Vector3(-0.16,0.88,0.32), "metal":Color("#d5ad58"), "enamel":Color("#65834b"), "motif":"rosette"},
	"tiger": {"bone":"spine", "target":Vector3(-0.16,0.88,0.32), "metal":Color("#e0ae51"), "enamel":Color("#c66635"), "motif":"stripe"},
	"lion": {"bone":"spine", "target":Vector3(-0.16,0.88,0.32), "metal":Color("#d9b76d"), "enamel":Color("#66608d"), "motif":"sun"},
	"bat": {"bone":"spine", "target":Vector3(0.14,0.89,0.36), "metal":Color("#e4bd69"), "enamel":Color("#7c5590"), "motif":"bat"},
	"beetle": {"bone":"torso", "target":Vector3(-0.18,0.81,0.40), "metal":Color("#d9ad54"), "enamel":Color("#24785d"), "motif":"beetle"},
}

var fitted := false
var detail_meshes := 0
var triangle_count := 0

func fit(unit) -> bool:
	if fitted or unit == null or int(unit.detail_level) != 0 or not SUPPORTED.has(String(unit.artist)) or unit.rig == null:
		return false
	var cfg: Dictionary = SUPPORTED[String(unit.artist)]
	var bone_name := String(cfg.bone)
	var bone: int = unit.rig.find_bone(bone_name)
	if bone < 0:
		return false
	var anchor := BoneAttachment3D.new()
	anchor.name = "TailoringAnchor"
	anchor.bone_name = bone_name
	unit.rig.add_child(anchor)
	# Targets were fitted against each jacket/lapel surface in cast-local space.
	# The offset node rides the animated bone while keeping the brooch seated on the coat.
	var rest_pose: Transform3D = unit.rig.get_bone_global_pose(bone)
	var offset := Node3D.new()
	offset.name = "TailoringSurfaceOffset"
	offset.position = rest_pose.basis.inverse() * (Vector3(cfg.target) - rest_pose.origin)
	anchor.add_child(offset)
	var backing := MeshInstance3D.new()
	backing.name = "BroochGoldRim"
	backing.mesh = _pin_backing(cfg.metal)
	backing.rotation.x = PI * 0.5
	offset.add_child(backing)
	var badge := MeshInstance3D.new()
	badge.name = "EmbroideredLapelBadge"
	badge.mesh = _badge_mesh(cfg)
	badge.position.z = 0.008
	offset.add_child(badge)
	# Fine, raised running stitch follows one short lapel edge. It is part of the
	# gold surface so the detail costs only one additional material draw.
	var seam := MeshInstance3D.new()
	seam.name = "LapelStitch"
	seam.mesh = _stitch_mesh(cfg.metal)
	seam.position = Vector3(-0.035, -0.095, 0.004)
	offset.add_child(seam)
	fitted = true
	detail_meshes = 2
	triangle_count = _triangle_count(backing.mesh) + _triangle_count(badge.mesh) + _triangle_count(seam.mesh)
	unit.stats["tailoring"] = {"draw_calls":4,"triangles":triangle_count,"bone":bone_name}
	return true

func _pin_backing(color: Color) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.037
	mesh.bottom_radius = 0.037
	mesh.height = 0.012
	mesh.radial_segments = 32
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.82
	material.roughness = 0.23
	material.clearcoat_enabled = true
	material.clearcoat = 0.55
	mesh.material = material
	return mesh

func _badge_mesh(cfg: Dictionary) -> ArrayMesh:
	var result := ArrayMesh.new()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = cfg.metal
	gold.metallic = 0.78
	gold.roughness = 0.27
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	gold.clearcoat_enabled = true
	gold.clearcoat = 0.45
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = cfg.enamel
	enamel.metallic = 0.24
	enamel.roughness = 0.22
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	enamel.clearcoat_enabled = true
	enamel.clearcoat = 0.8
	var motif := String(cfg.motif)
	var base := SurfaceTool.new()
	base.begin(Mesh.PRIMITIVE_TRIANGLES)
	base.set_material(gold)
	_disc(base, 0.034, 0.0, 28)
	_ring(base, 0.030, 0.026, 0.002, 28)
	# Tiny cap and hinge pins make the object read as a fastened brooch.
	_sphere(base, Vector3(-0.031, 0.0, 0.001), 0.0032, 6, 4)
	_sphere(base, Vector3(0.031, 0.0, 0.001), 0.0032, 6, 4)
	base.generate_normals()
	base.commit(result)
	var color := SurfaceTool.new()
	color.begin(Mesh.PRIMITIVE_TRIANGLES)
	color.set_material(enamel)
	_disc(color, 0.025, 0.0018, 24)
	_draw_motif(color, motif)
	color.generate_normals()
	color.commit(result)
	return result

func _disc(st: SurfaceTool, radius: float, z: float, steps: int, center: Vector2 = Vector2.ZERO) -> void:
	for i in steps:
		var a0 := TAU * float(i) / steps
		var a1 := TAU * float(i + 1) / steps
		st.add_vertex(Vector3(center.x, center.y, z))
		st.add_vertex(Vector3(center.x + cos(a0) * radius, center.y + sin(a0) * radius, z))
		st.add_vertex(Vector3(center.x + cos(a1) * radius, center.y + sin(a1) * radius, z))

func _ring(st: SurfaceTool, outer: float, inner: float, z: float, steps: int) -> void:
	for i in steps:
		var a0 := TAU * float(i) / steps
		var a1 := TAU * float(i + 1) / steps
		var p0 := Vector3(cos(a0) * outer, sin(a0) * outer, z)
		var p1 := Vector3(cos(a1) * outer, sin(a1) * outer, z)
		var q0 := Vector3(cos(a0) * inner, sin(a0) * inner, z)
		var q1 := Vector3(cos(a1) * inner, sin(a1) * inner, z)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(q0)
		st.add_vertex(p1); st.add_vertex(q1); st.add_vertex(q0)

func _sphere(st: SurfaceTool, center: Vector3, radius: float, seg: int, rings: int) -> void:
	for y in rings:
		var p0 := -PI * 0.5 + PI * float(y) / rings
		var p1 := -PI * 0.5 + PI * float(y + 1) / rings
		for x in seg:
			var a0 := TAU * float(x) / seg
			var a1 := TAU * float(x + 1) / seg
			var v00 := center + Vector3(cos(p0) * cos(a0), sin(p0), cos(p0) * sin(a0)) * radius
			var v01 := center + Vector3(cos(p0) * cos(a1), sin(p0), cos(p0) * sin(a1)) * radius
			var v10 := center + Vector3(cos(p1) * cos(a0), sin(p1), cos(p1) * sin(a0)) * radius
			var v11 := center + Vector3(cos(p1) * cos(a1), sin(p1), cos(p1) * sin(a1)) * radius
			st.add_vertex(v00); st.add_vertex(v10); st.add_vertex(v01)
			st.add_vertex(v01); st.add_vertex(v10); st.add_vertex(v11)

func _draw_motif(st: SurfaceTool, motif: String) -> void:
	# Raised enamel relief, all inside a 6 mm medallion. The silhouettes are
	# intentionally graphic so they remain legible at the live room distance.
	match motif:
		"leaf":
			_polygon(st, [Vector2(-0.003,-0.021),Vector2(0.015,-0.010),Vector2(0.012,0.014),Vector2(-0.005,0.020),Vector2(-0.016,0.002)], 0.004)
			_line(st, Vector2(-0.012,-0.012), Vector2(0.010,0.013), 0.0028, 0.006)
		"fox":
			_polygon(st, [Vector2(-0.021,0.012),Vector2(-0.014,0.028),Vector2(-0.002,0.016),Vector2(0.012,0.028),Vector2(0.020,0.010),Vector2(0.016,-0.010),Vector2(0,-0.023),Vector2(-0.016,-0.010)], 0.004)
			_polygon(st, [Vector2(-0.012,-0.001),Vector2(0.012,-0.001),Vector2(0,-0.017)], 0.006)
		"bat":
			_polygon(st, [Vector2(0,0.018),Vector2(-0.007,0.009),Vector2(-0.026,0.013),Vector2(-0.020,-0.003),Vector2(-0.023,-0.013),Vector2(-0.009,-0.008),Vector2(0,-0.021),Vector2(0.009,-0.008),Vector2(0.023,-0.013),Vector2(0.020,-0.003),Vector2(0.026,0.013),Vector2(0.007,0.009)], 0.004)
		"beetle":
			_disc(st, 0.018, 0.004, 12)
			_line(st, Vector2(0,-0.016), Vector2(0,0.016), 0.002, 0.006)
			_line(st, Vector2(-0.013,-0.009), Vector2(-0.013,0.009), 0.0016, 0.006)
			_line(st, Vector2(0.013,-0.009), Vector2(0.013,0.009), 0.0016, 0.006)
		"sun":
			_disc(st, 0.013, 0.004, 16)
			for i in 8:
				var a := TAU * float(i) / 8.0
				_line(st, Vector2(cos(a)*0.017,sin(a)*0.017), Vector2(cos(a)*0.026,sin(a)*0.026), 0.002, 0.006)
		"rosette":
			_ring(st, 0.021, 0.010, 0.004, 12)
			_disc(st, 0.006, 0.005, 10)
		"stripe":
			_line(st, Vector2(-0.019,0.017), Vector2(-0.003,-0.017), 0.006, 0.006)
			_line(st, Vector2(0.002,0.017), Vector2(0.018,-0.017), 0.006, 0.006)
		"crescent":
			_ring(st, 0.024, 0.016, 0.004, 20)
			_disc(st, 0.015, 0.005, 20)
			_disc(st, 0.014, 0.007, 20, Vector2(0.007,0.005))
		"wave":
			_line(st, Vector2(-0.019,-0.006), Vector2(-0.007,0.008), 0.005, 0.006)
			_line(st, Vector2(-0.007,0.008), Vector2(0.007,-0.006), 0.005, 0.006)
			_line(st, Vector2(0.007,-0.006), Vector2(0.019,0.008), 0.005, 0.006)
		_:
			_line(st, Vector2(-0.016,-0.015), Vector2(0.016,0.015), 0.005, 0.006)

func _polygon(st: SurfaceTool, points: Array, z: float) -> void:
	var area := 0.0
	for i in points.size():
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		area += a.x * b.y - b.x * a.y
	for i in range(1, points.size() - 1):
		var p1: Vector2 = points[i] if area >= 0.0 else points[points.size() - i]
		var p2: Vector2 = points[i + 1] if area >= 0.0 else points[points.size() - i - 1]
		st.add_vertex(Vector3(points[0].x, points[0].y, z))
		st.add_vertex(Vector3(p1.x, p1.y, z))
		st.add_vertex(Vector3(p2.x, p2.y, z))

func _line(st: SurfaceTool, a: Vector2, b: Vector2, width: float, z: float) -> void:
	var d := (b-a).normalized()
	var n := Vector2(-d.y, d.x) * width * 0.5
	_polygon(st, [a+n, b+n, b-n, a-n], z)

func _triangle_count(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		count += (indices.size() if indices is PackedInt32Array and indices.size() > 0 else vertices.size()) / 3
	return count

func _stitch_mesh(material_color: Color) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = material_color
	mat.metallic = 0.67
	mat.roughness = 0.31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for i in 5:
		var y := -0.073 + i * 0.020
		_line(st, Vector2(-0.009,y), Vector2(-0.001,y+0.007), 0.0022, 0.001)
	st.generate_normals()
	st.commit(mesh)
	return mesh
