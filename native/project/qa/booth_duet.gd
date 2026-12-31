extends "res://qa/meeting_lab.gd"
## Only the public synthetic practice script is eligible for capture.
func layout() -> void:
	await tap("menu")
	await tap("library")
	await tap("tutorial")
	check("fictional material selected",room.activity=="tutorial" and not room.private_active())
	if room.activity!="tutorial":return
	await tap("duet-open")
	if not check("two roles offered",room.take.duet_mode and room.take.duet.snapshot().total==4):return
	check("two seats",room.command("duet") and room.coop==1)
	await frame(5)
	var score_before:int=room.s.score
	var pictures:=[]
	for i in range(4):
		var speaker:=i%2
		var id:="duet-cue-interviewer" if speaker==0 else "duet-cue-you"
		var bad:="duet-cue-interviewer" if speaker!=0 else "duet-cue-you"
		var original:String=room.take.TUTORIAL[i].text
		check("other seat refused %d"%i,not room.command(id,1-speaker) and not room.take.duet.snapshot().cued)
		check("wrong role refused %d"%i,not room.command(bad,speaker) and not room.take.duet.snapshot().cued)
		await tap(id)
		var turn:Dictionary=room.take.snapshot()
		check("correct actor and line %d"%i,turn.actor==speaker and turn.speaking and turn.index==i and room.s.active_role==speaker and turn.line==original and room.focus_seat==speaker)
		check("no early advance %d"%i,not room.command("duet-take-turn",speaker) and not room.command("take-next",speaker))
		if i<2:
			var actor=room.ensemble.actors[speaker]
			var key:="face.chin" if not speaker else "bill"
			var bone:int=actor.aim.bones[key]
			var neutral:Quaternion=actor.aim.rest[bone].basis.orthonormalized().get_rotation_quaternion()
			var peak:=0.
			var pixels:=0
			var matched:=0
			var started:=Time.get_ticks_msec()
			room.command("shot-3",speaker)
			while Time.get_ticks_msec()-started<530:
				await frame()
				if room.ensemble.speaker==speaker and room.feeds[speaker].line_speaker==speaker and room.feeds[1-speaker].line_pose==room.ensemble.articulation:matched+=1
				var q:Quaternion=actor.rig.get_bone_pose_rotation(bone)
				peak=maxf(peak,rad_to_deg(q.angle_to(neutral)))
				pixels+=1
			check("shared mouth cue %d"%i,matched==pixels and pixels>=5 and peak>1.4,{"peak_degrees":peak,"matches":matched,"frames":pixels})
			pictures.append(peak)
		if i==0:
			await settle(.13)
			await snap("01-lion")
			await tap("duet-retry-turn")
			check("same turn restaged",room.take.duet.snapshot().retries==1 and not room.take.snapshot().speaking and room.take.snapshot().line==original and room.take.snapshot().index==0)
			await tap(id)
			await settle(.1)
			check("pause",room.command("pause",0) and room.s.paused)
			var t:float=room.take._elapsed
			await settle(.33)
			check("pause protects exact line",room.take._elapsed==t and not room.command("duet-take-turn",0))
			check("resume",room.command("resume",0) and not room.s.paused)
		elif i==1:
			await settle(.08)
			await snap("02-eagle")
		check("natural end %d"%i,await wait_until(func():return not room.take.snapshot().speaking,15000))
		check("other seat cannot sign %d"%i,not room.command("duet-take-turn",1-speaker))
		await tap("duet-take-turn")
		check("exactly once %d"%i,room.take.duet.snapshot().takes==i+1 and not room.command("duet-take-turn",speaker))
	room.command("shot-0",0)
	await settle(.5)
	await snap("03-done")
	check("finished four, no reward",room.take.snapshot().finished and room.take.duet.snapshot().takes==4 and room.s.score==score_before and room.ledger.last_tape.is_empty())
	await tap("duet-restart-take")
	check("reset counters",room.take.duet.snapshot().takes==0 and room.take.duet.snapshot().retries==0 and not room.take.snapshot().finished)
	await tap("duet-normal")
	check("restore standard grouping",not room.take.duet_mode and not room.take.duet.snapshot().ready and room.take.snapshot().index==0)
