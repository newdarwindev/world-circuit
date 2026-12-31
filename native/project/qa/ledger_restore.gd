extends SceneTree
## Exercise the two local save slots using only fictional Session inputs.
const Session = preload("res://floor/session.gd")
const Ledger = preload("res://floor/ledger.gd")
const SLOTS := ["take","progress"]
const SAVE_FILES := ["take","progress","pair"]
const SUFFIXES := ["",".bak",".part",".pending"]
var checks:=0
var failures:=[]
var journal:=Ledger.new()

# Stop the real writer at a selected boundary, leaving its exact disk state.
class Interrupted extends Ledger:
	var stop_before:=""
	func _write(name:String,data:Dictionary)->bool:
		if name==stop_before: return false
		return super._write(name,data) and not (name=="pair" and stop_before=="activate")
	func _publish(pair:Dictionary)->bool:
		return false if stop_before=="publish" else super._publish(pair)

func _initialize()->void:
	if not OS.get_cmdline_user_args().has("--qa"):
		quit(2)
		return
	call_deferred("run")

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok: failures.append(label)
	return ok

func record_episode(seed_number:int)->Dictionary:
	var s:=Session.new()
	s.setup("director-cut",seed_number)
	if journal.friendship: s.flags["recognition"]=true
	journal.begin(s)
	# The room greets returning players before accepting the invitation.
	if s.flags.get("recognition"):
		if s.takes==0: s.animate("wave","",1)
		check(not journal.perform(s,"agree","qa"),"wait for returning player's greeting")
		for frame in 120: journal.advance(s,Ledger.STEP)
	for id in ["agree","request","switch-board","inspect-log","mail-question","continue","continue",
			"close-a","confirm","show-screen","hand-over","pause","resume","wave","show-card-a",
			"compare","quiet","show-page","read-depart","caption-depart","continue","write",
			"show-screen","continue","bow"]:
		if id=="close-a": s.observe(7,10)
		if id=="confirm":
			for i in range(11,51): s.observe(7,i)
		if not check(journal.perform(s,id,"qa"),"director input "+id): return {}
		for frame in 400:
			if not s.blocked(): break
			journal.advance(s,Ledger.STEP)
	if not check(s.scene=="result" and journal.finish(s) and journal.last_error.is_empty(),"commit episode"): return {}
	check(not journal.finish(s) and journal.friendship,"one award with friendship")
	return {"run":journal.rehearsal_run,"score":s.score,"steps":journal.elapsed_steps,"seed":seed_number,"takes":s.takes}

func verify_replay(book,expected:Dictionary)->void:
	if not check(book.last_tape.get("run")==expected.run,"restored take"): return
	for i in book.last_tape.checkpoints.size():
		var actor:=Session.new()
		if not check(book.play(actor,i),"load checkpoint "+str(i)): continue
		for frame in 5000:
			if not book.playback: break
			book.advance(actor,.08 if frame%2==0 else .013)
		check(not book.playback and book.last_error.is_empty() and book.elapsed_steps==expected.steps,
			"exact replay clock "+str(i)+" "+book.last_error)
		check(actor.scene=="result" and actor.seed_value==expected.seed and actor.score==expected.score and actor.takes==expected.takes
			and actor.handover_count==1 and actor.evidence.cards.get("caption_fact")=="18:40 departure"
			and actor.feed_frame_b==50,"replayed evidence "+str(i))
		book.advance(actor,.1)
		check(book.elapsed_steps==expected.steps and not book.perform(actor,"home","qa"),"playback stays read only")
		book.begin(actor)
		check(not book.enabled and not book.finish(actor),"reopening a replay cannot award again")

func raw(path:String,text:String)->void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not check(file!=null,"open synthetic fixture"): return
	file.store_string(text)
	file.close()

func envelope(path:String,data:Dictionary)->void:
	var body:=JSON.stringify(data,"",true,true)
	raw(path,JSON.stringify({"body":body,"digest":body.sha256_text()}))

