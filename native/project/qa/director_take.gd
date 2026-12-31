extends "res://qa/arcade_sweep.gd"
## Rehearsed inputs use the actual 3D on-screen pads. For Mimic we remember
## only the completed Watch captions, with no access to a hidden pattern.
var live
var film
var visor
var gesture_count:=0
var saved:=[]
var script_moves:=[3,2,5,0,1,4]
var is_mimic:=false

func live_board() -> Dictionary:
	return film.scene_frame().get("board",{})

func report_state() -> Dictionary:
	var data:=live_board()
	return {"phase":data.get("phase",""),"status":live.status(),"title":visor.prompt,"note":visor.detail,
		"progress":visor.bar,"tick":film.scene_frame().get("tick",-1),"position":data.get("cue",{}).get("index",-1),"buttons":visor.commands}

func layout() -> void:
	is_mimic=args.has("--mimic")
	live=room.screens.arcade
	film=live.game
	visor=live.tabletop.title
	await tap("menu")
	await tap("screen-room")
	await tap("film-mode")
	await tap("film-arcade")
	if not check("ready for the director",await wait_until(func():return live.ready_for_input() and film.received>=5 and film.scene_frame().get("mode","")=="director-cut",18000)):return
	await tap("lens")
	if is_mimic:
		await browser_click(1077,102)
		await settle(.56)
	await snap("01-ready")
	await browser_click(968,501 if is_mimic else 542)
	if not check("selected activity started",await wait_until(func():return live_board().get("cue",{}).get("mimic",null)==is_mimic,5000),report_state()):
		await snap("02-check")
		return
	await tap("film-native")
	if not check("actual board mounted",await wait_until(func():return live.tabletop.active and live.tabletop.mode=="director-cut",2400)):return
	for lap in (3 if is_mimic else 1):
		if is_mimic:
			if not await watch_pattern(lap):return
		else:saved=script_moves.duplicate()
		for i in saved.size():
			if not await perform(i,lap):return
		if is_mimic and lap<2:
			if not await next_phrase(lap):return
	var final:=await wait_until(func():return live.complete(),6200)
	var result:Dictionary=film.last.get("round",{})
	check("real source verdict",final and result.get("outcome")=="win" and result.get("assisted")==false and result.score[0]>=(840 if is_mimic else 420) and result.score[1]==0 and gesture_count==(12 if is_mimic else 6),{"round":result,"gestures":gesture_count})
	await settle(.38)
	await snap("90-summary")
	if final:
		var cast=room.audience
		check("one reaction per scored cue",cast.events.count("cheer")==gesture_count and cast.events.count("win")==1 and cast.judgments==1,{"events":cast.events.duplicate(),"input_count":gesture_count})
		if room.magnify:await tap("lens")
		var peak:=await wait_until(func():return cast.age>=.83,1700)
		var measure:Dictionary=room.ensemble.grip_metrics()
		check("reaction visible without dislodging the device",peak and cast.pose(0).happy>.64 and cast.pose(1).lift>.5 and measure.max_error<.014,{"grip":measure.max_error,"player_smile":cast.pose(0).happy,"partner_gesture":cast.pose(1).lift})
		await snap("91-audience")
		var prev:int=film.pid
		check("no control after terminal frame",not live.ready_for_input() and not room.circuit_input.focused and not live.tabletop.active)
		await tap("film-retry")
		check("fresh attempt is uncompleted",await wait_until(func():return live.ready_for_input() and film.pid!=prev and not live.complete() and film.received>=4,14500))
		check("retry cleared the previous cast cue",room.audience.reactions==0 and not room.audience.terminal)
	await tap("screen-room")
	await tap("film-stop")
	check("game stopped",film.pid<0 and not room.circuit_input.focused and not room.magnify)

func watch_pattern(lap:int) -> bool:
	saved.clear()
	for step in (3+lap):
		var seen:=await wait_until(func():return visor.phase=="watch" and visor.action_index==step and visor.prompt.begins_with("Ollo") and visor.prompt==live_board().get("info",{}).get("prompt",""),4500)
		var word:String=visor.prompt.get_slice("·",1).strip_edges()
		var which:int=visor.GESTURES.find(word)
		if not check("watch %d.%d"%[lap,step],seen and which>=0 and which<5 and visor.commands==0,report_state()):
			await snap("observed-watch")
			return false
		saved.append(which)
		if step==0:await snap("%d1-watch"%[lap+1])
	return true

func perform(i:int,lap:int) -> bool:
	var has_pad:=await wait_until(func():return visor.commands>0 and visor.action_index==i and live_board().get("cue",{}).get("index",-1)==i and visor.bar>.42 and visor.bar<.72,5600)
	if not check("visible cue %d.%d"%[lap,i],has_pad and ((visor.commands==5 and visor.prompt.ends_with("?")) if is_mimic else (visor.commands==6 and visor.prompt.ends_with(visor.GESTURES[saved[i]]))),report_state()):
		await snap("missing-gesture-%d"%i)
		return false
	var uv:Vector2=visor.key_rect(saved[i]).get_center()/Vector2(1200,720)
	var display:Vector2=browser_point(uv)
	var old:=report_state()
	await click(display)
	var seen:=await wait_until(func():return live_board().get("cue",{}).get("action",-1)==saved[i] and visor.commands==0,820)
	if not check("game acted %d.%d"%[lap,i],seen and film.down.is_empty() and not film.dragging and (visor.detail.contains("+100") or visor.detail.contains("+70")),{"before":old,"after":report_state()}):
		await snap("failed-gesture-%d"%i)
		return false
	gesture_count+=1
	if i<3:
		await snap("%d%d-motion"%[lap+1,i+2])
		if not is_mimic:
			var stage_camera=live.tabletop.drama
			var from:Vector3=stage_camera.lens.position
			await tap("film-slope")
			await frame(4)
			check("changed physical lens %d"%i,stage_camera.angle==(i+1)%3 and stage_camera.lens.position.distance_to(from)>.3)
	return true

func next_phrase(lap:int) -> bool:
	if not check("phrase clear",await wait_until(func():return live_board().get("cue",{}).get("phase","")=="next",3800) and not live.complete(),report_state()):return false
	if not check("original next button visible",await wait_until(func():return not live.tabletop.active and room.device_texture()==film.pixels,1900)):return false
	await settle(.46)
	await snap("%d8-next"%[lap+1])
	await browser_click(876,482)
	if not check("start next watch",await wait_until(func():return live_board().get("phase","")=="watch",2100),report_state()):return false
	return check("rendering resumes in next phrase",await wait_until(func():return live.tabletop.active and room.device_texture()==live.tabletop.get_texture(),1800))
