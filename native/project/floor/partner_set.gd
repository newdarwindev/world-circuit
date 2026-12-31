extends Node3D
## Small procedural meeting backdrop. All solid decor is packed into one mesh.

var palette_id := "evening"
var low_detail := false
var draw_calls := 0
var triangle_count := 0

const PALETTES := {
	"evening": {
	"wall": Color("243744"), "wall_light": Color("314956"), "wall_deep": Color("1d2d3a"),
		"floor": Color("382a27"), "wood": Color("74452f"), "trim": Color("b47843"),
		"gold": Color("d6a35d"), "glass": Color("697c89"), "seat": Color("41515b"),
		"book_a": Color("5a4051"), "book_b": Color("b06a42"), "book_c": Color("3d6661"),
		"plant": Color("566b4a"), "pot": Color("8d5842"), "practical": Color("e6ad64")
	},
	"study": {
		"wall": Color("26394b"), "wall_light": Color("354e62"), "wall_deep": Color("1e3042"),
		"floor": Color("283440"), "wood": Color("67543f"), "trim": Color("879cac"),
		"gold": Color("c39c62"), "glass": Color("7897aa"), "seat": Color("354d62"),
		"book_a": Color("435b74"), "book_b": Color("8c6e5e"), "book_c": Color("52736f"),
		"plant": Color("57705a"), "pot": Color("566471"), "practical": Color("dfc389")
	}
}

func setup(palette: String = "evening", lite: bool = false) -> void:
	low_detail = lite
	set_palette(palette)

func set_palette(palette: String) -> void:
	var requested := palette.to_lower().strip_edges()
	if requested not in PALETTES: requested = "evening"
	if requested == palette_id and get_child_count() > 0: return
	palette_id = requested
	for child in get_children():
		remove_child(child)
		child.free()
	_build_palette(PALETTES[palette_id])

func _build_palette(colors: Dictionary) -> void:
	var groups: Dictionary = {}
	# Layered wall washes create a quiet dusk-to-study gradient without post effects.
	_box(groups, "wall", Vector3(0, 1.86, -1.62), Vector3(7.0, 3.72, .18), colors.wall)
	_box(groups, "glass", Vector3(0, 3.38, -1.51), Vector3(6.72, .64, .025), colors.glass)
	_box(groups, "floor", Vector3(0, .56, -1.51), Vector3(6.72, 1.18, .025), colors.floor)
	_box(groups, "floor", Vector3(0, -.055, -.20), Vector3(7.0, .11, 3.05), colors.floor)

	# Diffused window and contrasting timber frame sit left of the face silhouette.
	_box(groups, "glass", Vector3(-2.18, 2.08, -1.47), Vector3(1.12, 1.62, .035), colors.glass)
	_box(groups, "trim", Vector3(-2.18, 2.92, -1.40), Vector3(1.24, .10, .12), colors.trim)
	_box(groups, "trim", Vector3(-2.18, 1.24, -1.40), Vector3(1.24, .10, .12), colors.trim)
	_box(groups, "trim", Vector3(-2.80, 2.08, -1.40), Vector3(.10, 1.78, .12), colors.trim)
	_box(groups, "trim", Vector3(-1.56, 2.08, -1.40), Vector3(.10, 1.78, .12), colors.trim)
	_box(groups, "gold", Vector3(-2.18, 2.08, -1.375), Vector3(.035, 1.57, .025), colors.gold)
	_box(groups, "gold", Vector3(-2.18, 2.08, -1.375), Vector3(1.08, .035, .025), colors.gold)

	# Two compact book ledges, dimensional spines and a warm/cool picture ledge.
	for side in [1.0]:
		var x: float = side * 1.88
		_box(groups, "wood", Vector3(x, 2.92, -1.40), Vector3(1.30, .075, .18), colors.wood)
		_box(groups, "wood", Vector3(x, 1.89, -1.40), Vector3(1.30, .075, .18), colors.wood)
		_box(groups, "trim", Vector3(x - side * .61, 1.97, -1.43), Vector3(.08, 1.82, .13), colors.trim)
		_box(groups, "wood", Vector3(x, 1.09, -1.40), Vector3(1.30, .075, .23), colors.wood)
		_box(groups, "trim", Vector3(x + .61, 1.97, -1.43), Vector3(.08, 1.82, .13), colors.trim)
		var books_per_shelf := 4 if low_detail else 6
		for shelf_index in 2:
			for book_index in books_per_shelf:
				var bx: float = x - .48 + float(book_index) * (.96 / float(books_per_shelf - 1))
				var height: float = .40 + .07 * float((book_index * 3 + shelf_index * 5) % 4)
				var bottom: float = (1.93 if shelf_index == 1 else 1.13)
				var material_id: String = ["book_a", "book_b", "book_c"][(book_index + shelf_index + int(side > 0.0)) % 3]
				_box(groups, material_id, Vector3(bx, bottom + height * .5, -1.43), Vector3(.12, height, .17), colors[material_id])
				_box(groups, "gold", Vector3(bx, bottom + height * .72, -1.337), Vector3(.085, .016, .012), colors.gold)

	# Independent low seats keep the side spaces inhabited while leaving faces clear.
	for side in [-1.0, 1.0]:
		var x: float = side * 2.32
		_box(groups, "wood", Vector3(x, .54, -.04), Vector3(.78, .12, .56), colors.wood)
		_box(groups, "seat", Vector3(x, .79, -.27), Vector3(.78, .46, .12), colors.seat)
		_box(groups, "seat", Vector3(x, .59, -.05), Vector3(.77, .11, .52), colors.seat)
		for leg_x in [-.31, .31]:
			_box(groups, "wood", Vector3(x + leg_x, .28, -.20), Vector3(.075, .48, .075), colors.wood)

	# A small potted branch and practical sconce add a lived-in study cue.
	_box(groups, "wood", Vector3(-2.40, .48, -.94), Vector3(.38, .42, .32), colors.wood)
	_box(groups, "book_c", Vector3(-2.40, .92, -.94), Vector3(.035, .62, .035), colors.book_c)
	for leaf in 5:
		var side: float = -1.0 if leaf % 2 == 0 else 1.0
		var y: float = .82 + float(leaf) * .14
		var angle: float = deg_to_rad(side * (22.0 + float(leaf % 3) * 10.0))
		_box_rotated(groups, "book_c", Vector3(-2.40 + side * .17, y, -.94), Vector3(.31, .07, .045), colors.book_c, angle)
	_box(groups, "gold", Vector3(2.73, 2.48, -1.36), Vector3(.13, .26, .07), colors.gold)
	_box(groups, "gold", Vector3(2.73, 2.22, -1.39), Vector3(.035, .24, .045), colors.gold)

	var mesh := ArrayMesh.new()
	var surface_count := 0
	var triangles := 0
	for material_id in groups:
		var group: Dictionary = groups[material_id]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = group.vertices
		arrays[Mesh.ARRAY_NORMAL] = group.normals
		arrays[Mesh.ARRAY_INDEX] = group.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := StandardMaterial3D.new()
		material.resource_name = "Partner set · " + str(material_id)
		material.albedo_color = group.color
		material.roughness = .84
		material.metallic = .04 if material_id == "gold" else 0.0
		mesh.surface_set_material(surface_count, material)
		triangles += int(group.indices.size()) / 3
		surface_count += 1
	var instance := MeshInstance3D.new()
	instance.name = "Batched Partner Set"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	draw_calls = surface_count
	triangle_count = triangles

