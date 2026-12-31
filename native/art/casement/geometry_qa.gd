extends SceneTree
## Data-only budget and construction check for all fifteen palettes and lite fallback.
const Casement = preload("res://casement/casement.gd")
const ACTORS := ["owl","cat","beetle","eagle","ganesha","lion","bear","frog","panda","otter","tiger","bat","wolf","fox","leopard"]

func _initialize() -> void:
	var rows: Array = []
	for who in ACTORS:
		for lite in [false,true]:
			var scene: Node3D = Casement.build(who,lite)
			if scene == null:
				push_error("missing casement: "+who); quit(1); return
			var draws: int = int(scene.get_meta("casement_draws",0))
			var triangles: int = int(scene.get_meta("casement_triangles",0))
			if draws > 8 or triangles >= 10000 or triangles <= 0:
				push_error("budget fail "+who+" "+str(draws)+" "+str(triangles)); quit(1); return
			rows.append({"actor":who,"lite":lite,"draws":draws,"triangles":triangles})
			scene.free()
	var out := ""
	var i := OS.get_cmdline_user_args().find("--out")
	if i >= 0 and i+1 < OS.get_cmdline_user_args().size(): out=OS.get_cmdline_user_args()[i+1]
	var result := {"schema":"wc-casement-geometry/1","godot":Engine.get_version_info().string,"count":rows.size(),"all_valid":true,"meshes":rows}
	if out.is_empty(): print(JSON.stringify(result))
	else:
		var file=FileAccess.open(out,FileAccess.WRITE)
		if not file: push_error("cannot write geometry report");quit(2);return
		file.store_string(JSON.stringify(result,"\t")+"\n");file.close()
	print("CASEMENT_GEOMETRY_OK ",rows.size())
	quit(0)
