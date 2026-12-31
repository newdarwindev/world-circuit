extends SceneTree
## Silent two-seat Signal Jam driver. Only normalized event files are exported.
const Stage=preload("res://floor/room.tscn")
var room
var out:=""
var rows:=[]
var problems:=[]
var written:=[]
var start:=0
func _initialize()->void:call_deferred("run")

func check(label:String,ok:bool)->bool:
	rows.append({"case":label,"passed":ok})
	if not ok:problems.append(label)
	return ok

func wait_for(test:Callable,timeout:int=8000)->bool:
	var end:=Time.get_ticks_msec()+timeout
	while not test.call() and Time.get_ticks_msec()<end:await process_frame
	return test.call()

func export_take()->bool:
	var ok:bool=room.save_relay(true)
	if not check("source "+str(written.size()+1),ok):return false
	var src:String=ProjectSettings.globalize_path(room.relay.slot_dir.path_join("outbox.json"))
	var path:=out.path_join("take-%02d.json"%int(room.relay_count))
	if DirAccess.copy_absolute(src,path+".part")!=OK or DirAccess.rename_absolute(path+".part",path)!=OK:return check("write",false)
	var packet:Dictionary=room.relay.read_slot("outbox").packet
	written.append({"serial":packet.serial,"at_ms":Time.get_ticks_msec()-start,"end_tick":packet.end_tick,"events":packet.count,"scene":room.s.scene,"owner":room.s.owner,"transfers":room.s.handover_count,"points":room.s.score,"bytes":FileAccess.get_file_as_bytes(path).size(),"sha256":FileAccess.get_sha256(path)})
	print("RELAY_PACKET ",room.relay_count," ",packet.end_tick," ",room.s.scene)
	return true

func exercise()->void:
	check("start two seats",room.command("play-shift",0) and room.command("duet",0) and room.coop==1)
	if not check("select Signal Jam",room.command("signal",0) and room.s.scene=="reveal"):return
	var s=room.s
	var sh=s.shift
	if not check("visible three marks",await wait_for(func():return sh.board_snapshot().ordered.size()==3)):return
	var sequence:Array=sh.board_snapshot().ordered.duplicate()
	if not export_take():return
	check("wrong hand denied",not room.command("hand-over",1))
	await create_timer(.85).timeout
	if not check("A passes to B",room.command("hand-over",0) and s.act=="hand-over" and not sh.sequence_visible):return
	await create_timer(.94).timeout
	if not export_take():return
	if not check("B receives",await wait_for(func():return not s.blocked()) and s.handover_count==1 and s.owner==1):return
	check("A cannot claim",not room.command("receiver",0))
	check("B confirms",room.command("receiver",1))
	if not export_take():return
	for symbol in sequence:
		await create_timer(.56).timeout
		var id:="s"+str(symbol)
		check("A cannot answer for B",not room.command(id,0))
		if not check("B repeats the sign",room.command(id,1)):return
	if not check("sequence and celebration",s.score==125 and s.act=="wave" and not room.ledger.finish(s)):return
	await create_timer(.42).timeout
	if not export_take():return
	if not check("new pattern without duplicate points",await wait_for(func():return not s.blocked()) and sh.turn==1 and s.score==125):return
	await create_timer(1.8).timeout
	if not export_take():return
	check("one result in the rehearsal, no durable score",s.wins.size()==1 and room.ledger.history.is_empty() and not room.ledger.finish(s))

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("--qa") or not args.has("--out") or DisplayServer.get_name()!="headless":quit(2);return
	out=args[args.find("--out")+1]
	DirAccess.make_dir_recursive_absolute(out)
	room=Stage.instantiate()
	root.add_child(room)
	await process_frame
	start=Time.get_ticks_msec()
	await exercise()
	check("sent five updates",written.size()==5)
	var result:={"schema":"wc-public-rehearsal-source/1","checks":rows,"errors":problems,"packets":written}
	FileAccess.open(out.path_join("source.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	print("RELAY_SOURCE ",rows.size()," checks. Errors ",problems," / ",room.relay.last_error)
	var slot:=ProjectSettings.globalize_path(room.relay.slot_dir)
	DirAccess.remove_absolute(slot.path_join("outbox.json"))
	DirAccess.remove_absolute(slot)
	room.queue_free()
	await process_frame
	await process_frame
	quit(0 if problems.is_empty() else 1)
