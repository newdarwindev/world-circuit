extends SceneTree
## Synthetic-only transition regression and held-out partner policy study.
const Policy = preload("res://floor/companion_policy.gd")
const TASKS := ["deadline", "hidden_label", "transfer", "recovery", "visible_revision", "duplicate"]
const TRAIN_EPISODES := 2400
const EVAL_SEEDS := 240
var failures: Array[String] = []
var regressions: Array[Dictionary] = []
var train_curve: Array[Dictionary] = []
var metrics: Dictionary = {}
var q_table: Dictionary = {}
var evaluation_rows: Array[Dictionary] = []
var out_dir := ""

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var oi := args.find("--out")
	if oi >= 0 and oi + 1 < args.size(): out_dir = args[oi + 1]
	else: out_dir = ProjectSettings.globalize_path("res://../../research/meeting")
	test_transitions()
	train_policy()
	run_evaluation()
	var report := {"schema":"wc-companion-study/1", "synthetic_only":true,
		"training_episodes":TRAIN_EPISODES, "evaluation_seeds":EVAL_SEEDS,
		"tasks":TASKS, "training_seed_range":[10000,10000+TRAIN_EPISODES-1],
		"held_out_seed_range":[900000,900000+EVAL_SEEDS-1], "failures":failures,
		"regressions":regressions, "metrics":metrics,
		"human_acceptance_tested":false, "release_gate_waived":false}
	write_artifacts(report)
	test_frozen_artifact_load()
	report.failures = failures
	report.regressions = regressions
	_write_json(out_dir.path_join("companion-report.json"),report)
	print("COMPANION_STUDY ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func check(name: String, ok: bool, detail: Dictionary = {}) -> void:
	if not ok: failures.append(name)
	else: regressions.append({"case":name,"passed":true,"detail":detail})

func test_transitions() -> void:
	var p := Policy.new(1)
	var obs := p.start_episode(101,"hidden_label")
	check("observation_has_schema", obs.schema == Policy.SCHEMA)
	check("observation_hides_label", not obs.has("hidden_label") and not str(obs.visible_facts.label).length())
	check("offered_actions_are_discrete", obs.offered_actions == Policy.ACTIONS)
	var start := JSON.stringify(obs)
	p.step("submit")
	check("premature_submit_rejected", p.finished and p.result == "false_completion" and p.reward == -1.0)
	p.start_episode(101,"hidden_label")
	check("seed_replay_starts_identically", JSON.stringify(p.observe()) == start)
	var d := Policy.new(2)
	d.start_episode(202,"duplicate")
	d.step("submit")
	check("duplicate_cannot_award", d.result == "duplicate" and d.reward <= 0.0)
	var deadline := Policy.new(3)
	deadline.start_episode(303,"deadline")
	for i in 7: deadline.step("wait")
	check("seeded_deadline_terminates", deadline.finished and deadline.result == "deadline")
	var revision := Policy.new(4)
	revision.start_episode(404,"visible_revision")
	revision.step("request"); revision.step("inspect"); revision.step("point")
	check("old_revision_blocks_completion", not revision.finished and revision.state.revision != revision.target_revision)
	revision.step("recover")
	check("recovery_restores_confirmed_revision", revision.state.revision == revision.target_revision)
	var transfer := Policy.new(5)
	transfer.start_episode(505,"transfer")
	transfer.step("request"); transfer.step("point")
	check("transfer_requires_request_then_point", transfer.state.owner == 1 and transfer.state.held_object == "receiver")
	var recovery := Policy.new(6)
	recovery.start_episode(606,"recovery")
	recovery.step("request"); recovery.step("point")
	check("interrupted_transfer_stays_blocked", recovery.state.owner == 0)
	recovery.step("recover"); recovery.step("request"); recovery.step("inspect"); recovery.step("point")
	check("explicit_recovery_then_transfer", recovery.state.owner == 1 and recovery.state.visible_facts.recovered)

func train_policy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 731991
	var alpha := 0.32
	var gamma := 0.86
	var epsilon := 0.22
	for episode in TRAIN_EPISODES:
		var task: String = TASKS[episode % TASKS.size()]
		var p := Policy.new()
		p.start_episode(10000+episode, task)
		var steps := 0
		while not p.finished and steps < 12:
			var obs := p.observe()
			var key := Policy.key_for_observation(obs)
			if not q_table.has(key): q_table[key] = {}
			var choices: Array = obs.offered_actions
			var action: String
			if rng.randf() < epsilon:
				action = str(choices[rng.randi_range(0,choices.size()-1)])
			else:
				action = best_action(choices, q_table[key])
			var old_value := float(q_table[key].get(action,0.0))
			p.step(action)
			var next_key := Policy.key_for_observation(p.observe())
			var next_value := 0.0
			if not p.finished:
				if not q_table.has(next_key): q_table[next_key] = {}
				next_value = max_action_value(p.observe().offered_actions, q_table[next_key])
			var reward_step := -0.045
			if p.finished: reward_step += p.reward if p.result != "deadline" else -0.55
			q_table[key][action] = old_value + alpha*(reward_step + gamma*next_value-old_value)
			steps += 1
		epsilon = maxf(0.04, epsilon*0.999)
		if episode % 200 == 199:
			train_curve.append({"episode":episode+1,"q_states":q_table.size(),"epsilon":epsilon})

func best_action(actions: Array, values: Dictionary) -> String:
	var best := str(actions[0]); var best_value := -INF
	for action in actions:
		var value := float(values.get(action,0.0))
		if value > best_value: best_value=value; best=str(action)
	return best

func max_action_value(actions: Array, values: Dictionary) -> float:
	var result := -INF
	for action in actions: result=maxf(result,float(values.get(action,0.0)))
	return result

func run_episode(seed_number: int, task: String, mode: String) -> Dictionary:
	var p := Policy.new(seed_number ^ 0x5a17)
	p.start_episode(seed_number,task)
	var steps := 0
	while not p.finished and steps < 12:
		var action := p.choose(mode,q_table)
		p.step(action)
		steps += 1
	if not p.finished:
		p.finished = true; p.result = "turn_cap"
	return {"seed":seed_number,"task":task,"mode":mode,"result":p.result,"reward":p.reward,
		"steps":steps,"recovered":p.state.visible_facts.recovered,"trace":p.trace.duplicate(true)}

func run_evaluation() -> void:
	var rows: Array[Dictionary] = []
	var aggregates := {}
	var shift_rows := {}
	for mode in ["random","script","learned"]:
		aggregates[mode] = {"episodes":0,"verified":0,"false_completions":0,"duplicates":0,
			"deadlines":0,"steps":0,"recovered_success":0,"recovery_opportunities":0,"returns":0.0}
	for i in EVAL_SEEDS:
		var seed_number := 900000+i
		for task in TASKS:
			for mode in ["random","script","learned"]:
				var row := run_episode(seed_number,task,mode)
				rows.append(row)
				var shift_key := "%s:%d" % [mode,seed_number]
				if not shift_rows.has(shift_key): shift_rows[shift_key] = {"mode":mode,"seed":seed_number,"tasks":{}}
				shift_rows[shift_key].tasks[task] = row.result
				var a: Dictionary = aggregates[mode]
				a.episodes += 1; a.steps += row.steps; a.returns += row.reward
				if row.result == "verified": a.verified += 1
				if row.result == "false_completion": a.false_completions += 1
				if row.result == "duplicate": a.duplicates += 1
				if row.result == "deadline": a.deadlines += 1
				if task == "recovery":
					a.recovery_opportunities += 1
					if row.result == "verified" and row.recovered: a.recovered_success += 1
	for mode in ["random","script","learned"]:
		var complete := 0
		for shift in shift_rows.values():
			if shift.mode != mode: continue
			var complete_tasks := true
			for task in TASKS:
				var expected := "duplicate" if task == "duplicate" else "verified"
				if str(shift.tasks.get(task,"missing")) != expected: complete_tasks = false
			if complete_tasks: complete += 1
		aggregates[mode]["complete_shifts"] = complete
		aggregates[mode]["held_out_shifts"] = EVAL_SEEDS
	metrics = aggregates
	evaluation_rows = rows
	for mode in ["script","learned"]:
		var a: Dictionary = aggregates[mode]
		var baseline: Dictionary = aggregates["script"]
		check("%s_no_more_false_completions_than_script" % mode, a.false_completions <= baseline.false_completions,
			{"mode":mode,"false_completions":a.false_completions,"script":baseline.false_completions})
	check("learned_recovers_more_than_script", aggregates.learned.recovered_success > aggregates.script.recovered_success,
		{"learned":aggregates.learned.recovered_success,"script":aggregates.script.recovered_success})
	check("learned_completes_more_shifts_than_script", aggregates.learned.complete_shifts > aggregates.script.complete_shifts,
		{"learned":aggregates.learned.complete_shifts,"script":aggregates.script.complete_shifts})
	check("all_modes_same_seed_budget", rows.size() == EVAL_SEEDS*TASKS.size()*3)
	var frozen_diffs := 0
	for seed_number in [900003,900017,900211]:
		for task in TASKS:
			var p := Policy.new(seed_number); p.start_episode(seed_number,task)
			for j in 3:
				var obs := p.observe()
				var direct := p.choose("learned",q_table)
				var ported := Policy.frozen_port_choose(obs,q_table)
				if direct != ported: frozen_diffs += 1
				p.step(direct)
	check("frozen_port_differential_zero", frozen_diffs == 0, {"differences":frozen_diffs})

func write_artifacts(report: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_write_json(out_dir.path_join("companion-q-table.json"),{"schema":"wc-companion-q/1","states":q_table})
	var csv_rows: Array[Dictionary] = []
	for row in evaluation_rows:
		csv_rows.append({"seed":row.seed,"task":row.task,"mode":row.mode,"result":row.result,
			"reward":row.reward,"steps":row.steps,"recovered":row.recovered})
	_write_csv(out_dir.path_join("companion-evaluation.csv"),csv_rows)
	_write_json(out_dir.path_join("companion-replays.json"),{"schema":"wc-companion-replays/1","episodes":evaluation_rows})
	_write_csv(out_dir.path_join("companion-training.csv"),train_curve)

func test_frozen_artifact_load() -> void:
	var port := Policy.new(77)
	var path := out_dir.path_join("companion-q-table.json")
	var loaded := port.load_policy_table(path)
	var differences := 0
	if loaded:
		for seed_number in [900003,900017,900211]:
			for task in TASKS:
				port.start_episode(seed_number,task)
				for j in 3:
					var obs := port.observe()
					var expected := Policy.frozen_port_choose(obs,q_table)
					var got := port.choose("learned")
					if expected != got: differences += 1
					port.step(got)
	check("frozen_artifact_load_parity",loaded and differences == 0,
		{"loaded":loaded,"differences":differences,"states":port.frozen_q_table.size()})

func _write_json(path: String, value: Dictionary) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null: failures.append("write:%s" % path); return
	f.store_string(JSON.stringify(value,"\t")+"\n"); f.close()

func _write_csv(path: String, rows: Array) -> void:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null: failures.append("write:%s" % path); return
	if rows.is_empty(): f.store_string("\n"); f.close(); return
	var keys: Array = rows[0].keys()
	f.store_line(",".join(keys))
	for row in rows:
		var cells: Array[String] = []
		for key in keys:
			var raw := str(row[key]).replace("\"","\"\"")
			cells.append("\"%s\"" % raw)
		f.store_line(",".join(cells))
	f.close()
