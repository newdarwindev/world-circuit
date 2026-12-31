extends Node3D
## Small, rig-following wardrobe layer for the arena performers.
## Authored entirely from procedural meshes so it carries no portrait imagery.

const LOOKS := {
	"cat": ["c86d91", "b89ad8", "55c7bf", "e8c892"],
	"owl": ["668b62", "ee8caf", "205252", "d4b66b"],
	"lion": ["8176bd", "e5a071", "a6dbe6", "f2cf87"],
	"frog": ["a4c83f", "308d80", "e5bd4b", "f1e2a8"],
	"bat": ["805aa1", "8ed4c4", "df8589", "e5c17b"],
	"bear": ["6794bc", "b3a0d3", "8ad2c6", "e8d4a1"],
	"eagle": ["c9a754", "62866a", "d98655", "f0ddb0"],
	"fox": ["ba554f", "d6a353", "62c4b4", "ead5aa"],
	"ganesha": ["c9784b", "48b9ad", "e88c79", "f1d3a1"],
	"panda": ["7967a8", "e7dec8", "8dd0c5", "f1d6a0"],
	"tiger": ["c86b3d", "dfaa58", "55c3b3", "f0d39a"],
	"wolf": ["75a9b7", "8c88c5", "85d1c7", "e8d1b5"]
}

const HIDE_WORDS := {
	"cat": ["tailored cloth", "shirt", "lapel and cuff", "fine hardware"],
	"lion": ["tailored cloth", "shirt", "lapel and cuff", "fine hardware"],
	"tiger": ["tailored cloth", "shirt", "lapel and cuff", "fine hardware"],
	"frog": ["deep_navy_coat", "saffron_shirt", "warm_brass_buttons", "blue_wool_edge"],
	"owl": ["/ ink", "/ indigo", "/ pocket", "/ brocade", "/ vest", "/ tweed", "/ bronze", "/ gold", "/ stitch"],
	"eagle": ["/ ink", "/ indigo", "/ pocket", "/ vest", "/ tweed", "/ aspen", "/ slate", "/ bronze", "/ gold", "/ stitch"],
	"bat": ["jacket wool", "jacket piping", "antique buttons", "pressed shirt cloth", "satin lapel cloth", "edge piping", "brooch gold", "sleeve wool", "turned cuff", "watch rim", "raised stitch"],
	"fox": ["jacket wool", "jacket piping", "antique buttons", "pressed shirt cloth", "satin lapel cloth", "edge piping", "brooch gold", "sleeve wool", "turned cuff", "watch rim", "raised stitch"],
	"wolf": ["jacket wool", "jacket piping", "antique buttons", "pressed shirt cloth", "satin lapel cloth", "edge piping", "brooch gold", "sleeve wool", "turned cuff", "watch rim", "raised stitch"],
	"bear": ["jacket", "tailoring", "knit", "stitching", "brushed brass"],
	"panda": ["jacket", "tailoring", "knit", "stitching", "brushed brass"]
}

var performer: Node3D
var rig: Skeleton3D
var artist := ""
var clock := 0.0
var base_mat: StandardMaterial3D
var trim_mat: StandardMaterial3D
var lining_mat: StandardMaterial3D
var hardware_mat: StandardMaterial3D
var _bound := false
var _attachments: Array[BoneAttachment3D] = []


func bind(target: Node3D) -> bool:
	if _bound or target == null or not target.has_method("get"):
		return false
	performer = target
	artist = str(target.get("artist")).to_lower()
	rig = target.get("rig") as Skeleton3D
	if rig == null or not LOOKS.has(artist):
		return false
	var palette: Array = LOOKS[artist]
	base_mat = _cloth(Color(palette[0]))
	trim_mat = _cloth(Color(palette[1]))
	lining_mat = _cloth(Color(palette[2]))
	hardware_mat = _metal(Color(palette[3]))
	_hide_original_clothing()
	var torso := _first_bone(["spine", "Spine", "Torso", "torso", "Chest"])
	if torso < 0:
		return false
	var torso_root := _attachment(torso, "JacketCore")
	var body_scale := _body_scale()
	_build_torso(torso_root, body_scale)
	_build_hood(torso_root, body_scale)
	_build_pockets_and_placket(torso_root, body_scale)
	_build_arms(body_scale)
	_bound = true
	return true


