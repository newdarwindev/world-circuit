extends "res://qa/meeting_lab.gd"
## One real tour, including the workstation when present.
## -- --qa --showcase --out ABS   (add --no-desk only without Paper Bay)

func layout() -> void:
	if not check("tour active",room.demo and not room.ledger.enabled and room.ledger.file_dir.is_empty()):return
	var sent:=[]
	var previous:=-1
	var silent:=true
	var observed:=false
	var authored:=false
	var screen_proof:=false
	var launches:=false
	var original:=false
	var actual_hand:=false
	var limit:=Time.get_ticks_msec()+198000
	while room.demo and not room.demo_cycle and Time.get_ticks_msec()<limit:
		await frame()
		silent=silent and not room.ledger.enabled and room.ledger.history.is_empty() and room.ledger.file_dir.is_empty() and not room.private_active() and not room.permissioned_voice and not room.speech.enabled
		if room.s.scene=="result" and room.s.mode=="director-cut":
			observed=room.s.handover_count==1 and room.s.evidence.cards.get("caption_fact","")=="18:40 departure"
		if room.s.act=="write" and room.s.cast[0]=="ganesha" and room.s.amount()>.45:authored=true
		if room.seat.passed:original=true
		if room._linked and room.seat.return_count>0:launches=true
		if room.screens.kind=="take" and room.screens.screening.player:
			var cine=room.screens.screening.player
			if cine.theatre:
				if room.s.owner==1 and room.s.handover_count==1:actual_hand=true
				if cine.ended():
					screen_proof=cine.tick==639 and cine.theatre.s.score==125 and cine.theatre.s.handover_count==1 and room.s.score==0
		if room.demo_step!=previous and room.demo_step>=0 and room.demo_skips.is_empty():
			previous=room.demo_step
			var id:String=room.REEL[previous][1]
			sent.append(id)
			print("TOUR ",id," scene=",room.s.scene," next=",room.s.act," confirmed=",room.seat.last_confirmed," view=",room.screens.kind)
			if id in ["show-card-a","shot-0","seat-accept","seat-studio","portrait-take"]:
				await snap(str(previous)+"-"+id)
		if room.demo_skips.size()>1:break
	check("one complete loop",room.demo_cycle==1,{"accepted":room.demo_seen,"skips":room.demo_skips,"elapsed_ms":Time.get_ticks_msec()-start})
	check("unbound journal and silent public scenes throughout",silent)
	check("one literal handoff and the verified printed time",observed)
	check("Ganesha writes",authored)
	if args.has("--no-desk"):
		check("missing desk skipped honestly",not launches and room.demo_skips.size()==1 and room.demo_skips.front().next=="signal" and not room.demo_seen.has("seat-accept"))
	else:
		check("every cue accepted",room.demo_skips.is_empty() and sent.size()==room.REEL.size()-1,{"seen":sent.size(),"expected":room.REEL.size()-1,"skips":room.demo_skips})
		check("workspace R17 through R19 and back",original)
		check("game returned through its own window",launches and room.demo_seen.has("seat-return"))
	check("new holder receives the playing tablet",actual_hand)
	check("recorded play finishes behind the glass, outer score intact",screen_proof)
	check("back on the opening without a child",room.in_booth and room.activity=="opening" and not room._linked and room.browser.pid<=0 and not room.screens.opened)
	check("play takeover starts clean",room.command("start-meeting") and not room.demo and not room.ledger.file_dir.is_empty() and room.ledger.enabled and room.s.handover_count==0 and room.s.score==0 and room.s.scene=="invite")
