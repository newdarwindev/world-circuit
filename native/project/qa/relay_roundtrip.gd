extends "res://qa/meeting_lab.gd"
## Drive normal rendered menu controls. The receiver is given only the final
## file, as if the intermediate copies of a live screening did not arrive.
func normal_stage()->bool:
	return room.s.mode=="zoo-shift" and room.s.scene=="shift" and not room.s.shift.rehearsal_mode

func layout()->void:
	await tap("menu")
	await tap("play-shift")
	if not check("public scoring stage",normal_stage()):return
	await tap("menu")
	await tap("review")
	await tap("relay-go")
	if not check("arm before first action",room.tape.active and not room.panel and room.tape.written==0):return
	await tap("signal")
	var sh=room.s.shift
	if not check("wait for marks",await wait_until(func():return sh.board_snapshot().ordered.size()==3,5800)):return
	var memory:Array=sh.board_snapshot().ordered.duplicate()
	await tap("hand-over")
	if not check("hand passes",await wait_until(func():return not room.s.blocked(),5200) and room.s.owner==1 and room.s.handover_count==1):return
	await tap("receiver")
	for symbol in memory:
		await tap("s"+str(symbol))
	if not check("one turn",await wait_until(func():return not room.s.blocked() and sh.turn==1,4800) and room.s.score==125):return
	await settle(.41)
	await tap("menu")
	await tap("review")
	await snap("01-end-button")
	await tap("relay-go")
	if not check("stop and preserve",not room.tape.active and room.tape.ended and room.tape.issue=="" and room.tape.written>=3,{"reason":room.tape.issue,"n":room.tape.written}):return
	var folder:String=ProjectSettings.globalize_path(room.relay.slot_dir)
	var output:=folder.path_join(room.tape.OUT_NAME)
	var input:=folder.path_join(room.tape.IN_NAME)
	if not check("complete single copy",DirAccess.copy_absolute(output,input)==OK):return
	var doc=JSON.parse_string(FileAccess.get_file_as_string(input))
	if not check("only bounded public choices",room.tape.validate(doc) and doc.ended and doc.packet.count==6 and doc.cuts.size()==room.tape.written and FileAccess.get_file_as_bytes(input).size()<=65536,{"cuts":doc.cuts.size(),"bytes":FileAccess.get_file_as_bytes(input).size()}):return
	await tap("relay-share")
	check("single local take saved",room.relay.read_slot("outbox").get("accepted",false))
	await tap("relay-view")
	if not check("screening opens",room.gallery!=null and not room.gallery.follow):return
	await frame(6)
	await click(room.gallery.hit_rects.close.get_center())
	await frame(6)
	if not check("single take closes",not room.gallery and room.panel=="review"):return
	await tap("relay-audience")
	if not check("observer opens",room.gallery!=null and room.gallery.follow):return
	var viewer=room.gallery
	var time:float=room.s.instant
	var previous:float=room.s.score
	var count:int=room.s.handover_count
	var ticking:=await wait_until(func():return viewer.theatre.s.act=="hand-over",11000)
	if not check("in motion",ticking and viewer.theatre.s.handover_count==0 and viewer.theatre.s.owner==0,{"issue":viewer.note,"updates":viewer.changed}):return
	await snap("02-shared")
	if not check("late copy catches up",await wait_until(func():return viewer.tape.complete() and viewer.ended(),16000),{"issue":viewer.note,"updates":viewer.changed}):return
	var final=viewer.theatre.s
	check("visible replay result",viewer.changed==doc.cuts.size() and final.score==125 and final.handover_count==1 and final.shift.turn==1 and viewer.cursor==6 and viewer.tick==int(doc.packet.end_tick),{"score":final.score,"passes":final.handover_count,"stepped":viewer.changed,"events":viewer.cursor,"frames":viewer.tick})
	check("original untouched",room.s.instant==time and room.s.handover_count==count and room.s.score==previous and room.ledger.history.is_empty() and not room.command("wave") and not room.command("relay-go"))
	await snap("03-caught-up")
	await click(viewer.hit_rects.close.get_center())
	await frame(5)
	check("studio resumed",not room.gallery and room.hud.visible and not room.tape.active and room.s.score==125 and room.s.instant>time)
	for f in [input,output,folder.path_join("outbox.json")]:DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(folder)
