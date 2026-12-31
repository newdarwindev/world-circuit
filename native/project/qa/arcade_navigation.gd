extends "res://qa/arcade_sweep.gd"
## Real controls in the original page must also change the studio transport.

func layout() -> void:
	await tap("menu")
	await tap("screen-room")
	var desk=room.screens
	var live=desk.arcade
	var game=live.game
	if not check("camera tag selected",await select_mode("camera-tag")):return
	await tap("film-arcade")
	if not check("startup hub ignored",await wait_until(func():return live.ready_for_input() and game.received>=7,16000) and room.panel==""):return
	await tap("lens")
	await settle(.34)
	var pid:int=game.pid
	await snap("01-game")
	await browser_click(1026,32)
	if not check("projected Pause reached original game",await wait_until(func():return game.last.get("paused",false),2300)):return
	await settle(.18)
	check("studio adopts original Pause",desk.manual_hold and desk.paused and not room.circuit_input.focused)
	await snap("02-held")
	await tap("film-hold")
	if not check("one studio Play resumes",await wait_until(func():return live.ready_for_input(),2300) and game.pid==pid):
		await tap("film-hold")
		if not await wait_until(func():return live.ready_for_input(),2300):return
	await tap("film-hold")
	if not check("studio Pause reached game",await wait_until(func():return game.last.get("paused",false),2300)):return
	await settle(.25)
	await browser_click(535,355)
	if not check("in-game Resume releases studio",await wait_until(func():return live.ready_for_input() and not desk.manual_hold and not desk.paused,3300)):return
	await tap("screen-room")
	if not check("sources creates an automatic hold only",await wait_until(func():return game.last.get("paused",false),2400) and desk.paused and not desk.manual_hold):return
	await tap("film-hold")
	if not check("Hold frame keeps the game paused after leaving Sources",await wait_until(func():return room.panel.is_empty() and desk.manual_hold and desk.paused and game.last.get("paused",false),2400)):return
	await tap("screen-room")
	await tap("film-hold")
	if not check("Play on Sources returns to the same live game",await wait_until(func():return live.ready_for_input() and not desk.manual_hold and not desk.paused and not game.last.get("paused",true),3800) and game.pid==pid):return
	await tap("screen-room")
	await tap("film-aperture")
	await tap("back")
	if not check("wall active and deck unpatched",await wait_until(func():return live.ready_for_input() and desk.picture(true)!=null and desk.picture(false)==null,4000)):return
	if not room.magnify:await tap("lens")
	await settle(.25)
	var point:=browser_point(Vector2(.52,.51))
	check("wall lens accepts picks",room.circuit_input.locate(room,point).get("surface","")=="lens")
	await browser_click(75,31)
	await snap("03-return")
	if not check("Back to hub returns to Studio Sources",await wait_until(func():return room.panel=="screen-room" and game.pid<0,3400),{"mode":game.last.get("mode",""),"panel":room.panel}):return
	check("prior controls and stream gone",not live.active and not desk.opened and not room.magnify and not room.circuit_input.focused and game.down.is_empty() and not room.private_active())
	await tap("film-mode")
	await tap("film-arcade")
	await tap("film-hold")
	var paused:=await wait_until(func():return game.last.get("mode","")=="director-cut" and game.last.get("paused",false),15000)
	if not check("startup hold acknowledged on selected game",paused and desk.paused and desk.manual_hold and game.pid!=pid):return
	await tap("film-hold")
	check("new title resumes",await wait_until(func():return live.ready_for_input(),3500))
	await tap("screen-room")
	await tap("film-stop")
	check("clean return to cameras",not live.active and not desk.opened and room.panel.is_empty())
