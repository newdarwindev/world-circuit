extends SceneTree
## Verify real, read-only game observer samples, independent of video captions.
const Link = preload("res://app/game_surface.gd")
const Catalog = preload("res://app/catalog.gd")
var game := Link.new()
var results := []
var failures := []
var out := ""

func _initialize() -> void:
	root.add_child.call_deferred(game)
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--out")
	if index>=0: out=args[index+1]
	for mode in Catalog.MODES:
		var order: Array = []
		var packets := 0
		var first := game.samples
		var decoded := game.received
		var points := {}
		var start := Time.get_ticks_msec()
		var latest := -1
		game.connect_game(mode,true)
		while Time.get_ticks_msec()-start < 7500 and not game.problem:
			await process_frame
			if game.samples == first+packets: continue
			packets = game.samples - first
			var s := game.scene_frame()
			if s.is_empty() or s.mode!=mode or int(s.tick)==latest: continue
			latest = int(s.tick)
			if s.point is Array: points[str(s.point)]=true
			if order.size() < 8: order.append(s.duplicate(true))
			if order.size()>=8 and game.received-decoded>=4: break
		var row := {"mode":mode,"elapsed_ms":Time.get_ticks_msec()-start,"packets":packets,
			"video":game.received-decoded,"distinct_points":points.size(),"samples":order}
		results.append(row)
		print("SCENE ",mode," ",order.size()," snapshots / ",packets," packets / ",points.size()," positions")
		if order.size()<2 or row.video<1: failures.append(mode)
		if game.problem: break
	game.close()
	if out.is_absolute_path():
		DirAccess.make_dir_recursive_absolute(out)
		var file := FileAccess.open(out.path_join("observer.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify({"modes":results,"failures":failures},"  "))
		file.close()
	print("OBSERVE_DONE ",results.size()," ",failures)
	quit(0 if failures.is_empty() and results.size()==8 else 1)
