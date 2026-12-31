extends SceneTree
## Evaluate actual skinned hand vertices against the active display plane
## and four viewer rays. Frames are sampled at the authored 24 Hz.
const Stage = preload("res://app/stage.gd")
const EXPECT := {
	"bear":["Hand.R"],"otter":["Hand.R"],"panda":["Hand.R"],
    "wolf":["hand.R"],"fox":["hand.R"],"bat":["hand.R"],"tiger":["hand.R"],"cat":["hand.R"],"lion":["hand.R"],"leopard":["hand.R"]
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
	var report:={"schema":"wc-screen-clearance/1","unit":"mm","cameras":["A","B","C","D"],"samples":0,"hands":{},"errors":[]}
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
			stage.change_view("room")
			var device=stage.device
			var inverse: Transform3D=device.holder.global_transform.affine_inverse()
			var half_screen: Vector2=device.extent*.5
			var bad_frames:=[]
			var peak:=0
			var nearest:=INF
			var margin:=INF
			var screened:=0
			var behind:=0
			var txform_count:=0
			for frame in 192:
				stage.clock=float(frame)/24.
				stage.update_take()
				var transform:=inverse*rig.global_transform*rig.get_bone_global_pose(joint)
				var cameras:={}
				for cid in report.cameras:
					stage.camera_id=cid
					stage.configure_camera(stage.deck.content(),frame)
					cameras[cid]=inverse*stage.program.global_position
				var incursions:=0
				var bad:={}
				for p in points:
					var v:Vector3=transform*p
					txform_count+=1
					var dist:Vector2=(Vector2(v.x,v.y).abs()-half_screen).max(Vector2.ZERO)
					nearest=minf(nearest,Vector2(dist.length(),v.z).length())
					if v.z<=0.: behind+=1;continue
					for cid in cameras:
						var cam:Vector3=cameras[cid]
						if cam.z<=v.z: continue
						var hit:=cam.lerp(v,cam.z/(cam.z-v.z))
						var edge:=Vector2(hit.x,hit.y).abs()-half_screen
						var gap:=maxf(edge.x,edge.y)
						margin=minf(margin,gap)
						screened+=1
						if gap<0.0:
							incursions+=1
							bad[cid]=int(bad.get(cid,0))+1
				if incursions:
					bad_frames.append([frame,bad])
					peak=maxi(peak,incursions)
				report.samples+=1
			var id:String=artist+"/"+hand
			if not bad_frames.is_empty(): report.errors.append(id)
			report.hands[id]={"vertices":points.size(),"transforms":txform_count,"behind":behind,"rays":screened,
				"min_physical_mm":nearest*1000.,"min_projected_margin_mm":margin*1000. if screened else null,
				"bad_frames":bad_frames,"most_intersections":peak}
			print(id," gap=",snappedf(nearest*1000.,.01)," margin=",snappedf(margin*1000.,.01) if screened else "--"," bad=",bad_frames.size())
	var f:=FileAccess.open(dest.path_join("clearance.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t"))
	f.close()
	print("DISPLAY ",report.samples," ",report.errors)
	quit(0 if report.errors.is_empty() else 1)
