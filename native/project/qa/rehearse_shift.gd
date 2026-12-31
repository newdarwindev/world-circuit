extends "res://qa/shift_floor.gd"
## Opt-in Desk Raid practice. The public exercise generates no permanent
## rewards, live-workstation claims or production receipts.
func layout()->void:
	await tap("menu")
	await tap("play-shift")
	await tap("training-shift")
	var s=room.s
	var sh=s.shift
	if not check("start local rehearsal",not room.ledger.enabled and sh.rehearsal_mode and room.ledger.history.is_empty()):return
	await tap("all")
	check("no premature action",not room.command("coach-pass") and s.score==0 and s.errors==0 and not s.blocked())
	for i in 4:
		if not check("pass window "+str(i),await on_beat()):return
		var advice:Dictionary=room.coach.hint(s)
		if i==0:await snap("01-coach")
		var old:int=s.handover_count
		await tap("coach-pass")
		if not check("button confirms "+str(i),not advice.is_empty() and not room.coach.is_current(s,advice) and await idle() and s.handover_count==old+1):return
	if not check("practice pipeline",s.scene=="break" and s.score==400 and not room.ledger.enabled):return
	await tap("further")
	for i in 3:
		var options:Array=FIXES[i]
		await choose_rig(options[0],options[1])
		if not check("cameras "+str(i),sh.desk_phase==1 and not sh.waiting):return
		await choose_rig(options[2],options[3])
		await frame(6)
		var request:Dictionary=sh.board_snapshot().practice_cue
		var before:int=s.score
		var receipts:int=sh.stage_receipts.size()
		if not check("manual confirmation "+str(i),not request.is_empty() and sh.waiting and room.desk.online_evidence.is_empty() and room.browser.pid<0 and not room.ledger.enabled):return
		if i==0:await snap("02-confirm")
		check("no live substitution "+str(i),not sh.from_stean(s,request.cue,request.revision,request.slip,"paper-bay-live"))
		await tap("practice-cue")
		if not check("practice alone "+str(i),sh.proof_source=="practice" and s.act=="show-screen" and not sh.waiting and s.score==before and sh.stage_receipts.size()==receipts and not room.command("practice-cue")):return
		await idle()
	await snap("03-finish")
	check("no permanent record",s.scene=="break" and sh.success[1] and room.ledger.history.is_empty() and not room.ledger.finish(s))
	await tap("jobs")
	await tap("training-shift")
	check("no practice marks in scored mode",not sh.rehearsal_mode and room.ledger.enabled and s.score==0 and sh.success.count(true)==0 and sh.stage_receipts.is_empty() and s.handover_count==0)
	check("no practice callback in ordinary play",not room.command("practice-cue") and sh.proof_source!="practice")
