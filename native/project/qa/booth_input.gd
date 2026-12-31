extends "res://qa/meeting_lab.gd"
## Rendered, fictional tutorial. No reviewed material is loaded.
func layout() -> void:
	await tap("menu")
	await tap("library")
	await tap("tutorial")
	var first:Dictionary=room.take.snapshot()
	if not check("fictional lines",room.in_booth and not room.private_active() and first.index==0 and first.total==4):return
	await tap("take-choose")
	var answers:Array=room.line_panel.alternatives
	if not check("both candidate lines",room.panel=="lines" and answers.size()==2):return
	await snap("01-lines")
	var right:int=0 if answers[0].id=="exact-1" else 1
	await tap("line-card-"+str(1-right))
	await tap("line-select")
	check("incorrect response held",room.take.snapshot().index==0 and room.panel=="lines" and not room.take.snapshot().speaking)
	room.message_time=0
	root.size=Vector2i(452,845)
	await settle(.25)
	await tap("line-card-"+str(right))
	await snap("02-choice")
	var expected:String=answers[right].line
	await tap("line-select")
	await settle(.2)
	var current:Dictionary=room.take.snapshot()
	check("exact response cued",current.index==1 and current.line==expected and current.speaking and room.s.active_role==1)
	check("line cache closed",room.panel=="" and room.line_panel.alternatives.is_empty())
	check("listening reaction",room.feeds[0].cue_status().last=="listen_right")
	await snap("03-response")
	await tap("take-pause")
	await tap("take-choose")
	await tap("take-choose")
	check("returned to cueing",not room.choice_mode and room.panel=="" and room.line_panel.pages.is_empty())
	root.size=Vector2i(1440,900)
	await tap("menu")
	await tap("free-studio")
	await tap("hand-over")
	await settle(.34)
	check("two directed poses",room.feeds[0].cue_status().last=="pass_out" and room.feeds[1].cue_status().last=="pass_in")
	await snap("04-transition")
	await wait_until(func():return not room.s.blocked())
	check("recipient owns device",room.s.owner==1 and room.s.handover_count==1)
