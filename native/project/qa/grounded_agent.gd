extends SceneTree
## Headless policy study using the shipped Session/Shift mechanics and public state.
const Session = preload("res://floor/session.gd")
const Coach = preload("res://floor/rehearsal_coach.gd")
const ROUTES := ["pipeline", "camera-checkpoint"]
const POLICIES := ["random", "script", "learned"]
const TRAIN_EPISODES := 600
const EVAL_SEEDS := 120
const MAX_OBSERVATIONS_PER_TURN := 1000
var failures: Array[String] = []
var checks: Array[Dictionary] = []
var q_table: Dictionary = {}
var training_curve: Array[Dictionary] = []
var evaluations: Array[Dictionary] = []
var report_path := ""
var output_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--out")
	if index >= 0 and index + 1 < args.size(): output_dir = args[index + 1]
	else: output_dir = ProjectSettings.globalize_path("res://../../research/meeting/grounded")
	run_transition_checks()
	train()
	run_evaluation()
	check_replay_determinism()
	write_evidence()
	var report := build_report()
	_write_json(output_dir.path_join("report.json"), report)
	print("GROUNDED_AGENT ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func check(name: String, ok: bool, detail: Dictionary = {}) -> void:
	checks.append({"case":name,"passed":ok,"detail":detail})
	if not ok: failures.append(name)

func run_transition_checks() -> void:
	var s = Session.new()
	s.setup("zoo-shift", 701)
	s.shift.start(s, 0)
	var snap: Dictionary = s.shift.board_snapshot()
	check("pipeline_observation_comes_from_shift_snapshot", snap.task == "Hot Potato Pipeline" and snap.has("target") and snap.has("marker") and snap.has("gate"))
	check("pipeline_pass_is_an_offered_command", _choice_has(s, "hand-over"))
	var score_before: int = s.score
	var receipt_before: int = s.shift.stage_receipts.size()
	var rejected: bool = not s.handle("hand-over", "grounded-check")
	check("early_pass_rejected_by_actual_session", rejected and s.shift.errors == 1 and s.score == score_before and s.shift.stage_receipts.size() == receipt_before)
	s.shift.marker = s.shift.target
	var accepted: bool = s.handle("hand-over", "grounded-check")
	check("on_mark_pass_uses_actual_session_reward", accepted and s.shift.stage_receipts.size() == receipt_before + 1 and s.score == score_before + 100)
	check("pass_journaled_by_actual_session", not s.history.is_empty() and s.history.back().source == "grounded-check")
	var score_once: int = s.score
	check("blocked_animation_rejects_duplicate", not s.handle("hand-over", "grounded-check") and s.score == score_once and s.shift.stage_receipts.size() == receipt_before + 1)
	_drain_animation(s)
	var coach := Coach.new()
	s.shift.start(s, 0)
	check("coach_stays_quiet_outside_public_band", coach.hint(s).is_empty())
	s.shift.marker = s.shift.target
	var hint: Dictionary = coach.hint(s)
	check("coach_hints_current_legal_pass_only", hint.get("action_id", "") == "hand-over" and _choice_has(s,"hand-over") and bool(hint.get("requires_player_confirmation",false)))
	check("coach_hint_is_non_mutating_and_current", coach.is_current(s,hint) and s.score == score_once and s.shift.stage_receipts.size() == receipt_before + 1)
	s.shift.marker = 0.0
	check("coach_hint_expires_when_marker_leaves_band", not coach.is_current(s,hint))

	var camera = Session.new()
	camera.setup("zoo-shift", 702)
	camera.shift.recovery_step = 3
	camera.shift.start(camera, 3, true)
	check("camera_checkpoint_uses_public_shift_view", camera.scene == "duel" and camera.shift.board_snapshot().task == "Deadline Duel" and camera.shift.board_snapshot().has("target"))
	check("camera_actions_are_live_choices", _choice_has(camera,"demo-a") and _choice_has(camera,"demo-b"))
	var prior_errors: int = camera.shift.errors
	var wrong_id := "demo-b" if camera.shift.demo_choice == 0 else "demo-a"
	camera.shift.marker = camera.shift.target
	var wrong_ok: bool = not camera.handle(wrong_id,"grounded-check")
	check("camera_wrong_choice_is_real_game_failure", wrong_ok and camera.shift.errors == prior_errors + 1 and camera.shift.stage_receipts.is_empty())

func _choice_has(session, action_id: String) -> bool:
	for choice in session.choices():
		if choice is Array and not choice.is_empty() and str(choice[0]) == action_id: return true
	return false

func train() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 331907
	var epsilon := 0.28
	var alpha := 0.26
	var gamma := 0.88
	for episode in TRAIN_EPISODES:
		var route: String = ROUTES[episode % ROUTES.size()]
		var seed_number := 100000 + episode
		var start_turn := rng.randi_range(0, 3) if route == "pipeline" else rng.randi_range(3, 5)
		var _training_result := run_route(seed_number, route, "learned", q_table, true, epsilon, alpha, gamma, start_turn)
		epsilon = maxf(0.035, epsilon * 0.996)
		if episode % 50 == 49:
			training_curve.append({"episode":episode + 1,"route":route,"epsilon":epsilon,"q_states":q_table.size()})

func run_evaluation() -> void:
	for route in ROUTES:
		var base_seed := 900000 if route == "pipeline" else 950000
		for offset in EVAL_SEEDS:
			var seed_number := base_seed + offset
			for policy_name in POLICIES:
				evaluations.append(run_route(seed_number, route, policy_name, q_table, false, 0.0, 0.0, 0.0))

func check_replay_determinism() -> void:
	var first := run_route(900017,"pipeline","learned",q_table,false,0.0,0.0,0.0)
	var second := run_route(900017,"pipeline","learned",q_table,false,0.0,0.0,0.0)
	check("same_seed_policy_replays_identically", first.complete == second.complete and first.score == second.score \
		and JSON.stringify(first.trace) == JSON.stringify(second.trace))

func run_route(seed_number: int, route: String, policy_name: String, table: Dictionary,
		training: bool, epsilon: float, alpha: float, gamma: float, checkpoint_turn: int = -1) -> Dictionary:
	var session = Session.new()
	session.setup("zoo-shift", seed_number)
	if route == "pipeline":
		session.shift.recovery_step = maxi(0, checkpoint_turn)
		session.shift.start(session, 0, checkpoint_turn > 0)
	else:
		# Start at a real camera-turn checkpoint, using the public resume path.
		session.shift.recovery_step = checkpoint_turn if checkpoint_turn >= 3 else 3
		session.shift.start(session, 3, true)
	var schedule := RandomNumberGenerator.new()
	schedule.seed = seed_number * 97 + (1 if route == "pipeline" else 3)
	var chooser := RandomNumberGenerator.new()
	chooser.seed = seed_number * 193 + 17
	var max_steps := MAX_OBSERVATIONS_PER_TURN * (1 if training else (4 if route == "pipeline" else 3))
	var poll_plan: Array[int] = []
	var latency_plan: Array[int] = []
	for _i in max_steps:
		poll_plan.append(schedule.randi_range(3, 7))
		latency_plan.append(schedule.randi_range(1, 3))
	var prev_marker := -1.0
	var decisions := 0
	var rejected_passes := 0
	var rejected_choices := 0
	var waits := 0
	var traces: Array[Dictionary] = []
	var expected_turns := 1 if training else (4 if route == "pipeline" else 3)
	var start_receipts: int = session.shift.stage_receipts.size()
	while session.scene in ["relay", "duel"] and decisions < max_steps:
		var snapshot: Dictionary = session.shift.board_snapshot()
		var actions := _actions(session, route)
		var key := _state_key(snapshot, route, prev_marker)
		var action_id := _choose(policy_name, route, session, snapshot, actions, key, table, chooser, epsilon)
		var before_turn := int(snapshot.turn)
		var before_errors := int(session.shift.errors)
		var before_receipts: int = session.shift.stage_receipts.size()
		var applied := false
		var reward_step := 0.0
		var terminal := false
		var completed_event := false
		var latency_frames := latency_plan[decisions]
		if action_id == "wait":
			waits += 1
			_advance_frames(session, poll_plan[decisions])
			reward_step = -0.012
		else:
			_advance_frames(session, latency_frames)
			if session.scene in ["relay", "duel"] and _choice_has(session, action_id):
				applied = session.handle(action_id, "grounded-" + policy_name)
				if action_id == "hand-over":
					if session.shift.stage_receipts.size() > before_receipts:
						reward_step = 1.0
						completed_event = true
						_drain_animation(session)
					else:
						reward_step = -1.0
						rejected_passes += 1
				elif action_id in ["demo-a", "demo-b"]:
					if session.shift.stage_receipts.size() > before_receipts:
						reward_step = 1.0
						completed_event = true
						_drain_animation(session)
					else:
						reward_step = -1.0
						rejected_choices += 1
			if action_id == "show-screen" and applied:
				reward_step = -0.08
				_drain_animation(session)
			if not applied and session.shift.errors == before_errors:
				reward_step = -0.02
		if session.shift.errors > before_errors:
			# Use the actual failed pass/choice outcome as the learning penalty.
			reward_step = -1.0
		if session.scene not in ["relay", "duel"] or (training and completed_event):
			terminal = true
			if session.scene == "retry": reward_step -= 2.0
		if training and policy_name == "learned":
			var next_value := 0.0
			if not terminal and session.scene in ["relay", "duel"]:
				var next_snapshot: Dictionary = session.shift.board_snapshot()
				var next_key := _state_key(next_snapshot, route, float(snapshot.marker))
				if not table.has(next_key): table[next_key] = {}
				next_value = _max_value(_actions(session, route), table[next_key])
			if not table.has(key): table[key] = {}
			var old_value := float(table[key].get(action_id, 0.0))
			table[key][action_id] = old_value + alpha * (reward_step + gamma * next_value - old_value)
		traces.append({"decision":decisions,"turn":before_turn,"action":action_id,"latency_frames":latency_frames,
			"marker":snapshot.marker,"target":snapshot.target,"gate":snapshot.gate,"remaining":snapshot.seconds,
			"applied":applied,"reward":reward_step,"error_delta":int(session.shift.errors)-before_errors,
			"receipt_delta":session.shift.stage_receipts.size()-before_receipts,"scene_after":session.scene})
		decisions += 1
		if training and completed_event: break
		if session.scene not in ["relay", "duel"]: break
		if session.shift.turn != before_turn:
			prev_marker = -1.0
		else:
			prev_marker = float(snapshot.marker)
		if session.shift.errors >= 3 or session.shift.seconds <= 0.0:
			terminal = true
			break
		if decisions >= max_steps:
			break
	if training and policy_name == "learned" and session.scene in ["retry", "relay", "duel"] \
		and (session.shift.errors >= 3 or decisions >= max_steps):
		# Penalize a stuck route at the final public state without expanding the state space.
		var last_snapshot: Dictionary = session.shift.board_snapshot()
		var stuck_key := _state_key(last_snapshot, route, prev_marker)
		if not table.has(stuck_key): table[stuck_key] = {}
		var stuck_action := "wait"
		table[stuck_key][stuck_action] = float(table[stuck_key].get(stuck_action, 0.0)) - 0.6
	var completed_turns := int(session.shift.stage_receipts.size() - start_receipts)
	var complete := bool(session.shift.success[0] if route == "pipeline" else session.shift.success[3])
	var stuck_turns := 1 if not complete and (session.scene == "retry" or decisions >= max_steps) else 0
	return {"seed":seed_number,"route":route,"policy":policy_name,"complete":complete,
		"verified_turns":completed_turns,"expected_turns":expected_turns,"score":int(session.score),
		"observations":decisions,"waits":waits,"rejected_passes":rejected_passes,
		"rejected_choices":rejected_choices,"game_errors":int(session.shift.errors),
		"retry_or_stuck":not complete,"stuck_turns":stuck_turns,
		"history_events":session.history.duplicate(true),"trace":traces}

func _actions(session, route: String) -> Array[String]:
	var result: Array[String] = ["wait"]
	for choice in session.choices():
		if not (choice is Array) or choice.is_empty(): continue
		var id := str(choice[0])
		if route == "pipeline" and id in ["hand-over", "show-screen"]: result.append(id)
		elif route == "camera-checkpoint" and id in ["demo-a", "demo-b"]: result.append(id)
	return result

func _choose(policy_name: String, route: String, session, snapshot: Dictionary, actions: Array,
		key: String, table: Dictionary, rng: RandomNumberGenerator, epsilon: float) -> String:
	if policy_name == "random": return str(actions[rng.randi_range(0, actions.size() - 1)])
	if policy_name == "script":
		var distance := absf(float(snapshot.marker) - float(snapshot.target))
		if distance > float(snapshot.gate) * 0.72: return "wait"
		if route == "pipeline": return "hand-over" if "hand-over" in actions else "wait"
		return _script_camera_action(session, actions)
	if policy_name == "learned":
		# Safety mask forbids only actions visibly outside the real scoring band.
		# The Q table learns when to act inside that band.
		var public_distance := absf(float(snapshot.marker) - float(snapshot.target))
		if public_distance > float(snapshot.gate): return "wait"
		if rng.randf() < epsilon: return str(actions[rng.randi_range(0, actions.size() - 1)])
		return _best_action(actions, table.get(key, {}))
	return "wait"

func _script_camera_action(session, actions: Array) -> String:
	# A transparent text-only script may use only the public instruction and labels.
	var instruction := str(session.shift.line(session)).to_lower()
	var wanted := ""
	if "receiving seat" in instruction: wanted = "receiver"
	elif "build label" in instruction: wanted = "r18"
	elif "other animal visible" in instruction: wanted = "motion"
	if wanted.is_empty(): return "wait"
	for choice in session.choices():
		if choice is Array and choice.size() >= 2 and str(choice[1]).to_lower().contains(wanted):
			var action := str(choice[0])
			if action in actions: return action
	return "wait"

func _best_action(actions: Array, values: Dictionary) -> String:
	var best := str(actions[0])
	var highest := -INF
	for action in actions:
		var value := float(values.get(action, 0.0))
		if value > highest: highest = value; best = str(action)
	return best

func _max_value(actions: Array, values: Dictionary) -> float:
	var result := -INF
	for action in actions: result = maxf(result, float(values.get(action, 0.0)))
	return result

func _state_key(snapshot: Dictionary, route: String, previous_marker: float) -> String:
	var gate := maxf(0.02, float(snapshot.get("gate", 0.2)))
	var relative := (float(snapshot.get("marker", 0.0)) - float(snapshot.get("target", 0.5))) / gate
	# Keep pre-window and post-window phases distinct; a narrow clip would merge
	# the initial approach with the scoring gate and teach repeated early misses.
	var distance_bin := clampi(roundi((relative + 5.0) * 2.0), 0, 20)
	var direction := 0
	if previous_marker >= 0.0:
		var change := float(snapshot.marker) - previous_marker
		direction = 1 if change > 0.0004 else -1 if change < -0.0004 else 0
	var time_left := 0 if float(snapshot.get("seconds", 0.0)) < 8.0 else 1
	return "%s|%d|%d|%d|%d" % [route,str(snapshot.get("turn",0)).to_int()%6,distance_bin,direction,time_left]

func _advance_frames(session, frames: int) -> void:
	for _i in frames: session.advance(1.0 / 60.0)

func _drain_animation(session) -> void:
	var count := 0
	while session.blocked() and count < 30:
		session.advance(0.12)
		count += 1

func build_report() -> Dictionary:
	var metrics := {}
	for route in ROUTES:
		metrics[route] = {}
		for policy in POLICIES:
			var rows: Array = evaluations.filter(func(row): return row.route == route and row.policy == policy)
			var total_score := 0
			var verified := 0
			var rejects := 0
			var errors := 0
			var retries := 0
			var stuck_turns := 0
			var decisions := 0
			for row in rows:
				total_score += int(row.score)
				verified += int(row.verified_turns)
				rejects += int(row.rejected_passes) + int(row.rejected_choices)
				errors += int(row.game_errors)
				retries += 1 if row.retry_or_stuck else 0
				stuck_turns += int(row.stuck_turns)
				decisions += int(row.observations)
			metrics[route][policy] = {"episodes":rows.size(),"completed_routes":rows.filter(func(row): return row.complete).size(),
				"verified_turns":verified,"earned_game_points":total_score,"rejected_attempts":rejects,
				"game_errors":errors,"retry_or_stuck_routes":retries,"stuck_turns":stuck_turns,"observations":decisions}
	return {"schema":"wc-grounded-agent-study/1","environment":"actual Session/Shift, headless only",
		"training_episodes":TRAIN_EPISODES,"training_seeds":[100000,100000+TRAIN_EPISODES-1],
		"held_out_seeds":{"pipeline":[900000,900000+EVAL_SEEDS-1],"camera-checkpoint":[950000,950000+EVAL_SEEDS-1]},
		"observation_schema":"public Shift.board_snapshot + Session.choices + visible Shift.line for camera script",
		"poll_schedule":"seeded 3-7 frame waits; accepted command delay seeded 1-3 frames; shared per scenario seed",
		"policies":POLICIES,"metrics":metrics,"q_states":q_table.size(),"checks":checks,
		"failures":failures,"human_acceptance_tested":false,"private_or_external_data":false,
		"release_gate_waived":false}

func write_evidence() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	_write_json(output_dir.path_join("q-table.json"), {"schema":"wc-grounded-q/1","states":q_table})
	_write_json(output_dir.path_join("evaluation-replays.json"), {"schema":"wc-grounded-replays/1","episodes":evaluations})
	_write_csv(output_dir.path_join("evaluation.csv"), evaluations)
	_write_csv(output_dir.path_join("training.csv"), training_curve)

func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: failures.append("write:" + path); return
	file.store_string(JSON.stringify(value, "\t") + "\n")
	file.close()

func _write_csv(path: String, rows: Array) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: failures.append("write:" + path); return
	if rows.is_empty(): file.store_string("\n"); file.close(); return
	var columns := ["seed","route","policy","complete","verified_turns","expected_turns","score","observations","waits","rejected_passes","rejected_choices","game_errors","retry_or_stuck","stuck_turns"]
	file.store_line(",".join(columns))
	for row in rows:
		var values: Array[String] = []
		for column in columns: values.append(str(row.get(column,"")))
		file.store_line(",".join(values))
	file.close()
