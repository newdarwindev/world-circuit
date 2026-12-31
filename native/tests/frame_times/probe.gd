extends "res://qa/frame_times.gd"
## Separate diagnostics over the five qualification paths. No gate is relaxed.
const MODES:=["marks","rows","views"]
const METHOD_NAMES:=["root","camera","browser","mix","portrait"]
var current:=""

func run()->void:
	await super.run()
	var path:=destination.path_join("manifest.json")
	if not manifest.has("diagnostic") or not FileAccess.file_exists(path):return
	manifest["schema"]="wc-pacing/1"
	manifest.erase("main_viewport_only")
	manifest["diagnostic"]["viewport_scope"]="rows: root only, marks: none, views: per case measured_viewports"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not file:quit(2);return
	file.store_string(JSON.stringify(manifest,"\t")+"\n")
	file.close()

func record_case(case_name:String,duration_s:float,warmup_s:float)->void:
	var args:=OS.get_cmdline_user_args()
	var list:=option(args,"--methods","marks,rows,views").split(",",false)
	var repetitions:=clampi(int(option(args,"--repeat","2")),1,4)
	if list.is_empty() or drawable!=REQUESTED_SIZE:
		push_failure("Need a diagnostic method and 1920×1080 drawable")
		return
	for method in list:
		if method not in MODES or list.count(method)!=1:
			push_failure("Unknown or repeated method "+method)
			return
	manifest["diagnostic"]={"schema":"wc-pacing/1","screen_hz":DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()),"repetitions":repetitions,"timer":"post_draw wall time in us; viewport counters in ms may lag or repeat","presentation_timestamps":false}
	# Rotate by workload and reverse on even trials for paired measurements.
	var idx:=int(CASES.keys().find(case_name))%list.size()
	var schedule:=list.slice(idx)+list.slice(0,idx)
	var parent:=destination
	for repeat in repetitions:
		for method in schedule:
			current=method
			var tag:=method+"-"+str(repeat+1)
			destination=parent.path_join(tag)
			DirAccess.make_dir_recursive_absolute(destination)
			RenderingServer.viewport_set_measure_render_time(viewport_rid,current!="marks")
			var before:int=manifest.cases.size()
			if current=="rows":
				await super.record_case(case_name,duration_s,warmup_s)
			else:
				await probe(case_name,duration_s,warmup_s)
			destination=parent
			if manifest.cases.size()!=before+1:
				push_failure("No data for "+tag+" "+case_name)
				return
			var entry:Dictionary=manifest.cases.back()
			entry["csv"]=tag+"/"+str(entry.csv)
			entry["method"]=current
			entry["trial"]=repeat+1
			entry["order"]=manifest.cases.size()
		schedule.reverse()

func probe(case_name:String,duration_s:float,warmup_s:float)->void:
	configure_case(case_name)
	for i in 4:await RenderingServer.frame_post_draw
	var views:=[root,stage.alternate if case_name in ["camera-two","studio-mix"] else null,stage.surface if case_name in ["browser-room","studio-mix"] else null,stage.board.sink if case_name=="studio-mix" else null,stage.portrait]
	var rids:Array[RID]=[]
	var dimensions:={}
	var headers:PackedStringArray=["elapsed_us","interval_us"]
	for i in views.size():
		if current=="views" and views[i]!=null:
			var view:=views[i] as Viewport
			var code:String=METHOD_NAMES[i]
			dimensions[code]=[view.size.x,view.size.y]
			var rid:=view.get_viewport_rid()
			rids.append(rid)
			RenderingServer.viewport_set_measure_render_time(rid,true)
			headers.append(code+"_cpu_ms")
			headers.append(code+"_gpu_ms")
	await wait_duration(warmup_s)
	stage.clock=0.
	if case_name in ["movie","studio-mix"] and stage.player.stream!=null:
		stage.player.stop()
		stage.player.loop=true
		stage.player.play()
	stage.update_take()
	await RenderingServer.frame_post_draw
	var entry:={"name":case_name,"requested_seconds":duration_s,"warmup_seconds":warmup_s,"measured_viewports":dimensions,"csv":case_name+".csv","feed_id":stage.feed_id,"artist":stage.artist}
	if case_name=="studio-mix":entry["before"]=validate_mix()
	if case_name=="portrait":entry["before"]=validate_portrait()
	if stage.artist!="owl" or stage.feed_id!=CASES[case_name].feed or stage.gaming or stage.paused or stage.view_mode!="room":
		push_failure("Incorrect initial source: "+case_name)
	var capacity:=ceili(duration_s*550)+12
	var ticks:=PackedInt64Array()
	ticks.resize(capacity+1)
	var counters:=PackedFloat64Array()
	var width:=rids.size()*2
	counters.resize(capacity*width)
	var count:=0
	ticks[0]=Time.get_ticks_usec()
	var until:=ticks[0]+int(duration_s*1000000.)
	if current=="marks":
		while count<capacity and ticks[count]<until:
			await RenderingServer.frame_post_draw
			count+=1
			ticks[count]=Time.get_ticks_usec()
	else:
		while count<capacity and ticks[count]<until:
			await RenderingServer.frame_post_draw
			var cursor:=count*width
			count+=1
			ticks[count]=Time.get_ticks_usec()
			for viewport in rids:
				counters[cursor]=RenderingServer.viewport_get_measured_render_time_cpu(viewport)
				counters[cursor+1]=RenderingServer.viewport_get_measured_render_time_gpu(viewport)
				cursor+=2
	if ticks[count]<until or count<2 or stage.paused or stage.gaming or stage.feed_id!=entry.feed_id or stage.artist!=entry.artist:
		push_failure("Lost source or interval budget in "+case_name)
	entry["sample_count"]=count
	entry["clock_after"]=stage.clock
	for viewport in rids:
		if viewport!=viewport_rid:RenderingServer.viewport_set_measure_render_time(viewport,false)
	if case_name=="studio-mix":
		entry["after"]=validate_mix()
		entry["restore"]=await restore_after_mix()
	elif case_name=="portrait":
		entry["after"]=validate_portrait()
		if entry.after.portrait_frame_count_before_timing<=entry.before.portrait_frame_count_before_timing:push_failure("Frozen portrait")
		entry["restore"]=await restore_after_portrait()
	var file:=FileAccess.open(destination.path_join(entry.csv),FileAccess.WRITE)
	if not file:push_failure("Cannot write samples");return
	file.store_csv_line(headers)
	for i in count:
		var values:PackedStringArray=[str(ticks[i+1]-ticks[0]),str(ticks[i+1]-ticks[i])]
		for j in width:values.append(str(counters[i*width+j]))
		file.store_csv_line(values)
	file.close()
	manifest.cases.append(entry)
	print("PROBE ",case_name," ",current," samples=",count)
