extends "res://qa/meeting_lab.gd"
## Exercises the same launch flags as the local workshop adapter. All mouse
## events enter Godot's viewport and then the displayed game browser.
func layout() -> void:
	var bench=room.seat
	var link=room.browser
	var request:Dictionary=room.Inbound.parse(args)
	check("reject duplicate entry",not room.Inbound.parse(PackedStringArray(["--stean","--stean-entry","task","--stean-entry","task","--stean-fixture","shift"])).accepted)
	check("reject unknown fixture",not room.Inbound.parse(PackedStringArray(["--stean","--stean-entry","catalog","--stean-fixture","bad"])).accepted)
	if not check("launch selection",request.accepted and request.requested):return
	var ok:=await wait_until(func():return bench.return_count>0 and room._linked,18000)
	if not check("selected fixture received image",ok and bench.active==request.fixture_id and room.entered_from==request.entry,{"problem":link.problem,"launched":bench.active,"entry":room.entered_from,"frames":bench.return_count}):return
	await settle(.65)
	await snap("01-launched")
	if request.entry=="workspace":check("pinned live window",room.paired_window() and room.hud.direct.has_area())
	var thumb:int=bench.last_accepted
	await settle(1.42)
	check("thumbnail stays single",bench.last_accepted==thumb and bench.return_count==1)
	if request.fixture=="shift":
		await tap("pipeline")
		await wait_until(func():return absf(room.s.shift.marker-room.s.shift.target)<.05,5000)
		await tap("hand-over")
		await wait_until(func():return not room.s.blocked())
		check("first parcel",room.s.score==100 and room.s.handover_count==1)
	await tap("stean")
	await tap("set-depth")
	var prior=room.s
	var points:int=prior.score
	var position:int=prior.visit
	var other: String="seat-studio" if request.fixture=="shift" else "seat-shift"
	await tap(other)
	if not check("two levels",await wait_until(func():return room.s!=prior and bench.back_stack.size()==1 and bench.active!=request.fixture_id,5000)):return
	await settle(.9)
	var paused_at:float=prior.instant
	await snap("02-second")
	await tap("stean")
	await tap("seat-return")
	ok=await wait_until(func():return room.s==prior and bench.returning.is_empty(),6500)
	check("same scene resumed",ok and room.s.visit==position and room.s.score==points and prior.instant-paused_at<.24,{"time_delta":prior.instant-paused_at,"points":room.s.score,"stack":bench.back_stack.size()})
	if not ok:return
	await tap("stean")
	await tap("set-depth")
	var previous:int=bench.return_count
	ok=await wait_until(func():return bench.return_count>=previous+3 and link.last.get("nativeImage") is Dictionary and link.last.nativeImage.depth==2,8000)
	if not check("motion on return",ok and bench.last_accepted>thumb,{"accepted":bench.return_count,"frame":bench.last_accepted}):return
	var one:int=bench.last_accepted
	await snap("03-moving")
	await settle(.82)
	await snap("04-moving")
	check("independent frame advance",bench.last_accepted>one and room.nested_return)
	var shot:int=room.s.shot
	var rect:Rect2=room.hud.direct
	# Visible native return at the left of the original Studio iframe.
	await click(rect.position+rect.size*Vector2(.171,.456))
	ok=await wait_until(func():return room.s.shot!=shot,3500)
	check("return click changed native angle",ok,{"from":shot,"to":room.s.shot})
	await tap("seat-return")
	ok=await wait_until(func():return not room._linked and bench.active==bench.BAY and room.panel=="stean",4800)
	check("hand back",ok and bench.back_stack.is_empty() and link.last.get("nativeImage")==null)
	await snap("05-home")
	if ok:
		await tap("back")
		await settle(.45)
		var angle:int=room.s.takes
		# Center of the visible Wave button in the fixed 1024x576 parent.
		var uv:=Vector2(.921,.499)
		var coord:Vector2=room.project_deck(uv)
		var ray:Dictionary=room.world_click(coord)
		check("mesh coordinate",ray.get("where")=="deck" and ray.uv.distance_to(uv)<.001,{"at":[coord.x,coord.y]})
		await click(room.hud.main_view.position+room.hud.main_view.size*coord)
		ok=await wait_until(func():return room.s.act=="wave" and room.s.takes>angle,3000)
		check("projected button moves cast",ok,{"gesture":room.s.act,"before":angle,"after":room.s.takes,"last":bench.event_log.slice(-2)})
		await snap("06-deck-effect")
