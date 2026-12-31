extends SceneTree
## Independently reconstruct weighted bind-pose vertices under four expressions.
## Cancel the whole head transform so a nod cannot masquerade as a moving brow.
const Stage=preload("res://app/stage.gd")
const ACTORS := ["lion","cat","tiger","leopard","fox","wolf","bat","bear","panda","otter"]
const KEYS := ["brow.l","brow.r","corner.l","corner.r","cheek.l","cheek.r","snout","chin"]
var stage:=Stage.new()
var report:={"schema":"wc-face-test/1","unit":"mm","cast":{},"errors":[]}
var rig:Skeleton3D
var head:int
var head_rest:Transform3D
var influences:=[]
var samples:={}
func _initialize() -> void: start.call_deferred()
func start() -> void:
	var dest:=stage.option("--out")
	if not dest.is_absolute_path(): quit(2);return
	DirAccess.make_dir_recursive_absolute(dest)
	root.add_child(stage)
	stage.paused=true
	stage.testing=true
	await process_frame
	stage.set_process(false)
	for artist in ACTORS:
		if not stage.select_artist(artist): report.errors.append(artist+" missing");continue
		stage.change_view("room")
		stage.clock=.5
		stage.intensity=1.
		rig=stage.unit.rig
		head=stage.acting.bones["head"]
		head_rest=rig.get_bone_global_rest(head)
		influences.clear()
		samples.clear()
		var counts:={}
		for key in KEYS: samples[key]=[]
		for obj in stage.unit.puppet.find_children("*","MeshInstance3D",true,false):
			if obj.skin and obj.name!="Guard hairs": collect(obj)
		var ok:=true
		for key in KEYS:
			counts[key]=samples[key].size()
			if counts[key]<6:
				report.errors.append(artist+" "+key+" too few markers")
				ok=false
		if not ok: continue
		var neutral:=measure("neutral")
		var movements:={}
		for emotion in ["focus","delight","concern"]:
			var values:=measure(emotion)
			var diff:={}
			for key in KEYS:
				var d:Vector3=(values[key]-neutral[key])*1000.
				diff[key]=[snappedf(d.x,.001),snappedf(d.y,.001),snappedf(d.z,.001)]
			movements[emotion]=diff
		var repeat:=measure("neutral")
		var drift:=0.
		for key in KEYS: drift=maxf(drift,neutral[key].distance_to(repeat[key])*1000.)
		if drift>.01: report.errors.append(artist+" drift")
		for side in [".l",".r"]:
			if movements.focus["brow"+side][1]>-3.: report.errors.append(artist+" no focused brow "+side)
			if movements.concern["brow"+side][1]<4.: report.errors.append(artist+" no raised brow "+side)
			if movements.delight["corner"+side][1]<8.: report.errors.append(artist+" no smile "+side)
			if movements.concern["corner"+side][1]>-6.: report.errors.append(artist+" no frown "+side)
			if movements.delight["cheek"+side][1]<3.: report.errors.append(artist+" no cheek lift "+side)
		if movements.delight.chin[1]>-4.: report.errors.append(artist+" jaw")
		report.cast[artist]={"joints":rig.get_bone_count(),"markers":counts,"movement":movements,"worst_drift":drift}
	var f:=FileAccess.open(dest.path_join("expressions.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t"))
	f.close()
	print("EXPRESSIONS ",report.cast.size()," ",report.errors)
	quit(0 if report.errors.is_empty() else 1)

func collect(obj:MeshInstance3D) -> void:
	var skin:=obj.skin
	var base:=influences.size()
	for i in skin.get_bind_count():
		var bone:=rig.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i)!=&"" else skin.get_bind_bone(i)
		if bone<0:
			report.errors.append("Unknown skin bind "+str(skin.get_bind_name(i)))
			return
		influences.append([bone,skin.get_bind_pose(i),str(rig.get_bone_name(bone)).to_lower()])
	for k in obj.mesh.get_surface_count():
		var a:=obj.mesh.surface_get_arrays(k)
		if a[Mesh.ARRAY_BONES]==null: continue
		var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var bind:PackedInt32Array=a[Mesh.ARRAY_BONES]
		var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
		var stride:=int(bind.size()/points.size())
		for j in points.size():
			var marker:=""
			for b in range(j*stride,(j+1)*stride):
				if weights[b]>.65:
					var name:String=influences[base+bind[b]][2]
					if name.begins_with("face."): marker=name.substr(5)
					break
			if not samples.has(marker): continue
			var ids:=[]
			var strengths:=[]
			for b in range(j*stride,(j+1)*stride):
				if weights[b]>0.0:
					ids.append(base+bind[b])
					strengths.append(weights[b])
			samples[marker].append([points[j],ids,strengths])

func measure(expression:String) -> Dictionary:
	stage.expression=expression
	stage.update_take()
	var inverse:=head_rest*rig.get_bone_global_pose(head).affine_inverse()
	var transforms:=[]
	for p in influences:
		transforms.append(inverse*rig.get_bone_global_pose(p[0])*p[1])
	var positions:={}
	for key in KEYS:
		var total:=Vector3.ZERO
		for pt in samples[key]:
			for j in pt[1].size():
				total+=(transforms[pt[1][j]]*pt[0])*pt[2][j]
		positions[key]=total/samples[key].size()
	return positions
