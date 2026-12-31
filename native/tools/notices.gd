extends SceneTree
## Preserve the notices reported by the bundled Godot executable.
func _initialize() -> void:
	var inputs:=OS.get_cmdline_user_args()
	if inputs.size()!=1 or not inputs[0].is_absolute_path():
		quit(2)
		return
	var data:=FileAccess.open(inputs[0],FileAccess.WRITE)
	if not data:
		quit(2)
		return
	data.store_line("World Circuit · Runtime notices\nGodot "+Engine.get_version_info().string+"\n")
	data.store_line(Engine.get_license_text())
	data.store_line("\nThird-party components\n")
	for item in Engine.get_copyright_info():
		data.store_line("\n"+str(item.name))
		for part in item.parts:
			data.store_line("    "+str(part.license))
			for credit in part.copyright:
				data.store_line("    "+str(credit))
	var licenses:=Engine.get_license_info()
	var ids:=licenses.keys()
	ids.sort()
	for id in ids:
		data.store_line("\n"+id+"\n")
		data.store_line(licenses[id])
	data.close()
	print("GODOT_NOTICES ",Engine.get_copyright_info().size()," projects ",ids.size()," licenses")
	quit()