func fit(t: float, action: String) -> void:
	if not _bound:
		return
	clock = t
	var pulse := 1.0 + 0.014 * sin(t * 2.1)
	if action in ["run", "dash", "jump"]:
		pulse += 0.018 * sin(t * 9.0)
	for child in get_children():
		if child is Node3D and child.name == "JacketDetailMotion":
			child.scale.y = pulse


func _body_scale() -> Vector3:
	var ref: Vector3 = performer.get("size_ref")
	var k := clampf(ref.y / 1.65, 0.72, 1.28)
	return Vector3(k, k, k)


func _first_bone(options: Array) -> int:
	for candidate in options:
		var i := rig.find_bone(str(candidate))
		if i >= 0:
			return i
	return -1


func _attachment(index: int, label: String) -> Node3D:
	var bone := BoneAttachment3D.new()
	bone.name = label + "Bone"
	bone.bone_name = rig.get_bone_name(index)
	rig.add_child(bone)
	_attachments.append(bone)
	var rest_root := Node3D.new()
	rest_root.name = label
	var rest := rig.get_bone_global_rest(index)
	rest_root.transform = rest.affine_inverse()
	bone.add_child(rest_root)
	return rest_root


func _hide_original_clothing() -> void:
	var words: Array = HIDE_WORDS.get(artist, [])
	if words.is_empty():
		return
	var puppet: Node = performer.get("unit").get("puppet")
	if puppet == null:
		return
	for node in puppet.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var remove: Array[int] = []
		for s in mesh_node.mesh.get_surface_count():
			var label: String = mesh_node.mesh.surface_get_name(s).to_lower()
			for word in words:
				if label.contains(str(word).to_lower()):
					remove.append(s)
					break
		if remove.is_empty():
			continue
		var copy := mesh_node.mesh.duplicate(true) as ArrayMesh
		remove.reverse()
		for s in remove:
			copy.surface_remove(s)
		mesh_node.mesh = copy


func _build_torso(parent: Node3D, k: Vector3) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 12
	var sides := 32
	for row in rings:
		var v0 := float(row) / rings
		var v1 := float(row + 1) / rings
		for side in sides:
			var u0 := float(side) / sides
			var u1 := float(side + 1) / sides
			var a := _torso_point(u0, v0, k)
			var b := _torso_point(u1, v0, k)
			var c := _torso_point(u1, v1, k)
			var d := _torso_point(u0, v1, k)
			_add_tri(mesh, a, b, c, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1))
			_add_tri(mesh, a, c, d, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1))
	mesh.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "KnittedJacket"
	mi.mesh = mesh.commit()
	mi.material_override = base_mat
	parent.add_child(mi)


func _torso_point(u: float, v: float, k: Vector3) -> Vector3:
	var theta := TAU * u
	var y := (0.34 + 0.74 * v) * k.y
	var shoulder := sin(PI * v)
	var rx := lerpf(0.235, 0.305, shoulder) * k.x
	var rz := lerpf(0.17, 0.225, shoulder) * k.z
	return Vector3(cos(theta) * rx, y, sin(theta) * rz + 0.015 * k.z)


func _build_hood(parent: Node3D, k: Vector3) -> void:
	# A raised horseshoe over the nape leaves the face and bill unobstructed.
	var path := PackedVector3Array()
	for i in 13:
		var a := lerpf(PI * 0.08, PI * 0.92, float(i) / 12.0)
		path.append(Vector3(cos(a) * .205 * k.x, (1.035 + sin(a) * .17) * k.y, -.155 * k.z))
	_add_tube(parent, path, .026 * k.x, trim_mat, "HoodPiping", false)
	var lip := PackedVector3Array([Vector3(-.19*k.x,1.04*k.y,-.125*k.z), Vector3(0,1.10*k.y,-.18*k.z), Vector3(.19*k.x,1.04*k.y,-.125*k.z)])
	_add_tube(parent, lip, .062 * k.x, lining_mat, "SoftHoodRim", false)


