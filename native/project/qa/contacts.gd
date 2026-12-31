extends SceneTree
## Signed contact measurements for selected planted paws over the 8-second loop.
## The sample is the nearest actual hand vertex in the 0.78 m desktop footprint.
const Stage = preload("res://app/stage.gd")
const EXPECT := {
	"bear":["Hand.L"],"otter":["Hand.L"],"panda":["Hand.L"],
	"lion":["hand.L","hand.R"], "tiger":["hand.L"],
	"cat":["hand.R"], "leopard":["hand.R"],
	"wolf":["hand.L"],"bat":["hand.L"],"fox":["hand.L"]
}
var stage:=Stage.new()
func _initialize() -> void: start.call_deferred()
func start() -> void:
	var dest:=stage.option("--out")
	if not dest.is_absolute_path(): quit(2);return
	DirAccess.make_dir_recursive_absolute(dest)
	root.add_child(stage)
	stage.testing=true
	stage.paused=true
	await process_frame
	stage.set_process(false)
	var report:={"schema":"wc-contact/1","unit":"mm","limit_mm":3.0,"samples":0,"hands":{},"errors":[]}
	for artist in EXPECT:
		if not stage.select_artist(artist): report.errors.append("missing "+artist); continue
		var rig:=stage.unit.rig
		var node:=stage.unit.puppet.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var skin:=node.skin
		for hand in EXPECT[artist]:
			var joint:=rig.find_bone(hand)
			var bind:=-1
			for i in skin.get_bind_count():
				if skin.get_bind_name(i)==hand or skin.get_bind_bone(i)==joint:
					bind=i;break
			if joint<0 or bind<0: report.errors.append(artist+" missing "+hand);continue
			var points:=PackedVector3Array()
			for k in node.mesh.get_surface_count():
				var a:=node.mesh.surface_get_arrays(k)
				var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var bones:PackedInt32Array=a[Mesh.ARRAY_BONES]
				var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
				for j in verts.size():
					if bones[j*4]==bind and weights[j*4]>.999:
						points.append(skin.get_bind_pose(bind)*verts[j])
			if not points.size(): report.errors.append(artist+" no vertices "+hand);continue
			var heights:Array[float]=[]
			for frame in 192:
				stage.clock=float(frame)/24.
				stage.update_take()
				var transform:=rig.global_transform*rig.get_bone_global_pose(joint)
				var minimum:=INF
				for p in points:
					var v: Vector3=transform*p
					if v.z<.29 or v.z>1.19 or absf(v.x)>1.74: continue
					if v.y<minimum: minimum=v.y
				heights.append((minimum-.780)*1000.)
			var id:String=artist+"/"+hand
			if heights.min() < -3.0 or heights.max()>3.0: report.errors.append("contact "+id)
			report.samples+=heights.size()
			report.hands[id]={"low":heights.min(),"high":heights.max(),"vertices":points.size(),"height_by_frame":Array(heights)}
			print(id," ",points.size()," ",heights.min()," ",heights.max()," ",heights[0])
	var f:=FileAccess.open(dest.path_join("contacts.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t"))
	f.close()
	print("PAWS ",report.samples," ",report.errors)
	quit(0 if report.errors.is_empty() else 1)
