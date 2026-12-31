extends RefCounted
## Public game events only. Recording private work and fixture pixels is forbidden.
const Session = preload("res://floor/session.gd")
const VERSION := "wc-studio/replay/1"
const PROGRESSION := "wc-studio/progression/1"
const COMMIT := "wc-studio/save-pair/1"
const SLOTS := ["take","progress"]
const SAVED_SUFFIXES := ["",".part",".bak"]
const RECORDED_MODES := ["director-cut","zoo-shift","stage"]
const STEP := 1./60.
const MAX_STEPS := 216000
const MAX_EVENTS := 2048
const MAX_RESULTS := 25
const MAX_BYTES := 8*1024*1024
const MAX_JSON_INT := 9007199254740991
const CHECKPOINT_INTERVAL := 12
const TRACK_LENGTHS := [4,3,4,6]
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

func setup(test:bool) -> void:
	recovered = false
	enabled = false
	playback = false
	last_error = ""
	file_dir = "user://meeting-floor"
	if test: file_dir += "-test-"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(file_dir))
	var saved := _load_pair()
	history = saved.progress.get("results",[])
	friendship = saved.progress.get("gestures",false)
	last_tape = saved.take

func begin(session,eligible:bool=true) -> void:
	elapsed_steps = 0
	phase = 0.
	playback = false
	enabled = eligible and session.mode in RECORDED_MODES and not session.replaying
	if session.mode=="zoo-shift" and session.shift.rehearsal_mode: enabled=false
	last_error = ""
	rehearsal_run = "%s-%s-%s"%[int(Time.get_unix_time_from_system()*1000),OS.get_process_id(),Time.get_ticks_usec()]
	record={"schema":VERSION,"mode":session.mode,"seed":session.seed_value,"run":rehearsal_run,
		"contract":session.PROTOCOL,"fixture":session.shift.fixture_kind,"events":[],"checkpoints":[]}
	if enabled:
		# Include the room's returning-player greeting in the first checkpoint.
		# Otherwise inputs blocked during the wave succeed during playback.
		if session.mode=="director-cut" and session.scene=="invite" and session.flags.get("recognition") and session.takes==0:
			session.animate("wave","",1)
		checkpoint(session)

func checkpoint(session) -> void:
	var state := {"step":elapsed_steps,"next":record.events.size(),"session":{},"shift":{},"rng":str(session.shift.random.state)}
	for k in SESSION_FIELDS.split(" "): state.session[k] = session.get(k)
	for k in SHIFT_FIELDS.split(" "): state.shift[k] = session.shift.get(k)
	record.checkpoints.append(state.duplicate(true))

func perform(session,id:String,source:String) -> bool:
	if playback or session.replaying: return false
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
		if record.events.size()%CHECKPOINT_INTERVAL==0: checkpoint(session)
	elif enabled:
		enabled=false
		last_error="The recording reached its event limit."

func advance(session,delta:float) -> void:
	if playback: _due(session)
	if not playback and (session.paused or session.replaying): return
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
	if not enabled or playback or session.replaying or session.scene not in ["result","shift-end"]: return false
	if session.mode=="zoo-shift" and session.shift.rehearsal_mode: return false
	enabled=false
	record.total=elapsed_steps
	record.end=[session.scene,session.score,session.owner,session.handover_count,session.errors]
	if history.any(func(e):return e.get("run")==rehearsal_run): return false
	var item := {"run":rehearsal_run,"mode":session.mode,"points":session.score,"errors":session.errors,
		"handoffs":session.handover_count,"seed":session.seed_value,"seconds":elapsed_steps/60.}
	history.push_front(item)
	if history.size()>MAX_RESULTS: history.resize(MAX_RESULTS)
	if session.mode=="director-cut" and session.wins.has("observed-departure") and session.wins.has("transfer"):
		friendship=true
	last_tape=record.duplicate(true)
	var progress := {"schema":PROGRESSION,"results":history,"gestures":friendship}
	if not _commit(record,progress):
		last_error="Storage unavailable. This result is in memory for this visit."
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
		session.feed_frame_a=session.last_a
		session.feed_frame_b=session.last_b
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

# JSON numbers reload as floats. Check bounds and integrality before converting.
func _integer(value:Variant,low:int=0,high:int=MAX_JSON_INT) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and value>=low and value<=high and value==int(value)

