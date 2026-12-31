extends RefCounted
## Public game events only. Recording private work and fixture pixels is forbidden.
const Session = preload("res://floor/session.gd")
const VERSION := "wc-studio/replay/1"
const STEP := 1./60.
const MAX_STEPS := 216000
const MAX_EVENTS := 2048
const SESSION_FIELDS := "mode scene act state_age act_age instant act_duration queued active_role owner origin beat visit paused witness proof_b last_b last_a step errors chosen shot score wins flags last_input caption response_time handover_count paper prop face cut live_a live_b takes show_card seed_value cast stean_cue stean_active route inspect evidence spoken owner_prompt show_action feed_frame_a feed_frame_b card_compare"
const SHIFT_FIELDS := "track seconds metric marker pin turn cursor ready success pieces step marks drawn errors misses taps streak clear speed threshold target seed_id sequence orders stage_receipts note stopped full_shift waiting expected_node response_secs split variant submitted delivered acknowledged cooldown handoff_owner recovery_step sequence_visible demo_choice desk_phase proof_source"
var record := {}
var elapsed_steps := 0
var phase := 0.
var enabled := false
var recovered := false
var last_error := ""
var last_tape := {}
var file_dir := ""
var playback := false
var replay_index := 0
var history := []
var friendship := false
var rehearsal_run := ""
var _total := 0

func setup(test:bool) -> void:
	file_dir = "user://meeting-floor"
	if test: file_dir += "-test-"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(file_dir))
	var previous := _read("progress")
	history = previous.get("results",[]) if previous.get("results") is Array else []
	friendship = previous.get("gestures",false)==true
	last_tape = _read("take")
	if not _compatible(last_tape): last_tape = {}

func begin(session,eligible:bool=true) -> void:
	elapsed_steps = 0
	phase = 0.
	playback = false
	enabled = eligible and session.mode in ["director-cut","zoo-shift","stage"]
	last_error = ""
	rehearsal_run = "%s-%s-%s"%[int(Time.get_unix_time_from_system()*1000),OS.get_process_id(),Time.get_ticks_usec()]
	record={"schema":VERSION,"mode":session.mode,"seed":session.seed_value,"run":rehearsal_run,
		"contract":session.PROTOCOL,"fixture":session.shift.fixture_kind,"events":[],"checkpoints":[]}
	if enabled: checkpoint(session)

func checkpoint(session) -> void:
	var state := {"step":elapsed_steps,"next":record.events.size(),"session":{},"shift":{},"rng":str(session.shift.random.state)}
	for k in SESSION_FIELDS.split(" "): state.session[k] = session.get(k)
	for k in SHIFT_FIELDS.split(" "): state.shift[k] = session.shift.get(k)
	record.checkpoints.append(state.duplicate(true))

func perform(session,id:String,source:String) -> bool:
	if playback: return false
	var marker := [session.last_a,session.last_b,session.witness,session.proof_b]
	var accepted:bool = session.handle(id,source)
	_record_event(session,id,source,marker,accepted)
	return accepted

func receive(session,cue:int,revision:String,slip:String,source:String) -> bool:
	if playback or session.mode!="zoo-shift" or session.paused or session.replaying:return false
	var marker := [session.last_a,session.last_b,session.witness,session.proof_b]
	var ok:bool = session.shift.from_stean(session,cue,revision,slip,source)
	if ok:_record_event(session,"desk-proof",source,marker,true,[cue,revision,slip])
	return ok

func _record_event(session,id:String,source:String,marker:Array,accepted:bool,proof:Array=[]) -> void:
	if enabled and record.events.size()<MAX_EVENTS:
		record.events.append({"tick":elapsed_steps,"id":id,"source":source,"observed":marker,
			"ok":accepted,"proof":proof,"scene":session.scene,"score":session.score,"owner":session.owner})
		if record.events.size()%12==0: checkpoint(session)
	elif enabled:
		enabled=false
		last_error="The recording reached its event limit."

func advance(session,delta:float) -> void:
	if playback: _due(session)
	if session.paused and not playback: return
	phase+=minf(.12,maxf(0.,delta))
	while phase >= STEP:
		phase-=STEP
		session.advance(STEP)
		elapsed_steps+=1
		if playback:
			_due(session)
			if not playback: break
		if elapsed_steps>MAX_STEPS:
			enabled=false
			last_error="This take exceeded one hour."
			break