func _build_pockets_and_placket(parent: Node3D, k: Vector3) -> void:
	var detail := Node3D.new()
	detail.name = "JacketDetailMotion"
	parent.add_child(detail)
	_add_box(detail, Vector3(0, .79*k.y, .222*k.z), Vector3(.052*k.x, .54*k.y, .028*k.z), trim_mat, "BoundPlacket")
	for side in [-1.0, 1.0]:
		var x: float = float(side) * .145 * k.x
		_add_box(detail, Vector3(x, .61*k.y, .224*k.z), Vector3(.18*k.x,.13*k.y,.034*k.z), lining_mat, "PocketPanel")
		_add_box(detail, Vector3(x, .69*k.y, .247*k.z), Vector3(.19*k.x,.07*k.y,.038*k.z), trim_mat, "PipedPocketFlap")
		_add_sphere(detail, Vector3(x, .695*k.y, .274*k.z), .022*k.x, hardware_mat, "Toggle")
	for i in 4:
		_add_sphere(detail, Vector3(0, (.52 + i*.115)*k.y, .251*k.z), .016*k.x, hardware_mat, "FrogToggle")
	# Small diagonal bead chain and terminal tassel, kept close to the chest.
	var beads := PackedVector3Array()
	for i in 9:
		var f := float(i) / 8.0
		beads.append(Vector3(lerpf(-.12,.13,f)*k.x, lerpf(.91,.82,f)*k.y, .246*k.z))
	_add_tube(detail, beads, .009*k.x, hardware_mat, "BeadCord", false)
	for i in 9:
		var p := beads[i]
		_add_sphere(detail, p, .014*k.x, trim_mat if i%2 == 0 else hardware_mat, "GlassBead")


func _build_arms(k: Vector3) -> void:
	for side in ["L", "R"]:
		var upper := _first_bone(["arm.upper."+side.to_lower(), "ArmUpper."+side, "armUp."+side, "shoulder."+side.to_lower(), "Wing."+side])
		var lower := _first_bone(["arm.fore."+side.to_lower(), "ArmFore."+side, "armLow."+side, "forearm."+side, "Wrist."+side])
		var end_bone := _first_bone(["hand."+side.to_lower(), "Hand."+side, "WingTip."+side])
		if upper < 0:
			continue
		var end_idx := lower if lower >= 0 else end_bone
		if end_idx >= 0:
			var a := rig.get_bone_global_rest(upper).origin
			var b := rig.get_bone_global_rest(end_idx).origin
			var parent := _attachment(upper, "SleeveUpper"+side)
			_add_segment_sleeve(parent, upper, a, a.lerp(b,.62), .105*k.x, .084*k.x, "UpperSleeve"+side)
			_add_cuff(parent, upper, a.lerp(b,.62), .088*k.x, "ElbowCuff"+side)
			if lower >= 0 and end_bone >= 0:
				var lower_root := _attachment(lower, "SleeveFore"+side)
				_add_segment_sleeve(lower_root, lower, b, rig.get_bone_global_rest(end_bone).origin, .083*k.x, .066*k.x, "ForeSleeve"+side)
				_add_cuff(lower_root, lower, rig.get_bone_global_rest(end_bone).origin, .072*k.x, "WristCuff"+side)
			else:
				_add_cuff(parent, upper, b, .078*k.x, "WristCuff"+side)


func _add_segment_sleeve(parent: Node3D, bone_index: int, a: Vector3, b: Vector3, ra: float, rb: float, label: String) -> void:
	var rest_inv := rig.get_bone_global_rest(bone_index).affine_inverse()
	var mesh := _tube_between(rest_inv * a, rest_inv * b, ra, rb, 14)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = base_mat
	parent.add_child(mi)


