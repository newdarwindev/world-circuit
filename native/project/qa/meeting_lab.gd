extends SceneTree
## Captures only the fictional game viewport. No input injection into a desktop.
const Stage = preload("res://floor/room.tscn")
var room
var out := ""
var failures := []
var evidence := []
var args := OS.get_cmdline_user_args()
var seen := {}
var bench := []
var start := 0
var stream_run := false

func _initialize() -> void:
	call_deferred("run")

func check(id:String,ok:bool,data:Dictionary={}) -> bool:
	evidence.append({"case":id,"passed":ok,"observed":data})
	if not ok:
		failures.append(id)
		print("CHECK FAILED ",id," ",JSON.stringify(data).left(220))
	return ok

func frame(n:int=1) -> void:
	for i in n: await RenderingServer.frame_post_draw

func settle(seconds:float) -> void:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:await frame()

func snap(label:String) -> void:
	if room.private_active():failures.append("private capture forbidden");return
	await frame(3)
	var im:=root.get_texture().get_image()
	if im:im.save_png(out.path_join(label+".png"))
	else:failures.append(label+" capture")
	print("SCENE ",label," ",room.s.scene," prop ",room.s.prop," owner ",room.s.owner)

func click(pos:Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.position=pos
	ev.pressed=true
	ev.device=0
	root.push_input(ev,true)
	await frame()
	var up:InputEventMouseButton=ev.duplicate()
	up.pressed=false
	root.push_input(up,true)
	await frame(2)

func tap(id:String,timeout_ms:int=7600) -> bool:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while room.s.blocked() and Time.get_ticks_msec()<deadline:await frame()
	await frame(2)
	for item in room.hud.targets:
		if item.id==id:
			await click(item.r.get_center())
			return true
	return check("button "+id,false,{"scene":room.s.scene,"panel":room.panel,"buttons":room.hud.targets.map(func(q):return q.id)})

func wait_until(test:Callable,ms:int=7000) -> bool:
	var end:=Time.get_ticks_msec()+ms
	while not test.call() and Time.get_ticks_msec()<end: await frame()
	return test.call()

func run() -> void:
	if not args.has("--out") or DisplayServer.get_name()=="headless":quit(2);return
	out=args[args.find("--out")+1]
	DirAccess.make_dir_recursive_absolute(out)
	start=Time.get_ticks_msec()
	room=Stage.instantiate()
	root.add_child(room)
	await frame(12)
	check("room rendered",room.running and room.program.size.x>0 and room.feeds[1].sequence>3)
	if args.has("--web"):await website()
	elif args.has("--story"):await story()
	elif args.has("--reel"):await reel()
	else:await layout()
	FileAccess.open(out.path_join("results.json"),FileAccess.WRITE).store_string(JSON.stringify({"schema":"wc-studio-checks/1","errors":failures,"checks":evidence,"elapsed_ms":Time.get_ticks_msec()-start,"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method()},"  "))
	print("MEETING LAB ",evidence.size()," checks / ",failures.size()," failures ",failures)
	room.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)

func layout() -> void:
	await snap("01-opening")
	await tap("take-cue")
	check("fictional cue",room.take.snapshot().speaking)
	await snap("02-dialogue")
	await tap("menu")
	await snap("03-menu")
	await tap("start-meeting")
	await snap("04-join")
	await tap("agree")
	await tap("request")
	await settle(.74)
	await snap("05-amber")
	await tap("view")
	await snap("06-views")
	await tap("back")
	root.size=Vector2i(480,882)
	await frame(12)
	await snap("07-portrait")
	check("compact readable",room.hud.mobile and room.hud.rows.has("switch-board"))
	root.size=Vector2i(1220,725)
	await frame(8)
	await tap("switch-board")
	await tap("inspect-log")
	await snap("08-log")
	check("log proof",room.panel=="log" and room.s.scene=="board-log" and not room.s.evidence.board.count_known)
	await tap("mail-question")
	await tap("continue")
	await tap("continue")
	await tap("close-a")
	await settle(1.2)
	await snap("09-on-air")
	check("single survivor",room.s.scene=="witness" and room.s.live_b and not room.s.live_a and room.s.witness>=40,{"frames":room.s.witness})

func website() -> void:
	await tap("menu")
	await tap("workspace")
	if not await wait_until(func():return room.browser.received>0 and room.browser.online,16000):
		check("seat startup",false,{"problem":room.browser.problem})
		return
	await settle(.7)
	await snap("10-workdesk")
	check("genuine browser",room.browser.last.get("schema")=="wc-seat/1" and room.browser.last.get("paper") is Dictionary,{"width":room.browser.pixels.get_width(),"cue":room.seat.latest,"revision":room.seat.last_revision})
	await tap("back")
	await snap("11-projected")
	var uv:=Vector2(.5,.5)
	var browser_point:Vector2=room.project_deck(uv)
	var target:Vector2=room.hud.main_view.position+browser_point*room.hud.main_view.size
	var seq:int=room.browser.input_seq
	await click(target)
	var sent:=await wait_until(func():return room.browser.ack>seq)
	check("mid-display acknowledgment",sent,{"request":room.browser.input_seq,"ack":room.browser.ack})
	await tap("stean")
	var old_trace:Array=room.seat.revision_ledger.duplicate()
	var old_cue:int=room.seat.last_confirmed
	var inspection:bool=room.seat.seek(150)
	var inspected:=await wait_until(func():return room.paper.get("mode")=="Inspect only" and int(room.paper.get("time_seconds",-1))==150,4000)
	check("scrubber inspects R18 without credit",inspection and inspected and room.seat.last_confirmed==old_cue and room.seat.revision_ledger==old_trace and room.seat.request<0,{"mode":room.paper.get("mode"),"trace":room.seat.revision_ledger})
	await snap("11-inspect-only")
	for key in ["preview","accept","reject","discard","restore"]:
		var v:int=room.seat.BUTTONS[key]
		await tap("seat-"+key)
		var matched:=await wait_until(func():return room.seat.last_confirmed==v,3200)
		check("cue "+key,matched,{"second":room.seat.latest,"title":room.paper.get("title",""),"caption":room.paper.get("caption",""),"revision":room.seat.last_revision,"request":room.seat.request})
		if key in ["accept","reject"]:await settle(.28);await snap("12-"+key)
	check("revision chain",room.seat.passed,{"ledger":room.seat.revision_ledger})
	await tap("seat-studio")
	var linked:=await wait_until(func():return room.seat.return_count>0,6500)
	check("workspace into live studio",linked and room._linked,{"active":room.seat.active,"frames":room.seat.return_count,"status":room.browser.problem})
	if linked:
		room.command("stean")
		await settle(.8)
		await snap("13-return")
		await tap("seat-return")
		await settle(.5)
		check("returned",not room._linked and room.seat.active==room.seat.BAY)
	print("SEAT EVENTS ",JSON.stringify(room.seat.event_log).left(1300))

func story() -> void:
	await layout()
	root.size=Vector2i(1440,900)
	await frame(8)
	await tap("confirm")
	await tap("show-screen")
	if args.has("--confirm-pass"):
		await wait_until(func():return not room.s.blocked())
		var count:int=room.s.handover_count
		check("confirmed voice gate",room.cues.phrase(room,"pass the deck") and room.panel=="voice-yes" and room.s.owner==0 and room.s.handover_count==count)
		await snap("09-confirmation")
		await tap("confirm-voice")
		check("authorized action once",room.s.act=="hand-over" and not room.command("confirm-voice"))
	else:await tap("hand-over")
	await settle(1.27)
	await snap("10-pass")
	var held:int=room.original_deck_id
	await tap("wave")
	check("received physical prop",room.s.owner==1 and room.deck.get_instance_id()==held)
	await tap("show-card-a")
	await settle(.81)
	await snap("11-a")
	await tap("compare")
	await snap("12-compare")
	await tap("quiet")
	await tap("show-page")
	await settle(1.29)
	await snap("13-paper")
	await tap("read-early")
	check("wrong time rejected",room.s.scene=="read-card" and not room.s.wins.has("observed-departure"))
	await tap("read-depart")
	await tap("caption-early")
	await tap("continue")
	check("caption mismatch blocked",room.s.scene=="quiet-take" and room.s.flags.get("caption_mismatch")==true)
	await tap("caption-depart")
	await tap("continue")
	await tap("write")
	await settle(3.1)
	await snap("14-ink")
	check("nib contact",room.scribe.contact and room.scribe.tip_error<.01,{"error_mm":room.scribe.tip_error*1000,"strokes":room.scribe.stroke_count})
	await tap("show-screen")
	await settle(.93)
	await snap("15-note")
	await tap("beads")
	var before:int=room.s.score
	await settle(2.6)
	await snap("16-japa")
	await tap("bow")
	check("optional japa",before==room.s.score,{"points":before})
	await wait_until(func():return room.s.scene=="result",5500)
	await snap("17-wrap")
	check("recipient understands",room.s.scene=="result" and room.s.evidence.cards.caption_fact=="18:40 departure" and room.s.handover_count==1,{"scene":room.s.scene,"points":room.s.score,"count":room.s.handover_count})
	var score:int=room.s.score
	var journal=room.Journal.new()
	journal.setup(true)
	check("reloaded local episode",not journal.last_tape.is_empty() and journal.friendship and journal.history.size()==1)
	if journal.last_tape:
		for checkpoint in journal.last_tape.checkpoints.size():
			var sim=room.Session.new()
			var valid:bool=journal.play(sim,checkpoint)
			for j in range(12000):
				if not journal.playback:break
				journal.advance(sim,1./60.)
			check("rebuild "+str(checkpoint),valid and not journal.playback and not journal.last_error and sim.scene=="result" and sim.score==score,{"error":journal.last_error,"points":sim.score,"scene":sim.scene})
	if args.has("--mail-next"):
		await second_call()
		return
	await tap("play-shift")
	check("carry into Zoo Shift",room.s.mode=="zoo-shift" and room._shared_prop.id==held and room.s.flags.get("carried_handoffs")==1)
	await snap("18-shift")

func reel() -> void:
	room.set_demo(true)
	await settle(4.)
	await snap("reel01")

# Optional full fictional route. Use only the pinned, delivery-disabled sampler.
func second_call() -> void:
	var io=load("res://partners/mail_io.gd")
	var disabled:=ProjectSettings.globalize_path(io.REHEARSAL)+".disabled"
	if not check("pinned public exercise",not FileAccess.file_exists(disabled) and FileAccess.get_sha256(io.REHEARSAL)==io.REHEARSAL_HASH):return
	OS.set_environment("WC_GNUS_EXCERPTS",disabled)
	if not check("visible relay choice",room.air.offered(room) and await tap("air-mail")):return
	if not check("fictional thread only",await wait_until(func():return room.synthetic_mail and room.mail and room.mail.challenge_step=="receive_device",27000) and room.mail.desk.io.synthetic and room.mail.challenge_thread_id=="sample-relay"):return
	if not check("no premature desk",not room.command("air-bay") and room.command("dispatch-step",0)):return
	if not check("Lion has it",await wait_until(func():return room.s.owner==1 and room.mail.challenge_step=="read_messages",18000)):return
	for i in 3:
		if not check("article "+str(i+1),room.command("dispatch-step",1) and await wait_until(func():return not room.mail.pending and not room.s.blocked() and room.mail.challenge_read_ids.size()==i+1,14000)):return
	if not check("local submission",room.mail.challenge_step=="local_reply" and not room.mail.challenge_progress().receipt_verified and room.command("dispatch-step",1)):return
	if not check("local receipt",await wait_until(func():return room.mail.challenge_step=="handoff" and room.mail.challenge_progress().receipt_verified,24000)):return
	if not check("physical return",room.command("dispatch-step",1) and await wait_until(func():return room.air.returned(room),16000)):return
	if not await tap("air-bay"):return
	var ready:=await wait_until(func():return (not room.private_active() and not room.mail and room.air.on_set(room)
		and room.seat.last_confirmed==0 and room.browser.received>0 and room.device_texture()!=null
		and room.device_texture()==room.browser.pixels and not room.seat._need_init and room.browser.ack>=room.browser.input_seq
		and not room.seat.lock_pending and room.paper.get("fixture")=="PB-01"),24000)
	if not check("fresh PB-01 on the prop",ready,{"frames":room.browser.received,"live":room.browser.online,"no_mail":not room.private_active(),"bay":room.air.active,"first":room.seat.last_confirmed,"lock":room.seat.lock_pending,"init":room.seat._need_init}):return
	for cue in ["preview","accept","reject","discard","restore"]:
		if not await tap("seat-"+cue):return
		if not check("confirmed "+cue,await wait_until(func():return room.seat.last_confirmed==room.seat.BUTTONS[cue] and room.seat.request<0 and room.seat.queue.is_empty() and not room.s.blocked(),9500)):return
	await snap("18-restored")
	if not await tap("air-1840"):return
	check("old answer held",not room.air.complete)
	if not await tap("air-1810"):return
	check("signed new answer",room.air.accepted(room) and room.s.act=="show-screen" and not room.command("air-1810"))
	await settle(.7)
	await snap("19-on-air")
	if not await tap("air-replay"):return
	check("returned to public 3D film",await wait_until(func():return room.screens.kind=="take" and room.screens.screening.picture()!=null,7000) and room.browser.pid<=0 and not room.private_active())
	await snap("20-after-show")
