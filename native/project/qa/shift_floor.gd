extends "res://qa/meeting_lab.gd"
## Play through the visible buttons. Wait for animation, meter and receipt
## state instead of assigning scores, cues, elapsed time or poses.

const FIXES := [[1,1,1,2],[0,2,1,0],[2,0,0,2]]
const PROOFS := [[34,"F1","R18","APPLIED"],[64,"F3","R18","REOPENING"],[91,"X1","R17","MATCH"]]
const TRUE_SLIPS := ["F1","F3","X1"]

func idle() -> bool:
	return await wait_until(func():return not room.s.blocked(),8000)

func on_beat() -> bool:
	return await wait_until(func():return not room.s.blocked() and absf(room.s.shift.marker-room.s.shift.target)<.047,6200)

func choose_rig(a:int,b:int) -> void:
	if a>0:await tap("right" if a==1 else "left")
	if b>0:await tap("other-right" if b==1 else "other-left")
	await tap("lock-a")
	await tap("lock-b")

func layout() -> void:
	var s=room.s
	var sh=s.shift
	await tap("menu")
	await tap("play-shift")
	if not check("venue",s.mode=="zoo-shift" and s.scene=="shift"):return
	if args.has("--native"): room.surface_kind=2
	if args.has("--duel-only"):
		await tap("deadline")
		await deadline(true)
		return
	if args.has("--desk-only"): await tap("desk-raid")
	else:
		await tap("all")
		if not check("pipeline stage",s.scene=="relay"):return
		await snap("01-pass")
		for i in 4:
			if not check("beat "+str(i),await on_beat()):return
			var previous:int=s.handover_count
			await tap("hand-over")
			if i==0:await settle(1.1);await snap("02-share")
			if not await idle():failures.append("handoff timeout");return
			if not check("single delivery "+str(i),s.handover_count==previous+1 and s.score==(i+1)*100,{"count":s.handover_count,"score":s.score}):return
		if not check("Hot Potato Pipeline",sh.success[0] and s.scene=="break"):return
		await tap("further")
	if not check("Desk Raid",s.scene=="raid" and sh.turn==0):return
	if not args.has("--native") and sh.fixture_kind.begins_with("pinned"):
		if not check("PB-01 live",await wait_until(func():return room.browser.online and room.paper.has("fixture"),16000),{"problem":room.browser.problem}):return
	await snap("03-rig")
	for i in 3:
		var moves:Array=FIXES[i]
		await choose_rig(moves[0],moves[1])
		if not check("paired cameras "+str(i),sh.desk_phase==1 and not sh.waiting):return
		if i==0:await snap("04-edit")
		var before:int=sh.stage_receipts.size()
		await choose_rig(moves[2],moves[3])
		if args.has("--trace"):
			for j in 13:
				await settle(.16)
				if not sh.waiting:break
				print("WAIT ",[room.desk.cue,room.desk.armed,room.desk.viewing,room.desk.base,room.browser.received,room.seat.request,room.seat.latest,room.paper.get("visible_fixture_text","").left(70),room.paper.get("receipts",[]).slice(0,2)])
		var done:=await wait_until(func():return sh.stage_receipts.size()==before+1,4100)
		var review:={"scene":s.scene,"player":room.paper.get("time_seconds",-1),"receipt_count":room.paper.get("receipts",[]).size(),"response":sh.response_secs,"cue":room.desk.cue,"armed":room.desk.armed,"source":room.desk.route,"problem":room.browser.problem,"note":s.caption}
		if not check("confirmed edit "+str(i),done,review):
			await snap("05-held")
			return
		if room.desk.route=="paper-bay-live":
			var e:Dictionary=room.desk.online_evidence.back()
			if not check("observed original slip "+str(i),[e.cue,e.slip,e.revision,e.result]==PROOFS[i],e):return
		else:check("explicitly local "+str(i),not sh.stage_receipts.back().evidence.contains("live") and (args.has("--native") or not sh.fixture_kind.begins_with("pinned")))
		await settle(.34)
		await snap("05-receipt-"+str(i))
		await idle()
	if not check("three pairs",sh.success[1] and s.scene=="break",{"ledger":sh.stage_receipts}):return
	if args.has("--desk-only"):return
	await signal_jam()

func signal_jam() -> void:
	var s=room.s
	var sh=s.shift
	await tap("further")
	for count in 4:
		if not check("Signal Jam turn "+str(count),s.scene=="reveal" and sh.turn==count and s.owner==0):return
		if count<2:
			await settle(.64)
			await snap("06-"+("pen" if count==0 else "point"))
			check("physical gesture "+str(count),room.board.trace.symbol>=0 and room.ensemble._stylus.visible==(count==0) and room.ensemble.signal_error<.045 and room.ensemble._stylus.scale.x<.025 and room.ensemble._stylus.scale.y<.31,{"error_m":room.ensemble.signal_error,"pen":room.ensemble._stylus.visible})
		if not await wait_until(func():return sh.drawn==sh.sequence.size(),8400):failures.append("mark reveal");return
		var remembered:Array=sh.board_snapshot().ordered
		if not check("sequence witnessed "+str(count),remembered.size()==3+mini(count,2)):return
		await tap("hand-over")
		if not await idle():failures.append("conceal timeout");return
		if not check("order hidden "+str(count),s.scene=="conceal" and s.owner==1 and sh.board_snapshot().ordered.is_empty()):return
		await tap("receiver")
		if count==0:
			await tap("s"+str((remembered[0]+1)%4))
			check("wrong mark restores caller",s.scene=="reveal" and s.owner==0 and sh.drawn<=1)
			await wait_until(func():return sh.drawn==sh.sequence.size(),8400)
			check("retry keeps the same sequence",sh.board_snapshot().ordered==remembered)
			await tap("hand-over")
			await idle()
			await tap("receiver")
			await snap("07-concealed")
		for symbol in remembered:
			await tap("s"+str(symbol))
		await idle()
	if not check("Signal Jam completed",s.scene=="break" and sh.success[2]):return
	await tap("further")
	await deadline(false)

