extends RefCounted
## Board workshop. One instanced batch per relief shape and finish.
const TINT:=["193557","55f1c9","ff6749","ffce64","6bccff","fb7abe","ad94ff","fff1cf","ff4062","76db6e"]
const Bust=preload("res://plinth/bust.gd")
const Catalog=preload("res://app/catalog.gd")
var batches:={}
var buckets:={}
var mounts:={}
var made:=0
var visible_heads:=0
var unit:Node3D
var actors:=0
var tier:=0
var seconds:=0.
var visit:=0
var limits:=Vector2.ZERO

func profile(radius:float)->ArrayMesh:
	# Beveled rim, with a subtle lip on the upper face.
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(4294967295)
	var edges:=[Vector2(.87,-.5),Vector2(1.,-.35),Vector2(1.,.33),Vector2(.89,.50)]
	var path:=PackedVector2Array()
	for c in 4:
		var v:=Vector2.ONE.rotated((float(c)+.5)*PI*.5-PI*.25)
		var center:=v*(.5-radius)
		for j in 5:
			path.append(center+Vector2.RIGHT.rotated((float(c)+j/4.)*PI*.5)*radius)
	for k in path.size():
		var a:=path[k]
		var b:=path[(k+1)%path.size()]
		for j in edges.size()-1:
			var f:Vector2=edges[j]
			var t:Vector2=edges[j+1]
			var p:=Vector3(a.x*f.x,a.y*f.x,f.y)
			var q:=Vector3(b.x*f.x,b.y*f.x,f.y)
			var r:=Vector3(b.x*t.x,b.y*t.x,t.y)
			var s:=Vector3(a.x*t.x,a.y*t.x,t.y)
			for point in [p,r,q,p,s,r]:mesh.add_vertex(point)
		var last:Vector2=edges.back()
		for point in [Vector3(0,0,.5),Vector3(b.x*last.x,b.y*last.x,.5),Vector3(a.x*last.x,a.y*last.x,.5)]:
			mesh.add_vertex(point)
	mesh.generate_normals()
	return mesh.commit()

func finish(glow:float,metal:float,glass:=false)->StandardMaterial3D:
	var face:=StandardMaterial3D.new()
	face.vertex_color_use_as_albedo=true
	face.vertex_color_is_srgb=false
	face.roughness=.48
	face.metallic=metal
	face.metallic_specular=.29
	face.cull_mode=BaseMaterial3D.CULL_DISABLED
	if glow>0.:
		face.emission_enabled=true
		face.emission=Color.WHITE
		face.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
		face.emission_energy_multiplier=glow
	if glass:face.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	return face

func mold(label:String,shape:Mesh,surface:Material,shade:=true)->void:
	var batch:=MultiMeshInstance3D.new()
	batch.name="Inlay "+label
	var target:=MultiMesh.new()
	target.transform_format=MultiMesh.TRANSFORM_3D
	target.use_colors=true
	target.mesh=shape
	target.instance_count=32
	target.visible_instance_count=0
	batch.multimesh=target
	batch.material_override=surface
	if not shade:batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	unit.add_child(batch)
	batches[label]=target
	buckets[label]=[]

func make(parent:Node3D,lite:bool)->void:
	unit=parent
	tier=1 if lite else 0
	var round_edge:=profile(.16)
	var globe:=SphereMesh.new()
	globe.radius=.5
	globe.height=1.
	globe.radial_segments=18 if lite else 32
	globe.rings=9 if lite else 16
	var rim:=TorusMesh.new()
	rim.outer_radius=.5
	rim.inner_radius=.37
	rim.rings=28 if lite else 48
	rim.ring_segments=9
	var beam:=SurfaceTool.new()
	beam.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pt in [Vector3(-.5,0,0),Vector3(.5,.5,0),Vector3(.5,-.5,0)]:beam.add_vertex(pt)
	beam.generate_normals()
	mold("fan",beam.commit(),finish(.52,.0,true),false)
	mold("enamel",round_edge,finish(.026,.18))
	mold("gold",round_edge,finish(.15,.64),false)
	mold("opal",globe,finish(.10,.17))
	mold("rim",rim,finish(.13,.56))
	mold("glass",round_edge,finish(.13,.1,true),false)

func begin(t:float,w:float,h:float)->void:
	limits=Vector2(w,h)*.5
	seconds=t
	visit+=1
	actors=0
	visible_heads=0
	made=0
	for label in buckets:buckets[label].clear()
	for who in mounts:mounts[who].visible=false

func mark(label:String,p:Vector2,z:float,dims:Vector3,shade:Color,angle:=0.)->void:
	if minf(dims.x,dims.y)<.0004 or made>=768:return
	var axis:=Basis(Vector3.BACK,angle)
	axis=axis.scaled_local(dims)
	if label=="rim":axis=axis*Basis(Vector3.RIGHT,PI*.5)
	var tr:=Transform3D(axis,Vector3(p.x,p.y,z))
	buckets[label].append([tr,shade])
	made+=1

func send()->void:
	for label in batches:
		var mesh:MultiMesh=batches[label]
		var jobs:Array=buckets[label]
		if mesh.instance_count<jobs.size():mesh.instance_count=mini(768,maxi(64,jobs.size()+32))
		mesh.visible_instance_count=jobs.size()
		for j in jobs.size():
			mesh.set_instance_transform(j,jobs[j][0])
			mesh.set_instance_color(j,jobs[j][1].srgb_to_linear())

