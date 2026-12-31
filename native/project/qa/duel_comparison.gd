extends SceneTree
## Contract tests for the three Deadline Duel visual comparison panels.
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
	func line() -> String: return "Current demonstration objective."

var failures: Array[String] = []
func check(label: String, okay: bool) -> void:
	if not okay: failures.append(label)
	print("DUEL_COMPARE ", label, "=", okay)

func texture(color: Color) -> ImageTexture:
	var img := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var session := SessionView.new()
	session.shift.snapshot = {
		"task":"Deadline Duel", "variant":"camera-ready demonstration", "turn":3,
		"total":6, "seconds":24.0, "marker":.5, "target":.62, "gate":.17,
		"ordered":[], "submitted":false, "delivered":false, "acknowledged":false,
		"cooldown":0., "waiting":false, "source":"Practice"
	}
	var board := Board.new()
	root.add_child(board)
	board.set_live_views(texture(Color("#e05f5f")), texture(Color("#5c91dc")), "Fox", "Bear")
	var sender := texture(Color("#d3a347"))
	var receiver := texture(Color("#59b19c"))
	var frozen := texture(Color("#686b72"))
	board.set_duel_views(sender, receiver, frozen)

	var objectives := [
		"Compare the sender angle with the receiving-seat view.",
		"Compare the untitled view with the R18-labeled view.",
		"Compare the partner in motion with the frozen partner view."
	]
	var left_labels := ["RECEIVING SEAT", "UNTITLED VIEW", "PARTNER IN MOTION"]
	var right_labels := ["SENDER ANGLE", "R18-LABELED VIEW", "FROZEN PARTNER"]
	for i in 3:
		session.shift.snapshot.turn = i+3
		board.present(session)
		await process_frame
		var pair: Dictionary = board.duel_comparison_model()
		check("active_round_"+str(i+1), pair.active and pair.step==i)
		check("objective_"+str(i+1), pair.objective==objectives[i])
		check("left_caption_"+str(i+1), pair.left_label==left_labels[i])
		check("right_caption_"+str(i+1), pair.right_label==right_labels[i])
		check("both_frames_supplied_"+str(i+1), pair.left_supplied and pair.right_supplied)
		check("no_verdict_fields_"+str(i+1), not pair.has("answer") and not pair.has("accepted") and not pair.has("correct_choice"))
		if i==0: check("sender_and_receiver_frames_used", pair.left_texture==receiver and pair.right_texture==sender)
		if i==1: check("revision_comparison_uses_only_supplied_frames", pair.left_texture==sender and pair.right_texture==receiver)
		if i==2: check("moving_partner_and_frozen_frames", pair.left_texture==receiver and pair.right_texture==frozen)
		check("panel_ignores_input", board.mouse_filter==Control.MOUSE_FILTER_IGNORE)

	board.set_duel_views(sender,receiver,null)
	session.shift.snapshot.turn=5
	board.present(session)
	await process_frame
	var no_frozen: Dictionary = board.duel_comparison_model()
	check("missing_frozen_frame_is_explicit", no_frozen.left_supplied and not no_frozen.right_supplied and not no_frozen.frozen_partner_supplied)
	check("missing_frame_is_not_fabricated", no_frozen.right_texture==null)

	session.shift.snapshot.turn=2
	board.present(session)
	check("no_camera_panel_in_practice_rounds", not board.duel_comparison_model().active)

	session.scene="shift-end"
	session.shift.snapshot.turn=5
	board.present(session)
	check("clear_finished_board",not board.duel_comparison_model().active)
	board.clear_duel_views()
	board.clear_live_views()
	check("duel_textures_can_be_cleared", not board.duel_comparison_model().left_supplied and not board.duel_comparison_model().right_supplied)
	board.queue_free()
	await process_frame
	print("DUEL_COMPARE_DONE failures=", failures)
	quit(0 if failures.is_empty() else 1)
