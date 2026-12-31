extends SceneTree
## Bake the SAME IK and expression poses used on the playable set. Values are
## 3x4 transforms, metres, right-handed Y up. No application or room data.
const Kit = preload("res://arena/kit.gd")
const Ensemble = preload("res://floor/ensemble.gd")
const Deck = preload("res://floor/deck_prop.gd")

func _initialize() -> void:
	call_deferred("run")

func matrix(t:Transform3D) -> Array:
	var x:=t.basis.x
	var y:=t.basis.y
	var z:=t.basis.z
	var w:=t.origin
	return [x.x,y.x,z.x,w.x,x.y,y.y,z.y,w.y,x.z,y.z,z.z,w.z]

func rest_of(r:Skeleton3D) -> Dictionary:
	var rest:={}
	for i in r.get_bone_count():
		rest[r.get_bone_name(i)]=matrix(r.get_bone_global_rest(i))
	return rest

func pose_of(r:Skeleton3D) -> Dictionary:
	var pose:={}
	for i in r.get_bone_count():
		pose[r.get_bone_name(i)]=matrix(r.get_bone_global_pose(i))
	return {"world":matrix(r.global_transform),"pose":pose}

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("--out") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	var path:=args[args.find("--out")+1]
	if not path.ends_with(".json"):
		quit(2)
		return
	var host:=Kit.new()
	root.add_child(host)
	var low:bool=not args.has("--high")
	host.start(low)
	var players:=Ensemble.new()
	host.add_child(players)
	players.setup(host,low)
	var device:=Deck.new()
	host.add_child(device)
	device.setup(host,low)
	await process_frame
	if players.actors.has(null):
		quit(3)
		return
	var frames:=[]
	var contacts:=0
	var max_delta:=0.
	var rest:={}
	for actor in players.actors:
		rest[actor.artist]=rest_of(actor.rig)
	for tick in 192:
		var t:=tick/24.
		var move:="read" if tick<38 else ("hand-over" if tick<112 else "read")
		var owner:=0 if tick<112 else 1
		var p:=float(tick-38)/73. if move=="hand-over" else float(tick%38)/37.
		device.present("tablet",null,"",t,false)
		players.perform(["lion","eagle"],owner,owner,move,p,t,device,true)
		await process_frame
		var contact:Dictionary=players.grip_metrics()
		if contact.samples>0:contacts+=1
		max_delta=maxf(max_delta,contact.max_error)
		var step:={"n":tick+1,"owner":owner,"action":move,"grips":contact.samples,"error_m":contact.max_error,"tablet":matrix(device.global_transform)}
		for actor in players.actors:
			step[actor.artist]=pose_of(actor.rig)
		frames.append(step)
	if contacts!=192 or max_delta>.045:
		print("BAKE REJECTED ",contacts," frames with contacts, max distance ",max_delta)
		quit(1)
		return
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not file:
		quit(3)
		return
	file.store_string(JSON.stringify({"schema":"wc-baked-poses/1","fps":24,"detail":"lod2" if low else "cast","rest":rest,"frames":frames}))
	file.close()
	print("BAKE OK ",frames.size()," contact frames ",contacts," max ",max_delta)
	host.queue_free()
	await process_frame
	await process_frame
	quit(0)
