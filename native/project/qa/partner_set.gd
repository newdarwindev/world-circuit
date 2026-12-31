extends SceneTree

const PartnerSet := preload("res://floor/partner_set.gd")
var failures: Array[String] = []
var rows: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for lite in [false, true]:
		var set := PartnerSet.new()
		root.add_child(set)
		set.setup("evening", lite)
		var evening_colors := _surface_colors(set)
		var evening_draws: int = set.draw_calls
		var evening_triangles: int = set.triangle_count
		if evening_draws >= 12: failures.append("evening palette exceeded 11 decor draws")
		if evening_triangles >= 3000: failures.append("evening palette exceeded 2,999 triangles")
		if set.get_child_count() != 1: failures.append("set was not a single batched mesh")
		set.set_palette("study")
		if set.palette_id != "study": failures.append("study palette did not select")
		if set.draw_calls >= 12 or set.triangle_count >= 3000: failures.append("study palette exceeded geometry budget")
		var study_colors := _surface_colors(set)
		if evening_colors == study_colors: failures.append("palettes did not have distinct material colors")
		set.set_palette("study")
		if set.get_child_count() != 1: failures.append("same palette unnecessarily duplicated the set")
		rows.append({"quality": "low" if lite else "full", "evening_draws": evening_draws,
			"evening_triangles": evening_triangles, "study_draws": set.draw_calls,
			"study_triangles": set.triangle_count, "single_batched_mesh": set.get_child_count() == 1,
			"palettes_distinct": evening_colors != study_colors})
		set.free()
	var out_dir := ProjectSettings.globalize_path("res://../../out/partner")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var report := {"schema": "world-circuit.partner-set-qa.v1", "engine": Engine.get_version_info().string,
		"renderer": RenderingServer.get_current_rendering_method(), "headless": DisplayServer.get_name() == "headless",
		"rows": rows, "errors": failures}
	var file := FileAccess.open(out_dir.path_join("partner-set.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	print("PARTNER_SET_DONE palettes=", rows.size() * 2, " errors=", failures.size(), " evidence=", out_dir.path_join("partner-set.json"))
	quit(0 if failures.is_empty() else 1)

func _surface_colors(set: Node) -> Array[String]:
	var colors: Array[String] = []
	var mesh_instance := set.get_child(0) as MeshInstance3D
	if not mesh_instance or not mesh_instance.mesh: return colors
	for surface in mesh_instance.mesh.get_surface_count():
		var material := mesh_instance.mesh.surface_get_material(surface)
		if material is StandardMaterial3D: colors.append((material as StandardMaterial3D).albedo_color.to_html(true))
	colors.sort()
	return colors
