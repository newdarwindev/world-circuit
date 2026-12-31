extends SceneTree
## Run the public game state on an exact 60 Hz clock. No scenes, no browser.
const Session = preload("res://floor/session.gd")
const Ledger = preload("res://floor/ledger.gd")
var s:=Session.new()
var logbook:=Ledger.new()
var errors:=[]
var checks:=0

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool,title:String)->bool:
	checks+=1
	if not ok:errors.append(title)
	return ok

func step(count:int=1)->void:
	for i in count:logbook.advance(s,1./60.)

func press(id:String,expected:bool=true)->void:
	check(logbook.perform(s,id,"test")==expected,id+" @ "+s.scene)

func settle()->void:
	for i in 500:
		if not s.blocked():return
		step()
	errors.append("stuck animation "+s.act)

func dial(a:int,b:int)->void:
	if a!=0:press("left" if a==2 else "right")
	if b!=0:press("other-left" if b==2 else "other-right")
	press("lock-a")
	press("lock-b")

func beat()->void:
	for i in 500:
		if absf(s.shift.marker-s.shift.target)<.02:return
		step()
	errors.append("no beat")

func run()->void:
	logbook.setup(true)
	s.setup("zoo-shift",314159)
	logbook.begin(s)
	press("all")
	for i in 3:press("hand-over",false)
	check(s.scene=="retry" and s.score==0,"miss limit")
	press("try")
	for i in 4:
		beat()
		press("hand-over")
		press("hand-over",false)
		settle()
		check(s.handover_count==i+1 and s.score==(i+1)*100,"single score")
	press("further")
	var moves := [[1,1,1,2],[0,2,1,0],[2,0,0,2]]
	for i in 3:
		var m:Array=moves[i]
		dial(m[0],m[1])
		if i==0:
			dial(m[2],m[3])
			step(185)
			check(not s.shift.waiting and s.score==400,"stale timeout")
		if i==0:dial(0,0)
		else:dial(m[2],m[3])
		step(12)
		var k:int=[34,64,91][i]
		var rev: String=["R18","R18","R17"][i]
		var slip: String=["F1","F3","X1"][i]
		check(not logbook.receive(s,k,rev,"wrong","graph-offline"),"wrong slip")
		check(logbook.receive(s,k,rev,slip,"graph-offline"),"sheet result")
		check(not logbook.receive(s,k,rev,slip,"graph-offline"),"duplicate slip")
		settle()
	press("further")
	for i in 4:
		step(370)
		var order:Array=s.shift.board_snapshot().ordered
		if order.is_empty():
			print("NO ORDER ",s.scene," ",s.shift.turn," ",s.caption," ",errors)
			quit(2)
			return
		press("hand-over")
		settle()
		press("receiver")
		if i==0:
			press("s"+str((order[0]+1)%4),false)
			step(370)
			check(s.shift.board_snapshot().ordered==order,"restore previous sequence")
			press("hand-over")
			settle()
			press("receiver")
		for v in order:press("s"+str(v))
		settle()
	press("further")
	for i in 6:
		beat()
		if i<3:press("stamp" if s.shift.receipt()[1] in ["F1","F3","X1"] else "withhold")
		else:press("demo-b" if i==4 else "demo-a")
		settle()
	check(s.scene=="shift-end" and s.score==2350 and s.errors==4 and s.handover_count==9,"full circuit")
	check(logbook.finish(s) and not logbook.finish(s),"one award")
	var restored:=Ledger.new()
	restored.setup(true)
	var raw:=restored._read("take")
	check(not raw.is_empty(),"durable envelope")
	check(not restored.last_tape.is_empty(),"durable replay")
	print("STORAGE ",raw.get("events",[]).size()," events, compatible=",restored._compatible(raw)," end=",raw.get("end",[]))
	for i in restored.last_tape.get("checkpoints",[]).size():
		var clone:=Session.new()
		check(restored.play(clone,i),"start replay "+str(i))
		for n in 14000:
			if not restored.playback:break
			restored.advance(clone,1./60.)
		check(restored.last_error=="" and clone.scene=="shift-end" and clone.score==2350 and clone.handover_count==9,"match "+str(i)+" "+restored.last_error)
	print("SHIFT REPLAY ",checks," checks ",errors)
	quit(1 if errors else 0)
