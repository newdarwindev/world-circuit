extends "res://qa/meeting_lab.gd"
## Fixed four-workload timing run. Keep screenshots and JSON encoding OUT of
## the measured windows. Post-draw is a CPU boundary, not physical scanout.
var rows:=[]
var cases:=[]
var period:=20.
var warm:=4.
var limit:=16.667

func stat(values:Array)->Dictionary:
	var v:=values.duplicate()
	v.sort()
	if v.is_empty():return {}
	var q:={"n":v.size(),"max":v.back(),"over_16_667":0,"over_25":0,"over_33_334":0,"intervals_past_next_slot":0}
	for i in [50,95,99]: q["p%d"%i]=v[ceili(v.size()*i/100.)-1]
	for n in v:
		if n>limit:q.over_16_667+=1
		if n>25.:q.over_25+=1
		if n>limit*2:q.over_33_334+=1
		q.intervals_past_next_slot+=maxi(0,roundi(n/limit)-1)
	return q

func meters()->Array:
	var desk=room.browser
	var film=room.screens.stream
	return [room.feeds[0].sequence,room.feeds[1].sequence,desk.received,desk.dropped,film.received,film.dropped]

func mark(test:String,capture:bool,seconds:float)->Dictionary:
	var current=[]
	var proc=[]
	var prior:=0
	var prior_sim:=0
	var started:=Time.get_ticks_usec()
	var before:=meters()
	var last=before
	var at:=0
	var next_cue:=0
	var desk_start:int=room.seat.latest
	var actions:=[]
	var missed:=[]
	var simultaneous:=0
	while Time.get_ticks_usec()<started+roundi(seconds*1e6):
		await process_frame
		var sim:=Time.get_ticks_usec()
		var t:float=(sim-started)/1e6
		if test=="desk" and capture and sim-started>=next_cue*1000000:
			# PB-01 normally changes a shot only every five seconds. Exercise
			# one real Next control per second and track actual player time.
			next_cue+=1
			if not room.command("seat-step",room.s.owner,"player"):missed.append("seat-step")
		if sim-started>=at*3000000:
			var a:String=["wave","hand-over","show-screen","bow"][at%4]
			at+=1
			if room.command(a,room.s.owner,"player"):actions.append(a)
			else:missed.append(a)
		await RenderingServer.frame_post_draw
		var taken:=Time.get_ticks_usec()
		var observed:=meters()
		if capture and prior:
			var d:float=(taken-prior)/1000.
			current.append(d)
			proc.append((sim-prior_sim)/1000.)
			var desk:bool=observed[2]!=last[2]
			var film:bool=observed[4]!=last[4]
			if desk and film:simultaneous+=1
			rows.append([test,snappedf(t,.000001),sim-prior_sim,taken-prior,taken-sim,
				observed[0]-last[0],observed[1]-last[1],observed[2]-last[2],observed[3]-last[3],
				observed[4]-last[4],observed[5]-last[5],room.s.act,room.s.owner,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))])
		last=observed
		prior=taken
		prior_sim=sim
	var span:float=(Time.get_ticks_usec()-started)/1e6
	var total:=[]
	for i in before.size():total.append(last[i]-before[i])
	return {"workload":test,"seconds":span,"post_draw_ms":stat(current),"process_ms":stat(proc),
		"actions":actions,"skipped":missed,"cue_requests":next_cue,"first_cue":desk_start,"last_cue":room.seat.latest,"projected":total,"simultaneous_uploads":simultaneous,
		"viewport":[room.program.size.x,room.program.size.y],"detail":room.level,"low_rigs":room.lite}

func layout()->void:
	if "--period" in args:period=clampf(float(args[args.find("--period")+1]),5.,180.)
	if "--warm" in args:warm=clampf(float(args[args.find("--warm")+1]),2.,14.)
	room.enter("stage")
	room.auto_detail=false
	if room.lite:
		room.level=2
		room.set_detail(2)
	for workload in ["set","desk","film","two-seats"]:
		match workload:
			"desk":
				if not room.open_seat() or not await wait_until(func():return room.browser.received>=1 and room.seat.last_confirmed==0,16000):
					check("desk startup",false)
					continue
				room.command("back")
				room.command("seat-toggle")
			"film":
				room._end_bridge()
				room.enter("stage")
				if not room.screen_action("stream") or not await wait_until(func():return room.screens.stream.received>3,12000):
					check("film startup",false)
					continue
			"two-seats":
				room.screens.end()
				room.enter("stage")
				room.command("duet")
		await mark(workload,false,warm)
		await wait_until(func():return not room.s.blocked())
		await snap("test-"+workload)
		await frame(20)
		var report:=await mark(workload,true,period)
		cases.append(report)
		var frames:Array=report.projected
		var valid:bool=frames[0]>5 and frames[1]>5 and not report.skipped
		if workload=="desk":valid=valid and frames[2]>10 and room.browser.online and report.last_cue>report.first_cue
		if workload=="film":valid=valid and frames[4]>10 and room.screens.stream.active
		if workload=="two-seats":valid=valid and room.split
		check("observed "+workload,valid,{"uploads":frames,"skipped":report.skipped})
		print("INTERVAL ",workload," ",report.post_draw_ms)
		await wait_until(func():return not room.s.blocked())
	var csv:=FileAccess.open(out.path_join("timing.csv"),FileAccess.WRITE)
	csv.store_line("case,t_seconds,process_interval_us,post_draw_interval_us,process_to_post_us,actor_a,actor_b,desk_frames,desk_drops,film_frames,film_drops,gesture,owner,draw_calls,primitives,video_bytes")
	for row in rows:csv.store_csv_line(PackedStringArray(row))
	csv.close()
	var info:={"schema":"wc-room-timing/1","period":period,"warmup":warm,"renderer":RenderingServer.get_current_rendering_method(),
		"target_ms":limit,"window":[root.size.x,root.size.y],"workloads":cases,"limitations":"CPU intervals around post-draw on a virtual display. No compositor or physical display timing."}
	var f:=FileAccess.open(out.path_join("timing.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(info,"  "))
	f.close()
