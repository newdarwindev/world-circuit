extends SceneTree
## Floor and seat envelope for the seated animation at native sampling.
## Full-weight skin and rigid components, vertical direction only.
## Test the footprint under the cushion's top surface. This is not full collision QA.
const Stage=preload("res://app/stage.gd")
const Cast=preload("res://app/catalog.gd")
var stage:=Stage.new()
var result:={"schema":"wc-plinth-samples/1","errors":[],"actors":{},"samples":0,"units":"mm"}

func _initialize()->void:run.call_deferred()

func candidates()->Dictionary:
	var samples:={}
	for mesh in stage.unit.puppet.find_children("*","MeshInstance3D",true,false):
		var skin:Skin=mesh.skin
		if mesh.name=="Guard hairs":continue
		if not skin:
			var points:=PackedVector3Array()
			for k in mesh.mesh.get_surface_count():
				for point in mesh.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
					if (mesh.global_transform*point).y<=.52:points.append(point)
			if points.size():samples[mesh]=points
			continue
		var rig:=stage.unit.rig
		for k in mesh.mesh.get_surface_count():
			var surface:Array=mesh.mesh.surface_get_arrays(k)
			var bones:Variant=surface[Mesh.ARRAY_BONES]
			var weights:Variant=surface[Mesh.ARRAY_WEIGHTS]
			if not bones:continue
			var positions:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
			for j in positions.size():
				if weights[j*4]<.999:continue
				var joint:int=bones[j*4]
				var id:=rig.find_bone(skin.get_bind_name(joint)) if skin.get_bind_name(joint)!="" else skin.get_bind_bone(joint)
				if id<0:continue
				var point:=skin.get_bind_pose(joint)*positions[j]
				var rest:=rig.get_bone_global_rest(id)*point
				if rest.y>.52:continue
				if not samples.has(id):samples[id]=PackedVector3Array()
				samples[id].append(point)
	return samples

func run()->void:
	var out:=stage.option("--out")
	if not out.is_absolute_path():quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	root.add_child(stage)
	stage.paused=true
	stage.set_process(false)
	stage.change_view("gallery")
	var steps:=12 if "--quick" in stage.args else 1
	for who in Cast.ARTISTS:
		if not stage.select_artist(who):
			result.errors.append(who+" load")
			continue
		stage.update_take()
		var groups:=candidates()
		if groups.is_empty():
			result.errors.append(who+" skin")
			continue
		var rig:=stage.unit.rig
		var count:=0
		var foot:=[]
		var seat:=[]
		for f in range(0,192,steps):
			stage.clock=f/24.
			stage.update_take()
			var lowest:=INF
			var weight:=INF
			for joint in groups:
				var palette:Transform3D=joint.global_transform if joint is MeshInstance3D else rig.global_transform*rig.get_bone_global_pose(joint)
				for point in groups[joint]:
					var p:Vector3=palette*point
					lowest=minf(lowest,p.y)
					if Vector2((p.x+.64)/.343,(p.z+.13)/.194).length_squared()<1.:weight=minf(weight,p.y)
					if f==0:count+=1
			foot.append(lowest*1000.)
			seat.append(weight*1000.)
			result.samples+=1
		if not is_finite(seat.max()) or not is_finite(foot.max()):
			result.errors.append(who+" support")
			continue
		print(who,"   foot [",snappedf(foot.min(),.01),",",snappedf(foot.max(),.01),"]  seat [",snappedf(seat.min(),.01),",",snappedf(seat.max(),.01),"]")
		var floor_mm:=stage.exhibit.plinth.position.y*1000.
		var seat_mm:=stage.exhibit.seat_top*1000.
		var floor_error:=maxf(absf(foot.min()-floor_mm),absf(foot.max()-floor_mm))
		var seat_error:=maxf(absf(seat.min()-seat_mm),absf(seat.max()-seat_mm)) if seat_mm>0. else 0.
		if floor_error>1. or seat_error>1. or (stage.exhibit.seat.visible!=(who not in ["owl","eagle"])):
			result.errors.append(who+" support tolerance")
		result.actors[who]={"floor":[foot.min(),foot.max()],"seat":[seat.min(),seat.max()],"vertices":count,
			"floor_mm":floor_mm,"seat_mm":seat_mm,"floor_error":floor_error,"seat_error":seat_error,"frames":foot.size()}
	result.tolerance_mm=1.
	var output:=FileAccess.open(out.path_join("support.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(result,"\t")+"\n")
	output.close()
	print("SUPPORT ",result.samples," ",result.errors)
	quit(0 if result.errors.is_empty() else 1)
