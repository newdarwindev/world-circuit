extends SceneTree
## Full-route, game-only agent study through public Session handlers.
const Session = preload("res://floor/session.gd")
const ShiftBoard = preload("res://floor/shift_board.gd")
const POLICIES := ["random", "script", "trained"]
const TRAINING_EPISODES := 500
const EVALUATION_SEEDS := 20
const ROUTE_DECISION_LIMIT := 1400
const MAX_Q_STATES := 50000
var failures: Array[String] = []
var checks: Array[Dictionary] = []
var q_table: Dictionary = {}
var training_log: Array[Dictionary] = []
var evaluation_rows: Array[Dictionary] = []
var output_dir := ""
var rehearsal_mode := false
var learned_deadline_true_count := 0
var learned_deadline_false_count := 0
var demonstration_steps := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	rehearsal_mode = "--rehearsal" in args
	var out_index := args.find("--out")
	output_dir = ProjectSettings.globalize_path("res://../../"+args[out_index + 1]) \
		if out_index >= 0 and out_index + 1 < args.size() else ProjectSettings.globalize_path("res://../../research/meeting/shift_agent")
	run_interface_checks()
	train()
	evaluate()
	check_replay()
	write_evidence()
	var report := make_report()
	_write_json(output_dir.path_join("report.json"), report)
	print("SHIFT_AGENT ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func check(name: String, passed: bool, detail: Dictionary = {}) -> void:
	checks.append({"case":name,"passed":passed,"detail":detail})
	if not passed: failures.append(name)

func run_interface_checks() -> void:
	var s = Session.new()
	s.setup("zoo-shift", 50001)
	check("all_route_starts_through_session_handler", s.handle("all", "shift-agent-check") and s.scene == "relay" and s.shift.full_shift)
	check("offered_actions_are_session_choices", _offered(s, "hand-over") and s.shift.board_snapshot().has("target"))
	var early_ok: bool = s.handle("hand-over", "shift-agent-check")
	check("bad_pipeline_pass_is_real_error", not early_ok and s.shift.errors == 1 and s.score == 0)

	var d = Session.new()
	d.setup("zoo-shift", 50002)
	d.shift.start(d, 3)
	var old_caption: String = d.caption
	var old_turn: int = d.shift.turn
	check("deadline_view_cue_is_offered", _offered(d, "inspect"))
	var inspect_ok: bool = d.handle("inspect", "shift-agent-check")
	check("duel_inspection_keeps_camera_and_score", inspect_ok and d.shift.turn == old_turn and d.caption == old_caption and d.shot == 0 and d.score == 0 and not d.shift.inspection().is_empty(),
		{"choices":_choice_ids(d),"caption_changed":d.caption != old_caption,"shot":d.shot})

	d.shift.start(d, 1)
	d.shift.waiting = true
	d.shift.expected_node = 34
	var waiting_ids := _choice_ids(d)
	check("desk_wait_has_no_session_proof_action", waiting_ids == ["cancel"], {"choices":waiting_ids})
	check_practice_cue_path()

	var sg = Session.new()
	sg.setup("zoo-shift", 50003)
	sg.shift.start(sg, 2)
	var public_line := sg.line()
	check("signal_order_is_public_during_reveal", public_line.begins_with("Watch Fox") and sg.shift.board_snapshot().step_total >= 3)
	sg.shift.sequence_visible = false
	sg.jump("conceal")
	check("signal_pattern_is_hidden_after_pass", sg.shift.board_snapshot().ordered.is_empty() and sg.choices()[0][0] == "receiver")

func check_practice_cue_path() -> void:
	var p = Session.new()
	p.setup("zoo-shift", 50004)
	check("rehearsal_defaults_off", not bool(p.shift.board_snapshot().get("rehearsal_mode",true)))
	p.shift.set_rehearsal_mode(true)
	var started:bool=p.handle("desk-raid","shift-agent-check")
	var rig_line:=str(p.line())
	var rig_a:=_rig_index(rig_line,"Owl")
	var rig_b:=_rig_index(rig_line,"Bear")
	var rig_ok:=started and rig_a>=0 and rig_b>=0 and _drive_desk_controls(p,rig_a,rig_b)
	var options:Dictionary=p.shift.board_snapshot().get("station_options",{})
	var station_targets:=_public_station_targets(str(p.line()),options)
	var station_ok:=rig_ok and int(station_targets.x)>=0 and int(station_targets.y)>=0 \
		and _drive_desk_controls(p,int(station_targets.x),int(station_targets.y))
	var waiting_snapshot:Dictionary=p.shift.board_snapshot()
	var cue:Dictionary=waiting_snapshot.get("practice_cue",{})
	var choice_ok:=station_ok and bool(waiting_snapshot.get("waiting",false)) \
		and _offered(p,"practice-cue") and not cue.is_empty()
	var board=ShiftBoard.new()
	board.state=waiting_snapshot.duplicate(true)
	board.state["scene"]=p.scene
	board.state["line"]=p.line()
	board.state["cast"]=p.cast.duplicate()
	var board_model:Dictionary=board.view_model()
	var visible_ok:bool=bool(board_model.get("rehearsal_mode",false)) \
		and board_model.get("practice_cue",{}).get("cue",-1)==cue.get("cue",-2)
	var score_before:int=p.score
	var receipts_before:int=p.shift.stage_receipts.size()
	var proof_ok:bool=choice_ok and bool(p.handle("practice-cue","shift-agent-check")) \
		and p.shift.proof_source=="practice" and p.score==score_before \
		and p.shift.stage_receipts.size()==receipts_before \
		and bool(p.flags.get("practice_cue_verified",false))
	check("visible_practice_cue_uses_public_session_action_without_receipt_or_points", proof_ok and visible_ok,
		{"started":started,"rig_ok":rig_ok,"station_ok":station_ok,"choice_ok":choice_ok,
		"board_visible":visible_ok,"line":p.line(),"options":options,"cue":cue,"score_before":score_before,"score_after":p.score,
		"receipts_before":receipts_before,"receipts_after":p.shift.stage_receipts.size()})
	board.free()

func _drive_desk_controls(session, a_target:int, b_target:int) -> bool:
	for seat in 2:
		var cursor_index:=seat
		var target:=a_target if seat==0 else b_target
		var actions:Array=["left","right"] if seat==0 else ["other-left","other-right"]
		while int(session.shift.cursor[cursor_index])!=target:
			var current:=int(session.shift.cursor[cursor_index])
			var clockwise:=posmod(target-current,3)==1
			var action_id:String=actions[1] if clockwise else actions[0]
			if not _offered(session,action_id) or not session.handle(action_id,"shift-agent-check"):return false
		var lock_id:="lock-a" if seat==0 else "lock-b"
		if not _offered(session,lock_id) or not session.handle(lock_id,"shift-agent-check"):return false
	return true

func _public_station_targets(line:String, options:Dictionary) -> Vector2i:
	var a_options:Array=options.get("a",[])
	var b_options:Array=options.get("b",[])
	var a_target:=-1
	var b_target:=-1
	var lower:=line.to_lower()
	if lower.contains("try amber on a copy"):
		a_target=_visible_option(a_options,"R18")
		b_target=_visible_option(b_options,"Amber")
	elif lower.contains("controller check failed"):
		a_target=_visible_option(a_options,"Discard")
		if a_target>=0:b_target=_visible_keep_option(b_options,str(a_options[a_target]).get_slice(" ",1))
	elif lower.contains("close paper bay"):
		a_target=_visible_option(a_options,"Restore")
		b_target=_visible_option(b_options,"Blue")
	return Vector2i(a_target,b_target)

func _choice_ids(session) -> Array[String]:
	var ids: Array[String] = []
	for choice in session.choices():
		if choice is Array and not choice.is_empty(): ids.append(str(choice[0]))
	return ids

func _offered(session, id: String) -> bool:
	return id in _choice_ids(session)

func train() -> void:
	var epsilon := 0.32
	var alpha := 0.24
	var gamma := 0.86
	for episode in TRAINING_EPISODES:
		var seed_number := 120000 + episode
		var curriculum_track := episode % 4 if rehearsal_mode else -1
		var public_demo_steps:=0
		if rehearsal_mode:
			var demo_row := run_route(seed_number,"script",false,0.0,0.0,0.0,curriculum_track,true)
			public_demo_steps=int(demo_row.get("decisions",0))
			for demo_action in demo_row.get("actions",[]):
				var demo_key:=str(demo_action.get("state_key",""))
				var demo_choice:=str(demo_action.get("action",""))
				if demo_key.is_empty() or demo_choice.is_empty():continue
				if not q_table.has(demo_key):q_table[demo_key]={}
				q_table[demo_key][demo_choice]=maxf(float(q_table[demo_key].get(demo_choice,0.0)),0.45)
				demonstration_steps+=1
			for truth in demo_row.get("public_truths",[]):
				if str(truth)=="true":learned_deadline_true_count+=1
				elif str(truth)=="false":learned_deadline_false_count+=1
		var row := run_route(seed_number, "trained", true, epsilon, alpha, gamma, curriculum_track)
		if rehearsal_mode:
			for truth in row.get("public_truths",[]):
				if str(truth)=="true":learned_deadline_true_count+=1
				elif str(truth)=="false":learned_deadline_false_count+=1
		training_log.append({"episode":episode + 1,"seed":seed_number,"epsilon":epsilon,
			"isolated_start_contest":curriculum_track,
			"public_demo_steps":public_demo_steps,
			"route_complete":row.get("complete",false),"track":row.get("furthest_track",0),
			"verified_events":row.get("verified_events",0),"blocked":row.get("blocker",""),"q_states":q_table.size()})
		epsilon = maxf(0.045, epsilon * 0.994)
		if q_table.size() >= MAX_Q_STATES: break

func evaluate() -> void:
	for seed_offset in EVALUATION_SEEDS:
		var seed_number := 880000 + seed_offset
		for policy in POLICIES:
			evaluation_rows.append(run_route(seed_number, policy, false, 0.0, 0.0, 0.0))
	if rehearsal_mode:
		var script_rows:Array=evaluation_rows.filter(func(row):return str(row.get("policy",""))=="script")
		var trained_rows:Array=evaluation_rows.filter(func(row):return str(row.get("policy",""))=="trained")
		check("public_script_completes_all_four_contests_on_heldout_routes",
			script_rows.size()==EVALUATION_SEEDS and script_rows.all(func(row):return bool(row.get("complete",false))))
		check("demonstration_initialized_q_reaches_signal_jam_on_heldout_routes",
			trained_rows.size()==EVALUATION_SEEDS and trained_rows.all(func(row):return int(row.get("furthest_track",-1))>=2))
		check("demonstration_initialized_q_reaches_deadline_duel_in_heldout_sample",
			trained_rows.any(func(row):return int(row.get("furthest_track",-1))==3))

func run_route(seed_number: int, policy: String, training: bool,
		epsilon: float, alpha: float, gamma: float, start_track: int = -1,
		include_transition_demo: bool = false) -> Dictionary:
	var session = Session.new()
	session.setup("zoo-shift", seed_number)
	if rehearsal_mode: session.shift.set_rehearsal_mode(true)
	# Training may start at one isolated contest; held-out evaluation always starts a full route.
	var start_action:String="all" if start_track<0 else ["pipeline","desk-raid","signal","deadline"][start_track]
	if not session.handle(start_action, "shift-agent-" + policy):
		return _result(session, seed_number, policy, false, 0, "start-rejected", [], {})
	var chooser := RandomNumberGenerator.new()
	chooser.seed = seed_number * 317 + (51001 if training else 61003)
	var clock := RandomNumberGenerator.new()
	clock.seed = seed_number * 911 + 701
	var memory := _new_memory()
	var traces: Array[Dictionary] = []
	var decisions := 0
	var score_before := 0
	var errors_before := 0
	var verified_events := 0
	var failed_actions := 0
	var practice_cue_actions := 0
	var rewards := 0.0
	var blocker := ""
	var furthest_track := int(session.shift.track)
	var max_decisions := ROUTE_DECISION_LIMIT
	var last_scene := ""
	var last_turn := -1
	while decisions < max_decisions and session.scene not in ["shift-end", "stopped", "shift"]:
		_sync_memory(session, memory)
		furthest_track = maxi(furthest_track, int(session.shift.track))
		if session.scene == "raid" and bool(session.shift.board_snapshot().get("waiting",false)) \
			and not (rehearsal_mode and _offered(session,"practice-cue")):
			blocker = "desk-source-proof-not-offered-by-session"
			break
		var observation := _observe(session, memory)
		var action_set: Array = observation.action_set
		var state_key := _state_key(observation, memory)
		var action_id := _choose(policy, observation, memory, action_set, state_key, chooser, epsilon)
		var before_score: int = session.score
		var before_errors: int = session.shift.errors
		var before_receipts: int = session.shift.stage_receipts.size()
		var before_line: String = session.line()
		var before_scene: String = session.scene
		var before_turn: int = session.shift.turn
		var accepted := false
		var reward := 0.0
		var delta_frames := clock.randi_range(3, 7)
		if action_id == "wait":
			for _frame in delta_frames: session.advance(1.0 / 60.0)
			reward -= 0.01
		else:
			accepted = session.handle(action_id, "shift-agent-" + policy)
			# Discourage no-progress inputs so Q learning cannot prefer animation loops.
			reward -= 0.06
			if action_id=="practice-cue" and accepted:
				practice_cue_actions += 1
				reward += 0.25 # algorithmic progress shaping; the game adds no score or receipt
			if accepted or action_id in ["left","right","other-left","other-right","lock-a","lock-b","stamp","withhold"]:
				_remember_action(session, memory, action_id, accepted)
			if session.blocked(): _drain(session)
			if session.shift.errors > before_errors: failed_actions += 1
		var after_snapshot: Dictionary = session.shift.board_snapshot()
		if session.shift.stage_receipts.size() > before_receipts:
			verified_events += session.shift.stage_receipts.size() - before_receipts
			reward += float(session.score - before_score) / 100.0
		if session.shift.turn != before_turn or session.scene != before_scene:
			reward += 0.10
		if session.shift.errors > before_errors: reward -= 1.0
		if before_line.begins_with("Rig the shot") and not session.line().begins_with("Rig the shot"):
			reward += 0.20 # actual public Desk Raid phase transition, not route success
		if session.scene == "raid" and bool(after_snapshot.get("waiting",false)): reward += 0.25
		if session.scene == "retry": reward -= 2.0
		if session.scene == "shift" and before_scene != "shift": reward -= 2.0
		if training and policy == "trained":
			var isolated_terminal:bool=start_track>=0 and session.scene=="break" and session.shift.success[start_track]
			var terminal: bool = session.scene in ["retry", "shift-end", "stopped", "shift"] \
				or (session.scene == "raid" and bool(after_snapshot.get("waiting",false))) or isolated_terminal
			var next_value := 0.0
			if not terminal:
				_sync_memory(session, memory)
				var next_observation := _observe(session, memory)
				var next_key := _state_key(next_observation, memory)
				if not q_table.has(next_key): q_table[next_key] = {}
				next_value = _max_q(next_observation.action_set, q_table[next_key])
			if not q_table.has(state_key): q_table[state_key] = {}
			var old_q := float(q_table[state_key].get(action_id, 0.0))
			q_table[state_key][action_id] = old_q + alpha * (reward + gamma * next_value - old_q)
		rewards += reward
		var track_index := ["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"].find(str(observation.snapshot.get("task","")))
		traces.append({"decision":decisions,"state_key":state_key,"track":track_index,"turn":int(observation.snapshot.turn),
			"scene":before_scene,"line":observation.line,"choices":observation.choice_ids,
			"action_set":observation.action_set,
			"observation":{"task":observation.snapshot.get("task",""),"turn":observation.snapshot.get("turn",0),
				"step":observation.snapshot.get("step",0),"step_total":observation.snapshot.get("step_total",0),
				"ordered":observation.snapshot.get("ordered",[]),"seconds":observation.snapshot.get("seconds",0.0),
				"marker":observation.snapshot.get("marker",-1.0),"target":observation.snapshot.get("target",-1.0),
				"gate":observation.snapshot.get("gate",0.0),"waiting":observation.snapshot.get("waiting",false),
				"public_caption":observation.public_caption,"memory_cursor":observation.memory_cursor,
				"memory_ready":observation.memory_ready,"memory_sequence":observation.memory_sequence,
				"memory_truth":observation.memory_truth,"memory_truth_history":observation.memory_truth_history,
				"station_options":observation.snapshot.get("station_options",{}),
				"practice_cue":observation.snapshot.get("practice_cue",{})},
			"action":action_id,"accepted":accepted,"reward":reward,"errors":session.shift.errors,
			"score":session.score,"marker":observation.snapshot.get("marker",-1.0),
			"target":observation.snapshot.get("target",-1.0),"phase":_desk_phase(observation.line),
			"waiting":after_snapshot.get("waiting",false),"after_scene":session.scene})
		decisions += 1
		if session.scene == "retry":
			if session.shift.misses >= 2:
				blocker = "retry-cap-after-game-errors"
				break
		if session.scene == "break":
			if start_track>=0 and session.shift.success[start_track] and not include_transition_demo:
				blocker="isolated-contest-complete"
				break
			if start_track>=0 and session.shift.success[start_track] \
				and include_transition_demo and before_scene=="break" and action_id=="further":
				blocker="isolated-contest-complete"
				break
			last_scene = session.scene
			last_turn = session.shift.turn
		elif session.scene == "shift":
			blocker = "left-full-route"
			break
		if decisions >= max_decisions: blocker = "decision-budget-exhausted"
	var complete: bool = session.scene == "shift-end" and session.shift.success.count(true) == 4
	if complete: blocker = ""
	if blocker.is_empty() and not complete: blocker = "route-ended-before-all-four-contests"
	return _result(session, seed_number, policy, complete, decisions, blocker, traces,
		{"verified_events":verified_events,"failed_actions":failed_actions,"earned_points":session.score,
		"practice_cue_actions":practice_cue_actions,
		"public_truths":_public_truth_history(memory),
		"return":rewards,"furthest_track":furthest_track,"completed_contests":session.shift.success.count(true),
		"receipt_count":session.shift.stage_receipts.size(),"game_errors":session.shift.errors,
		"stuck_turns":1 if not complete else 0,"last_scene":last_scene,"last_turn":last_turn})

func _new_memory() -> Dictionary:
	return {"track":-1,"turn":-1,"phase":"","cursor":[0,0],"ready":[false,false],"station_attempt":0,
		"sequence":[],"truth":"","truth_history":[],"inspected_turn":-1,"last_caption":"","last_action":"",
		"last_public_step":-1}

func _sync_memory(session, memory: Dictionary) -> void:
	var snapshot: Dictionary = session.shift.board_snapshot()
	var track := ["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"].find(str(snapshot.get("task","")))
	var turn := int(snapshot.get("turn",0))
	var line := str(session.line())
	var phase := _desk_phase(line) if session.scene == "raid" else ""
	if track != int(memory.track) or turn != int(memory.turn):
		if session.scene=="duel" and int(memory.turn)>=0 and int(memory.turn)<3 and not str(memory.truth).is_empty():
			memory.truth_history.append(str(memory.truth))
		memory.track = track
		memory.turn = turn
		memory.cursor = [0,0]
		memory.ready = [false,false]
		memory.sequence = []
		memory.truth = ""
		memory.inspected_turn = -1
		memory.last_caption = str(session.caption)
		memory.phase = phase
	elif phase != str(memory.phase):
		if phase == "workstation":
			memory.cursor = [0,0]
			memory.ready = [false,false]
			memory.station_attempt = 0
		memory.phase = phase
	if session.scene == "reveal":
		var shown: Array = session.shift.board_snapshot().ordered
		if shown.size() > 0: memory.sequence = shown.duplicate()
	if session.scene == "duel" and turn < 3 and str(session.caption) != str(memory.last_caption):
		var truth := _public_truth(str(session.caption))
		if not truth.is_empty(): memory.truth = truth
		memory.last_caption = str(session.caption)

func _remember_action(session, memory: Dictionary, action_id: String, accepted: bool) -> void:
	match action_id:
		"left", "right":
			memory.cursor[0] = posmod(int(memory.cursor[0]) + (1 if action_id == "right" else -1), 3)
			memory.ready[0] = false
		"other-left", "other-right":
			memory.cursor[1] = posmod(int(memory.cursor[1]) + (1 if action_id == "other-right" else -1), 3)
			memory.ready[1] = false
		"lock-a": memory.ready[0] = not bool(memory.ready[0])
		"lock-b": memory.ready[1] = not bool(memory.ready[1])
		"inspect": memory.inspected_turn = int(session.shift.turn)
	if session.scene == "raid" and session.line().contains("Match the edit with its result") \
		and (action_id == "lock-a" or action_id == "lock-b") and not accepted:
		memory.ready = [false,false]
		memory.station_attempt = int(memory.station_attempt) + 1
	if session.scene == "duel":
		var current_caption:=str(session.caption)
		if not rehearsal_mode:
			var public_truth := _public_truth(current_caption)
			if not public_truth.is_empty(): memory.truth = public_truth
			memory.last_caption = current_caption
		elif current_caption!=str(memory.last_caption):
			var public_truth := _public_truth(current_caption)
			if not public_truth.is_empty(): memory.truth = public_truth
			memory.last_caption = current_caption
	memory.last_action = action_id

func _observe(session, memory: Dictionary) -> Dictionary:
	var snapshot: Dictionary = session.shift.board_snapshot()
	var choices: Array = session.choices()
	var ids: Array[String] = []
	var labels: Array[String] = []
	for item in choices:
		if item is Array and item.size() >= 2:
			ids.append(str(item[0]));labels.append(str(item[1]))
	var actions: Array[String] = ["wait"]
	for id in ids:
		if session.scene == "duel" and int(session.shift.turn) < 3 and id == "inspect" \
			and int(memory.inspected_turn) == int(session.shift.turn): continue
		actions.append(id)
	return {"snapshot":snapshot,"line":str(session.line()),"choice_ids":ids,"choice_labels":labels,
		"action_set":actions,"scene":session.scene,"public_caption":str(session.caption),
		"memory_cursor":memory.cursor.duplicate(),"memory_ready":memory.ready.duplicate(),
		"memory_sequence":memory.sequence.duplicate(),"memory_truth":memory.truth,
		"memory_truth_history":memory.truth_history.duplicate()}

func _choose(policy: String, observation: Dictionary, memory: Dictionary, action_set: Array,
		key: String, rng: RandomNumberGenerator, epsilon: float) -> String:
	if policy == "random": return str(action_set[rng.randi_range(0,action_set.size()-1)])
	if policy == "script": return _script_action(observation, memory, action_set, rng)
	if policy == "trained":
		if rng.randf() < epsilon: return str(action_set[rng.randi_range(0,action_set.size()-1)])
		return _best_action(action_set, q_table.get(key,{}))
	return "wait"

func _script_action(o: Dictionary, memory: Dictionary, action_set: Array, rng: RandomNumberGenerator) -> String:
	var scene := str(o.scene)
	var line := str(o.line)
	var snapshot: Dictionary = o.snapshot
	if scene == "break": return "further" if "further" in action_set else "wait"
	if scene == "relay":
		var dist := absf(float(snapshot.marker)-float(snapshot.target))
		return "hand-over" if dist <= float(snapshot.gate)*0.72 else "wait"
	if scene == "raid":
		if bool(snapshot.get("waiting",false)):
			return "practice-cue" if rehearsal_mode and "practice-cue" in action_set else "wait"
		if _desk_phase(line) == "workstation":
			var a_target := -1
			var b_target := -1
			if rehearsal_mode:
				# Use only rehearsal-visible options and public objective text.
				var station:Dictionary=snapshot.get("station_options",{})
				var targets:=_public_station_targets(line,station)
				a_target=targets.x;b_target=targets.y
			else:
				# First-study blind sweep remains unchanged and never reads hidden targets.
				var pair := int(memory.station_attempt) % 9
				a_target = int(pair / 3)
				b_target = pair % 3
			if a_target < 0 or b_target < 0: return "wait"
			if int(memory.cursor[0]) != a_target:
				return "right" if posmod(a_target-int(memory.cursor[0]),3)==1 else "left"
			if int(memory.cursor[1]) != b_target:
				return "other-right" if posmod(b_target-int(memory.cursor[1]),3)==1 else "other-left"
			return "lock-a" if not bool(memory.ready[0]) else "lock-b"
		var a_target := _rig_index(line,"Owl")
		var b_target := _rig_index(line,"Bear")
		if a_target < 0 or b_target < 0: return "wait"
		if not bool(memory.ready[0]):
			if int(memory.cursor[0]) != a_target: return "right" if posmod(a_target-int(memory.cursor[0]),3)==1 else "left"
			return "lock-a"
		if not bool(memory.ready[1]):
			if int(memory.cursor[1]) != b_target: return "other-right" if posmod(b_target-int(memory.cursor[1]),3)==1 else "other-left"
			return "lock-b"
		return "wait"
	if scene == "reveal":
		return "hand-over" if o.snapshot.ordered.size() >= int(o.snapshot.step_total) and int(o.snapshot.step_total)>0 else "wait"
	if scene == "conceal": return "receiver" if "receiver" in action_set else "wait"
	if scene == "answer":
		var step := int(o.snapshot.step)
		if step < 0 or step >= memory.sequence.size(): return "wait"
		var symbol := int(memory.sequence[step])
		var candidate := "s%d" % symbol
		return candidate if candidate in action_set else "wait"
	if scene == "duel":
		var turn := int(snapshot.turn)
		if turn < 3:
			if int(memory.inspected_turn) != turn and "inspect" in action_set: return "inspect"
			if not rehearsal_mode:
				if str(memory.truth)=="true":return "stamp"
				if str(memory.truth)=="false":return "withhold"
				return "stamp" if turn%2==0 else "withhold"
			var guess_truth:=str(memory.truth)
			if guess_truth.is_empty():
				var observed_true:int=memory.truth_history.count("true")
				var observed_false:int=memory.truth_history.count("false")
				var training_total:=learned_deadline_true_count+learned_deadline_false_count
				var learned_deck_true:=3 if training_total==0 else clampi(roundi((float(learned_deadline_true_count)+0.5)/float(training_total+1)*6.0),1,5)
				var p_true:float=float(learned_deck_true-observed_true)/float(maxi(1,6-observed_true-observed_false))
				guess_truth="true" if p_true>=0.5 else "false"
			var choice_id:="stamp" if guess_truth=="true" else "withhold"
			if choice_id=="stamp" and absf(float(snapshot.marker)-float(snapshot.target))>float(snapshot.gate):return "wait"
			return choice_id
		var lower := line.to_lower()
		var word := "receiver" if "receiving seat" in lower else "r18" if "build label" in lower else "motion" if "other animal visible" in lower else ""
		for i in o.choice_ids.size():
			if str(o.choice_labels[i]).to_lower().contains(word) and word != "":
				var demo_action:=str(o.choice_ids[i])
				if absf(float(snapshot.marker)-float(snapshot.target))>float(snapshot.gate):return "wait"
				return demo_action
		return "wait"
	if scene == "retry": return "try" if "try" in action_set else "wait"
	return "wait"

func _visible_option(options:Array, token:String) -> int:
	for index in options.size():
		if str(options[index]).to_lower().contains(token.to_lower()): return index
	return -1

func _visible_keep_option(options:Array, excluded:String) -> int:
	for index in options.size():
		var label:=str(options[index])
		if label.to_lower().begins_with("keep ") and not label.contains(excluded): return index
	return -1

func _public_truth_history(memory:Dictionary) -> Array[String]:
	var result:Array[String]=[]
	for truth in memory.get("truth_history",[]):result.append(str(truth))
	if str(memory.get("truth", "")) in ["true","false"]:result.append(str(memory.truth))
	return result

func _rig_index(line: String, name: String) -> int:
	var lower := line.to_lower()
	var n := lower.find(name.to_lower())
	if n < 0: return -1
	var end:=lower.find(",",n)
	if end<0:end=lower.length()
	var actor_segment:=lower.substr(n,end-n)
	for i in ["wide","portrait","macro"].size():
		var rig: String = ["wide","portrait","macro"][i]
		if actor_segment.contains(rig): return i
	return -1

func _public_truth(text: String) -> String:
	var lower := text.to_lower()
	if "edit was applied" in lower or "failed draft was discarded" in lower or "returned to blue" in lower: return "true"
	if "model gate was skipped" in lower or "draft failed its check" in lower or "no staffed test took place" in lower: return "false"
	return ""

func _desk_phase(line: String) -> String:
	if line.begins_with("Rig the shot"): return "rig"
	if line.contains("Match the edit with its result"): return "workstation"
	return ""

func _state_key(o: Dictionary, memory: Dictionary) -> String:
	var snapshot: Dictionary = o.snapshot
	var turn := int(snapshot.get("turn",0))
	var contest := ["Hot Potato Pipeline","Desk Raid","Signal Jam","Deadline Duel"].find(str(snapshot.get("task","")))
	var marker_delta := 0
	if snapshot.has("marker") and snapshot.has("target"):
		var gate := maxf(0.02,float(snapshot.gate))
		marker_delta = clampi(roundi((float(snapshot.marker)-float(snapshot.target))/gate*2.0)+8,0,16)
	var sequence := ",".join(memory.sequence.map(func(x): return str(x)))
	var truth_history := ",".join(memory.truth_history)
	var phase := _desk_phase(str(o.line))
	var station_key := JSON.stringify(snapshot.get("station_options",{}))
	var words := "".join(str(o.line).to_lower().split(" ",false))
	var public_detail:=sequence+"|"+str(memory.truth)+"|"+words+"|"+str(o.public_caption)+"|"+station_key
	if rehearsal_mode:public_detail=sequence+"|"+str(memory.truth)+"|"+truth_history+"|"+words+"|"+str(o.public_caption)+"|"+station_key
	return "%d|%s|%d|%d|%s|%d|%s|%s|%s" % [contest,str(o.scene),turn,
		int(snapshot.get("step",0)),phase,marker_delta,
		"/".join(memory.cursor.map(func(x):return str(x))),
		"/".join(memory.ready.map(func(x):return "1" if x else "0")),
		public_detail]

func _best_action(action_set: Array, values: Dictionary) -> String:
	var best := str(action_set[0])
	var top := -INF
	for action in action_set:
		var value := float(values.get(action,0.0))
		if value > top: top=value;best=str(action)
	return best

func _max_q(action_set: Array, values: Dictionary) -> float:
	var top := -INF
	for action in action_set: top=maxf(top,float(values.get(action,0.0)))
	return top

func _drain(session) -> void:
	var count := 0
	while session.blocked() and count < 30:
		session.advance(0.12)
		count += 1

func _result(session, seed_number: int, policy: String, complete: bool, decisions: int,
		blocker: String, traces: Array, extra: Dictionary) -> Dictionary:
	var base := {"seed":seed_number,"policy":policy,"complete":complete,"decisions":decisions,
		"route_scene":session.scene,"blocker":blocker,"track":session.shift.track,
		"furthest_track":int(extra.get("furthest_track",session.shift.track)),
		"completed_contests":int(extra.get("completed_contests",session.shift.success.count(true))),
		"verified_events":int(extra.get("verified_events",session.shift.stage_receipts.size())),
		"practice_cue_actions":int(extra.get("practice_cue_actions",0)),
		"public_truths":extra.get("public_truths",[]),
		"failed_actions":int(extra.get("failed_actions",0)),"game_errors":int(extra.get("game_errors",session.shift.errors)),
		"earned_points":int(extra.get("earned_points",session.score)),"return":float(extra.get("return",0.0)),
		"stuck_turns":int(extra.get("stuck_turns",1 if not complete else 0)),
		"actions":traces}
	return base

func check_replay() -> void:
	var a := run_route(880021,"random",false,0.0,0.0,0.0)
	var b := run_route(880021,"random",false,0.0,0.0,0.0)
	check("random_policy_seed_replays_same_decisions", bool(a.get("complete",false)) == bool(b.get("complete",false)) and JSON.stringify(a.get("actions",[])) == JSON.stringify(b.get("actions",[])))

func make_report() -> Dictionary:
	var metrics := {}
	for policy in POLICIES:
		var rows: Array = evaluation_rows.filter(func(row):return str(row.get("policy",""))==policy)
		var sum_points := 0
		var sum_events := 0
		var sum_failures := 0
		var sum_stuck := 0
		var sum_practice := 0
		var sum_decisions := 0
		var completed := 0
		var furthest := 0
		var blockers := {}
		var reach_counts:Dictionary={}
		for row in rows:
			sum_points += int(row.get("earned_points",0))
			sum_events += int(row.get("verified_events",0))
			sum_failures += int(row.get("failed_actions",0))
			sum_stuck += int(row.get("stuck_turns",0))
			sum_practice += int(row.get("practice_cue_actions",0))
			sum_decisions += int(row.get("decisions",0))
			if bool(row.get("complete",false)): completed += 1
			furthest = maxi(furthest,int(row.get("furthest_track",0)))
			var code := str(row.get("blocker",""))
			if not blockers.has(code): blockers[code]=0
			blockers[code]+=1
			for contest_index in 4:
				if int(row.get("furthest_track",-1))>=contest_index:
					reach_counts[str(contest_index)]=int(reach_counts.get(str(contest_index),0))+1
		metrics[policy]={"episodes":rows.size(),"complete_routes":completed,"earned_game_points":sum_points,
			"verified_events":sum_events,"failed_actions":sum_failures,"stuck_turns":sum_stuck,
			"accepted_practice_cue_actions":sum_practice,
			"decisions":sum_decisions,"max_contest_index_reached":furthest,"routes_reaching_contest_index":reach_counts,"blocker_counts":blockers}
	return {"schema":"wc-shift-agent-study/2","environment":"actual Session + Shift, headless game-only",
		"lane":"explicit practice rehearsal; no production receipts or points" if rehearsal_mode else "ordinary route; rehearsal off",
		"training_episodes":training_log.size(),"training_seed_range":[120000,120000+training_log.size()-1],
		"curriculum":"125 isolated normal-Session contest starts per contest, each paired with a public scripted demonstration on the same training seed, then an online Q rollout. Demonstrations use only visible prompts, options, markers, and feedback; held-out seeds are untouched." if rehearsal_mode else "ordinary control: 500 full-route Q rollouts, no demonstrations or isolated-contest curriculum.",
		"public_demonstration_steps":demonstration_steps,
		"deadline_public_truth_observations":{"training_true":learned_deadline_true_count,"training_false":learned_deadline_false_count,
			"used_hidden_slips":false},
		"evaluation_seeds":[880000,880000+EVALUATION_SEEDS-1],"policies":POLICIES,
		"observation_contract":{"snapshot":"Shift.board_snapshot()","line":"Session.line()",
			"legal_actions":"Session.choices() IDs plus an explicit wait/no-input action",
			"memory":"only publicly observed Signal Jam symbols and this agent's own accepted Desk Raid cursor inputs",
			"excluded":["Shift.JOBS expected cursor values","Shift.SLIPS truth before feedback","Shift.sequence before it is revealed","Shift.demo_choice","harbor source receipts"]},
		"reward":"actual Session score delta / 100, -1 per actual game error, -0.01 per wait, -0.06 per input, -2 for retry or abandoning the active full route; shaped +0.10 for public turn/scene progress and +0.20 for public Desk transition. In rehearsal only, accepting practice-cue adds +0.25 learner shaping while the game awards no points or receipt.",
		"metrics":metrics,"q_states":q_table.size(),"checks":checks,"failures":failures,
		"synthetic_fixture_lane":{"status":"enabled-local-only" if rehearsal_mode else "disabled-by-default",
			"board_audit":"shift_board.gd exposes option labels during explicit rehearsal and the currently requested local cue/revision/slip at confirmation. The normal route retains the old cancel-only waiting choices.",
		"room_api":"After Session.setup(), call session.shift.set_rehearsal_mode(true) before starting. Session.choices() then exposes practice-cue only while an eligible local cue is visibly displayed; the normal route remains rehearsal-off.",
		"validation":"Session.handle(practice-cue) resolves the displayed cue against the current local graph and from_stean() validator; practice source records no Session score or stage receipt."},
		"reproducible":true,"human_acceptance_tested":false,"external_or_private_data":false,
		"full_route_success_claimed":false}

func write_evidence() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	_write_json(output_dir.path_join("q-table.json"),{"schema":"wc-shift-q/1","states":q_table})
	_write_json(output_dir.path_join("evaluation-replays.json"),{"schema":"wc-shift-replays/1","episodes":evaluation_rows})
	_write_csv(output_dir.path_join("evaluation.csv"),evaluation_rows)
	_write_csv(output_dir.path_join("training.csv"),training_log)

func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null: failures.append("write:"+path);return
	file.store_string(JSON.stringify(value,"\t")+"\n");file.close()

func _write_csv(path: String, rows: Array) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null: failures.append("write:"+path);return
	var cols := ["seed","policy","complete","decisions","route_scene","blocker","track","furthest_track","completed_contests","verified_events","practice_cue_actions","failed_actions","game_errors","earned_points","return","stuck_turns"]
	if not rows.is_empty() and rows[0].has("episode"):
		cols=["episode","seed","isolated_start_contest","public_demo_steps","epsilon","route_complete","track","verified_events","blocked","q_states"]
	file.store_line(",".join(cols))
	for row in rows:
		var values: Array[String] = []
		for col in cols: values.append(str(row.get(col,"")))
		file.store_line(",".join(values))
	file.close()