func _add_cuff(parent: Node3D, bone_index: int, at: Vector3, radius: float, label: String) -> void:
	var local := rig.get_bone_global_rest(bone_index).affine_inverse() * at
	var path := PackedVector3Array([local + Vector3(0,-.045,0), local + Vector3(0,.045,0)])
	_add_tube(parent, path, radius, trim_mat, label, true)


func _add_box(parent: Node3D, at: Vector3, size: Vector3, mat: Material, label: String) -> void:
	var m := BoxMesh.new()
	m.size = size
	var mi := MeshInstance3D.new(); mi.name = label; mi.mesh = m; mi.material_override = mat
	mi.position = at
	parent.add_child(mi)


func _add_sphere(parent: Node3D, at: Vector3, radius: float, mat: Material, label: String) -> void:
	var m := SphereMesh.new(); m.radius = radius; m.height = radius*2.0; m.radial_segments = 8; m.rings = 5
	var mi := MeshInstance3D.new(); mi.name = label; mi.mesh = m; mi.material_override = mat; mi.position = at
	parent.add_child(mi)


func _add_tube(parent: Node3D, points: PackedVector3Array, radius: float, mat: Material, label: String, ring: bool) -> void:
	if points.size() < 2:
		return
	var mesh := SurfaceTool.new(); mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size()-1:
		var d := points[i+1] - points[i]
		var along := d.normalized()
		var u := along.cross(Vector3.FORWARD).normalized()
		if u.length_squared() < .1: u = along.cross(Vector3.UP).normalized()
		var v := along.cross(u).normalized()
		for j in 8:
			var p0 := points[i] + (u*cos(TAU*j/8.0)+v*sin(TAU*j/8.0))*radius
			var p1 := points[i] + (u*cos(TAU*(j+1)/8.0)+v*sin(TAU*(j+1)/8.0))*radius
			var q0 := points[i+1] + (u*cos(TAU*j/8.0)+v*sin(TAU*j/8.0))*radius
			var q1 := points[i+1] + (u*cos(TAU*(j+1)/8.0)+v*sin(TAU*(j+1)/8.0))*radius
			_add_tri(mesh,p0,p1,q1,Vector2.ZERO,Vector2.RIGHT,Vector2.ONE)
			_add_tri(mesh,p0,q1,q0,Vector2.ZERO,Vector2.ONE,Vector2.UP)
	mesh.generate_normals()
	var mi := MeshInstance3D.new(); mi.name=label; mi.mesh=mesh.commit(); mi.material_override=mat; parent.add_child(mi)


func _tube_between(a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> ArrayMesh:
	var mesh := SurfaceTool.new(); mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.FORWARD).normalized()
	if u.length_squared() < .1: u=axis.cross(Vector3.UP).normalized()
	var v := axis.cross(u).normalized()
	for j in sides:
		var angle0 := TAU*float(j)/sides; var angle1 := TAU*float(j+1)/sides
		var r0a := a+(u*cos(angle0)+v*sin(angle0))*ra
		var r1a := a+(u*cos(angle1)+v*sin(angle1))*ra
		var r0b := b+(u*cos(angle0)+v*sin(angle0))*rb
		var r1b := b+(u*cos(angle1)+v*sin(angle1))*rb
		_add_tri(mesh,r0a,r1a,r1b,Vector2.ZERO,Vector2.RIGHT,Vector2.ONE)
		_add_tri(mesh,r0a,r1b,r0b,Vector2.ZERO,Vector2.ONE,Vector2.UP)
	mesh.generate_normals()
	return mesh.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua := Vector2.ZERO, ub := Vector2.RIGHT, uc := Vector2.ONE) -> void:
	st.set_uv(ua); st.add_vertex(a); st.set_uv(ub); st.add_vertex(b); st.set_uv(uc); st.add_vertex(c)


func _cloth(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color=color; m.roughness=.84; m.metallic=.015
	m.clearcoat_enabled=true; m.clearcoat_roughness=.72
	return m


func _metal(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color=color; m.roughness=.32; m.metallic=.68
	return m