func actor_icon(who:String,p:Vector2,k:float,value:Color)->void:
	var station:="%d:%s"%[actors,who]
	actors+=1
	var socket:Node3D=mounts.get(station)
	if not socket and actors<=6 and mounts.size()<12 and tier==0:
		var next:=Bust.new()
		unit.add_child(next)
		if next.prepare(who):
			socket=next
			mounts[station]=socket
		else:
			next.queue_free()
	var d:=clampf(k,.145,1.68)
	mark("opal",p,.103,Vector3(d*1.18,d*1.18,.21),Color("132539"))
	mark("rim",p,.191,Vector3(d*1.19,d*1.19,.49),value)
	mark("rim",p,.153,Vector3(d*1.265,d*1.265,.18),Color("c79761"))
	if socket:
		var head:=socket as Bust
		head.visible=true
		if head.last_visit==visit-1:
			head.movement=head.movement.lerp(((p-head.last_pos)*8.).limit_length(1.),.21)
		else:head.movement=Vector2.ZERO
		head.last_visit=visit
		head.last_pos=p
		var f:=d/maxf(head.size_ref.x,head.size_ref.y)
		head.position=Vector3(p.x,p.y,.187+f*head.size_ref.z*.24)
		head.scale=Vector3.ONE*f
		head.act(seconds,head.movement,false)
		visible_heads+=1
	else:
		mark("opal",p,.253,Vector3(d*.82,d*.80,.29),value)
		for i in [-1.,1.]:
			mark("opal",p+Vector2(.139*i,.05)*d,.401,Vector3(.081*d,.212*d,.06),Color("18192c"))

func place(row:Array,s:float)->void:
	var what:=str(row[0])
	var p:=Vector2(float(row[1])*s-limits.x,limits.y-float(row[2])*s)
	var dim:=Vector2(row[3],row[4])*s
	var d:=maxf(dim.x,dim.y)
	if absf(p.x)>limits.x+d*.55 or absf(p.y)>limits.y+d*.55:return
	var angle:=deg_to_rad(-float(row[5]))
	var value:=Color(TINT[clampi(int(row[6]),0,9)])
	var layer:=clampi(int(row[7]),0,3)
	var base:=.024+float(layer)*.050
	if what=="floor":return
	if what in Catalog.ARTISTS:
		actor_icon(what,p,d,value)
		return
	if what in ["player","friend","runner","courier","creature","bird","enemy","monster"]:
		actor_icon("wolf" if what in ["monster","enemy"] else "frog" if what=="creature" else "lion",p,d,value)
		return
	match what:
		"cone":
			mark("fan",p,.042,Vector3(dim.x,dim.y,1.),Color(value,.36),angle)
			var hyp:=Vector2(dim.x,.5*dim.y)
			for i in [-1.,1.]:
				mark("gold",p+Vector2(0,.25*dim.y*i).rotated(angle),.054,Vector3(hyp.length(),.012,.008),value,angle+i*hyp.angle())
		"portal","ring","hoop","gate","target","goal","shield","nest":
			mark("rim",p,base+.017,Vector3(dim.x,dim.y,.38),value,angle)
			mark("rim",p,base+.024,Vector3(dim.x*.72,dim.y*.72,.18),Color("ffe7b2"),angle)
			if what in ["target","ring","goal"]:
				mark("opal",p,base+.061,Vector3(dim.x*.43,dim.y*.43,.092),value,angle)
		"ball","coin","token","light","heart","star","gem","sun","moon","egg","pickup","key":
			mark("opal",p,base+.065,Vector3(dim.x,dim.y,minf(.45,d)),value,angle)
			mark("rim",p,base+.014,Vector3(dim.x*1.42,dim.y*1.42,.14),value,angle)
			mark("opal",p+Vector2(-.17*dim.x,.19*dim.y).rotated(angle),base+.07+minf(.45,d)*.44,Vector3(.19*d,.13*d,.03),Color("fff8c7"),angle)
		"beam","ray","trail","arrow","rail","bolt":
			mark("gold",p,base,Vector3(dim.x,dim.y,.035),value,angle)
		"lava","water","wave","hazard","spike","fire":
			mark("enamel",p,base,Vector3(dim.x,dim.y,.053),value.darkened(.23),angle)
			mark("gold",p+Vector2(0,dim.y*.44).rotated(angle),base+.043,Vector3(dim.x,.027,.026),value,angle)
		"shadow":
			mark("glass",p,.025,Vector3(dim.x,dim.y,.018),Color("0c102182"),angle)
		_:
			var depth:=clampf(minf(dim.x,dim.y)*.43,.04,.32)
			var dye:=value.darkened(.31) if what not in ["paddle","parcel","block","camera"] else value
			mark("enamel",p,base,Vector3(dim.x,dim.y,depth),dye,angle)
			var z:=base+.52*depth
			mark("gold",p, z,Vector3(dim.x*.92,dim.y*.87,.028),Color("c99a68") if what!="paddle" else value.lightened(.51),angle)
			mark("enamel",p,z+.025,Vector3(dim.x*.85,dim.y*.71,.042),value,angle)
			if what in ["desk","shelf","building","crate","parcel"]:
				for i in [-1.,1.]:
					mark("gold",p+Vector2(dim.x*.22*i,0.).rotated(angle),z+.052,Vector3(dim.x*.055,dim.y*.68,.018),Color("ffce80"),angle)