func finish(session) -> bool:
	if not enabled or playback or session.scene not in ["result","shift-end"]: return false
	enabled=false
	record.total=elapsed_steps
	record.end=[session.scene,session.score,session.owner,session.handover_count,session.errors]
	if history.any(func(e):return e.get("run")==rehearsal_run): return false
	var item := {"run":rehearsal_run,"mode":session.mode,"points":session.score,"errors":session.errors,
		"handoffs":session.handover_count,"seed":session.seed_value,"seconds":elapsed_steps/60.}
	history.push_front(item)
	if history.size()>25: history.resize(25)
	if session.mode=="director-cut" and session.wins.has("observed-departure") and session.wins.has("transfer"):
		friendship=true
	last_tape=record.duplicate(true)
	var a := _write("take",record)
	var b := _write("progress",{"schema":"wc-studio/progression/1","results":history,"gestures":friendship})
	if not a or not b: last_error="Storage unavailable. This result is in memory for this visit."
	return true

func play(session,where:int=0) -> bool:
	if not _compatible(last_tape) or where<0 or where>=last_tape.checkpoints.size(): return false
	if session.shift.fixture_kind!=last_tape.fixture:
		last_error="Replay needs the same workshop data."
		return false
	enabled=false
	playback=true
	last_error=""
	var cp:Dictionary = last_tape.checkpoints[where].duplicate(true)
	session.setup(last_tape.mode,int(last_tape.seed))
	for key in SESSION_FIELDS.split(" "):
		if cp.session.has(key): session.set(key,cp.session[key])
	for key in SHIFT_FIELDS.split(" "):
		if cp.shift.has(key): session.shift.set(key,cp.shift[key])
	session.shift.random.state=int(cp.rng)
	elapsed_steps=int(cp.step)
	replay_index=int(cp.next)
	phase=0.
	session.replaying=true
	return true

func _due(session) -> void:
	while replay_index<last_tape.events.size():
		var e:Dictionary=last_tape.events[replay_index]
		if int(e.tick)>elapsed_steps:return
		session.last_a=int(e.observed[0])
		session.last_b=int(e.observed[1])
		session.witness=int(e.observed[2])
		session.proof_b=int(e.observed[3])
		replay_index+=1
		var ok := false
		if e.id=="desk-proof":
			# Reconstruct the witnessed result. No browser or document is
			# opened by a replay, and the run cannot earn another reward.
			ok=session.shift.from_stean(session,int(e.proof[0]),str(e.proof[1]),str(e.proof[2]),e.source)
		else:
			ok=session.handle(e.id,"replay")
		if ok!=e.ok or session.scene!=e.scene or session.score!=int(e.score) or session.owner!=int(e.owner):
			last_error="Replay diverged on event "+str(replay_index)
			playback=false
			return
	if elapsed_steps>=int(last_tape.total):
		var final := [session.scene,session.score,session.owner,session.handover_count,session.errors]
		for i in final.size():
			if final[i]!=last_tape.end[i]: last_error="Replay result mismatch."
		playback=false

func _compatible(data:Dictionary) -> bool:
	if data.get("schema")!=VERSION or data.get("contract")!=Session.PROTOCOL: return false
	if data.get("mode") not in Session.ACTIVITIES or not data.get("events") is Array or data.events.size()>MAX_EVENTS: return false
	if not data.get("checkpoints") is Array or data.checkpoints.is_empty(): return false
	if not data.get("end") is Array or data.end.size()!=5 or not data.has("total") or int(data.total)>MAX_STEPS: return false
	for e in data.events:
		if not e is Dictionary or not e.get("id") is String or not e.get("observed") is Array or e.observed.size()!=4: return false
		if e.id=="desk-proof":
			if data.mode!="zoo-shift" or not e.get("proof") is Array or e.proof.size()!=3:return false
			if typeof(e.proof[0]) not in [TYPE_INT,TYPE_FLOAT] or e.proof[0]!=int(e.proof[0]):return false
			if int(e.proof[0]) not in [34,64,91] or e.proof[1] not in ["R17","R18"] or e.proof[2] not in ["F1","F3","X1"]:return false
			if e.get("source") not in ["paper-bay-live","graph-offline","practice"]:return false
	return true

func _path(name:String) -> String:
	return ProjectSettings.globalize_path(file_dir.path_join(name+".json"))

func _write(name:String,data:Dictionary) -> bool:
	var path := _path(name)
	var file := FileAccess.open(path+".part",FileAccess.WRITE)
	if not file:return false
	var body := JSON.stringify(data,"",true,true)
	file.store_string(JSON.stringify({"body":body,"digest":body.sha256_text()}))
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	if not ok:return false
	if FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path,path+".bak")!=OK: return false
	return DirAccess.rename_absolute(path+".part",path)==OK

func _read(name:String) -> Dictionary:
	for suffix in ["",".bak"]:
		var path:String=_path(name)+suffix
		if not FileAccess.file_exists(path):continue
		var f:=FileAccess.open(path,FileAccess.READ)
		if not f or f.get_length()>8*1024*1024: continue
		var item:Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if not item is Dictionary or not item.get("body") is String or item.body.sha256_text()!=item.get("digest"): continue
		var data:Variant=JSON.parse_string(item.body)
		if data is Dictionary:
			if suffix: recovered=true
			return data
	return {}