func _valid_header(data:Dictionary) -> bool:
	return data.get("mode") in RECORDED_MODES and _integer(data.get("seed"),-MAX_JSON_INT) \
		and data.get("run") is String and not data.run.is_empty() and data.run.length()<=128

func _valid_progress(data:Dictionary) -> bool:
	if data.get("schema")!=PROGRESSION or not data.get("gestures",false) is bool: return false
	if not data.get("results") is Array or data.results.size()>MAX_RESULTS: return false
	var seen := {}
	for row in data.results:
		if not row is Dictionary or not _valid_header(row) or seen.has(row.run): return false
		seen[row.run]=true
		for key in ["points","handoffs","errors"]:
			if not _integer(row.get(key)): return false
		if typeof(row.get("seconds")) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(row.seconds) \
				or row.seconds<0 or row.seconds>MAX_STEPS*STEP: return false
	return true

# Allow additive v1 fields to be absent. Check the types of all fields that
# play() will assign, including when a JSON float represents a typed integer.
func _valid_fields(state:Dictionary,source:Script) -> bool:
	for field in source.get_script_property_list():
		if not state.has(field.name): continue
		var value:Variant=state[field.name]
		match field.type:
			TYPE_INT:
				if not _integer(value,-MAX_JSON_INT): return false
			TYPE_FLOAT:
				if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value): return false
			_:
				if typeof(value)!=field.type: return false
	return true

func _valid_checkpoint(cp:Dictionary,data:Dictionary) -> bool:
	if not _integer(cp.get("step"),0,int(data.total)) or not _integer(cp.get("next"),0,data.events.size()): return false
	var index:=int(cp.next)
	if index>0 and data.events[index-1].tick>cp.step: return false
	if index<data.events.size() and data.events[index].tick<cp.step: return false
	if not cp.get("rng") is String or not cp.rng.is_valid_int() or str(int(cp.rng))!=cp.rng: return false
	if not cp.get("session") is Dictionary or not cp.get("shift") is Dictionary: return false
	var s:Dictionary=cp.session
	var sh:Dictionary=cp.shift
	if not _valid_fields(s,Session) or not _valid_fields(sh,Session.Shift): return false
	if s.get("mode")!=data.mode or s.get("seed_value")!=data.seed or not s.has_all(["scene","act","score","cast"]): return false
	if not _integer(s.get("owner"),0,1) or not _integer(s.get("origin"),0,1) or s.cast.size()!=4: return false
	if not _integer(s.get("active_role"),0,3) or not _integer(s.get("shot"),0,3): return false
	if not _integer(s.get("beat"),0,Session.CHAPTERS.size()-1): return false
	for actor in s.cast:
		if not actor is String or actor.is_empty(): return false
	if s.has("evidence"):
		var evidence:Dictionary=s.evidence
		if not evidence.get("board") is Dictionary or not evidence.board.get("handoff_log") is Array \
				or not evidence.get("cards") is Dictionary or not evidence.get("shots") is Array: return false
	return data.mode!="zoo-shift" or _valid_shift(sh,s)

func _valid_shift(sh:Dictionary,s:Dictionary) -> bool:
	if not _integer(sh.get("track"),0,3) or not _integer(sh.get("turn"),0,TRACK_LENGTHS[int(sh.track)]): return false
	if not sh.has_all(["cursor","ready","success","sequence","orders","step"]): return false
	if sh.cursor.size()!=2 or sh.ready.size()!=2 or sh.success.size()!=4: return false
	if sh.sequence.size()>5 or sh.orders.size()>6: return false
	for choice in sh.cursor:
		if not _integer(choice,0,2): return false
	for flag in sh.ready+sh.success:
		if not flag is bool: return false
	for sign in sh.sequence:
		if not _integer(sign,0,3): return false
	for slip in sh.orders:
		if not _integer(slip,0,5): return false
	var active_track:=["relay","raid","reveal","duel"].find(s.scene)
	if s.scene in ["conceal","answer"]: active_track=2
	if active_track>=0 and (sh.track!=active_track or sh.turn>=TRACK_LENGTHS[active_track]): return false
	if active_track==2:
		if sh.sequence.size()!=3+mini(int(sh.turn),2) or not _integer(sh.step,0,sh.sequence.size()): return false
		if sh.step==sh.sequence.size() and s.get("queued")!="next-step": return false
	if s.scene=="duel" and sh.orders.size()!=6: return false
	return true

