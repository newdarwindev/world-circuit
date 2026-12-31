extends RefCounted
## Game-only, deterministic handoff environment and small frozen policy port.
## The observation never includes the hidden answer or scenario generator seed.
const SCHEMA := "wc-companion-state/1"
const ACTIONS := ["cue", "request", "point", "inspect", "submit", "recover", "wait"]
const TASKS := ["deadline", "hidden_label", "transfer", "recovery", "visible_revision", "duplicate"]

var rng := RandomNumberGenerator.new()
var task := ""
var hidden_label := ""
var target_revision := 0
var event_id := ""
var state: Dictionary = {}
var trace: Array[Dictionary] = []
var finished := false
var result := ""
var reward := 0.0
var frozen_q_table: Dictionary = {}

func _init(seed_number: int = 1) -> void:
	rng.seed = seed_number

func start_episode(seed_number: int, task_id: String) -> Dictionary:
	rng.seed = seed_number
	task = task_id if task_id in TASKS else TASKS[0]
	hidden_label = "amber" if rng.randi_range(0, 1) == 0 else "blue"
	target_revision = 18 + rng.randi_range(0, 2)
	event_id = "evt-%d-%s" % [seed_number, task]
	finished = false
	result = ""
	reward = 0.0
	trace.clear()
	state = {
		"schema": SCHEMA, "task": task, "role": "receiver", "held_object": "source",
		"revision": target_revision - (1 if task == "visible_revision" else 0),
		"visible_facts": {"label": "", "label_visible": false, "revision_checked": false,
			"request_seen": false, "pointed": false, "transfer_interrupted": task == "recovery",
			"recovered": false, "duplicate_seen": false, "completed": false},
		"turn": 0, "deadline": 7 if task == "deadline" else 10,
		"remaining": 7 if task == "deadline" else 10, "offered_actions": ACTIONS.duplicate(),
		"owner": 0, "transfer_ready": task not in ["transfer", "recovery"], "event_id": event_id
	}
	if task == "duplicate": state.visible_facts.completed = true
	_append_trace("start", "", "")
	return observe()

func observe() -> Dictionary:
	# This explicit projection is the privacy boundary of the simulation.
	return {"schema": SCHEMA, "task": state.task, "role": state.role,
		"held_object": state.held_object, "revision": state.revision,
		"visible_facts": state.visible_facts.duplicate(true), "turn": state.turn,
		"remaining": state.remaining, "offered_actions": state.offered_actions.duplicate(),
		"owner": state.owner, "event_id": state.event_id,
		"terminal": finished, "result": result}

func step(action: String) -> Dictionary:
	if finished: return observe()
	if action not in ACTIONS or action not in state.offered_actions:
		return observe()
	var before := _key()
	var note := ""
	state.turn += 1
	state.remaining -= 1
	match action:
		"cue":
			state.visible_facts.request_seen = true
			note = "cue acknowledged"
		"request":
			state.visible_facts.request_seen = true
			if state.task == "transfer" and not state.visible_facts.transfer_interrupted: state.transfer_ready = true
			note = "object requested"
		"point":
			state.visible_facts.pointed = true
			if state.transfer_ready and state.visible_facts.request_seen:
				state.owner = 1
				state.held_object = "receiver"
				note = "transfer verified"
			else:
				note = "point without ready handoff"
		"inspect":
			state.visible_facts.revision_checked = true
			state.visible_facts.label = hidden_label
			state.visible_facts.label_visible = true
			note = "public face inspected"
		"recover":
			if state.task == "visible_revision": state.revision = target_revision
			if state.owner != 1:
				state.transfer_ready = true
				state.visible_facts.transfer_interrupted = false
				state.visible_facts.recovered = true
				state.held_object = "source"
				note = "handoff recovered"
			else:
				note = "already with receiver"
		"submit":
			if state.visible_facts.completed:
				state.visible_facts.duplicate_seen = true
				result = "duplicate"
				finished = true
				note = "duplicate completion rejected"
			elif _can_complete():
				state.visible_facts.completed = true
				finished = true
				result = "verified"
				reward += 1.0
				note = "verified handoff"
			else:
				result = "false_completion"
				reward -= 1.0
				finished = true
				note = "completion rejected"
		"wait": note = "waited"
	if not finished and state.remaining <= 0:
		finished = true
		result = "deadline"
		note += "; deadline"
	_append_trace(action, before, note)
	return observe()

