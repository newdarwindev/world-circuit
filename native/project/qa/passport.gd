extends "res://qa/playback.gd"
## One earned badge from a clean single-player game, then a new Chromium
## process reads the same isolated journal. There are no save or score setters.
func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	stage.testing=true
	await settle(15)
	if not stage.circuit.active: await press_release(KEY_F6)
	await press_release(KEY_1)
	await settle(32)
	await press_release(KEY_ENTER)
	var loaded:=await settled_game("portal-arcade")
	check("first_stop_from_map",loaded and stage.view_mode=="split",summary())
	if not loaded:
		await finish_trip()
		return
	await settle(32)
	await snap("first")
	var baseline_revision:int=stage.game.last.get("storageRevision",0)
	check("clean_journal",stage.game.last.get("badges",{}).get("earned",[]).is_empty(),summary())
	# Click Call a vote on the actual scaled browser frame, then cast A.
	click_uv(Vector2(.650,.857))
	await settle(23)
	await press_release(KEY_A)
	await settle(24)
	await snap("voted")
	await create_timer(8.1).timeout
	await settle(4)
	await snap("admitted")
	if "--sample-only" in OS.get_cmdline_user_args():
		await finish_trip()
		return
	click_uv(Vector2(.297,.646))
	await settle(37)
	await snap("start")
	for j in 4:
		if j>=2: await press_release(KEY_RIGHT)
		await press_release(KEY_SPACE)
		await create_timer(.56).timeout
		if j==1 or j==3: await snap("hop-"+str(j+1))
	var observed:=await wait_for(func(): return stage.game.last.get("round",{}).get("status")=="complete",300)
	await settle(50)
	var on_disk:=await wait_for(func(): return stage.game.last.get("save",{}).get("state")=="saved" and int(stage.game.last.get("storageRevision",0))>baseline_revision,240)
	check("checkpoint_before_leave",on_disk,summary())
	await snap("result")
	var before:=summary()
	check("terminal",observed,before)
	var done: Dictionary=stage.game.last.get("round",{})
	var earned: Array=stage.game.last.get("badges",{}).get("earned",[])
	check("score_and_badge",done.get("outcome")=="win" and done.get("score")==[1.0,0.0] and done.get("assisted")==false and earned.size()==1 and earned[0].begins_with("Portal Arcade"),before)
	var pid=stage.game.pid
	var closed:=await end_game()
	await settle(16)
	check("badge_on_model_route",closed and stage.circuit.active and stage.circuit.stored_badges==[0],{"earned":stage.circuit.stored_badges.duplicate()})
	await snap("passport")
	await press_release(KEY_ENTER)
	var back:=await settled_game("portal-arcade")
	await settle(35)
	check("new_process_restores_once",back and stage.game.pid!=pid and earned.size()==1 and stage.game.last.get("badges",{}).get("earned",[])==earned,summary())
	await snap("reopened")
	await finish_trip()

func summary() -> Dictionary:
	var result:=status_summary()
	for k in ["badges","save","capture","lastReward","storageRevision","storageCount"]:
		result[k]=stage.game.last.get(k)
	return result

func snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	if picture.save_png(out_dir.path_join(tag+".png"))!=OK: report.failures.append("readback "+tag)
	if stage.game.pixels:
		var info:=texture_evidence(tag,tag+"-frame.png")
		report.interaction.append({"sample":tag,"texture":info,"state":summary()})

func finish_trip() -> void:
	if stage.gaming: await end_game()
	report["passed"]=report.failures.is_empty() and report.checks.size()==7
	var file:=FileAccess.open(out_dir.path_join("passport.json"),FileAccess.WRITE)
	file.store_line(JSON.stringify(report,"\t"))
	file.close()
	print("PASSPORT ",report.passed," ",report.failures)
	quit(0 if report.passed else 1)
