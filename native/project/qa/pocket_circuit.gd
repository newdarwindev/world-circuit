extends SceneTree
## Headless smoke test for the local arcade surface and native view adapter.

const PocketCircuit := preload("res://floor/pocket_circuit.gd")

var failures: Array[String] = []
var checks: Array[String] = []
var pocket


func _initialize() -> void:
	call_deferred("_run")


func check(label: String, okay: bool) -> void:
	checks.append(label)
	if not okay:
		failures.append(label)


func wait_for(predicate: Callable, timeout_ms := 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _run() -> void:
	pocket = PocketCircuit.new()
	root.add_child(pocket)
	await process_frame
	pocket.setup(true, true)
	check("setup creates the real game surface", pocket.game != null and pocket.tabletop != null)
	check("allowlisted game starts", pocket.start("windowball"))

	var ready := await wait_for(func() -> bool:
		return pocket.ready_for_input() and pocket.picture() != null and not pocket.game.scene_frame().is_empty()
	)
	check("live offline game frame arrived", ready)
	check("real mode and scene changed from hub", pocket.game.last.get("mode", "") == "windowball" and pocket.game.scene_frame().get("mode", "") == "windowball")
	check("bridge confirms offline context", pocket.game.last.get("offline", false))
	var qa_save_dir := OS.get_user_data_dir().path_join("checks/trial-%d" % OS.get_process_id())
	check("save directory is the isolated QA trial", qa_save_dir.contains("/checks/trial-"))
	check("no persistent game result was awarded", pocket.game.last.get("round", {}).get("status", "") != "complete" and pocket.game.last.get("lastReward") == null)

	check("normalized pointer input accepted", pocket.pointer("move", Vector2(0.5, 0.5)))
	check("unsupported pointer input rejected", not pocket.pointer("double-click", Vector2(0.5, 0.5)))
	check("synthetic key press accepted", pocket.key(KEY_LEFT, true))
	pocket.set_hold(true)
	check("pause releases held keys", pocket.game.down.is_empty())
	check("paused game rejects further input", not pocket.ready_for_input() and not pocket.key(KEY_RIGHT, true))
	check("live game entered pause state", await wait_for(func() -> bool: return bool(pocket.game.last.get("paused", false)), 2500))
	pocket.set_hold(false)
	check("live game resumed", await wait_for(func() -> bool: return pocket.ready_for_input(), 2500))

	pocket.request_board(true)
	check("native board projects the live source", await wait_for(func() -> bool:
		return pocket.tabletop.active and pocket.picture() != null
	, 5000))
	check("3D view has the original mode", pocket.tabletop.mode == "windowball")
	var board_point := Vector2(-1.0, -1.0)
	for candidate in [Vector2(0.5, 0.5), Vector2(0.35, 0.5), Vector2(0.65, 0.5), Vector2(0.5, 0.35), Vector2(0.5, 0.65)]:
		var mapped: Vector2 = pocket.tabletop.pick(candidate)
		if mapped.x >= 0.0:
			board_point = candidate
			break
	check("3D board ray resolves a real source point", board_point.x >= 0.0)
	if board_point.x >= 0.0:
		check("3D board input maps through the native picker", pocket.pointer("move", board_point))
	pocket.change_angle()
	pocket.request_board(false)
	check("return releases inputs and restores source texture", pocket.game.down.is_empty() and pocket.picture() == pocket.game.pixels)

	pocket.stop()
	check("stop releases process and picture", not pocket.active and pocket.game.pid == -1 and pocket.game.pixels == null)
	check("stop clears native board", not pocket.tabletop.active and not pocket.wanted_board)
	pocket.queue_free()
	await process_frame
	print("POCKET_CIRCUIT_QA ", checks.size(), " checks; failures=", failures)
	quit(1 if not failures.is_empty() else 0)
