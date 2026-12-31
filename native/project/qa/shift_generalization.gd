extends SceneTree
## Factorized imitation study for the public Signal Jam sequence relation.
const Session = preload("res://floor/session.gd")
const TRAIN_FIRST := 130000
const TRAIN_COUNT := 100
const VALID_FIRST := 140000
const VALID_COUNT := 20
const TEST_FIRST := 970000
const TEST_COUNT := 20
const MODEL_CHECKPOINTS := [1,5,10,25,50,100]
const ROUTE_LIMIT := 1800
var examples: Array[Dictionary] = []
var model := {"match_weight":0.0,"bias":0.0}
var validation_rows: Array[Dictionary] = []
var evaluation_rows: Array[Dictionary] = []
var failures: Array[String] = []
var checks: Array[Dictionary] = []
var replay_verification:Dictionary={}
var training_passes := 0
var training_examples := 0
var public_true := 0
var public_false := 0
var deadline_prior_true := 3
var output_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_index := args.find("--out")
	output_dir = ProjectSettings.globalize_path("res://../../"+args[out_index+1]) \
		if out_index>=0 and out_index+1<args.size() else ProjectSettings.globalize_path("res://../../research/meeting/shift_generalization")
	train_deadline_prior()
	for episode in TRAIN_COUNT:
		var seed_number:=TRAIN_FIRST+episode
		var result:=collect_signal_demonstration(seed_number,episode+1)
		if bool(result.get("success",false)):training_passes+=1
		training_examples+=int(result.get("examples",0))
	for checkpoint in MODEL_CHECKPOINTS:
		var checkpoint_model:=fit_model(checkpoint)
		var successes:=0
		for validation_offset in VALID_COUNT:
			var row:=run_signal(VALID_FIRST+validation_offset,checkpoint_model,"learner",false)
			if bool(row.get("success",false)):successes+=1
		validation_rows.append({"episodes":checkpoint,"successes":successes,"total":VALID_COUNT,
			"match_weight":checkpoint_model.match_weight,"bias":checkpoint_model.bias})
	model=fit_model(TRAIN_COUNT)
	for test_offset in TEST_COUNT:
		var seed_number:=TEST_FIRST+test_offset
		evaluation_rows.append(run_full_route(seed_number,model,"learner"))
		evaluation_rows.append(run_full_route(seed_number,model,"public-rule"))
	check("all_training_demonstrations_used_public_signal_reveals",training_passes==TRAIN_COUNT and training_examples>0,
		{"passed_training_signal_routes":training_passes,"examples":training_examples})
	check("factorized_model_is_two_parameter_and_learned",model.has("match_weight") and model.has("bias") and float(model.match_weight)>0.0,
		{"weights":model,"training_episodes":TRAIN_COUNT})
	var learned_rows:=evaluation_rows.filter(func(row):return str(row.get("signal_policy",""))=="learner")
	var rule_rows:=evaluation_rows.filter(func(row):return str(row.get("signal_policy",""))=="public-rule")
	check("learned_signal_policy_replays_full_routes",learned_rows.size()==TEST_COUNT \
		and learned_rows.all(func(row):return bool(row.get("complete",false))))
	var replay_ok:=_check_test_split_and_replay()
	check("fresh_test_cohort_is_disjoint_and_reproducible",replay_ok,replay_verification)
	write_evidence()
	var report:=make_report()
	write_json(output_dir.path_join("report.json"),report)
	print("SHIFT_GENERALIZATION ",JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func check(name:String,passed:bool,detail:Dictionary={}) -> void:
	checks.append({"case":name,"passed":passed,"detail":detail})
	if not passed:failures.append(name)

func train_deadline_prior() -> void:
	## Estimate only from feedback emitted by actual Session handlers in training seeds.
	for offset in TRAIN_COUNT:
		var session=Session.new()
		session.setup("zoo-shift",TRAIN_FIRST+offset)
		if not session.handle("deadline","generalization-train"):continue
		var memory:Dictionary={"turn":-1,"truth":"","truth_history":[],"caption":"","inspected_turn":-1}
		var turns_seen:Dictionary={}
		var decisions:=0
		while decisions<500 and session.scene not in ["break","shift-end","stopped"]:
			_sync_deadline_memory(session,memory)
			if session.scene=="retry":
				if "try" in _choice_ids(session) and session.shift.misses<2:session.handle("try","generalization-train")
				else:break
				decisions+=1
				continue
			var action:=_deadline_action(session,memory,3,"public-rule")
			if action=="wait":session.advance(0.1)
			else:
				var accepted:bool=session.handle(action,"generalization-train")
				if session.blocked():_drain(session)
				if action=="inspect":memory.inspected_turn=int(session.shift.turn)
				var truth:=_parse_public_truth(str(session.caption))
				if not truth.is_empty() and int(memory.turn)<3 and not turns_seen.has(int(memory.turn)):
					turns_seen[int(memory.turn)]=truth
					if truth=="true":public_true+=1
					else:public_false+=1
				# The first public feedback on this turn is enough for the empirical prior.
				if not truth.is_empty():memory.truth=truth
			decisions+=1
	var observed:=public_true+public_false
	deadline_prior_true=3 if observed==0 else clampi(roundi(float(public_true)/float(observed)*6.0),1,5)

func collect_signal_demonstration(seed_number:int,episode_number:int) -> Dictionary:
	var session=Session.new()
	session.setup("zoo-shift",seed_number)
	if not session.handle("signal","signal-demo"):return {"success":false,"examples":0}
	var observed_symbols:Array=[]
	var decision:=0
	var count:=0
	while decision<4200 and session.scene not in ["break","retry","shift-end"]:
		var snapshot:Dictionary=session.shift.board_snapshot()
		match session.scene:
			"reveal":
				var shown:Array=snapshot.get("ordered",[])
				if shown.size()>0:observed_symbols=shown.duplicate()
				if int(snapshot.get("step_total",0))>0 and shown.size()>=int(snapshot.step_total):
					if session.handle("hand-over","signal-demo"):_drain(session)
				else:session.advance(0.1)
			"conceal":session.handle("receiver","signal-demo")
			"answer":
				var step:=int(snapshot.get("step",0))
				if step<0 or step>=observed_symbols.size():break
				var choices:=_choices(session)
				var correct_id:="s%d"%int(observed_symbols[step])
				var offered:=false
				for choice in choices:
					var candidate:=_symbol_from_id(str(choice.id))
					if candidate<0:continue
					var match_feature:=1.0 if candidate==int(observed_symbols[step]) else 0.0
					examples.append({"episode":episode_number,"candidate":candidate,"shown":int(observed_symbols[step]),
						"step":step,"match":match_feature,"label":1 if match_feature>0.5 else 0})
					count+=1
					if str(choice.id)==correct_id:offered=true
				if not offered or not session.handle(correct_id,"signal-demo"):
					break
				if session.blocked():_drain(session)
			"break":break
			_:break
		decision+=1
	return {"success":session.scene=="break" and session.shift.success[2],"examples":count}

func fit_model(episode_limit:int) -> Dictionary:
	## Binary logistic learner over x=[candidate matches public symbol at step, bias].
	var w_match:=0.0
	var bias:=0.0
	var selected:Array[Dictionary]=examples.filter(func(ex):return int(ex.episode)<=episode_limit)
	for epoch in 24:
		for example in selected:
			var x:=float(example.match)
			var y:=float(example.label)
			var z:=clampf(w_match*x+bias,-12.0,12.0)
			var probability:=1.0/(1.0+exp(-z))
			var gradient:=0.18*(y-probability)
			w_match+=gradient*x
			bias+=gradient
	return {"match_weight":w_match,"bias":bias,"features":["candidate_equals_public_symbol_at_step","bias"],
		"episodes":episode_limit,"examples":selected.size()}

func run_signal(seed_number:int,weights:Dictionary,signal_policy:String,record:bool) -> Dictionary:
	var session=Session.new()
	session.setup("zoo-shift",seed_number)
	if not session.handle("signal","signal-validation"):return {"success":false,"actions":[]}
	var memory:Array=[]
	var trace:Array[Dictionary]=[]
	var decisions:=0
	while decisions<4200 and session.scene not in ["break","retry","shift-end"]:
		var snapshot:Dictionary=session.shift.board_snapshot()
		var line:=str(session.line())
		var ids:=_choice_ids(session)
		var action_id:="wait"
		var scores:Dictionary={}
		match session.scene:
			"reveal":
				var shown:Array=snapshot.get("ordered",[])
				if shown.size()>0:memory=shown.duplicate()
				if int(snapshot.get("step_total",0))>0 and shown.size()>=int(snapshot.step_total):action_id="hand-over"
			"conceal":action_id="receiver"
			"answer":
				var step:=int(snapshot.get("step",0))
				if step>=0 and step<memory.size():
					action_id=_signal_choice(ids,memory,step,weights,signal_policy,scores)
			_:break
		var accepted:=false
		if action_id=="wait":session.advance(0.1)
		else:
			accepted=session.handle(action_id,"signal-"+signal_policy)
			if session.blocked():_drain(session)
		if record:
			trace.append({"decision":decisions,"scene":session.scene,"before_scene":line,
				"public_sequence_memory":memory.duplicate(),"step":snapshot.get("step",0),
				"legal_actions":ids,"scores":scores,"action":action_id,"accepted":accepted,
				"errors":session.shift.errors,"score":session.score})
		decisions+=1
	var success:bool=session.scene=="break" and session.shift.success[2]
	return {"seed":seed_number,"success":success,"decisions":decisions,"errors":session.shift.errors,
		"earned_game_points":session.score,"trace":trace}

func _signal_choice(ids:Array,memory:Array,step:int,weights:Dictionary,policy:String,scores:Dictionary) -> String:
	var best_id:=""
	var best_score:=-INF
	for id in ids:
		var candidate:=_symbol_from_id(str(id))
		if candidate<0:continue
		var match_feature:=1.0 if candidate==int(memory[step]) else 0.0
		var score:float
		if policy=="learner":
			score=float(weights.match_weight)*match_feature+float(weights.bias)
		else:
			# Separate comparator: direct public rule, never used by learner inference.
			score=1.0 if match_feature>0.5 else 0.0
		scores[str(id)]={"match_public_symbol":match_feature,"score":score}
		if score>best_score:best_score=score;best_id=str(id)
	return best_id

func run_full_route(seed_number:int,weights:Dictionary,signal_policy:String) -> Dictionary:
	var session=Session.new()
	session.setup("zoo-shift",seed_number)
	session.shift.set_rehearsal_mode(true)
	if not session.handle("all","generalization-"+signal_policy):return {"seed":seed_number,"complete":false,"trace":[]}
	var memory:Dictionary={"track":-1,"turn":-1,"phase":"","cursor":[0,0],"ready":[false,false],
		"signal":[],"truth":"","truth_history":[],"caption":"","inspected_turn":-1,"last_line":""}
	var trace:Array[Dictionary]=[]
	var decisions:=0
	var receipts:=0
	var practice_cues:=0
	var failure_reason:=""
	while decisions<ROUTE_LIMIT and session.scene not in ["shift-end","stopped","shift"]:
		_sync_memory(session,memory)
		var snapshot:Dictionary=session.shift.board_snapshot()
		var line:=str(session.line())
		var choices:=_choices(session)
		var ids:=_choice_ids(session)
		var action_id:=_route_action(session,memory,snapshot,line,choices,weights,signal_policy)
		var before_score:int=session.score
		var before_receipts:int=session.shift.stage_receipts.size()
		var before_scene:String=str(session.scene)
		var accepted:=false
		if action_id=="wait":session.advance(0.1)
		else:
			accepted=session.handle(action_id,"generalization-"+signal_policy)
			if session.blocked():_drain(session)
			_update_memory(session,memory,action_id)
		if session.shift.stage_receipts.size()>before_receipts:
			receipts+=session.shift.stage_receipts.size()-before_receipts
		if action_id=="practice-cue" and accepted:practice_cues+=1
		trace.append({"decision":decisions,"scene":before_scene,"line":line,"observation":_public_snapshot(snapshot,memory),
			"legal_actions":ids,"action":action_id,"accepted":accepted,"score_before":before_score,
			"score_after":session.score,"errors":session.shift.errors,"receipts":session.shift.stage_receipts.size()})
		decisions+=1
		if session.scene=="retry":
			if session.shift.misses>=2:failure_reason="retry-cap-after-game-errors";break
		if session.scene=="shift":failure_reason="left-route-before-completion";break
	if decisions>=ROUTE_LIMIT:failure_reason="decision-budget-exhausted"
	var complete:bool=session.scene=="shift-end" and session.shift.success.count(true)==4
	return {"seed":seed_number,"signal_policy":signal_policy,"complete":complete,"decisions":decisions,
		"failure_reason":"" if complete else failure_reason,"furthest_track":session.shift.track,
		"completed_contests":session.shift.success.count(true),"verified_game_receipts":receipts,
		"practice_cue_calls":practice_cues,"earned_game_points":session.score,"game_errors":session.shift.errors,
		"trace":trace}

func _route_action(session,memory:Dictionary,snapshot:Dictionary,line:String,choices:Array,
		weights:Dictionary,signal_policy:String) -> String:
	var ids:=_choice_ids(session)
	match session.scene:
		"break":return "further" if "further" in ids else "wait"
		"relay":return "hand-over" if absf(float(snapshot.marker)-float(snapshot.target))<=float(snapshot.gate)*0.72 else "wait"
		"raid":
			if bool(snapshot.get("waiting",false)):return "practice-cue" if "practice-cue" in ids else "wait"
			if _desk_phase(line)=="rig":
				var a:=_rig_index(line,"Owl");var b:=_rig_index(line,"Bear")
				if a<0 or b<0:return "wait"
				return _cursor_action(memory,a,b)
			if _desk_phase(line)=="workstation":
				var options:Dictionary=snapshot.get("station_options",{})
				var targets:=_station_targets(line,options)
				if targets.x<0 or targets.y<0:return "wait"
				return _cursor_action(memory,targets.x,targets.y)
			return "wait"
		"reveal":
			var shown:Array=snapshot.get("ordered",[])
			if shown.size()>0:memory.signal=shown.duplicate()
			return "hand-over" if shown.size()>=int(snapshot.get("step_total",0)) and int(snapshot.get("step_total",0))>0 else "wait"
		"conceal":return "receiver" if "receiver" in ids else "wait"
		"answer":
			var step:=int(snapshot.get("step",0))
			return _signal_choice(ids,memory.signal,step,weights,signal_policy,{}) if step>=0 and step<memory.signal.size() else "wait"
		"duel":
			var turn:=int(snapshot.turn)
			if turn<3:
				if int(memory.inspected_turn)!=turn and "inspect" in ids:return "inspect"
				var guess:=str(memory.truth)
				if guess.is_empty():
					var seen_true:int=memory.truth_history.count("true")
					var seen_false:int=memory.truth_history.count("false")
					var p_true:=float(deadline_prior_true-seen_true)/float(maxi(1,6-seen_true-seen_false))
					guess="true" if p_true>=0.5 else "false"
				var id:="stamp" if guess=="true" else "withhold"
				return "wait" if id=="stamp" and absf(float(snapshot.marker)-float(snapshot.target))>float(snapshot.gate) else id
			var lower:=line.to_lower()
			var token:="receiver" if "receiving seat" in lower else "r18" if "build label" in lower else "motion" if "other animal visible" in lower else ""
			for choice in choices:
				if token!="" and str(choice.get("label","")).to_lower().contains(token):
					return "wait" if absf(float(snapshot.marker)-float(snapshot.target))>float(snapshot.gate) else str(choice.get("id",""))
			return "wait"
		"retry":return "try" if "try" in ids else "wait"
	return "wait"

func _cursor_action(memory:Dictionary,a_target:int,b_target:int) -> String:
	for seat in 2:
		var current:=int(memory.cursor[seat])
		var target:=a_target if seat==0 else b_target
		if current!=target:
			var clockwise:=posmod(target-current,3)==1
			return ("right" if clockwise else "left") if seat==0 else ("other-right" if clockwise else "other-left")
		if not bool(memory.ready[seat]):return "lock-a" if seat==0 else "lock-b"
	return "wait"

func _sync_memory(session,memory:Dictionary) -> void:
	var snapshot:Dictionary=session.shift.board_snapshot()
	var track:=int(session.shift.track);var turn:=int(snapshot.get("turn",0))
	var current_line:=str(session.line())
	if track!=int(memory.track) or turn!=int(memory.turn) or (session.scene=="raid" and current_line!=str(memory.last_line)):
		if session.scene=="duel" and int(memory.turn)>=0 and int(memory.turn)<3 and not str(memory.truth).is_empty():memory.truth_history.append(str(memory.truth))
		memory.track=track;memory.turn=turn;memory.phase="";memory.cursor=[0,0];memory.ready=[false,false]
		memory.signal=[];memory.truth="";memory.inspected_turn=-1;memory.caption=str(session.caption)
		if session.scene=="raid":memory.cursor=[0,0];memory.ready=[false,false]
	memory.last_line=current_line
	if session.scene=="duel" and turn<3 and str(session.caption)!=str(memory.caption):
		var truth:=_parse_public_truth(str(session.caption))
		if not truth.is_empty():memory.truth=truth
		memory.caption=str(session.caption)

func _update_memory(session,memory:Dictionary,action_id:String) -> void:
	if action_id in ["left","right"]:memory.cursor[0]=posmod(int(memory.cursor[0])+(1 if action_id=="right" else -1),3);memory.ready[0]=false
	elif action_id in ["other-left","other-right"]:memory.cursor[1]=posmod(int(memory.cursor[1])+(1 if action_id=="other-right" else -1),3);memory.ready[1]=false
	elif action_id=="lock-a":memory.ready[0]=not bool(memory.ready[0])
	elif action_id=="lock-b":memory.ready[1]=not bool(memory.ready[1])
	elif action_id=="inspect":memory.inspected_turn=int(session.shift.turn)
	if session.scene=="duel" and str(session.caption)!=str(memory.caption):
		var truth:=_parse_public_truth(str(session.caption))
		if not truth.is_empty():memory.truth=truth
		memory.caption=str(session.caption)

func _deadline_action(session,memory:Dictionary,prior_true:int,policy:String) -> String:
	var snapshot:Dictionary=session.shift.board_snapshot()
	var ids:=_choice_ids(session);var turn:=int(snapshot.turn)
	if turn>=3:return "wait"
	if int(memory.get("inspected_turn",-1))!=turn and "inspect" in ids:
		return "inspect"
	var truth:=str(memory.truth)
	if truth.is_empty():
		var seen_true:int=memory.truth_history.count("true");var seen_false:int=memory.truth_history.count("false")
		var p_true:=float(prior_true-seen_true)/float(maxi(1,6-seen_true-seen_false))
		truth="true" if p_true>=0.5 else "false"
	var action_id:="stamp" if truth=="true" else "withhold"
	return "wait" if action_id=="stamp" and absf(float(snapshot.marker)-float(snapshot.target))>float(snapshot.gate) else action_id

func _public_snapshot(snapshot:Dictionary,memory:Dictionary) -> Dictionary:
	return {"task":snapshot.get("task",""),"turn":snapshot.get("turn",0),"step":snapshot.get("step",0),
		"step_total":snapshot.get("step_total",0),"ordered":snapshot.get("ordered",[]),
		"marker":snapshot.get("marker",-1.0),"target":snapshot.get("target",-1.0),"gate":snapshot.get("gate",0.0),
		"seconds":snapshot.get("seconds",0.0),"waiting":snapshot.get("waiting",false),
		"station_options":snapshot.get("station_options",{}),
		"public_signal_memory":memory.get("signal",[]).duplicate() if memory.get("signal",[]) is Array else [],
		"public_truth_history":memory.get("truth_history",[]).duplicate()}

func _station_targets(line:String,options:Dictionary) -> Vector2i:
	var a:Array=options.get("a",[]);var b:Array=options.get("b",[]);var lower:=line.to_lower()
	if lower.contains("try amber on a copy"):return Vector2i(_find_option(a,"R18"),_find_option(b,"Amber"))
	if lower.contains("controller check failed"):
		var ai:=_find_option(a,"Discard")
		return Vector2i(ai,_find_keep_other(b,str(a[ai]).get_slice(" ",1)) if ai>=0 else -1)
	if lower.contains("close paper bay"):return Vector2i(_find_option(a,"Restore"),_find_option(b,"Blue"))
	return Vector2i(-1,-1)

func _find_option(options:Array,token:String) -> int:
	for i in options.size():
		if str(options[i]).to_lower().contains(token.to_lower()):return i
	return -1

func _find_keep_other(options:Array,excluded:String) -> int:
	for i in options.size():
		var label:=str(options[i])
		if label.to_lower().begins_with("keep ") and not label.contains(excluded):return i
	return -1

func _rig_index(line:String,name:String) -> int:
	var lower:=line.to_lower();var start:=lower.find(name.to_lower())
	if start<0:return -1
	var end:=lower.find(",",start);if end<0:end=lower.length()
	var segment:=lower.substr(start,end-start)
	for i in ["wide","portrait","macro"].size():
		if segment.contains(["wide","portrait","macro"][i]):return i
	return -1

func _desk_phase(line:String) -> String:
	if line.begins_with("Rig the shot"):return "rig"
	if line.contains("Match the edit with its result"):return "workstation"
	return ""

func _symbol_from_id(id:String) -> int:
	if id.length()<2 or id[0]!="s":return -1
	return int(id.substr(1)) if id.substr(1).is_valid_int() else -1

func _choices(session) -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for choice in session.choices():
		if choice is Array and choice.size()>=2:result.append({"id":str(choice[0]),"label":str(choice[1])})
	return result

func _choice_ids(session) -> Array:
	var ids:Array=[]
	for choice in session.choices():
		if choice is Array and not choice.is_empty():ids.append(str(choice[0]))
	return ids

func _parse_public_truth(text:String) -> String:
	var lower:=text.to_lower()
	if "edit was applied" in lower or "failed draft was discarded" in lower or "returned to blue" in lower:return "true"
	if "model gate was skipped" in lower or "draft failed its check" in lower or "no staffed test took place" in lower:return "false"
	return ""

func _check_test_split_and_replay() -> bool:
	for seed_number in range(TEST_FIRST,TEST_FIRST+TEST_COUNT):
		if seed_number>=TRAIN_FIRST and seed_number<TRAIN_FIRST+TRAIN_COUNT:return false
		if seed_number>=VALID_FIRST and seed_number<VALID_FIRST+VALID_COUNT:return false
	var a:=run_full_route(TEST_FIRST,model,"learner")
	var b:=run_full_route(TEST_FIRST,model,"learner")
	var equal:=JSON.stringify(a.get("trace",[]))==JSON.stringify(b.get("trace",[]))
	replay_verification={"seed":TEST_FIRST,"policy":"learner","traces_equal":equal,
		"first_trace_decisions":(a.get("trace",[]) as Array).size(),"replay_trace_decisions":(b.get("trace",[]) as Array).size()}
	return equal

func _drain(session) -> void:
	var ticks:=0
	while session.blocked() and ticks<30:
		session.advance(0.12);ticks+=1

func _sync_deadline_memory(session,memory:Dictionary) -> void:
	var turn:=int(session.shift.turn)
	if turn!=int(memory.turn):
		if int(memory.turn)>=0 and int(memory.turn)<3 and not str(memory.truth).is_empty():
			memory.truth_history.append(str(memory.truth))
		memory.turn=turn
		memory.truth=""
		memory.inspected=-1
		memory.caption=str(session.caption)
	if str(session.caption)!=str(memory.caption) and turn<3:
		var truth:=_parse_public_truth(str(session.caption))
		if not truth.is_empty():memory.truth=truth
		memory.caption=str(session.caption)

func make_report() -> Dictionary:
	var signal_eval:=evaluation_rows.filter(func(row):return str(row.get("signal_policy",""))=="learner")
	var rule_eval:=evaluation_rows.filter(func(row):return str(row.get("signal_policy",""))=="public-rule")
	var learned_passes:=0
	var rule_passes:=0
	for row in signal_eval:
		if bool(row.get("complete",false)):learned_passes+=1
	for row in rule_eval:
		if bool(row.get("complete",false)):rule_passes+=1
	return {"schema":"wc-shift-generalization/1","environment":"actual Session/Shift; local game only",
		"training_seed_range":[TRAIN_FIRST,TRAIN_FIRST+TRAIN_COUNT-1],"validation_seed_range":[VALID_FIRST,VALID_FIRST+VALID_COUNT-1],
		"fresh_heldout_seed_range":[TEST_FIRST,TEST_FIRST+TEST_COUNT-1],"signal_training_episodes":TRAIN_COUNT,
		"signal_training_passes":training_passes,"training_examples":training_examples,
		"deadline_prior_public_feedback":{"true":public_true,"false":public_false,"estimated_true_of_six":deadline_prior_true},
		"model":{"kind":"two-parameter logistic imitation model","weights":model,"factorized_feature":"candidate action symbol equals public revealed sequence symbol at current step","parameters":2},
		"validation_sample_efficiency":validation_rows,"learned_full_routes":{"complete":learned_passes,"total":signal_eval.size()},
		"public_rule_signal_comparator":{"complete":rule_passes,"total":rule_eval.size()},
		"checks":checks,"failures":failures,"uses_hidden_answers":false,"test_labels_used_for_training":false,
		"non_signal_policy":"transparent rule-based controller for timing gates, visible Desk options, local practice cue, and public Deadline feedback; Signal answer steps use the selected model/comparator only.",
		"limitations":["The learner is evaluated only on Signal Jam generalization; other contests use a separately labeled rule-based controller.",
			"Deadline inspect remains globally intercepted; public training feedback and an empirical prior are used instead."],
		"replay_verification":replay_verification,
		"reproducible":true}

func write_evidence() -> void:
	DirAccess.make_dir_recursive_absolute(output_dir)
	write_json(output_dir.path_join("model.json"),model)
	write_json(output_dir.path_join("validation.json"),{"checkpoints":validation_rows})
	write_json(output_dir.path_join("replay-verification.json"),replay_verification)
	write_json(output_dir.path_join("heldout-replays.json"),{"episodes":evaluation_rows})
	var file:=FileAccess.open(output_dir.path_join("summary.csv"),FileAccess.WRITE)
	if file:
		file.store_line("seed,signal_policy,complete,furthest_track,completed_contests,verified_game_receipts,practice_cue_calls,earned_game_points,game_errors,decisions,failure_reason")
		for row in evaluation_rows:
			file.store_line(",".join([str(row.get("seed","")),str(row.get("signal_policy","")),str(row.get("complete",false)),
				str(row.get("furthest_track",-1)),str(row.get("completed_contests",0)),str(row.get("verified_game_receipts",0)),
				str(row.get("practice_cue_calls",0)),str(row.get("earned_game_points",0)),str(row.get("game_errors",0)),
				str(row.get("decisions",0)),str(row.get("failure_reason",""))]))
		file.close()

func write_json(path:String,value:Dictionary) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:failures.append("write:"+path);return
	file.store_string(JSON.stringify(value,"\t")+"\n");file.close()
