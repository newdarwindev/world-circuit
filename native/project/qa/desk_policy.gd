extends SceneTree
## Bounded game-only workstation policy study. All interaction uses Session.choices/handle.
const Session = preload("res://floor/session.gd")
const TRAIN_BASE := 230000
const TEST_BASE := 980000
const TEST_COUNT := 20
const MAX_DECISIONS := 700
const PAIRS := 3
var output_dir := ""
var learned_pairs: Array[Vector2i] = []
var learned_q: Array = []
var training_rows: Array[Dictionary] = []
var evaluation_rows: Array[Dictionary] = []
var checks: Array[Dictionary] = []
var failures: Array[String] = []
var replay_verification: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_index := args.find("--out")
	var requested_output := str(args[out_index + 1]) if out_index >= 0 and out_index + 1 < args.size() else ""
	if requested_output.is_empty():
		output_dir = ProjectSettings.globalize_path("res://../../out/study-desk")
	elif requested_output.begins_with("/"):
		output_dir = requested_output.simplify_path()
	else:
		output_dir = ProjectSettings.globalize_path("res://../../" + requested_output)
	train_from_legal_game_feedback()
	for offset in TEST_COUNT:
		var seed_number := TEST_BASE + offset
		for policy in ["scripted", "learned", "random"]:
			evaluation_rows.append(play_desk_route(seed_number, policy))
	var one_winner_per_task := learned_q.size() == 3 and learned_q.all(func(row: Dictionary): return int(row.get("positive_feedback", 0)) == 1 and int(row.get("tested_pairs", 0)) == 9)
	_check("each_workstation_task_has_one_game_confirmed_training_pair", learned_pairs.size() == 3 \
		and learned_pairs.all(func(pair: Vector2i): return pair.x >= 0 and pair.y >= 0) and one_winner_per_task,
		{"learned_task_count": learned_pairs.size(), "numeric_pair_slots": _pair_slots(), "one_game_confirmed_pair_per_task": one_winner_per_task})
	_check("learned_policy_completes_all_fresh_desk_routes", _complete_count("learned") == TEST_COUNT,
		{"complete": _complete_count("learned"), "total": TEST_COUNT})
	_check("fixture_confirmations_are_normal_buttons_without_game_reward", _confirmations_are_rewardless(),
		{"confirmation_events": _confirmation_total(), "points_after_confirmation": 0, "receipts_after_confirmation": 0})
	_check("heldout_seed_cohort_is_separate", _heldout_is_separate(), {"training_first": TRAIN_BASE, "heldout_first": TEST_BASE})
	var replay_a := play_desk_route(TEST_BASE, "learned")
	var replay_b := play_desk_route(TEST_BASE, "learned")
	var same_replay := JSON.stringify(replay_a) == JSON.stringify(replay_b)
	replay_verification = {"seed": TEST_BASE, "policy": "learned", "summary_equal": same_replay,
		"complete": bool(replay_a.get("complete", false)), "legal_action_count": int(replay_a.get("legal_action_count", 0))}
	_check("heldout_learned_route_replays_deterministically", same_replay, replay_verification)
	write_evidence()
	var report := _report()
	_write_json(output_dir.path_join("report.json"), report)
	print("DESK_POLICY ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func _check(name: String, passed: bool, detail: Dictionary = {}) -> void:
	checks.append({"case": name, "passed": passed, "detail": detail})
	if not passed: failures.append(name)

func train_from_legal_game_feedback() -> void:
	## Enumerate the 3×3 visible button pair on each turn. A positive label exists
	## only when the ordinary rehearsal UI exposes its public practice-cue button.
	## No private task table or source callback is consulted by the learner.
	learned_pairs.clear()
	learned_q.clear()
	for turn in 3:
		var observations: Array = []
		var wins: Array[int] = []
		for a_index in PAIRS:
			for b_index in PAIRS:
				var seed_number := TRAIN_BASE + turn * PAIRS * PAIRS + a_index * PAIRS + b_index
				var preceding := learned_pairs.duplicate()
				var row := sample_workstation(seed_number, turn, preceding, Vector2i(a_index, b_index))
				training_rows.append(row)
				observations.append({"a": a_index, "b": b_index, "confirmed": bool(row.get("public_confirmation_offered", false))})
				wins.append(1 if bool(row.get("public_confirmation_offered", false)) else 0)
		var best_index := -1
		var best_value := -INF
		for i in observations.size():
			var value := float(wins[i])
			if value > best_value:
				best_value = value
				best_index = i
		if best_index < 0 or wins[best_index] != 1:
			learned_pairs.append(Vector2i(-1, -1))
			learned_q.append({"task": turn, "tested_pairs": observations.size(), "positive_feedback": wins.count(1), "best_value": 0.0})
		else:
			var selected: Dictionary = observations[best_index]
			learned_pairs.append(Vector2i(int(selected.a), int(selected.b)))
			learned_q.append({"task": turn, "tested_pairs": observations.size(), "positive_feedback": wins.count(1),
				"best_value": best_value, "selected_a_slot": selected.a, "selected_b_slot": selected.b})

func sample_workstation(seed_number: int, target_turn: int, preceding: Array, pair: Vector2i) -> Dictionary:
	var session = Session.new()
	session.setup("zoo-shift", seed_number)
	session.shift.set_rehearsal_mode(true)
	if not session.handle("desk-raid", "desk-policy-training"):
		return {"seed": seed_number, "task": target_turn, "pair_a": pair.x, "pair_b": pair.y, "public_confirmation_offered": false, "reason_code": "route_start_rejected"}
	var run := _drive(session, "learned", preceding, target_turn, pair, null)
	return {"seed": seed_number, "task": target_turn, "pair_a": pair.x, "pair_b": pair.y,
		"public_confirmation_offered": bool(run.get("confirmation_offered", false)),
		"confirm_action_accepted": bool(run.get("confirm_action_accepted", false)),
		"confirm_score_delta": int(run.get("confirm_score_delta", 0)),
		"confirm_receipt_delta": int(run.get("confirm_receipt_delta", 0)),
		"reason_code": str(run.get("reason_code", ""))}

func play_desk_route(seed_number: int, policy: String) -> Dictionary:
	var session = Session.new()
	session.setup("zoo-shift", seed_number)
	session.shift.set_rehearsal_mode(true)
	if not session.handle("desk-raid", "desk-policy-" + policy):
		return {"seed": seed_number, "policy": policy, "complete": false, "reason_code": "route_start_rejected"}
	var route_rng := RandomNumberGenerator.new()
	route_rng.seed = seed_number + 190001
	var result := _drive(session, policy, learned_pairs, -1, Vector2i(-1, -1), route_rng)
	return {"seed": seed_number, "policy": policy, "complete": bool(result.get("complete", false)),
		"completed_tasks": int(result.get("completed_tasks", 0)), "legal_action_count": int(result.get("legal_action_count", 0)),
		"accepted_action_count": int(result.get("accepted_action_count", 0)), "game_errors": int(result.get("game_errors", 0)),
		"practice_confirmations": int(result.get("practice_confirmations", 0)),
		"practice_confirm_score_delta": int(result.get("practice_confirm_score_delta", 0)),
		"practice_confirm_receipt_delta": int(result.get("practice_confirm_receipt_delta", 0)),
		"earned_game_points": int(result.get("earned_game_points", 0)),
		"reason_code": str(result.get("reason_code", ""))}

func _drive(session, policy: String, prior_pairs: Array, target_turn: int, trial_pair: Vector2i,
		rng: Variant) -> Dictionary:
	var memory := {"cursor": [0, 0], "ready": [false, false], "line": "", "turn": -1}
	var decisions := 0
	var accepted_actions := 0
	var practice_confirmations := 0
	var confirm_score_delta := 0
	var confirm_receipt_delta := 0
	var confirm_action_accepted := false
	var confirmation_offered := false
	var target_confirmation_offered := false
	var reason_code := "decision_budget_exhausted"
	while decisions < MAX_DECISIONS and session.scene not in ["break", "retry", "shift-end", "shift-end"]:
		_sync_public_memory(session, memory)
		var snapshot: Dictionary = session.shift.board_snapshot()
		var legal_ids := _legal_ids(session)
		var action_id := "wait"
		var turn := int(snapshot.get("turn", 0))
		if policy == "random":
			action_id = _random_action(legal_ids, rng, session.scene)
		elif session.scene == "relay":
			action_id = "hand-over" if absf(float(snapshot.get("marker", 0.0)) - float(snapshot.get("target", 0.0))) <= float(snapshot.get("gate", 0.0)) * 0.72 else "wait"
		elif session.scene == "raid":
			if bool(snapshot.get("waiting", false)):
				var confirmation := _confirm_visible_fixture(session, "desk-policy-" + policy)
				if bool(confirmation.get("offered", false)):
					confirmation_offered = true
					if target_turn >= 0 and turn == target_turn: target_confirmation_offered = true
					if bool(confirmation.get("accepted", false)): accepted_actions += 1
					practice_confirmations += 1
					confirm_score_delta += int(confirmation.get("score_delta", 0))
					confirm_receipt_delta += int(confirmation.get("receipt_delta", 0))
					if target_turn >= 0 and turn == target_turn:
						confirm_action_accepted = bool(confirmation.get("accepted", false))
						reason_code = "public_confirmation_accepted" if confirm_action_accepted else "public_confirmation_rejected"
						break
				else:
					action_id = "cancel" if "cancel" in legal_ids else "wait"
			else:
				action_id = _desk_action(session, memory, policy, prior_pairs, target_turn, trial_pair, legal_ids)
		elif session.scene == "break":
			reason_code = "route_complete"
			break
		else:
			action_id = "wait"
		if action_id == "wait":
			session.advance(0.1)
		else:
			if action_id in legal_ids:
				var accepted_action: bool = session.handle(action_id, "desk-policy-" + policy)
				if accepted_action: accepted_actions += 1
				else: reason_code = "legal_action_declined"
				if target_turn >= 0 and turn == target_turn and action_id == "lock-b" and not accepted_action:
					reason_code = "public_game_rejected_pair"
					break
			else:
				reason_code = "adapter_action_not_legal"
				break
			if session.blocked(): _drain(session)
			_update_memory(session, memory, action_id)
		decisions += 1
		if target_turn >= 0 and session.scene == "retry":
			reason_code = "public_game_rejected_pair"
			break
	if decisions >= MAX_DECISIONS: reason_code = "decision_budget_exhausted"
	var complete: bool = session.scene == "break"
	if complete: reason_code = "route_complete"
	return {"complete": complete, "completed_tasks": 3 if complete else int(session.shift.turn),
		"legal_action_count": decisions, "accepted_action_count": accepted_actions, "game_errors": session.shift.errors,
		"practice_confirmations": practice_confirmations, "practice_confirm_score_delta": confirm_score_delta,
		"practice_confirm_receipt_delta": confirm_receipt_delta,
		"confirmation_offered": target_confirmation_offered if target_turn >= 0 else confirmation_offered,
		"confirm_action_accepted": confirm_action_accepted, "confirm_score_delta": confirm_score_delta,
		"confirm_receipt_delta": confirm_receipt_delta, "earned_game_points": session.score, "reason_code": reason_code}

func _desk_action(session, memory: Dictionary, policy: String, prior_pairs: Array,
		target_turn: int, trial_pair: Vector2i, legal_ids: Array) -> String:
	var line := str(session.line())
	var snapshot: Dictionary = session.shift.board_snapshot()
	var turn := int(snapshot.get("turn", 0))
	var desired := Vector2i(-1, -1)
	if line.begins_with("Rig the shot"):
		desired = _rig_pair_from_public_line(line)
	elif policy == "scripted":
		desired = _script_pair_from_public_task(turn, line, snapshot.get("station_options", {}))
	elif target_turn >= 0 and turn == target_turn:
		desired = trial_pair
	elif policy == "learned" and turn >= 0 and turn < prior_pairs.size():
		desired = prior_pairs[turn]
	if desired.x < 0 or desired.y < 0: return "wait"
	var seat := 0 if not bool(memory.ready[0]) else 1
	var target := desired.x if seat == 0 else desired.y
	var current := int(memory.cursor[seat])
	if current != target:
		var right_distance := posmod(target - current, 3)
		var left_distance := posmod(current - target, 3)
		var clockwise := right_distance <= left_distance
		var button := ("right" if clockwise else "left") if seat == 0 else ("other-right" if clockwise else "other-left")
		return button if button in legal_ids else "wait"
	var lock := "lock-a" if seat == 0 else "lock-b"
	return lock if lock in legal_ids else "wait"

func _script_pair_from_public_task(turn: int, line: String, options_value: Variant) -> Vector2i:
	if not options_value is Dictionary: return Vector2i(-1, -1)
	var options: Dictionary = options_value
	var a: Array = options.get("a", [])
	var b: Array = options.get("b", [])
	var lower := line.to_lower()
	if lower.contains("try amber on a copy"):
		return Vector2i(_find_option(a, "R18"), _find_option(b, "Amber"))
	if lower.contains("controller check failed"):
		var ai := _find_option(a, "Discard")
		var excluded := str(a[ai]).get_slice(" ", 1) if ai >= 0 else ""
		return Vector2i(ai, _find_keep_other(b, excluded))
	if lower.contains("close paper bay"):
		return Vector2i(_find_option(a, "Restore"), _find_option(b, "Blue"))
	return Vector2i(-1, -1)

func _confirm_visible_fixture(session, source: String) -> Dictionary:
	## Small adapter from one displayed fixture request to the existing ordinary
	## practice button. It never reads the graph or invokes an internal callback.
	var snapshot: Dictionary = session.shift.board_snapshot()
	var legal_ids := _legal_ids(session)
	var visible_request: Variant = snapshot.get("practice_cue", {})
	if not bool(snapshot.get("waiting", false)) or not visible_request is Dictionary \
		or visible_request.is_empty() or "practice-cue" not in legal_ids:
		return {"offered": false, "accepted": false, "score_delta": 0, "receipt_delta": 0}
	var before_score: int = session.score
	var before_receipts: int = session.shift.stage_receipts.size()
	var accepted: bool = session.handle("practice-cue", source)
	if session.blocked(): _drain(session)
	return {"offered": true, "accepted": accepted, "score_delta": session.score - before_score,
		"receipt_delta": session.shift.stage_receipts.size() - before_receipts}

func _rig_pair_from_public_line(line: String) -> Vector2i:
	var lower := line.to_lower()
	var owl_start := lower.find("owl ")
	var bear_start := lower.find(", bear ")
	if owl_start < 0 or bear_start < 0: return Vector2i(-1, -1)
	var owl_label := line.substr(owl_start + 4, bear_start - (owl_start + 4)).strip_edges()
	var bear_label := line.substr(bear_start + 7).trim_suffix(".").strip_edges()
	return Vector2i(_rig_index(owl_label), _rig_index(bear_label))

func _rig_index(label: String) -> int:
	var lower := label.to_lower()
	if lower == "wide": return 0
	if lower == "portrait": return 1
	if lower == "macro": return 2
	return -1

func _find_option(options: Array, token: String) -> int:
	for i in options.size():
		if str(options[i]).to_lower().contains(token.to_lower()): return i
	return -1

func _find_keep_other(options: Array, excluded: String) -> int:
	for i in options.size():
		var label := str(options[i])
		if label.to_lower().begins_with("keep ") and not label.contains(excluded): return i
	return -1

func _sync_public_memory(session, memory: Dictionary) -> void:
	var line := str(session.line())
	var turn := int(session.shift.board_snapshot().get("turn", 0))
	if turn != int(memory.turn) or line != str(memory.line):
		memory.cursor = [0, 0]
		memory.ready = [false, false]
		memory.turn = turn
		memory.line = line

func _update_memory(session, memory: Dictionary, action_id: String) -> void:
	if action_id in ["left", "right"]:
		memory.cursor[0] = posmod(int(memory.cursor[0]) + (1 if action_id == "right" else -1), 3)
		memory.ready[0] = false
	elif action_id in ["other-left", "other-right"]:
		memory.cursor[1] = posmod(int(memory.cursor[1]) + (1 if action_id == "other-right" else -1), 3)
		memory.ready[1] = false
	elif action_id == "lock-a": memory.ready[0] = not bool(memory.ready[0])
	elif action_id == "lock-b": memory.ready[1] = not bool(memory.ready[1])

func _random_action(legal_ids: Array, rng_value: Variant, scene: String) -> String:
	if legal_ids.is_empty(): return "wait"
	if rng_value == null:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		rng_value = rng
	var index := int(rng_value.randi_range(0, legal_ids.size() - 1))
	return str(legal_ids[index])

func _legal_ids(session) -> Array:
	var ids: Array = []
	for choice in session.choices():
		if choice is Array and not choice.is_empty(): ids.append(str(choice[0]))
	return ids

func _drain(session) -> void:
	var ticks := 0
	while session.blocked() and ticks < 40:
		session.advance(0.12)
		ticks += 1

func _complete_count(policy: String) -> int:
	var count := 0
	for row in evaluation_rows:
		if str(row.get("policy", "")) == policy and bool(row.get("complete", false)): count += 1
	return count

func _heldout_is_separate() -> bool:
	for seed_number in range(TEST_BASE, TEST_BASE + TEST_COUNT):
		if seed_number >= TRAIN_BASE and seed_number < TRAIN_BASE + 27: return false
	return true

func _confirmation_total() -> int:
	var total := 0
	for row in evaluation_rows:
		if str(row.get("policy", "")) == "learned": total += int(row.get("practice_confirmations", 0))
	return total

func _confirmations_are_rewardless() -> bool:
	for row in training_rows:
		if bool(row.get("confirm_action_accepted", false)) and (int(row.get("confirm_score_delta", 0)) != 0 or int(row.get("confirm_receipt_delta", 0)) != 0): return false
	for row in evaluation_rows:
		if str(row.get("policy", "")) == "learned" and (int(row.get("practice_confirm_score_delta", 0)) != 0 or int(row.get("practice_confirm_receipt_delta", 0)) != 0): return false
	return true

func _pair_slots() -> Array:
	var out: Array = []
	for pair in learned_pairs: out.append([pair.x, pair.y])
	return out

func _report() -> Dictionary:
	var policies := {}
	for policy in ["scripted", "learned", "random"]:
		var rows: Array = evaluation_rows.filter(func(row): return str(row.get("policy", "")) == policy)
		var complete := 0
		var errors := 0
		var confirms := 0
		var points := 0
		for row in rows:
			if bool(row.get("complete", false)): complete += 1
			errors += int(row.get("game_errors", 0))
			confirms += int(row.get("practice_confirmations", 0))
			points += int(row.get("earned_game_points", 0))
		policies[policy] = {"complete": complete, "total": rows.size(), "game_errors": errors,
			"practice_confirmations": confirms, "earned_game_points": points}
	return {"schema": "wc-desk-policy-study/1", "environment": "actual Session/Shift local rehearsal with legal public actions",
		"fixture": "approved synthetic/offline game fixture; no external workspace", "seed_split": {
			"training_probe_seeds": [TRAIN_BASE, TRAIN_BASE + 26], "heldout_seeds": [TEST_BASE, TEST_BASE + TEST_COUNT - 1]},
		"training_method": "For each public task turn, enumerate the 3×3 legal button-slot pairs in fresh actual Sessions. The public practice-cue choice becoming available is the only positive label. A 27-entry numeric reward table selects the best pair; held-out labels are never queried during training.",
		"learned_workstation_pairs_numeric_slots": _pair_slots(), "learned_policy_size": 27,
		"training_probe_count": training_rows.size(), "training_public_confirmations": _training_positive_count(),
		"heldout_policy_results": policies, "checks": checks, "failures": failures,
		"positional_perturbation": {"performed": false,
			"reason": "The supported public rehearsal API has no workstation-option order override.",
			"limitation": "The numeric slot policy is validated only against the existing displayed option order and may not transfer to a reordered display."},
		"practice_confirmation": "Adapter invokes only the visible ordinary practice-confirmation button. It does not call an internal handler directly; each accepted confirmation is checked for zero Session score and zero stage receipt delta.",
		"replay_verification": replay_verification,
		"limits": ["Scripted rig matching follows the visible two-seat prompt; learned reward-table policy is for workstation slot pairs.",
			"All measurements are synthetic local game rehearsals and make no real PB-01, browser, workspace, approval, or human-acceptance claim.",
			"The local synthetic fixture is used only through the game UI; no fixture payload is included in evidence."],
		"fixture_source_dependency": "Optional dependency: approved local PB-01 synthetic/offline fixture generator. Without it, the in-game portable fixture fallback is used."}

func _training_positive_count() -> int:
	var n := 0
	for row in training_rows:
		if bool(row.get("public_confirmation_offered", false)): n += 1
	return n

func write_evidence() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	_write_json(output_dir.path_join("numeric-q-table.json"), {"schema": "wc-desk-q/1", "task_pair_values": learned_q})
	_write_json(output_dir.path_join("training-probes.json"), {"rows": training_rows})
	_write_json(output_dir.path_join("heldout-results.json"), {"rows": evaluation_rows})
	var csv := FileAccess.open(output_dir.path_join("summary.csv"), FileAccess.WRITE)
	if csv:
		csv.store_line("seed,policy,complete,completed_tasks,legal_action_count,accepted_action_count,game_errors,practice_confirmations,practice_confirm_score_delta,practice_confirm_receipt_delta,earned_game_points,reason_code")
		for row in evaluation_rows:
			csv.store_line(",".join([str(row.get("seed", "")), str(row.get("policy", "")), str(row.get("complete", false)),
				str(row.get("completed_tasks", 0)), str(row.get("legal_action_count", 0)), str(row.get("accepted_action_count", 0)),
				str(row.get("game_errors", 0)), str(row.get("practice_confirmations", 0)), str(row.get("practice_confirm_score_delta", 0)),
				str(row.get("practice_confirm_receipt_delta", 0)), str(row.get("earned_game_points", 0)), str(row.get("reason_code", ""))]))
		csv.close()

func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("write_failed")
		return
	file.store_string(JSON.stringify(value, "\t") + "\n")
	file.close()
