extends SceneTree
const Stream = preload("res://app/game_surface.gd")
var game := Stream.new()
var launch := Time.get_ticks_msec()
var seen := false
var ending := false

func _initialize() -> void:
	root.add_child.call_deferred(game)
	start.call_deferred()

func start() -> void:
	game.failed.connect(func(reason): print("FAIL ",reason))
	game.first_frame.connect(func(texture): print("FIRST ",texture.get_size()))
	game.status_changed.connect(func(val):
		if not seen: print("STATUS ",val.mode," ",val.frame)
		if val.mode == "camera-tag": seen = true)
	game.connect_game("camera-tag",true)

func _process(_dt: float) -> bool:
	if ending: return false
	var duration := Time.get_ticks_msec()-launch
	if (seen and game.received >= 15) or duration > 12500 or game.problem:
		ending = true
		print("RESULT ",seen," frames ",game.received," ms ",duration," buffer ",game.pending.size()," written ",game.writes," failed ",game.refused)
		game.close()
		quit(0 if seen and game.received >= 15 else 1)
	return false
