extends MeshInstance3D
## Continuous profile around Ganesha's seven control bones. The artist's
## skin is preserved in the source GLB. This in-game sweep follows the same
## animated centerline even far outside the original pencil pose.

var rig: Skeleton3D
var joints := PackedInt32Array()
var sections := 4
var ring := 18
var edges := PackedInt32Array()
var uv := PackedVector2Array()
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var spans := PackedVector3Array()
var previous := PackedVector3Array()

func bind(actor:Node3D, lite:bool) -> bool:
	rig = actor.rig
	for i in range(1,8):
		var bone:int = actor.aim.bones.get("trunk_%02d"%i,-1)
		if bone<0:return false
		joints.append(bone)
	var source: MeshInstance3D
	for node in actor.unit.puppet.find_children("*","MeshInstance3D",true,false):
		if "articulated trunk" in String(node.name):
			source=node
			break
	if not source or not source.mesh:return false
	layers = source.layers
	material_override = source.get_active_material(0)
	source.visible = false
	rig.add_child(self)
	name="Continuous trunk sweep"
	if lite:
		ring=10
		sections=3
	var count := (joints.size()-1)*sections
	# Each ring has one repeated vertex for the UV seam. A small inset
	# at each end closes the tube, including when seen from below.
	for row in range(count+3):
		for column in range(ring+1):
			uv.append(Vector2(float(column)/ring,float(row)/(count+2)))
			if column<ring and row<count+2:
				var a := row*(ring+1)+column
				var b := a+ring+1
				edges.append_array(PackedInt32Array([a,b,a+1,a+1,b,b+1]))
	vertices.resize(uv.size())
	normals.resize(uv.size())
	mesh=ArrayMesh.new()
	refresh()
	return true

func refresh() -> void:
	rig.force_update_all_bone_transforms()
	var points := PackedVector3Array()
	for id in joints:points.append(rig.get_bone_global_pose(id).origin)
	if previous==points:return
	previous=points
	spans.clear()
	for index in range(points.size()-1):
		var a := points[index]
		var b := points[index+1]
		var p := points[index-1] if index>0 else 2*a-b
		var q := points[index+2] if index+2<points.size() else 2*b-a
		for j in sections:
			spans.append(a.cubic_interpolate(b,p,q,float(j)/sections))
	spans.append(points[-1])
	var tangent := (spans[1]-spans[0]).normalized()
	var axis := Vector3.RIGHT.slide(tangent).normalized()
	var tip := spans.size()-1
	var k := 0
	for i in range(-1,tip+2):
		var n := clampi(i,0,tip)
		var next := (spans[mini(tip,n+1)]-spans[maxi(0,n-1)]).normalized()
		axis=(Quaternion(tangent,next)*axis).slide(next).normalized()
		tangent=next
		var cross := tangent.cross(axis)
		var f := float(n)/tip
		var radius := lerpf(.101,.039,smoothstep(.02,.88,f))
		radius *= 1.0+.021*cos(f*TAU*11.)+.09*smoothstep(.87,1.,f)
		var center := spans[n]
		if i<0: center-=tangent*.055
		if i>tip: center+=tangent*.022
		var cap := i!=n
		for j in range(ring+1):
			var angle := TAU*j/ring
			var normal := axis*cos(angle)+cross*sin(angle)
			vertices[k]=center+normal*(.001 if cap else radius)
			normals[k]=tangent*float(i-n) if cap else (normal+tangent*.085).normalized()
			k+=1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = edges
	var surface := mesh as ArrayMesh
	surface.clear_surfaces()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
