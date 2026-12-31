extends SceneTree
## Signed distance from actual full-weight hand vertices to the beveled
## support and front controls. Units are metres except in the JSON report.
const Stage = preload("res://app/stage.gd")
const CASES := {"bear":"Hand.R","wolf":"hand.R","otter":"Hand.R","fox":"hand.R"}
var stage:=Stage.new()
var output:={"schema":"wc-casing-contact/1","samples":0,"hands":{},"errors":[],"tolerance_mm":3.0}
var count:=192

func _initialize()->void: begin.call_deferred()

static func join_distance(x:float, y:float)->float:
	return minf(maxf(x,y),0.)+Vector2(maxf(x,0.),maxf(y,0.)).length()

static func rounded(p:Vector3, half:Vector3, edge:float, bevel:float)->float:
	var a:=p.abs()-half
	var face:=join_distance(a.x+edge,a.y+edge)-edge
	return join_distance(face+bevel,a.z+bevel)-bevel

static func distance(p:Vector3,handheld:bool)->float:
	if not handheld:
		var half:=Vector3(.257,.478*470./540.+.031,.0195)
		var shell:=rounded(p+Vector3(0,0,.024),half,.043,.008)
		var band:=rounded(p+Vector3(0,0,.005),half-Vector3(.0045,.0045,.0165),.043*.9,.002)
		var glass:=rounded(p+Vector3(0,0,.003),half-Vector3(.0075,.0075,.017),.043*.85,.002)
		return minf(shell,minf(band,glass))
	var v:=p+Vector3(.543,0,.039)
	var d:=rounded(v,Vector3(.0945,.2875,.056),.08,.027)
	var xy:=Vector2(v.x,v.y)
	if p.z>-.01 and v.y>0.:
		d=minf(d,rounded(p-Vector3(-.543,.202,.019),Vector3(.0235,.0065,.006),.006,.002))
		var axis:=xy.distance_to(Vector2(0.,.093))
		d=minf(d,join_distance(axis-.068,absf(p.z-.022)-.013))
		d=minf(d,join_distance(axis-.054,absf(p.z-.041)-.012))
		d=minf(d,join_distance(axis-.047,absf(p.z-.056)-.0075))
	if p.z>-.01 and v.y<0.:
		for center in [Vector2(.043,-.093),Vector2(-.043,-.093),Vector2(0,-.05),Vector2(0,-.136)]:
			var dist:=xy.distance_to(center)
			d=minf(d,join_distance(dist-.023,absf(p.z-.023)-.013))
			d=minf(d,join_distance(dist-.006,absf(p.z-.037)-.0015))
	return d

func begin()->void:
	var out:=stage.option("--out")
	if not out.is_absolute_path() or not "--qa" in stage.args:quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	root.add_child(stage)
	stage.paused=true
	stage.set_process(false)
	if "--single" in stage.args: count=1
	for who in CASES:
		if not stage.select_artist(who):
			output.errors.append("Missing "+who)
			continue
		var rig:=stage.unit.rig
		var joint:=rig.find_bone(CASES[who])
		var points:=PackedVector3Array()
		for m in stage.unit.puppet.find_children("*","MeshInstance3D",true,false):
			var skin:Skin=m.skin
			if not skin or m.name=="Guard hairs":continue
			var id:=-1
			for i in skin.get_bind_count():
				if skin.get_bind_name(i)==CASES[who] or skin.get_bind_bone(i)==joint: id=i;break
			if id<0:continue
			for k in m.mesh.get_surface_count():
				var a:Array=m.mesh.surface_get_arrays(k)
				if a[Mesh.ARRAY_BONES]==null:continue
				for j in a[0].size():
					if a[Mesh.ARRAY_BONES][j*4]==id and a[Mesh.ARRAY_WEIGHTS][j*4]>.999:
						points.append(skin.get_bind_pose(id)*a[0][j])
		if not points.size() or joint<0:
			output.errors.append("No hand mesh for "+who)
			continue
		var inverse:=stage.device.holder.global_transform.affine_inverse()
		var handheld:=stage.device.kind=="handheld"
		var gap_by_frame:=[]
		var closest:=Vector3.ZERO
		var contact_min:=points.size()
		var table:=INF
		for f in count:
			stage.clock=float(f)/24.
			stage.update_take()
			var to_desk:=rig.global_transform*rig.get_bone_global_pose(joint)
			var gap:=INF
			var n:=0
			for point in points:
				var world:=to_desk*point
				table=minf(table,world.y-.78)
				var p:=inverse*world
				var d:=distance(p,handheld)
				if d<gap:gap=d;closest=p
				if absf(d)<.003:n+=1
			gap_by_frame.append(1000.*gap)
			contact_min=mini(contact_min,n)
			output.samples+=1
		var low:float=gap_by_frame.min()
		var high:float=gap_by_frame.max()
		print(who," min ",snappedf(low,.001)," max ",snappedf(high,.001)," at ",closest," table ",snappedf(table*1000,.01)," n ",contact_min)
		output.hands[who]={"min_mm":low,"max_mm":high,"vertices":points.size(),"desk_mm":table*1000.,
			"gap_mm":gap_by_frame,"min_contact_vertices":contact_min}
		if low< -3. or high>3. or table<-.003 or not contact_min:output.errors.append(who+" contact")
	var file:=FileAccess.open(out.path_join("grip.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(output,"\t")+"\n")
	file.close()
	print("GRIP ",output.samples," ",output.errors)
	quit(0 if output.errors.is_empty() else 1)
