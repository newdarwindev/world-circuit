extends SceneTree
## Both a real pass of the cast and a deliberately broken projection binding.
const Stage=preload("res://app/stage.gd")
const SignalTest=preload("res://app/confidence.gd")
var stage:=Stage.new()
var folder:=""
var result:={"schema":"wc-projector/2","checks":[],"failures":[],"readouts":[]}

func _initialize()->void:begin.call_deferred()

func check(test:String,ok:bool,data:Dictionary={})->void:
	result.checks.append({"label":test,"pass":ok,"data":data})
	if not ok:result.failures.append(test)

func wait_frames(n:int,forced:=false)->void:
	for f in n:
		stage.update_take()
		if forced:stage.device.display.albedo_color=Color.BLACK
		await RenderingServer.frame_post_draw

func snapshot(label:String,save:=false)->Dictionary:
	var image:=root.get_texture().get_image()
	var raw:=stage.alternate.get_texture().get_image()
	var info:={"label":label,"artist":stage.artist,"status":stage.confidence.status,"attempts":stage.confidence.attempts,
		"panel":SignalTest.scan(image,stage.device,stage.program),"source":SignalTest.scan(raw)}
	result.readouts.append(info)
	if save:check("write_"+label,image.save_png(folder.path_join(label+".png"))==OK)
	return info

func begin()->void:
	folder=stage.option("--out")
	if not folder.is_absolute_path() or DisplayServer.get_name()=="headless" or "--qa" not in stage.args:
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	root.add_child(stage)
	stage.set_process(false)
	stage.set_process_input(false)
	stage.reel=false
	stage.deck.clean=true
	stage.deck.hide()
	stage.change_view("room")
	stage.camera_id="A"
	result.adapter=RenderingServer.get_video_adapter_name()
	result.engine=Engine.get_version_info().string
	result.size=[root.size.x,root.size.y]
	await wait_frames(8)
	for who in Stage.Catalog.ARTISTS:
		stage.select_source(0)
		check("loaded_"+who,stage.select_artist(who))
		stage.select_source(1)
		await wait_frames(12)
		var view:=snapshot(who)
		check("show_"+who,view.panel.signal and view.source.signal and view.status in ["ready","recovered"])
	# Inject a failed material in the actual Tiger monitor, leaving the source live.
	stage.select_source(0)
	stage.select_artist("otter")
	stage.select_source(1)
	await wait_frames(8)
	stage.select_source(0)
	stage.select_artist("tiger")
	stage.select_source(1)
	stage.device.display.albedo_color=Color.BLACK
	await wait_frames(2)
	var dark:=snapshot("lost",true)
	check("fault_observed",dark.panel.blackout and not dark.panel.signal and dark.source.signal)
	await wait_frames(10)
	var good:=snapshot("restored",true)
	check("visible_again",good.panel.signal and good.source.signal and good.attempts==1 and good.status=="recovered")
	var stable_reads:int=stage.confidence.reads
	await wait_frames(24)
	check("no_steady_state_readback",stage.confidence.reads==stable_reads)
	# A blocked source needs a new render target, not just a new material.
	stage.select_source(1)
	var id:=stage.alternate.get_instance_id()
	var resets:int=stage.confidence.camera_restarts
	var mask:=ColorRect.new()
	mask.color=Color.BLACK
	stage.alternate.add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_frames(3)
	var voided:=snapshot("source_lost",true)
	check("camera_failure_observed",voided.panel.blackout and voided.source.blackout)
	await wait_frames(12)
	var restarted:=snapshot("source_restored",true)
	check("camera_recovered",restarted.panel.signal and restarted.source.signal and restarted.attempts==1 and restarted.status=="recovered")
	check("camera_replaced_once",stage.confidence.camera_restarts==resets+1 and stage.alternate.get_instance_id()!=id and stage.device.active==stage.alternate.get_texture() and stage.camera_two.current and not is_instance_valid(mask))
	stage.select_source(1)
	await wait_frames(19,true)
	var bad:=snapshot("forced")
	check("persistent_fault_bounded",bad.panel.blackout and bad.status=="no-signal" and bad.attempts==2)
	stable_reads=stage.confidence.reads
	await wait_frames(30,true)
	check("no_retry_loop",stage.confidence.reads==stable_reads)
	stage.device.display.albedo_color=Color.WHITE
	stage.select_source(1)
	await wait_frames(3)
	stage.update_take()
	stage.select_source(0)
	var retained:=stage.device.display
	await wait_frames(8)
	check("stale_probe_cancelled",stage.device.active==stage.surface.get_texture() and stage.confidence.status=="off" and retained==stage.device.display)
	stage.select_source(1)
	stage.change_view("screen")
	await wait_frames(8)
	check("enlarged_output_excluded",stage.confidence.status=="off")
	stage.change_view("room")
	await wait_frames(10)
	check("return_to_room",snapshot("back").panel.signal and stage.confidence.status in ["ready","recovered"])
	stage.begin_mix("camera")
	await wait_frames(10)
	check("mix_excluded",stage.confidence.status=="off" and stage.device.active==stage.board.monitor())
	stage.close_mix()
	stage.select_source(0)
	await wait_frames(4)
	result.passed=result.failures.is_empty()
	var out:=FileAccess.open(folder.path_join("confidence.json"),FileAccess.WRITE)
	if not out:quit(2);return
	out.store_string(JSON.stringify(result,"\t")+"\n")
	out.close()
	print("CONFIDENCE ",result.passed," ",result.checks.size()," ",result.failures)
	quit(0 if result.passed else 1)