func _box(groups: Dictionary, material_id: String, center: Vector3, size: Vector3, color: Color) -> void:
	_box_rotated(groups, material_id, center, size, color, 0.0)

func _box_rotated(groups: Dictionary, material_id: String, center: Vector3, size: Vector3, color: Color, rotation_z: float) -> void:
	if not groups.has(material_id):
		groups[material_id] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "indices": PackedInt32Array(), "color": color}
	var group: Dictionary = groups[material_id]
	var vertices: PackedVector3Array = group.vertices
	var normals: PackedVector3Array = group.normals
	var indices: PackedInt32Array = group.indices
	var basis := Basis(Vector3(0, 0, 1), rotation_z)
	var half := size * .5
	var faces := [
		[Vector3(-half.x,-half.y,half.z),Vector3(half.x,-half.y,half.z),Vector3(half.x,half.y,half.z),Vector3(-half.x,half.y,half.z),Vector3.BACK],
		[Vector3(half.x,-half.y,-half.z),Vector3(-half.x,-half.y,-half.z),Vector3(-half.x,half.y,-half.z),Vector3(half.x,half.y,-half.z),Vector3.FORWARD],
		[Vector3(half.x,-half.y,half.z),Vector3(half.x,-half.y,-half.z),Vector3(half.x,half.y,-half.z),Vector3(half.x,half.y,half.z),Vector3.RIGHT],
		[Vector3(-half.x,-half.y,-half.z),Vector3(-half.x,-half.y,half.z),Vector3(-half.x,half.y,half.z),Vector3(-half.x,half.y,-half.z),Vector3.LEFT],
		[Vector3(-half.x,half.y,half.z),Vector3(half.x,half.y,half.z),Vector3(half.x,half.y,-half.z),Vector3(-half.x,half.y,-half.z),Vector3.UP],
		[Vector3(-half.x,-half.y,-half.z),Vector3(half.x,-half.y,-half.z),Vector3(half.x,-half.y,half.z),Vector3(-half.x,-half.y,half.z),Vector3.DOWN]
	]
	var offset := vertices.size()
	for face in faces:
		var normal: Vector3 = (basis * face[4]).normalized()
		for corner in 4:
			vertices.append(center + basis * face[corner])
			normals.append(normal)
		indices.append_array(PackedInt32Array([offset, offset + 2, offset + 1, offset, offset + 3, offset + 2]))
		offset += 4
	group.vertices = vertices
	group.normals = normals
	group.indices = indices
	groups[material_id] = group
