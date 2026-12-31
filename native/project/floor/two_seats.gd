extends RefCounted
## Optimistic revisions for one real PB-01 player with two independent
## operators. A transport acknowledgment is never a player receipt.
const WRITES := ["play_pause","next_cue","advance_to","repeat_fixture","stop_run","seek_cue"]
const TIMEOUT_MS := 4400
var enabled := false
var current := 0
var seen := [0,0]
var pending := {}
var last_actor := -1
var accepted := 0
var blocked := 0
var refusal := ""
var edits := []

func setup(enable:bool, serial:int=0) -> void:
	enabled=enable
	current=maxi(0,serial)
	seen=[current,current]
	pending={}
	last_actor=-1
	accepted=0
	blocked=0
	refusal=""
	edits=[]

func observe(serial:int) -> void:
	if not enabled or serial<=current:return
	var first:=current==0
	current=serial
	if first:seen=[current,current]
	elif pending:
		if pending.get("accepted",false) and current>=pending.after:
			_commit()
	elif last_actor>=0:
		seen[last_actor]=current

func refresh(who:int) -> bool:
	if not enabled or who not in [0,1] or current<=0 or pending:return false
	seen[who]=current
	refusal=""
	return true

func ready(who:int) -> bool:
	if not enabled:return true
	if who not in [0,1] or current==0:return _hold("Wait for the original screen.")
	if pending:return _hold("The other edit is still being checked.")
	if seen[who]!=current:return _hold("Review the new revision, then choose Sync.")
	refusal=""
	return true

func begin(who:int,op:String,now:int) -> bool:
	if not enabled or op not in WRITES:return true
	if not ready(who):return false
	pending={"actor":who,"op":op,"before":current,"request":"","submitted":now,"accepted":false,"after":0}
	return true

func event(kind:String,data:Dictionary) -> void:
	if not enabled or pending.is_empty():return
	var req:=str(data.get("requestId",""))
	if req.is_empty() or pending.op!=str(data.get("action","")):return
	if kind=="paper.action" and pending.request=="" and pending.before==int(data.get("expected_revision",-1)):
		pending.request=req
	if kind!="paper.result" or req!=pending.request:return
	var serial:=int(data.get("view_revision",0))
	if not data.get("result",{}).get("accepted",false):
		cancel("The player declined the edit. Review the revision.")
		return
	if serial<=pending.before:
		cancel("The screen did not change.")
		return
	pending.accepted=true
	pending.after=serial
	if current>=serial:_commit()

func _commit() -> void:
	last_actor=int(pending.actor)
	seen[last_actor]=current
	accepted+=1
	edits.append({"seat":last_actor,"action":pending.op,"before":pending.before,"after":pending.after})
	if edits.size()>96:edits.pop_front()
	refusal=""
	pending={}

func _hold(reason:String) -> bool:
	blocked+=1
	refusal=reason
	return false

func cancel(reason:String) -> void:
	if not pending:return
	pending={}
	_hold(reason)

func step(now:int) -> void:
	if pending and now-int(pending.submitted)>TIMEOUT_MS:cancel("No receipt arrived. Check the screen and try again.")

func summary(who:int) -> String:
	var letter:="A" if who==0 else "B"
	if pending:return "Seat %s   /   waiting for the player"%["A" if pending.actor==0 else "B"]
	return "Seat %s   /   view %d   ·   %s"%[letter,current,"current" if current==seen[who] else "sync required"]