func expect_save(book,episode:Dictionary,count:int,recovered:bool,label:String)->void:
	book.setup(true)
	check(book.recovered==recovered and book.friendship and book.history.size()==count
		and book.history[0].run==episode.run and book.last_tape.get("run")==episode.run
		and book.history.filter(func(row): return row.run==episode.run).size()==1,label)

func clear_fixtures()->void:
	for slot in SAVE_FILES:
		for suffix in SUFFIXES:
			var path:String=journal._path(slot)+suffix
			if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func reset_pair(original:Dictionary)->void:
	clear_fixtures()
	for slot in original: raw(journal._path(slot),original[slot])

func interrupt(original:Dictionary,next:Dictionary,before:String,moves:int=0)->void:
	reset_pair(original)
	var writer:=Interrupted.new()
	writer.setup(true)
	writer.stop_before=before
	check(writer._commit(next.take,next.progress)==(before=="publish"),"commit boundary "+before)
	# Both slots have two atomic moves. Reproduce each possible crash point.
	for i in moves:
		var path:=writer._path(SLOTS[i>>1])
		var src:=path if i%2==0 else path+".pending"
		var dst:=path+".bak" if i%2==0 else path
		check(DirAccess.rename_absolute(src,dst)==OK,"interrupt publication "+str(i))

func transaction_checks(first:Dictionary,second:Dictionary,book)->bool:
	var original:={}
	var latest:={}
	var initial:={}
	for name in SLOTS:
		original[name]=FileAccess.get_file_as_string(journal._path(name)+".bak")
		latest[name]=FileAccess.get_file_as_string(journal._path(name))
		initial[name]=journal._candidate(name,journal._path(name)+".bak")
	var next:={"take":book.last_tape.duplicate(true),"progress":book._read("progress")}
	interrupt({},initial,"activate")
	book.setup(true)
	check(book.history.is_empty() and book.last_tape.is_empty(),"no reward before first commit")
	interrupt({},initial,"publish")
	expect_save(book,first,1,true,"first commit recovers without backups")
	interrupt({},initial,"publish")
	var take:=journal._path("take")
	check(DirAccess.rename_absolute(take+".pending",take)==OK,"first replay published")
	raw(journal._path("progress")+".pending","{")
	book.setup(true)
	check(not book.recovered and not book.friendship and book.history.is_empty()
		and book.last_tape.is_empty(),"no orphan when one half of the first commit is lost")
	for before in ["take","progress","pair","activate"]:
		interrupt(original,next,before)
		expect_save(book,first,1,false,"keep prior run before "+before)
	for moves in 5:
		interrupt(original,next,"publish",moves)
		expect_save(book,second,2,true,"finish committed pair after "+str(moves)+" moves")
		for name in SLOTS:
			check(FileAccess.get_file_as_string(journal._path(name)+".bak")==original[name],"preserve backup "+name)
			check(not FileAccess.file_exists(journal._path(name)+".pending"),"consume staging "+name)
		check(not FileAccess.file_exists(journal._path("pair")),"clear marker")
		expect_save(book,second,2,false,"idempotent second open "+str(moves))
	verify_replay(book,second)
	expect_save(book,second,2,false,"replay recovered pair without duplicate")
	check(not book._commit(next.take,next.progress) and not book._commit(initial.take,initial.progress),
		"reject duplicate current and previously rewarded runs")
	expect_save(book,second,2,false,"duplicate attempts leave both files intact")
	interrupt(original,next,"publish")
	var blocked:=Interrupted.new()
	blocked.stop_before="publish"
	expect_save(blocked,second,2,true,"committed pair remains readable while publication is blocked")
	check(not blocked._commit(initial.take,initial.progress) and FileAccess.file_exists(journal._path("pair")),
		"do not reuse staging while publication is blocked")
	expect_save(book,second,2,true,"retry interrupted publication")
	interrupt(original,next,"publish",2)
	var altered:Dictionary=next.progress.duplicate(true)
	altered.gestures=false
	envelope(journal._path("progress")+".pending",altered)
	expect_save(book,first,1,true,"mismatched staged digest restores prior pair")
	check(book._commit(next.take,next.progress),"repair after invalid transaction")
	expect_save(book,second,2,false,"repair commits one matching pair")
	interrupt(original,next,"publish",4)
	envelope(journal._path("progress"),altered)
	expect_save(book,first,1,true,"failed marker digest cannot bypass validation through the legacy reader")
	interrupt(original,next,"publish")
	raw(journal._path("pair"),"{")
	expect_save(book,first,1,false,"truncated marker cannot commit staging")
	interrupt(original,next,"publish")
	var marker:=journal._candidate("pair",journal._path("pair"))
	marker.prior.take=".unknown"
	envelope(journal._path("pair"),marker)
	expect_save(book,first,1,false,"reject unrecognized backup slots")
	reset_pair(original)
	check(not book._commit(next.take,initial.progress),"mismatched input cannot commit")
	expect_save(book,first,1,false,"mismatched input leaves the committed pair intact")
	var conflicting:Dictionary=initial.take.duplicate(true)
	conflicting.end[1]+=1
	raw(take+".bak",original.take)
	envelope(take,conflicting)
	expect_save(book,first,1,true,"match the score as well as the run ID")
	check(book._commit(next.take,next.progress) and FileAccess.get_file_as_string(take+".bak")==original.take,
		"preserve the selected backup despite a conflicting primary")
	reset_pair({"take":original.take})
	book.setup(true)
	check(book.last_tape.get("run")==first.run and book.history.is_empty() and not book.friendship,
		"standalone v1 replay never manufactures a reward")
	reset_pair({"progress":original.progress})
	book.setup(true)
	check(book.history.size()==1 and book.history[0].run==first.run and book.friendship and book.last_tape.is_empty(),
		"standalone v1 progression keeps its existing award")
	# A v1 writer could replace the replay first and leave progress behind.
	raw(journal._path("take"),latest.take)
	book.setup(true)
	check(book.history.size()==1 and book.history[0].run==first.run and book.last_tape.is_empty(),
		"omit unrelated replay when no matching v1 tape survives")
	raw(journal._path("take")+".bak",original.take)
	expect_save(book,first,1,true,"v1 split write finds a matching backup")
	reset_pair(latest)
	for name in SLOTS: raw(journal._path(name)+".bak",original[name])
	expect_save(book,second,2,false,"restore baseline")
	return true

