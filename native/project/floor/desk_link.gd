extends RefCounted
## Desk Raid commits a move only when it sees the expected player revision
## AND the corresponding slip inside the original PB-01 receipts panel.
## Detached practice reads a local graph and retains a different source tag.
var cue := 0
var armed := false
var viewing := false
var previous := -1
var seq := 0
var base := -1
var online_evidence := []
var route := ""

func reset(room) -> void:
	if viewing and room.browser.online and room.seat.active==room.seat.BAY:
		room.seat.paper_action("close_receipts")
	viewing=false
	armed=false
	cue=0

func source(room) -> String:
	if not room.s.shift.fixture_kind.begins_with("pinned"):return "graph-offline"
	if room.surface_kind==2 or room.seat.season==2 or room.seat.active!=room.seat.BAY:return "graph-offline"
	if room.browser.problem:return "graph-offline"
	return "paper-bay-live"

func tick(room) -> void:
	var s=room.s
	var sh=s.shift
	var seat=room.seat
	var link=room.browser
	if s.mode!="zoo-shift" or s.scene!="raid" or s.replaying:
		if cue>0 or viewing:reset(room)
		previous=-1
		return
	if room.private_active() or s.paused:return
	if previous!=sh.turn:
		reset(room)
		previous=sh.turn
		if sh.turn==0:
			online_evidence.clear()
			room.rushes.build_image=null
		if source(room)=="paper-bay-live":
			if link.pid<=0:link.start()
			elif link.online:link.send({"op":"resume"})
		route=source(room)
	if not sh.waiting:
		if cue>0:reset(room)
		if room.browser.problem and route=="paper-bay-live":
			route=source(room)
			room.notice("The browser is offline. Desk Raid will use the local cue sheet.")
		return
	if cue!=sh.expected_node:
		reset(room)
		cue=sh.expected_node
		route=source(room)
		s.requested=""
		seq+=1
	if cue not in [34,64,91] or s.blocked():return
	var row:Dictionary=sh.harbor_node(cue)
	if not row.get("slip") is Dictionary or not row.get("active") is Dictionary:return
	var slip:=str(row.slip.id)
	var revision:=str(row.active.revision)
	if route!="paper-bay-live":
		if sh.response_secs>=.25 and room.ledger.receive(s,cue,revision,slip,route):
			room.notice("Local cue sheet   ·   "+slip+" / "+revision+"   ·   No live check")
			reset(room)
		return
	if not link.online or seat.active!=seat.BAY or seat.locks or seat.lock_pending:return
	if not armed:
		if seat.request>=0:return
		if not room.paper.get("receipts",[]).is_empty():
			if not viewing:seat.paper_action("close_receipts")
			viewing=true
			return
		viewing=false
		base=link.received
		if seat.advance_to((cue-1)*5):armed=true
		return
	if seat.request>=0 or link.received<=base:return
	var visible:Dictionary=room.paper
	if visible.get("mode")!="Paused":return
	if visible.get("fixture")!="PB-01" or int(visible.get("time_seconds",-1))!=(cue-1)*5:return
	if not str(visible.get("visible_fixture_text","")).contains(revision):return
	if not viewing:
		if seat.paper_action("open_receipts"):
			viewing=true
			base=link.received
		return
	var receipt := ""
	for item in visible.get("receipts",[]):
		if item is Dictionary and item.get("slip")==slip and item.get("result")==sh.SLIP_RESULTS[slip]:
			receipt=str(item.result)
	if receipt.is_empty() or (row.slip.result!=receipt):return
	if room.ledger.receive(s,cue,revision,slip,route):
		online_evidence.append({"fixture":"PB-01","cue":cue,"at":int(visible.time_seconds),"revision":revision,"slip":slip,"result":receipt,"video_frame":link.received})
		if cue==34:room.rushes.remember_slip(link.pixels,online_evidence.back())
		room.notice("Paper Bay   ·   "+slip+"   /   "+receipt+"   ·   "+revision)
		reset(room)