func deadline(single:bool)->void:
	var s=room.s
	var sh=s.shift
	for i in 6:
		if not check("duel "+str(i),s.scene=="duel" and sh.turn==i):return
		if i in [0,4]:
			var shot:int=s.shot
			var old_score:int=s.score
			await tap("inspect")
			var remaining:float=sh.seconds
			if not check("view source "+str(i),room.panel=="duel-brief" and s.scene=="duel" and sh.turn==i and not sh.inspection().is_empty()):return
			await settle(.33)
			check("read without losing time "+str(i),is_equal_approx(remaining,sh.seconds) and not room.command("stamp") and s.shot==shot and s.score==old_score)
			await snap("08-slip-"+str(i))
			await tap("back")
			if not check("resume duel "+str(i),room.panel.is_empty() and s.scene=="duel" and sh.turn==i):return
		if i>=3:
			if not check("two inserts prepared "+str(i),await wait_until(func():return room.rushes.ready and room.rushes.step==i-3,4600),{"step":room.rushes.step,"generation":room.rushes.exposure_generation,"end":room.rushes.written,"scene":s.scene,"turn":sh.turn,"pending":room.rushes.pending.size()}):return
			await settle(.15)
			var pair:Dictionary=room.board.duel_comparison_model()
			var a:Texture2D=pair.left_texture
			var b:Texture2D=pair.right_texture
			if not check("inserts "+str(i),pair.left_supplied and pair.right_supplied and a!=null and b!=null,{"source":room.rushes.source,"label_a":pair.left_label,"label_b":pair.right_label}):return
			if i==3:
				check("paired camera positions",a==room.rushes.held[1] and b==room.rushes.held[0] and a.get_image().get_data()!=b.get_image().get_data() and room.rushes.pending.is_empty())
			if i==4:
				check("two physical displays differ",b==room.rushes.held[1] and a.get_image().get_data()!=b.get_image().get_data() and room.portrait_phone.label=="R18" and room.device_texture()==room.portrait_vp.get_texture())
				if room.desk.online_evidence.is_empty():check("rehearsal slate",room.rushes.build_image==null and room.rushes.source.begins_with("Rehearsal"))
				else:check("Desk Raid still",room.portrait_phone.has_source and room.rushes.source.contains("PB-01") and room.rushes.build_image.get_width()<=960)
			if i==5:
				var moving:=a.get_image().get_data()
				var held:=b.get_image().get_data()
				await settle(.36)
				check("independent frozen partner",a==room.feeds[1].texture() and b==room.rushes.frozen and held==b.get_image().get_data() and moving!=a.get_image().get_data() and room.feeds[1].sequence-room.rushes.frozen_seq>2)
				if single:
					root.size=Vector2i(480,882)
					await frame(12)
					await snap("08-portrait")
					root.size=Vector2i(1440,900)
					await frame(8)
		if i==0 or i>=3:await snap("08-evidence-"+str(i))
		var choice:String
		if i<3:
			choice="stamp" if sh.receipt()[1] in TRUE_SLIPS else "withhold"
		else:choice=["demo-a","demo-b","demo-a"][i-3]
		if choice!="withhold" and not await on_beat():failures.append("late camera");return
		await tap(choice)
		if not await idle():failures.append("presentation timeout");return
	await frame(5)
	await snap("09-shift-end")
	check("comparison released",room.rushes.pending.is_empty() and room.rushes.held.is_empty() and room.rushes.build_image==null and room.rushes.frozen==null and room.board.duel_sender==null)
	if single:
		check("independent duel",sh.success[3] and sh.stage_receipts.size()==6 and s.errors==0,{"score":s.score,"scene":s.scene})
		return
	var summary:Dictionary={"score":s.score,"passes":s.handover_count,"awards":s.wins.size(),"errors":s.errors,"events":room.ledger.record.events.size(),"live_slips":room.desk.online_evidence}
	if not check("all four contests",s.scene=="shift-end" and s.score==2350 and s.handover_count==9 and s.errors==1 and sh.stage_receipts.size()==17 and sh.success.count(true)==4,summary):return
	check("one local result",room.ledger.history.size()==1 and not room.ledger.finish(s))
	var restored:=preload("res://floor/ledger.gd").new()
	restored.setup(true)
	if not check("durable replay",restored.last_tape.get("checkpoints",[]).size()>=4):return
	for slot in restored.last_tape.checkpoints.size():
		var clone:=preload("res://floor/session.gd").new()
		var ok:=restored.play(clone,slot)
		for n in range(36000):
			if not restored.playback:break
			restored.advance(clone,1./60.)
		if not check("replay "+str(slot),ok and not restored.playback and restored.last_error.is_empty() and clone.scene=="shift-end" and clone.score==2350 and clone.handover_count==9 and clone.shift.stage_receipts.size()==17,{"error":restored.last_error,"scene":clone.scene,"score":clone.score}):return
	check("replay never resubmits",restored.history.size()==1 and restored.last_tape.checkpoints.size()>=4)