func malformed_tapes(tape:Dictionary)->void:
	for key in ["next","step","rng","session","shift"]:
		var damaged:=tape.duplicate(true)
		damaged.checkpoints[0][key]=null
		check(not journal._compatible(damaged),"reject invalid checkpoint "+key)
	for key in ["tick","observed","scene","ok","score","owner"]:
		var damaged:=tape.duplicate(true)
		damaged.events[0][key]=[null]
		check(not journal._compatible(damaged),"reject invalid event "+key)
	var reversed:=tape.duplicate(true)
	reversed.events[2].tick=0
	check(not journal._compatible(reversed),"reject decreasing ticks")
	var invalid:=tape.duplicate(true)
	invalid.checkpoints[1].session.paused="no"
	check(not journal._compatible(invalid),"reject mistyped session fields")
	invalid=tape.duplicate(true)
	invalid.events[0].id="home"
	check(not journal._compatible(invalid),"reject commands that would leave playback")
	invalid=tape.duplicate(true)
	invalid.checkpoints[0].session.beat=999
	check(not journal._compatible(invalid),"reject out-of-bounds chapter")
	invalid=tape.duplicate(true)
	invalid.checkpoints[1].next=invalid.events.size()+1
	check(not journal._compatible(invalid),"reject out-of-bounds event index")

func shift_checks()->void:
	var actor:=Session.new()
	actor.setup("zoo-shift",56)
	actor.shift.set_rehearsal_mode(true)
	journal.begin(actor)
	check(not journal.enabled,"practice is never eligible for a saved result")
	actor.shift.set_rehearsal_mode(false)
	journal.begin(actor)
	journal.perform(actor,"signal","qa")
	journal.checkpoint(actor)
	var cp:Dictionary=journal.record.checkpoints.back()
	check(journal._valid_shift(cp.shift,cp.session),"valid signal checkpoint")
	cp.shift.sequence=[]
	check(not journal._valid_shift(cp.shift,cp.session),"reject missing signal order")
	cp.shift.track=8
	check(not journal._valid_shift(cp.shift,cp.session),"reject out-of-bounds track")