func _can_complete() -> bool:
	return state.owner == 1 and state.held_object == "receiver" and state.visible_facts.label_visible \
		and state.visible_facts.revision_checked and state.visible_facts.label == hidden_label \
		and state.revision == target_revision and state.visible_facts.request_seen and state.visible_facts.pointed

func choose(action_mode: String, q_table: Dictionary = {}) -> String:
	var obs := observe()
	var table := q_table if not q_table.is_empty() else frozen_q_table
	return choose_from_observation(obs, table, action_mode)

func install_policy_table(table: Dictionary) -> void:
	frozen_q_table = table.duplicate(true)

func load_policy_table(path: String) -> bool:
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null: return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary or parsed.get("schema","") != "wc-companion-q/1" or not parsed.get("states") is Dictionary:
		return false
	install_policy_table(parsed.states)
	return true

func choose_from_observation(obs: Dictionary, q_table: Dictionary, action_mode := "learned") -> String:
	if obs.get("schema","") != SCHEMA or obs.get("terminal",true): return "wait"
	if action_mode == "random": return str(obs.offered_actions[rng.randi_range(0, obs.offered_actions.size()-1)])
	if action_mode == "script":
		# Fixed inspect-and-pass script. It cannot diagnose an interrupted or stale revision.
		var facts: Dictionary = obs.visible_facts
		if not facts.request_seen: return "request"
		if not facts.label_visible: return "inspect"
		if not facts.pointed: return "point"
		return "submit"
	if action_mode == "learned":
		if bool(obs.visible_facts.completed): return "submit"
		var values: Dictionary = q_table.get(key_for_observation(obs), {})
		var best := "wait"
		var best_value := -INF
		for action in obs.offered_actions:
			var value := float(values.get(action, 0.0))
			if value > best_value: best_value = value; best = action
		return best
	return "wait"

func _key() -> String:
	if state.is_empty(): return ""
	return key_for_observation(observe())

static func key_for_observation(obs: Dictionary) -> String:
	var facts: Dictionary = obs.visible_facts
	return "%s|%s|%s|%d|%d|%d|%d|%d|%d|%d" % [obs.task, obs.held_object, str(obs.owner),
		int(facts.label_visible), int(facts.revision_checked), int(facts.request_seen), int(facts.pointed),
		int(facts.transfer_interrupted), int(facts.recovered), mini(obs.remaining, 3)]

## Deliberately separate, allocation-light frozen policy port for parity checks.
static func frozen_port_choose(obs: Dictionary, table: Dictionary) -> String:
	if obs.get("schema", "") != SCHEMA or bool(obs.get("terminal", true)): return "wait"
	if bool(obs.visible_facts.get("completed", false)): return "submit"
	var values: Dictionary = table.get(frozen_port_key(obs), {})
	var choice := "wait"
	var high := -INF
	for candidate in obs.offered_actions:
		var score := float(values.get(candidate, 0.0))
		if score > high:
			high = score
			choice = str(candidate)
	return choice

static func frozen_port_key(obs: Dictionary) -> String:
	var f: Dictionary = obs.visible_facts
	var task_id := str(obs.task)
	var object_id := str(obs.held_object)
	var owner_id := str(obs.owner)
	var label_flag := 1 if bool(f.label_visible) else 0
	var revision_flag := 1 if bool(f.revision_checked) else 0
	var request_flag := 1 if bool(f.request_seen) else 0
	var point_flag := 1 if bool(f.pointed) else 0
	var interrupted_flag := 1 if bool(f.transfer_interrupted) else 0
	var recovered_flag := 1 if bool(f.recovered) else 0
	var remaining_bucket := mini(int(obs.remaining), 3)
	return "%s|%s|%s|%d|%d|%d|%d|%d|%d|%d" % [task_id, object_id, owner_id,
		label_flag, revision_flag, request_flag, point_flag, interrupted_flag, recovered_flag, remaining_bucket]

func _append_trace(action: String, before: String, note: String) -> void:
	trace.append({"turn": state.turn, "action": action, "state_key": _key(), "event_id": event_id,
		"remaining": state.remaining, "note": note, "result": result})
