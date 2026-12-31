extends SceneTree
## Deterministic 8 fps rehearsal checks for Director's Cut and fictional evidence.
const Session = preload("res://floor/session.gd")
var failures: Array[String] = []
var checks: Array[Dictionary] = []

func check(label: String, ok: bool, evidence: Dictionary = {}) -> void:
	checks.append({"name":label,"passed":ok,"evidence":evidence})
	if not ok: failures.append(label)

func settle(s, limit := 240) -> void:
	for i in limit:
		if not s.blocked(): return
		s.advance(1.0/8.0)

func tap(s, id: String, expected := true) -> bool:
	var ok: bool = s.handle(id,"qa")
	check("action:"+id,ok==expected,{"scene":s.scene,"action":id,"accepted":ok})
	await settle(s)
	return ok

func run() -> void:
	var s=Session.new()
	s.setup("director-cut",17)
	check("defaults-lion-eagle",s.cast.slice(0,2)==["lion","eagle"],{"cast":s.cast})
	check("meeting-stage-source-loaded",s.evidence.get("source_schema","")=="meeting-lab-stage-source/1" and s.evidence.get("source_facts",{}).get("fixture",{}).get("fps",0)==8)
	await tap(s,"agree")
	check("granted-fictional-page",s.scene=="amber" and s.live_a and s.live_b)
	await tap(s,"switch-board",false)
	await tap(s,"request")
	check("eagle-is-board-owner",s.scene=="close-turn" and s.evidence.board.handoff_log.size()==1 and s.evidence.board.handoff_log[0].owner=="Eagle")
	await tap(s,"switch-board")
	check("turn-log-review",s.scene=="counter" and s.board_snapshot().count_known==false)
	await tap(s,"inspect-log")
	await tap(s,"mail-question")
	check("mail-submission-not-ack",s.scene=="board-mail" and not s.evidence.board.has("follow_up"))
	await tap(s,"continue")
	check("unresolved-count-preserved",s.scene=="two-live-intro" and not s.board_snapshot().count_known)
	await tap(s,"continue")
	check("separate-live-feeds",s.scene=="feeds" and s.live_a and s.live_b)
	for frame in range(0,24): s.observe(frame,frame)
	await tap(s,"close-b",false)
	await tap(s,"retry")
	for frame in range(24,48): s.observe(frame,frame)
	await tap(s,"close-a")
	var proof: int=s.proof_b
	for frame in range(49,88): s.observe(frame,frame)
	check("witness-40-distinct-frames",s.witness==39,{"proof_b":proof,"witness":s.witness,"fps":8})
	# One more distinct presented frame reaches the fixture's 40 post-cut samples.
	s.observe(88,88)
	check("witness-late-result",s.witness==40 and s.scene=="witness")
	await tap(s,"confirm")
	await tap(s,"show-screen")
	await tap(s,"hand-over")
	await tap(s,"wave")
	check("card-a-entry",s.scene=="card-a")
	await tap(s,"show-card-a")
	check("card-a-unlabeled",s.evidence.cards.A.labels.is_empty())
	await tap(s,"compare")
	await tap(s,"quiet")
	await tap(s,"show-page")
	check("card-b-labeled",s.evidence.cards.B.rows["18:40"]=="departure")
	await tap(s,"read-early",false)
	await tap(s,"read-depart")
	check("spoken-fact-separated",s.spoken.contains("18:40") and s.caption.is_empty())
	await tap(s,"caption-early")
	await tap(s,"continue",false)
	await tap(s,"caption-depart")
	await tap(s,"continue")
	check("caption-verifies-card",s.scene=="notes" and s.evidence.cards.caption_fact=="18:40 departure")
	# Verify pause blocks time and commands; a stale result after stop cannot reopen the take.
	var p=Session.new(); p.setup("director-cut",21)
	await tap(p,"pause")
	var age: float=p.instant
	check("pause-rejects-input",not p.handle("agree","qa") and p.instant==age)
	p.advance(.5)
	check("pause-freezes-animation",p.instant==age)
	await tap(p,"resume")
	await tap(p,"stop")
	var stopped_round: int=p.round_id
	check("late-result-rejected",not p.handle("confirm","late") and p.scene=="stopped" and p.round_id==stopped_round)
	# Repeated inputs are idempotent while the matching take is already running.
	var d=Session.new(); d.setup("director-cut",3)
	await tap(d,"agree")
	var take_count: int=d.takes
	await tap(d,"agree",false)
	check("duplicate-does-not-start-second-take",d.takes==take_count)
	print("DIRECTOR_QA ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _initialize() -> void:
	run.call_deferred()
