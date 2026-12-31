extends SceneTree
## Bounded late join and interrupted-copy cases without a display.
const Relay=preload("res://floor/public_relay.gd")
const Tape=preload("res://floor/relay_tape.gd")
const Session=preload("res://floor/session.gd")
var errors:Array=[]
var count:=0

func expect(ok:bool,test:String)->void:
	count+=1
	if not ok:errors.append(test)

func _initialize()->void:run.call_deferred()

func write(path:String,data:Variant)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(data) if data is Dictionary else str(data))
	f.close()

func run()->void:
	var session:=Session.new()
	session.setup("zoo-shift",2345)
	var relay:=Relay.new()
	relay.setup(true)
	var writer:=Tape.new()
	var reader:=Tape.new()
	writer.start(relay.slot_dir)
	reader.reset(relay.slot_dir)
	var input:=writer.folder.path_join(Tape.IN_NAME)
	var output:=writer.folder.path_join(Tape.OUT_NAME)
	expect(not writer.advance(session) and not FileAccess.file_exists(output),"empty session")
	expect(session.handle("signal"),"signal")
	for i in 4:
		for n in 90:session.advance(1./60.)
		expect(writer.advance(session) and writer.written==i+1,"append "+str(i))
		expect(not writer.advance(session,true),"no duplicate")
	expect(writer.finish() and not writer.active and writer.ended,"seal")
	var proof:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(output))
	expect(reader.validate(proof) and proof.cuts.size()==4,"validate output")
	expect(not reader.read_next(1) and not reader.seen,"empty inbox")
	write(input,"{")
	expect(not reader.read_next(1) and not reader.seen,"partial write")
	write(input," ".repeat(65537))
	expect(not reader.read_next(1) and not reader.seen,"oversize held")
	for id in ["unexpected","mode","metadata","early","revision","rewind","counter","id","label","future","wrong","limit","ended"]:
		var mutated:=proof.duplicate(true)
		match id:
			"unexpected":mutated["pixel"]=1
			"mode":mutated.packet.mode="private"
			"metadata":mutated.packet.events[0]["line"]="placeholder"
			"early":mutated.cuts[0][0]=.5
			"revision":mutated.schema="wc-public-screening/2"
			"rewind":mutated.cuts[1][0]=mutated.cuts[0][0]
			"counter":mutated.cuts[1][1]=-1
			"id":mutated.take="g".repeat(16)
			"label":mutated.packet.events[0].scene=[]
			"future":mutated.cuts[0][0]=mutated.cuts[2][0]
			"wrong":mutated.packet.serial=6
			"limit":mutated.cuts[3][0]=18001
			"ended":mutated.ended=0
		expect(not reader.validate(mutated),"reject "+id)
	write(input,proof)
	for serial in range(1,5):
		var row:=reader.read_next(serial)
		if row.is_empty():errors.append("empty cut "+str(serial));break
		expect(relay.receive(row.packet).accepted and relay.last_packet.end_tick==90*serial,"late join %d"%serial)
		reader.consumed(row)
		if serial==2:
			var changed:=proof.duplicate(true)
			changed.take="f".repeat(16)
			write(input,changed)
			expect(not reader.read_next(3),"hold changed take")
			changed=proof.duplicate(true)
			changed.cuts[1][0]-=1
			write(input,changed)
			expect(not reader.read_next(3),"hold changed cut")
			write(input,proof)
	expect(reader.complete() and not reader.read_next(5) and relay.last_packet_serial==4,"one complete series")
	expect(not writer.advance(session,true) and not writer.finish(),"closed sender")
	writer.start(relay.slot_dir)
	session.shift.set_rehearsal_mode(true)
	expect(not writer.advance(session,true) and not writer.active and not writer.latest,"practice suppressed")
	for path in [input,output]:DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(writer.folder)
	print("RELAY_TAPE ",count," checks / ",errors)
	quit(0 if errors.is_empty() else 1)
