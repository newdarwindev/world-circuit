extends "res://qa/meeting_lab.gd"
## Observer of test files produced by qa/relay_sender.gd on a second instance.
## Only five fixed public event files are considered. The host stays frozen.
var observed:=[]

func layout()->void:
	var before:Dictionary={"scene":room.s.scene,"time":room.s.instant,"passes":room.s.handover_count,"score":room.s.score,"actor":room.s.active_role}
	await tap("menu")
	await tap("review")
	await tap("relay-audience")
	if not check("read-only room",room.gallery!=null and room.gallery.follow and not room.private_active()):return
	var viewer=room.gallery
	check("live inputs refused",not room.command("wave") and room.browser.pid<0 and viewer.theatre.browser.pid<0)
	check("no parent tick",room.program.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	var started:=Time.get_ticks_msec()
	var base:float=room.s.instant
	var host_scene:String=room.s.scene
	var host_score:int=room.s.score
	for i in range(1,6):
		var path:=out.path_join("take-%02d.json"%i)
		if not check("arrived "+str(i),await wait_until(func():return FileAccess.file_exists(path),55000 if i==1 else 14500)):return
		var f:=FileAccess.open(path,FileAccess.READ)
		if not check("bounded event file "+str(i),f!=null and f.get_length()<65536):return
		var event:Variant=JSON.parse_string(f.get_as_text())
		f.close()
		var accepted:bool=event is Dictionary and int(event.serial)==i and viewer.relay.write_slot("inbox",event)
		if not check("staged "+str(i),accepted):return
		var at_msec:=Time.get_ticks_msec()-started
		if not check("accepted in order "+str(i),await wait_until(func():return viewer.waiting_for==i+1,5000),{"note":viewer.note}):return
		if not check("exact end tick "+str(i),await wait_until(func():return viewer.ended(),9300),{"stop":viewer.stopped,"note":viewer.note}):return
		var stage=viewer.theatre.s
		var expected=viewer.relay.last_shadow
		var status:={"serial":i,"arrived_ms":at_msec,"shown_ms":Time.get_ticks_msec()-started,
			"end_tick":viewer.tick,"events":viewer.cursor,"scene":stage.scene,"owner":stage.owner,
			"transfers":stage.handover_count,"points":stage.score,"sha256":FileAccess.get_sha256(path)}
		observed.append(status)
		for field in ["scene","prop","act","owner","handover_count","score"]:
			if not check("reconstructed "+field+" "+str(i),stage.get(field)==expected.get(field)):return
		check("source cannot write to observer "+str(i),stage!=room.s and room.s.instant==base and room.s.scene==host_scene and room.s.score==host_score and room.ledger.history.is_empty())
		if i==1:
			check("duplicate held",not viewer.accept(event) and viewer.changed==1)
			var bad:Dictionary=event.duplicate(true)
			bad.serial=3
			check("gap held",not viewer.accept(bad) and viewer.changed==1)
			viewer.note=""
			viewer.queue_redraw()
		if i==2:check("mid-pass",stage.act=="hand-over" and stage.owner==0 and stage.handover_count==0)
		if i==3:check("recipient view",stage.scene=="answer" and stage.owner==1 and stage.handover_count==1)
		await snap("view-"+str(i))
	check("read-only round",viewer.theatre.s.score==125 and viewer.theatre.s.shift.turn==1 and room.s.score==0 and viewer.changed==5)
	FileAccess.open(out.path_join("observer.json"),FileAccess.WRITE).store_string(JSON.stringify({"schema":"wc-relay-audit/1","packets":observed,"host_before":before,"host_after":room.s.score},"  "))
	await click(viewer.hit_rects["again"].get_center())
	await settle(.22)
	await click(viewer.hit_rects["toggle"].get_center())
	var stopped_at:int=viewer.tick
	await settle(.21)
	check("transport restart and pause",viewer.held and viewer.tick==stopped_at and viewer.tick>0 and not viewer.ended())
	await click(viewer.hit_rects["camera"].get_center())
	check("independent lens",viewer.view==1 and viewer.tick==stopped_at)
	root.size=Vector2i(480,882)
	await frame(10)
	await snap("view-portrait")
	var slot:=ProjectSettings.globalize_path(viewer.relay.slot_dir)
	await click(viewer.hit_rects["close"].get_center())
	check("controlled return to original room",room.gallery==null and room.panel=="review" and room.hud.visible and room.program.render_target_update_mode!=SubViewport.UPDATE_DISABLED and room.s.score==host_score)
	DirAccess.remove_absolute(slot.path_join("inbox.json"))
	DirAccess.remove_absolute(slot)
