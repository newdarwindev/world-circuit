extends SceneTree
## Layout and identity checks for the read-only Zoo Shift projection.
const Board = preload("res://floor/shift_board.gd")

class ShiftView extends RefCounted:
	var snapshot := {}
	func board_snapshot() -> Dictionary: return snapshot.duplicate(true)

class SessionView extends RefCounted:
	var scene := "duel"
	var cast := ["fox", "bear"]
	var owner := 0
	var origin := 0
	var act := ""
	var shift := ShiftView.new()
	func line() -> String: return "Pick a response for the fictional in-game thread."

var failures: Array[String] = []
func check(name: String, okay: bool) -> void:
	if not okay: failures.append(name)
	print("SHIFT_BOARD ", name, "=", okay)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var session := SessionView.new()
	session.shift.snapshot = {
		"task":"Deadline Duel", "variant":"urgent mail reply", "turn":0, "total":6,
		"ordered":[], "seconds":32., "marker":.4, "target":.6, "gate":.18,
		"owner":"Fox", "submitted":false, "delivered":false, "acknowledged":false,
		"cooldown":2.8, "waiting":true, "source":"PB-01 · confirmed"
	}
	var board := Board.new()
	root.add_child(board)
	board.present(session)
	await process_frame
	var model: Dictionary = board.view_model()
	check("fixed_projection_size", board.custom_minimum_size == Vector2(1024,576))
	check("board_ignores_game_input", board.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	check("deadline_task_visible", model.task == "Deadline Duel" and model.short == "DEADLINE DUEL")
	check("fictional_mail_is_marked_simulated", str(model.fictional_mail).contains("FICTIONAL") and str(model.fictional_mail).contains("SIMULATED"))
	check("actual_gnus_is_a_separate_workspace", str(model.local_gnus).contains("REAL LOCAL GNUS") and str(model.local_gnus).contains("SEPARATE"))
	check("deadline_objective_is_distinct", model.objective == session.line())
	check("gate_and_clock_are_projected", is_equal_approx(float(model.marker),.4) and is_equal_approx(float(model.seconds),32.))
	check("pending_submission_and_delivery_are_distinct", not model.submission and not model.delivery and not model.acknowledgment)

	session.act = "hand-over"
	session.origin = 0
	session.owner = 0
	board.present(session)
	model = board.view_model()
	check("handoff_shows_source_identity", model.owner_before == "Fox")
	check("handoff_shows_destination_identity", model.owner_after == "Bear" and model.handoff_active)
	session.act = ""
	session.owner = 1
	board.present(session)
	model = board.view_model()
	check("completed_handoff_shows_current_owner", model.owner_current == "Bear" and not model.handoff_active)

	var image := Image.create(12,12,false,Image.FORMAT_RGBA8)
	image.fill(Color("#58bca4"))
	var feed := ImageTexture.create_from_image(image)
	board.set_live_views(feed,feed,"Fox camera","Bear desk")
	model = board.view_model()
	check("two_live_viewports_can_be_attached", model.live_views and model.live_labels == ["Fox camera","Bear desk"])
	board.clear_live_views()
	check("live_viewports_can_be_cleared", not board.view_model().live_views)

	var tasks := ["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"]
	var shorts := ["PIPELINE","DESK RAID","SIGNAL JAM","DEADLINE DUEL"]
	for i in 4:
		session.shift.snapshot.task = tasks[i]
		board.present(session)
		check("contest_layout_"+str(i+1), board.view_model().short == shorts[i])

	board.queue_free()
	await process_frame
	print("SHIFT_BOARD_DONE failures=", failures)
	quit(0 if failures.is_empty() else 1)
