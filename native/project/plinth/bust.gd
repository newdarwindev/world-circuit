extends Node3D
## Retain the actual skinned portrait geometry. No original stage or device
## needs to be loaded for a small actor on a board.
const Production=preload("res://app/production.gd")
const Head=preload("res://portrait/head.gd")
const Motion=preload("res://app/motion.gd")
var unit:=Production.new()
var aim:=Motion.new()
var source:=""
var raised:=false
var size_ref:=Vector3.ONE
var base:=Vector3.ZERO
var center:=Vector3.ZERO
var used:=0
var last_pos:=Vector2.ZERO
var last_visit:=-1
var movement:=Vector2.ZERO

func prepare(name_id:String)->bool:
	var folder:="res://assets/variants/lod2/" if name_id in ["owl","frog"] else "res://lod2/"
	source=folder+name_id+".glb"
	if not FileAccess.file_exists(source) or name_id=="ganesha":return false
	add_child(unit)
	unit.detail_level=2
	unit.artist=name_id
	unit.stats={"actor":name_id,"detail":2}
	unit.puppet=unit.import_glb(source,Production.ACTOR_LAYER)
	if not unit.puppet:return false
	unit.add_child(unit.puppet)
	var bones:=unit.puppet.find_children("*","Skeleton3D",true,false)
	if bones.is_empty():return false
	unit.rig=bones.front()
	aim.bind(name_id,unit.rig)
	unit.rig.add_child(unit.lids)
	unit.lids.setup(name_id,unit.rig)
	var part:=Head.isolate(unit)
	if part.is_empty() or part.retained_triangles<250:return false
	used=part.retained_triangles
	unit.rig.reset_bone_poses()
	var space:=unit.global_transform.affine_inverse()
	var bounds:=AABB()
	var found:=false
	for obj in unit.puppet.find_children("*","MeshInstance3D",true,false):
		if not obj.visible or not obj.skin or not obj.mesh:continue
		for i in obj.mesh.get_surface_count():
			var data:Array=obj.mesh.surface_get_arrays(i)
			var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			for ix in data[Mesh.ARRAY_INDEX]:
				var pt:Vector3=space*(obj.global_transform*verts[ix])
				if not found:
					bounds=AABB(pt,Vector3.ZERO)
					found=true
				else:bounds=bounds.expand(pt)
	if not found or bounds.size.x<.01 or bounds.size.y<.01:return false
	size_ref=bounds.size
	center=bounds.get_center()
	unit.position=-center
	raised=true
	return true

func act(t:float,move:Vector2,marked:bool)->void:
	if not raised:return
	var angle:=t*TAU/8.
	unit.rig.reset_bone_poses()
	var smile:=.52+.25*sin(angle*2.)
	aim.weight=smile
	aim.expression="delight" if marked else "focus"
	aim.gaze=Vector2(move.x*8.,move.y*6.)
	aim.turn("head",Vector3(aim.gaze.y,aim.gaze.x,1.8*sin(3.*angle)))
	aim.expression_rig(angle,.2,smile,.0)
	unit.lids.evaluate(t,aim)
