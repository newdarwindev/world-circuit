extends SceneTree
## Headless state coverage for the original four Zoo Shift contests.
const Shift = preload("res://floor/shift.gd")
const Board = preload("res://floor/shift_board.gd")

class SessionStub extends RefCounted:
	var scene := "shift"
	var cast := ["eagle","lion","fox","owl"]
	var owner := 0
	var active_role := 0
	var live_a := true
	var live_b := true
	var shot := 0
	var show_card := false
	var prop := ""
	var face := ""
	var route := ""
	var response_time := 0.0
	var flags := {}
	var requested := ""
	var stean_cue := 0
	var stean_active := "R17"
	var state_age := 0.
	var instant := 12.0
	var act := ""
	var handover_count := 0
	var awards := {}
	var caption := ""
	var shift
	func change_cast(_i:int) -> void: pass
	func jump(where:String, _chapter:int=-1) -> void: scene=where
	func animate(_name:String, _after:String="", _seat:int=-1) -> bool:
		act=_name
		if _name=="hand-over": owner=1-owner
		return true
	func award(key:String, points:int=100) -> bool:
		if awards.has(key): return false
		awards[key]=points
		return true
	func wrong(msg:String) -> bool: caption=msg;return false
	func message(msg:String, _duration:float=2.4) -> void: caption=msg
	func blocked() -> bool: return not act.is_empty()

var failures: Array[String] = []
func _initialize() -> void: run.call_deferred()

func check(name:String, ok:bool) -> void:
	if not ok: failures.append(name)
	print("SHIFT_CASE ", name, "=", ok)

func run() -> void:
	var s := SessionStub.new()
	var shift := Shift.new()
	s.shift=shift
	shift.reset(931)
	check("paper_bay_fixture_loaded", shift.harbor.size()==96)
	var board := Board.new()
	board.present(s)
	check("projected_board_snapshot", board.state.get("task","")=="Hot Potato Pipeline")

	shift.start(s,0)
	check("pipeline_device_variant", shift.variant=="device pass")
	shift.marker=0.0
	shift.target=.64
	check("pipeline_rejects_early_pass", not shift.handle(s,"hand-over") and not shift.submitted)
	shift.marker=.64
	check("pipeline_submit_once", shift.handle(s,"hand-over") and shift.submitted and shift.stage_receipts.size()==1)
	check("blocked_animation_prevents_duplicate", not shift.handle(s,"hand-over") and shift.stage_receipts.size()==1)
	check("pipeline_submission_not_delivery", not shift.delivered and not shift.acknowledged)
	shift.fail(s,"simulated interruption")
	check("retry_keeps_confirmed_receipt", shift.stage_receipts.size()==1 and shift.recovery_step==0)
	s.act=""
	shift.handle(s,"try")
	check("retry_resumes_same_turn", shift.turn==0 and shift.track==0)
	shift.start(s,0)
	shift.turn=1
	shift.prepare_relay(s)
	s.act=""
	shift.marker=shift.target
	check("pipeline_revision_bound_build_pass", shift.handle(s,"hand-over") and bool(s.flags.get("revision_bound_build",false)))

	shift.start(s,1)
	check("paired_desk_cast",s.cast.slice(0,2)==["owl","bear"])
	shift.desk_pick(s,"right")
	shift.desk_pick(s,"other-right")
	shift.desk_pick(s,"lock-a")
	shift.desk_pick(s,"lock-b")
	check("desk_camera_rigs_precede_workstation", shift.desk_phase==1 and bool(s.flags.get("camera_rigs_matched",false)) and not shift.submitted)
	shift.desk_pick(s,"right")
	shift.desk_pick(s,"other-left")
	shift.desk_pick(s,"lock-a")
	check("desk_pair_has_three_second_gate", shift.desk_pick(s,"lock-b") and shift.waiting and shift.cooldown==3.0)
	var paper:Dictionary=shift.harbor_node(34)
	check("desk_rejects_wrong_revision", not shift.from_stean(s,34,"R17",str(paper.slip.id),"graph-offline"))
	check("desk_rejects_wrong_cue", not shift.from_stean(s,33,str(paper.active.revision),str(paper.slip.id),"graph-offline"))
	check("desk_accepts_exact_offline_evidence", shift.from_stean(s,34,str(paper.active.revision),str(paper.slip.id),"graph-offline"))
	check("desk_duplicate_is_rejected", not shift.from_stean(s,34,str(paper.active.revision),str(paper.slip.id),"graph-offline"))
	check("desk_submission_keeps_order", shift.stage_receipts.back().step==0 and shift.stage_receipts.back().subgame=="Desk Raid")

	shift.start(s,2)
	check("paired_signal_cast",s.cast.slice(0,2)==["fox","owl"])
	s.act=""
	check("signal_blank_before_first_mark",shift.board_snapshot().ordered.is_empty())
	s.state_age=.1
	shift.advance(s,.1)
	check("signal_one_mark_before_second",shift.board_snapshot().ordered.size()==1)
	s.state_age=shift.sequence.size()*shift.MARK_SECONDS
	shift.advance(s,.1)
	var shown:Array=shift.board_snapshot().ordered
	check("signal_reveal_order_visible", shown.size()>=3)
	shift.handle(s,"hand-over")
	shift.after(s,"hand-over","")
	check("signal_order_hidden_after_pass", shift.board_snapshot().ordered.is_empty())
	check("signal_receiver_owns_deck", shift.handoff_owner==1)

	shift.start(s,3)
	check("paired_deadline_cast",s.cast.slice(0,2)==["fox","bear"])
	s.act=""
	check("deadline_order_is_seeded_and_complete", shift.orders.size()==6 and shift.board_snapshot().ordered.is_empty())
	check("deadline_mail_then_camera_variants", shift.variant=="urgent mail reply")
	var initial_receipts:=shift.stage_receipts.size()
	var slip:Array=shift.receipt()
	shift.marker=shift.target
	var right_action:="stamp" if bool(slip[4]) else "withhold"
	check("deadline_correct_submission", shift.handle(s,right_action) and shift.submitted and shift.stage_receipts.size()==initial_receipts+1)
	check("deadline_simulated_not_external", bool(s.flags.get("simulated_mail_submission",false)) and not shift.delivered)
	shift.after(s,"nod","next-step")
	shift.after(s,"nod","next-step")
	check("deadline_duplicate_step_not_awarded", shift.stage_receipts.size()==initial_receipts+1)
	shift.turn=3
	shift.prepare_receipt(s)
	s.act=""
	shift.marker=shift.target
	var demo_action:="demo-a" if shift.demo_choice==0 else "demo-b"
	check("deadline_camera_variant_has_distinct_controls", shift.choices(s)[0][0]=="demo-a" and shift.variant=="camera-ready demonstration")
	check("deadline_camera_demo_is_submitted", shift.handle(s,demo_action) and bool(s.flags.get("camera_demo_submitted",false)))

	print("SHIFT_CASES_DONE failures=", failures)
	board.free()
	quit(0 if failures.is_empty() else 1)
