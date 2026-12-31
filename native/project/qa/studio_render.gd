extends SceneTree
## Real offscreen render under a virtual desktop. No desktop screenshots.
const Studio = preload("res://floor/studio.gd")
var scene := Studio.new()
var out := ""
var failures := []

func _initialize():
	call_deferred("run")

func capture(tag:String) -> void:
	for n in 4:
		scene.update_set(1./60.)
		await RenderingServer.frame_post_draw
	if scene.program.get_texture().get_image().save_png(out.path_join(tag+".png"))!=OK: failures.append("image")
	scene.receiver.get_texture().get_image().save_png(out.path_join(tag+"-other.png"))
	var worst := 0.
	var missed := 0
	if scene.deck.visible:
		for u in [.10,.50,.90]:
			for v in [.1,.5,.9]:
				var xy := Vector2(u,v)
				var screen := scene.project_deck(xy)
				var pick := scene.world_click(screen)
				if not pick.has("uv") or pick.where!="deck": missed+=1
				else: worst=maxf(worst,xy.distance_to(pick.uv))
		if worst>.003 or missed: failures.append(tag+" uv")
	print("PICTURE ",tag," ray_error=",worst," missed=",missed," pose=",scene.ensemble.grip_metrics())

func run():
	var args := OS.get_cmdline_user_args()
	if not args.has("--out") or DisplayServer.get_name()=="headless":
		quit(2)
		return
	out = args[args.find("--out")+1]
	DirAccess.make_dir_recursive_absolute(out)
	root.add_child(scene)
	scene.s.setup("stage",42)
	scene.s.cast = ["lion","eagle","fox","cat"]
	scene.build_set(args.has("--low"))
	scene.update_set(.01)
	await capture("duo")
	scene.s.handle("hand-over")
	for n in 10:
		scene.s.advance(.118)
		scene.update_set(.118)
		await process_frame
	await capture("pass")
	for n in 12: scene.s.advance(.118)
	await capture("end")
	scene.s.handle("show-page")
	for n in 12: scene.s.advance(.115)
	await capture("paper")
	for n in 12: scene.s.advance(.115)
	scene.s.handle("write")
	for n in 48: scene.s.advance(.116)
	scene.s.shot = 2
	scene.cut_now = true
	await capture("ink")
	scene.s.setup("stage")
	scene.s.cast = ["lion","eagle","fox","cat"]
	scene.backing = "stean"
	scene.s.shot = 0
	scene.cut_now = true
	if scene.browser.start():
		var deadline := Time.get_ticks_msec()+18000
		while not scene.browser.problem and Time.get_ticks_msec() < deadline and (scene.browser.received<1 or not scene.browser.online):
			scene.update_set(.016)
			await process_frame
		if scene.browser.received:
			await capture("stean")
			scene.browser.pixels.get_image().save_png(out.path_join("web.png"))
			print("BROWSER ",scene.browser.received," via ",scene.browser.last.get("schema","missing"))
		else: failures.append("browser "+scene.browser.problem)
	else: failures.append("start")
	scene.close_set()
	scene.queue_free()
	await process_frame
	await process_frame
	print("RENDER RESULTS ",JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
