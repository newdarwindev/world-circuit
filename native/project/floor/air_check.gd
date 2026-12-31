extends RefCounted
## Paper Bay goes on air. This optional, unsaved episode uses a single known
## fictional rehearsal. It never reads a private article or sends a reply.
const Reader = preload("res://partners/mail_io.gd")
const EXERCISE := ["sample-relay-1","sample-relay-2","sample-relay-3"]
const TRACE := [0,115,150,285,315,440]
const CUES := ["blue","preview","accept","reject","discard","restore"]
const TITLES := ["Return to blue","Preview","Accept R18","Check R19","Discard draft","Restore R17"]
var active:=false
var complete:=false
var revision:=-1
var player:=-1
var hint:=""

func reset() -> void:
	active=false
	complete=false
	revision=-1
	player=-1
	hint=""

func offered(r) -> bool:
	return not r.demo and not r.private_active() and not r._linked and not r.ledger.playback \
		and not r.s.replaying and r.s.mode=="director-cut" and r.s.scene=="result" \
		and r.s.evidence.cards.get("caption_fact")=="18:40 departure" and r.s.handover_count==1

func returned(r) -> bool:
	if not r.synthetic_mail or not r.private_mail or r.demo or not r.mail:return false
	var m=r.mail
	return r.fleet.slot==1 and r.fleet.done and not r.fleet.fault and m.verified \
		and m.challenge_complete and m.challenge_progress().receipt_verified and m.challenge_thread_id=="sample-relay" \
		and m.challenge_message_ids==EXERCISE and m.challenge_read_ids.size()==3 \
		and not m.challenge_recognition.is_empty() and r.s.owner==0 and r.s.handover_count==2 \
		and m.desk.io and m.desk.io.synthetic and FileAccess.get_sha256(Reader.REHEARSAL)==Reader.REHEARSAL_HASH

func on_set(r) -> bool:
	return active and not r.demo and not r.private_active() and not r._linked \
		and r.activity=="stean" and r.s.mode=="stage" and r.seat.active==r.seat.BAY \
		and r.browser.online and not r.browser.problem and player==r.browser.pid and player>0

func restored(r) -> bool:
	return on_set(r) and r.seat.request<0 and r.seat.passed and r.seat.revision_ledger==TRACE \
		and r.seat.last_confirmed==440 and r.seat.last_revision=="R17" \
		and r.paper.get("mode")=="Paused" and r.paper.get("time_seconds")==440 \
		and not r.seat.interruption and r.seat.awaiting.is_empty()

func accepted(r) -> bool:
	return complete and restored(r) and revision==r.paper.get("view_revision",-1)

func prompt(r) -> String:
	if accepted(r):return "New departure confirmed  ·  18:10 on R17. Play the next take on the tablet."
	if complete:return "Paper Bay changed. Check the new view before confirming again."
	if restored(r):return hint if hint else "The new thread replaces the old card. Which departure did Lion read?"
	if r.seat.request>=0:return "Waiting for Paper Bay to confirm the edit…"
	return "Eagle needs the blue copy back. Check each change before choosing a caption."

func controls(r) -> Array:
	if accepted(r):return [["air-replay","Show Signal Jam"],["hand-over","Pass Deck"],["home","Finish"]]
	if complete:return [["air-recheck","Check again"],["home","Finish"]]
	if restored(r):return [["air-1740","17:40"],["air-1810","18:10"],["air-1840","18:40"],["stean","Workspace"]]
	var pos:int=r.seat.revision_ledger.size()
	if pos>=TRACE.size() or r.seat.revision_ledger!=TRACE.slice(0,pos):
		return [["air-recheck","Restart review"],["home","Exit"]]
	return [["seat-"+CUES[pos],TITLES[pos]],["stean","Workspace"],["lens","Reduce" if r.magnify else "Enlarge"],["home","Exit"]]

func act(r,id:String,who:int,source:String) -> bool:
	if source not in ["player","keyboard"] or r.demo or r.s.paused or r.panel or r.s.replaying or r.ledger.playback or r._linked:return false
	if id=="air-mail":
		if not offered(r):return false
		return r.fleet.start(r,1,true)
	if id in ["air-bay","air-recheck"]:
		if id=="air-bay":
			if not returned(r):return false
		else:
			if not on_set(r) or accepted(r) or r.s.blocked() or r.seat.request>=0:return false
			if not r._allowed("work-input",who,source):return false
		# End Gnus before creating a fresh player. Only the public route is
		# carried across. Even its local receipt stays behind in the reader.
		if id=="air-bay":r.close_private()
		r._end_bridge()
		r.enter("stage")
		if not r.open_seat():return false
		r.panel=""
		active=true
		player=r.browser.pid
		return true
	if not on_set(r) or r.s.blocked() or not r.seat.queue.is_empty() or not r._allowed("work-input",who,source):return false
	if not restored(r):return false
	if id=="air-replay":
		if not accepted(r):return false
		r._end_bridge()
		r.enter("stage")
		return r.play_on_set("signal")
	if complete:return false
	match id:
		"air-1740":hint="17:40 is boarding in this thread. Check the departure line."
		"air-1840":hint="18:40 belongs to the first card. Use Lion’s new message."
		"air-1810":
			if not r.s.animate("show-screen"):return false
			complete=true
			revision=int(r.paper.view_revision)
			hint=""
			return true
	return false
