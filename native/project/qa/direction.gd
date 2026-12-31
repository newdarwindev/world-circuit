extends "res://qa/playback.gd"
## End-to-end native acceptance of the local MCP exchange and visible editor.
const Book = preload("res://app/cutbook.gd")

func position_at(f: int) -> void:
	stage.clock = f/24.0
	stage.paused = true
	stage.update_take()
	await settle(4)

func invoke(id: String) -> void:
	var ok := await click_area("dir-"+id)
	if not ok: check("visible_"+id,false,{})

func photo(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(out_dir.path_join(name+".png"))!=OK: check("save_"+name,false,{})

func run() -> void:
	out_dir=args_value("--out")
	if not out_dir.is_absolute_path(): quit(2); return
	DirAccess.make_dir_recursive_absolute(out_dir)
	stage=StageScript.new()
	root.add_child(stage)
	await settle(6)
	var editor=stage.direction
	var exchange=stage.option("--take")
	if not stage.ready_for_stage or stage.artist!="eagle" or exchange.is_empty(): quit(2); return
	var digest:=FileAccess.get_sha256(exchange)
	var reference:=FileAccess.get_sha256(Book.ORIGINAL)
	editor.book.setup(true,out_dir.path_join("saved"))
	var expected:={"0":"A","67":"A","68":"B","88":"B","113":"B","114":"A","191":"A"}
	for f in expected.keys():
		await position_at(int(f))
		var correct: bool=stage.camera_id==expected[f] and not stage.mixing.visible
		correct = correct and is_equal_approx(stage.lens,45. if expected[f]=="A" else 62.)
		if f=="68": correct = correct and absf(stage.focus_m-1.19)<.01
		if f=="113": correct = correct and absf(stage.focus_m-.94)<.01
		if expected[f]=="A": correct = correct and stage.program.position.distance_to(Vector3(-.42,1.43,2.75))<.001
		check("camera_"+f,correct,{"camera":stage.camera_id,"focus":stage.focus_m,"mm":stage.lens,"position":stage.program.position})
	await position_at(133)
	if not editor.controls: await invoke("tools")
	stage.deck.note_until=0
	stage.deck.queue_redraw()
	await settle(5)
	await photo("eagle-acting")
	var previous: String=stage.unit.fingerprint()
	await invoke("concern")
	check("acting_change",stage.acting.expression=="concern" and stage.unit.fingerprint()!=previous,
		{"weight":stage.acting.weight,"emotion":stage.acting.expression})
	await invoke("undo")
	check("undo_recovers_pose",previous==stage.unit.fingerprint(),{})
	await position_at(88)
	await invoke("enable")
	check("explicit_local_preview",stage.mixing.visible and is_equal_approx(stage.mixing.alpha,.50) and stage.mixing.scope=="preview",{})
	await invoke("alpha+")
	check("preview_opacity",stage.mixing.visible and is_equal_approx(stage.mixing.alpha,.75),{})
	await invoke("scope")
	check("output_still_denied",not stage.mixing.visible and stage.mixing.texture==null,{})
	await invoke("scope")
	await invoke("source-cycle")
	check("selection_revoked",not stage.mixing.visible and stage.mixing.texture==null,{})
	await invoke("enable")
	check("browser_layer",stage.mixing.visible and stage.mixing.source_id=="studio-browser",{})
	await invoke("source-cycle")
	await invoke("enable")
	await settle(12)
	check("second_camera_preview",stage.mixing.visible and stage.mixing.source_id=="camera-two"
		and stage.alternate.render_target_update_mode==SubViewport.UPDATE_ALWAYS,{})
	await photo("program-inset")
	await invoke("enable")
	check("stop_unbinds_pixels",not stage.mixing.visible and stage.mixing.texture==null
		and stage.alternate.render_target_update_mode==SubViewport.UPDATE_DISABLED,{})
	await invoke("angle-a")
	check("new_cut",stage.camera_id=="A",{})
	await invoke("lens+")
	check("lens_change",is_equal_approx(stage.lens,49),{})
	await invoke("save_take")
	var stored:String=editor.book.applied
	var book: Dictionary=editor.book.read(stored)
	check("save_redacts_grants",not book.is_empty() and stored!=exchange and not book.permission_at_export
		and book.cues.all(func(row): return not row.preview_granted and not row.output_granted and not row.inset),{})
	await invoke("original")
	await invoke("open_take")
	await position_at(88)
	check("reopen_preserves_edit",stage.camera_id=="A" and is_equal_approx(stage.lens,49) and not stage.mixing.visible and not stage.granted,{})
	var unchanged: String=stage.unit.fingerprint()
	var rev: int=editor.book.revision
	var invalid_rows := [
		["actor","nobody"],["emotion","other"],["intensity",1.2],["camera","Z"],["media","unavailable"],
		["clip_time",9],["frame",0],["blend_frames",97],["inset",true],["contact","not-a-contact"]
	]
	for mutation in invalid_rows:
		var bad: Dictionary=book.duplicate(true)
		bad.cues[88][mutation[0]]=mutation[1]
		var rejected:=not Book.valid(bad).is_empty()
		check("reject_bad_"+mutation[0],rejected,{})
	var truncated:=out_dir.path_join("truncated.godot-cues.json")
	var broken:=FileAccess.open(truncated,FileAccess.WRITE)
	broken.store_string('{"schema":"godot-cues/1","cues":[')
	broken.close()
	var rejected: bool=not editor.load_take(truncated)
	await settle(5)
	check("reject_without_mutation",rejected and rev==editor.book.revision and stage.unit.fingerprint()==unchanged,{})
	check("inputs_unchanged",digest==FileAccess.get_sha256(exchange) and reference==FileAccess.get_sha256(Book.ORIGINAL),
		{"fixture":reference,"exchanged_take":digest})
	report["schema"]="wc-director-exchange/1"
	report["passed"]=report.failures.is_empty()
	report["engine"]=Engine.get_version_info().string
	report["renderer"]=RenderingServer.get_current_rendering_method()
	var file:=FileAccess.open(out_dir.path_join("direction.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("DIRECTION_DONE ",report.checks.size()," ",report.failures)
	quit(0 if report.passed else 1)
