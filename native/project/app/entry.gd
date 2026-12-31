extends Node
## The editor, native app and ordinary offline launcher share a front door.
## Explicit legacy screening, board and QA commands retain their original entry.
func _ready() -> void:
	var flags := OS.get_cmdline_user_args()
	var meeting := flags.is_empty()
	for flag in ["--meeting","--director","--shift","--open-studio","--stean","--showcase","--stean-entry"]:
		if flag in flags: meeting=true
	if flags.size()==1 and flags[0] in ["--lite","--low"]:meeting=true
	var path:="res://floor/room.tscn" if meeting else "res://app/stage.tscn"
	get_tree().change_scene_to_file.call_deferred(path)
