extends SceneTree
## Session-level tests for neutral Deadline Duel inspection dispatch.
const Session = preload("res://floor/session.gd")

var failures: Array[String] = []
func check(label: String, okay: bool) -> void:
	if not okay: failures.append(label)
	print("DUEL_SLIP ", label, "=", okay)

func _initialize() -> void: run.call_deferred()

func enter_mail_turn(s, slip_index: int) -> void:
	s.setup("zoo-shift", 702+slip_index)
	s.shift.track = 3
	s.shift.turn = 0
	s.shift.orders = [slip_index]
	s.shift.prepare_receipt(s)

func run() -> void:
	var session = Session.new()
	for i in 6:
		enter_mail_turn(session,i)
		session.shot = 2
		var before_score: int = session.score
		var before_turn: int = session.shift.turn
		var before_scene: String = session.scene
		var readout: Dictionary = session.shift.inspection()
		var slip: Array = session.shift.SLIPS[i]
		var expected_detail: String = str(slip[3])
		var expected_revision := ""
		var expected_source := "Zoo Shift game brief fallback · no PB-01 validation"
		if session.shift.fixture_kind.begins_with("pinned"):
			var node: Dictionary = session.shift.harbor_node(int(slip[0]))
			expected_detail = str(node.slip.detail)
			expected_revision = str(node.active.revision)
			expected_source = "PB-01 pinned offline graph"
		check("slip_%d_exact_public_id" % i, readout.get("id","")==str(slip[1]))
		check("slip_%d_public_claim" % i, readout.get("claim","")==str(slip[2]))
		check("slip_%d_source_detail" % i, readout.get("detail","")==expected_detail and readout.get("source","")==expected_source)
		check("slip_%d_revision" % i, readout.get("revision","")==expected_revision)
		check("slip_%d_neutral_schema" % i, readout.keys().size()==5 and readout.has_all(["id","claim","source","detail","revision"]) and not readout.has("truth") and not readout.has("verdict"))
		var accepted: bool = session.handle("inspect")
		check("session_routes_inspect_%d" % i, accepted)
		check("inspect_preserves_shot_score_turn_%d" % i, session.shot==2 and session.score==before_score and session.shift.turn==before_turn)
		check("inspect_preserves_duel_scene_%d" % i, session.scene==before_scene)
		check("inspection_not_copied_into_game_snapshot_%d" % i, not session.shift.board_snapshot().has("inspection"))

	for turn in [3,4,5]:
		session.setup("zoo-shift", 800+turn)
		session.shift.track=3
		session.shift.turn=turn
		session.shift.prepare_receipt(session)
		session.shot=3
		var before_score: int = session.score
		var readout: Dictionary = session.shift.inspection()
		check("demo_%d_comparison_clue" % turn, readout.get("id","")==["DEMO-A","DEMO-B","DEMO-C"][turn-3] and readout.get("source","")=="Camera demonstration brief" and str(readout.get("detail","")).contains("Compare"))
		check("demo_%d_does_not_change_turn_or_score" % turn, session.handle("inspect") and session.shift.turn==turn and session.score==before_score and session.shot==3)

	enter_mail_turn(session,2)
	session.shift.make_portable_fixture()
	var fallback: Dictionary = session.shift.inspection()
	check("fallback_uses_original_game_brief", fallback.get("detail","")==str(session.shift.SLIPS[2][3]) and fallback.get("source","").contains("fallback"))
	check("fallback_keeps_revision_context", fallback.get("revision","")=="R18")

	enter_mail_turn(session, 0)
	session.shot = 1
	session.handle("pause")
	check("paused_inspect_rejected", not session.handle("inspect") and session.shot==1)
	session.handle("resume")
	session.act = "nod"
	check("blocked_inspect_rejected", not session.handle("inspect") and session.shot==1)
	session.act = ""
	check("unblocked_inspect_still_routes", session.handle("inspect") and session.shot==1)

	print("DUEL_SLIP_DONE failures=", failures)
	quit(0 if failures.is_empty() else 1)
