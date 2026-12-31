extends "res://qa/arcade_sweep.gd"
## Sequences replay on a second stage. Only the outer stage gets input.
func layout()->void:
	await tap("menu")
	await tap("screen-room")
	await tap("film-takes")
	await snap("01-choices")
	if not check("no implicit inbox fallback",not room.screen_action("inbox") and not room.screens.opened and room.panel=="rehearsals"):return
	await tap("film-signal")
	var desk=room.screens
	var take=desk.screening
	if not check("included take opened",desk.opened and desk.kind=="take" and take.player!=null,{"screen":desk.status(),"message":room.message}):return
	var cast=take.player
	var inside=cast.theatre
	var outer_score:int=room.s.score
	var outer_history:int=room.ledger.history.size()
	var texture:Texture2D=take.picture()
	await frame(7)
	check("one nested 3D room only",room.program!=inside.program and inside.projection_desk==null and inside.allow_witness==false and not cast.follow and not room.private_active() and not cast.visible)
	check("wall and tablet sample the inner camera",texture==room.device_texture() and texture==desk.picture(true) and texture==inside.program.get_texture())
	var previous:=texture_signature(texture)
	await settle(.65)
	var seen:=texture_signature(texture)
	if not check("inner camera rendered animation",not previous.is_empty() and previous!=seen and inside.s.scene=="reveal",{"tick":cast.tick,"scene":inside.s.scene,"size":seen.size()}):return
	await snap("02-reveal")
	await tap("film-hold")
	var marker:int=cast.tick
	await settle(.47)
	check("freeze without stopping the outer room",cast.held and marker==cast.tick and room.s.instant>float(marker)/60.)
	var a:Vector3=inside.lens.position
	await tap("film-lens")
	await tap("film-lens")
	await frame(7)
	check("recompose a held inner shot",cast.view==2 and inside.lens.position.distance_to(a)>.1 and cast.tick==marker and texture_signature(texture)!=seen,{"camera_delta":a.distance_to(inside.lens.position)})
	await snap("03-reframed")
	await tap("hand-over")
	if not check("outer handoff independent",await wait_until(func():return room.s.owner==1 and not room.s.blocked(),4600) and inside.s.owner==0 and cast.tick==marker):return
	await snap("04-after-pass")
	await tap("film-hold")
	if not check("recorded handoff in flight",await wait_until(func():return inside.s.act=="hand-over" and inside.s.amount()>.38,5500) and room.s.owner==1 and inside.s.owner==0):return
	await snap("05-inner-transfer")
	await tap("lens")
	await wait_until(func():return inside.s.owner==1 and inside.s.scene=="answer",4200)
	await snap("06-witness")
	await tap("lens")
	if not check("recorded answer and natural end",await wait_until(func():return take.ended(),11000) and inside.s.score==125 and inside.s.handover_count==1 and inside.s.owner==0 and inside.s.scene=="reveal" and inside.s.shift.turn==1 and cast.tick==639 and not cast.stopped,{"score":inside.s.score,"scene":inside.s.scene,"owner":inside.s.owner,"turn":inside.s.shift.turn,"tick":cast.tick}):return
	check("no score or session leak",room.s.score==outer_score and room.s.handover_count==1 and room.ledger.history.size()==outer_history and not room.browser.online and not inside.browser.online)
	await snap("07-score")
	await tap("film-replay")
	await settle(.32)
	check("restart affects only the film",cast.tick>0 and cast.tick<90 and inside.s.score==0 and inside.s.owner==0 and room.s.owner==1 and room.s.handover_count==1)
	var incoming:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://cinema/signal-jam.json"))
	check("staged public copies",room.relay.write_slot("inbox",incoming) and room.relay.write_slot("outbox",incoming))
	for source in ["film-saved","film-inbox"]:
		await tap("screen-room")
		await tap("film-takes")
		await tap(source)
		await frame(8)
		var current=take.player
		check(source+" loads validated copy",desk.opened and current!=null and current.sheet.serial==1 and current.sheet.end_tick==639 and current.tick>0 and current.theatre.s.scene=="reveal" and room.s.score==outer_score)
		check(source+" preserves original serial",room.relay.read_slot("inbox").packet.serial==5 and room.relay.read_slot("outbox").packet.serial==5)
	await tap("film-stop")
	await frame(5)
	check("no remaining replay stage",take.player==null and not desk.opened and not desk.picture(true) and take.get_child_count()==0 and room.ledger.history.size()==outer_history)