func _compatible(data:Dictionary) -> bool:
	if data.get("schema")!=VERSION or data.get("contract")!=Session.PROTOCOL or not _valid_header(data): return false
	if not data.get("fixture") is String or not _integer(data.get("total"),0,MAX_STEPS): return false
	if not data.get("events") is Array or data.events.size()>MAX_EVENTS: return false
	if not data.get("end") is Array or data.end.size()!=5 or data.end[0] not in ["result","shift-end"]: return false
	if (data.mode=="zoo-shift")!=(data.end[0]=="shift-end"): return false
	for i in range(1,5):
		if not _integer(data.end[i]): return false
	if data.end[2]>1: return false
	var tick:=0
	for e in data.events:
		if not e is Dictionary or not _integer(e.get("tick"),tick,int(data.total)): return false
		tick=int(e.tick)
		if not e.get("id") is String or not e.get("ok") is bool or not e.get("scene") is String: return false
		# These room commands start a different session and clear its replay flag.
		if e.id in ["home","play-shift","start-meeting","free-studio"]: return false
		if not _integer(e.get("score")) or not _integer(e.get("owner"),0,1): return false
		if not e.get("observed") is Array or e.observed.size()!=4: return false
		for marker in e.observed:
			if not _integer(marker,-1): return false
		if e.id=="desk-proof":
			if data.mode!="zoo-shift" or not e.get("proof") is Array or e.proof.size()!=3: return false
			if not _integer(e.proof[0]) or int(e.proof[0]) not in [34,64,91]: return false
			if e.proof[1] not in ["R17","R18"] or e.proof[2] not in ["F1","F3","X1"]: return false
			if e.get("source") not in ["paper-bay-live","graph-offline","practice"]: return false
	if not data.get("checkpoints") is Array or data.checkpoints.is_empty() \
			or data.checkpoints.size()>1+MAX_EVENTS/CHECKPOINT_INTERVAL: return false
	var previous_step:=0
	var previous_index:=0
	for cp in data.checkpoints:
		if not cp is Dictionary or not _valid_checkpoint(cp,data): return false
		if cp.step<previous_step or cp.next<previous_index: return false
		previous_step=int(cp.step)
		previous_index=int(cp.next)
	return data.checkpoints[0].step==0 and data.checkpoints[0].next==0

func _path(name:String) -> String:
	return ProjectSettings.globalize_path(file_dir.path_join(name+".json"))

func _valid_save(name:String,data:Dictionary) -> bool:
	if name=="pair":
		if data.get("schema")!=COMMIT or not data.get("run") is String or data.run.is_empty() or data.run.length()>128: return false
		if not data.get("prior") is Dictionary: return false
		for slot in SLOTS:
			if data.prior.get(slot) not in SAVED_SUFFIXES: return false
			if not data.get(slot) is String or data[slot].length()!=64 or not data[slot].is_valid_hex_number(): return false
		return true
	return (name=="take" and _compatible(data)) or (name=="progress" and _valid_progress(data))

# New staging files are invisible until pair.json is atomically installed.
# Legacy .part files still belong to the pre-transaction v1 reader.
func _write(name:String,data:Dictionary) -> bool:
	if not _valid_save(name,data): return false
	var path := _path(name)+".pending"
	var body := JSON.stringify(data,"",true,true)
	var bytes := JSON.stringify({"body":body,"digest":body.sha256_text()}).to_utf8_buffer()
	if bytes.size()>MAX_BYTES: return false
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:return false
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error()==OK
	file.close()
	return ok and not _candidate(name,path).is_empty()

