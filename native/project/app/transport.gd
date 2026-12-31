extends RefCounted
## A single I/O owner for both non-blocking ends of the arcade pipe.
## GPU work and game observations stay on the main thread. An optional
## framed picture queue handles JPEGs for the arcade only.
const MAX_IN:=1440000
const MAX_SEND:=128
var channel: FileAccess
var diagnostics: FileAccess
var worker:=Thread.new()
var pictures: RefCounted
var gate:=Mutex.new()
var halt:=false
var incoming:=PackedByteArray()
var outgoing: Array[PackedByteArray]=[]
var broken:=false
var highwater:=0
var writes:=0
var received_bytes:=0

func start(pipe: FileAccess, other: FileAccess, framing:RefCounted=null) -> bool:
	pictures=framing
	channel=pipe
	diagnostics=other
	return worker.start(_drain)==OK

func _drain() -> void:
	var rest:=850
	while true:
		gate.lock()
		if halt:
			gate.unlock()
			break
		var budget:=MAX_IN-incoming.size()
		var commands:=outgoing
		outgoing=[]
		gate.unlock()
		for command in commands:
			if not channel.store_buffer(command):
				gate.lock()
				broken=true
				gate.unlock()
				return
			writes+=1
		if diagnostics: diagnostics.get_buffer(8192)
		var bytes:=PackedByteArray()
		for k in 32:
			if budget<=0: break
			var chunk:=channel.get_buffer(mini(65536,budget))
			if chunk.is_empty(): break
			budget-=chunk.size()
			bytes.append_array(chunk)
		if bytes.is_empty():
			# Allow a producer to refill a small pipe without busy waiting.
			OS.delay_usec(rest)
			rest=mini(rest+200,1150)
			continue
		rest=155
		var size_in:=bytes.size()
		if pictures:bytes=pictures.split(bytes)
		gate.lock()
		incoming.append_array(bytes)
		highwater=maxi(highwater,incoming.size())
		received_bytes+=size_in
		gate.unlock()

func take() -> PackedByteArray:
	gate.lock()
	var result:=incoming
	incoming=PackedByteArray()
	gate.unlock()
	return result

func healthy() -> bool:
	gate.lock()
	var ok:=not broken and not halt
	gate.unlock()
	return ok

func send(bytes: PackedByteArray) -> bool:
	gate.lock()
	var room:=outgoing.size()<MAX_SEND and not broken and not halt
	if room: outgoing.append(bytes)
	gate.unlock()
	return room

func stop() -> Dictionary:
	gate.lock()
	halt=true
	gate.unlock()
	if worker.is_started(): worker.wait_to_finish()
	pictures=null
	channel=null
	diagnostics=null
	return {"highwater":highwater,"received_bytes":received_bytes,"writes":writes,"unsent":outgoing.size(),"write_error":broken}
