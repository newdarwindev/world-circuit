extends SceneTree
## Evaluate the imported performers in real meter units, including rigid attachments.
const Runner = preload("res://arena/runner.gd")
func _initialize(): call_deferred("sample")
func sample():
	for who in ["ganesha","lion","eagle","fox","owl","bear","cat","wolf","bat"]:
		var actor := Runner.new()
		root.add_child(actor)
		if not actor.prepare(who,OS.get_cmdline_user_args().has("--low")):
			actor.queue_free()
			continue
		actor.perform(Vector3.ZERO,Vector3.BACK,2.5,"idle",0.,.25)
		var rig := actor.rig
		rig.force_update_all_bone_transforms()
		await process_frame
		var limits := AABB()
		var frame := actor.unit.puppet.global_transform.affine_inverse()
		var found := false
		for child in actor.unit.puppet.find_children("*","MeshInstance3D",true,false):
			var item := child as MeshInstance3D
			if not item.visible or not item.mesh: continue
			var b := frame * item.global_transform * item.get_aabb()
			if who=="ganesha" and OS.get_cmdline_user_args().has("--details"):
				print(item.name," @ ",b.get_center().snapped(Vector3.ONE*.01)," span ",b.size.snapped(Vector3.ONE*.01)," bound=", item.skin!=null)
			limits = limits.merge(b) if found else b
			found = true
		print("MARKS ",who," scale ",actor.size_ref.snapped(Vector3.ONE*.01)," min ",actor.base_min_y," axis ",actor.base_offset.snapped(Vector3.ONE*.01)," full ",limits)
		for k in actor.aim.bones:
			if not k.begins_with("trunk") and not k.ends_with(".r") and not k.ends_with(".l") and k not in ["head","hips"]:continue
			if k.begins_with("leg") or k.begins_with("foot") or k.begins_with("eye") or k.begins_with("lid"):continue
			if who=="eagle":
				print("  rest ",rig.get_bone_global_rest(actor.aim.bones[k]).origin.snapped(Vector3.ONE*.01))
			print(k," ",rig.to_global(rig.get_bone_global_pose(actor.aim.bones[k]).origin).snapped(Vector3.ONE*.01))
		actor.queue_free()
		await process_frame
	quit(0)