func _candidate(name:String,path:String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>(2048 if name=="pair" else MAX_BYTES): return {}
	var text:=file.get_as_text()
	file.close()
	var json:=JSON.new()
	if json.parse(text)!=OK or not json.data is Dictionary: return {}
	var item:Dictionary=json.data
	if not item.get("body") is String or item.body.sha256_text()!=item.get("digest"): return {}
	if json.parse(item.body)!=OK or not json.data is Dictionary: return {}
	var data:Dictionary=json.data
	return data if _valid_save(name,data) else {}

func _matched(take:Dictionary,progress:Dictionary) -> bool:
	if take.is_empty() or progress.get("results",[]).is_empty(): return false
	var row:Dictionary=progress.results[0]
	return row.run==take.run and row.mode==take.mode and row.seed==take.seed \
		and row.points==take.end[1] and row.handoffs==take.end[3] and row.errors==take.end[4] \
		and roundi(row.seconds*60.)==take.total

func _saved_pair() -> Dictionary:
	# v1 had no commit marker. Search the old slots by run, including a
	# previous take beside still-current progress after an interrupted save.
	# If a marker failed verification, do not accept its run as a v1 pair.
	var rejected:String=_candidate("pair",_path("pair")).get("run","")
	var takes:={}
	var results:={}
	for suffix in SAVED_SUFFIXES:
		var take:=_candidate("take",_path("take")+suffix)
		var progress:=_candidate("progress",_path("progress")+suffix)
		if rejected and take.get("run")==rejected: take={}
		if rejected and not progress.get("results",[]).is_empty() and progress.results[0].run==rejected: progress={}
		if not take.is_empty(): takes[suffix]=take
		if not progress.is_empty(): results[suffix]=progress
		if suffix=="" and _matched(take,progress): break
	for p in results:
		for t in takes:
			if _matched(takes[t],results[p]):
				return {"take":takes[t],"progress":results[p],"prior":{"take":t,"progress":p},"fallback":t!="" or p!=""}
	# Preserve independent v1 saves. Never award points from a tape, or
	# present an unrelated take as the replay of a different result.
	var t:String=takes.keys().front() if takes else ".bak"
	var p:String=results.keys().front() if results else ".bak"
	var standalone:=results.is_empty() and not FileAccess.file_exists(_path("pair"))
	var fallback:=(not results.is_empty() and p!="") or (standalone and not takes.is_empty() and t!="")
	return {"take":takes.get(t,{}) if standalone else {},"progress":results.get(p,{}),
		"prior":{"take":t,"progress":p},"fallback":fallback}

func _marked_pair() -> Dictionary:
	var marker:=_candidate("pair",_path("pair"))
	if marker.is_empty(): return {}
	var pair:={"marker":marker,"pending":[]}
	for name in SLOTS:
		for suffix in [".pending",""]:
			var path:String=_path(name)+suffix
			var data:=_candidate(name,path)
			if data.is_empty() or FileAccess.get_sha256(path)!=marker[name]: continue
			pair[name]=data
			if suffix: pair.pending.append(name)
			break
		if not pair.has(name): return {}
	return pair if marker.run==pair.take.run and _matched(pair.take,pair.progress) else {}

func _publish(pair:Dictionary) -> bool:
	# Idempotent after each rename. Rotate only the selected prior run so
	# that a damaged or mismatched primary cannot overwrite a good backup.
	for name in pair.pending:
		var path:=_path(name)
		var prior:String=pair.marker.prior[name]
		if prior!=".bak" and not _candidate(name,path+prior).is_empty():
			if DirAccess.rename_absolute(path+prior,path+".bak")!=OK: return false
		if DirAccess.rename_absolute(path+".pending",path)!=OK: return false
	return DirAccess.remove_absolute(_path("pair"))==OK

func _load_pair() -> Dictionary:
	var pair:=_marked_pair()
	if not pair.is_empty():
		recovered=true
		_publish(pair)
		return pair
	pair=_saved_pair()
	if pair.fallback: recovered=true
	return pair

func _commit(take:Dictionary,progress:Dictionary) -> bool:
	# Do not reuse staging while a previous committed pair still needs it.
	var pending:=_marked_pair()
	if not pending.is_empty() and not _publish(pending): return false
	var saved:=_saved_pair()
	for row in saved.progress.get("results",[]):
		if row.run==take.get("run"): return false
	if not _write("take",take) or not _write("progress",progress) or not _matched(take,progress): return false
	var marker:={"schema":COMMIT,"run":take.run,"prior":saved.prior}
	for name in SLOTS: marker[name]=FileAccess.get_sha256(_path(name)+".pending")
	if not _write("pair",marker): return false
	if DirAccess.rename_absolute(_path("pair")+".pending",_path("pair"))!=OK: return false
	var committed:=_marked_pair()
	if committed.is_empty(): return false
	# The marker commits both files. If cleanup fails, the next open retries
	# publication using the same checked pair without appending a result.
	_publish(committed)
	return true

func _read(name:String) -> Dictionary:
	return _load_pair().get(name,{}) if name in SLOTS else {}