func exercise()->bool:
	shift_checks()
	var first:=record_episode(117)
	if first.is_empty(): return false
	var second:=record_episode(118)
	if second.is_empty(): return false
	var book:=Ledger.new()
	expect_save(book,second,2,false,"latest committed take")
	if not transaction_checks(first,second,book): return false
	verify_replay(book,second)
	malformed_tapes(book.last_tape)
	var take:=journal._path("take")
	var progress:=journal._path("progress")
	var earlier:=book.last_tape.duplicate(true)
	for cp in earlier.checkpoints:
		cp.session.erase("card_compare")
		cp.shift.erase("proof_source")
	envelope(take,earlier)
	expect_save(book,second,2,false,"v1 checkpoints without later optional fields")
	verify_replay(book,second)
	var duplicate:=book._read("progress")
	duplicate.results.append(duplicate.results.front())
	check(not journal._write("progress",duplicate),"duplicate run cannot replace good progress")
	duplicate.results.pop_back()
	duplicate.schema="unknown"
	check(not journal._write("progress",duplicate),"unknown schema cannot replace good progress")
	# A complete temporary copy is preferred only once the primary is gone.
	for slot in SLOTS:
		var path:=journal._path(slot)
		check(DirAccess.copy_absolute(path+".bak",path+".part")==OK,"stage stale part")
	expect_save(book,second,2,false,"ignore stale part")
	for slot in SLOTS:
		var path:=journal._path(slot)
		check(DirAccess.rename_absolute(path,path+".part")==OK,"interrupt final rename")
	expect_save(book,second,2,true,"recover complete staged save")
	var bad_progress:=book._read("progress")
	bad_progress.results[0].points="many"
	envelope(progress,bad_progress)
	var bad_take:=book.last_tape.duplicate(true)
	bad_take.checkpoints[0].session.cast=[]
	envelope(take,bad_take)
	raw(progress+".part","{")
	raw(take+".part",JSON.stringify({"body":"{}","digest":"wrong"}))
	expect_save(book,first,1,true,"reject malformed but checksummed primaries and broken staging")
	verify_replay(book,first)
	expect_save(book,first,1,true,"replay never writes progress")
	journal=book
	var third:=record_episode(119)
	if third.is_empty(): return false
	expect_save(book,third,2,false,"successful commit after corrupt primary")
	raw(take,"{")
	raw(progress,"{")
	expect_save(book,first,1,true,"preserve the good backup across another write")
	for slot in SLOTS:
		var path:=journal._path(slot)
		check(DirAccess.rename_absolute(path+".bak",path+".part")==OK,"isolate the staged save")
	expect_save(book,first,1,true,"recover from staging alone")
	var fourth:=record_episode(120)
	if fourth.is_empty(): return false
	expect_save(book,fourth,2,false,"save after recovery from staging")
	raw(take,"{")
	raw(progress,"{")
	expect_save(book,first,1,true,"staged copy was protected before reuse")
	for slot in SLOTS:
		raw(journal._path(slot)+".bak","[]")
	book.setup(true)
	return check(not book.recovered and not book.friendship and book.history.is_empty()
		and book.last_tape.is_empty(),"all invalid copies leave a usable empty ledger")

func run()->void:
	var qa_dir:="user://meeting-floor-test-"+str(OS.get_process_id())
	for slot in SAVE_FILES:
		for suffix in SUFFIXES:
			if FileAccess.file_exists(qa_dir.path_join(slot+".json"+suffix)):
				print("LEDGER RESTORE needs an unused QA directory")
				quit(2)
				return
	journal.setup(true)
	if not check(journal.file_dir==qa_dir,"isolated QA directory"):
		quit(1)
		return
	check(exercise(),"exercise completed")
	clear_fixtures()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(journal.file_dir))
	print("LEDGER RESTORE ",checks," checks ",failures)
	quit(0 if failures.is_empty() else 1)
