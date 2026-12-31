extends RefCounted
## Opt-in progressive public rehearsal. One full choice prefix plus cut points
## lets a late observer recover skipped file copies without skipping a cue.
## No pixel, text, voice, input device or workstation state enters this file.
const Relay=preload("res://floor/public_relay.gd")
const SCHEMA:="wc-public-screening/1"
const LIMIT:=240
const TICKS:=18000
const PERIOD:=90
const IN_NAME:="screen-in.json"
const OUT_NAME:="screen-out.json"
var validator:=Relay.new()
var cuts:Array=[]
var latest:Dictionary={}
var take:=""
var ended:=false
var active:=false
var folder:=""
var issue:=""
var seen:=""
var wait_to:=0
var written:=0
var _read_cuts:Array=[]
var _read_completed:=false

func reset(dir:String)->void:
	cuts=[]
	latest={}
	take=""
	folder=ProjectSettings.globalize_path(dir)
	active=false
	ended=false
	issue=""
	seen=""
	_read_cuts=[]
	_read_completed=false
	wait_to=0
	written=0
	validator.reset_receiver()

func start(dir:String)->void:
	reset(dir)
	take=(str(Time.get_ticks_usec())+"-"+str(Time.get_unix_time_from_system())).sha256_text().left(16)
	active=true

func serialize(packet:Dictionary,points:Array,final:bool)->PackedByteArray:
	var value:={"schema":SCHEMA,"take":take,"packet":packet,"cuts":points,"ended":final}
	return JSON.stringify(value,"",true,true).to_utf8_buffer()

func _write(bytes:PackedByteArray)->bool:
	if folder.is_empty() or bytes.size()>Relay.MAX_FILE_BYTES:return false
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:return false
	var path:=folder.path_join(OUT_NAME)
	var f:=FileAccess.open(path+".part",FileAccess.WRITE)
	if not f:return false
	f.store_buffer(bytes)
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if ok and DirAccess.rename_absolute(path+".part",path)==OK:return true
	DirAccess.remove_absolute(path+".part")
	return false

func finish()->bool:
	if not active:return false
	active=false
	ended=true
	if latest.is_empty():return true
	if _write(serialize(latest,cuts,true)):return true
	issue="Could not close the screening file."
	return false

func _halt(reason:String)->bool:
	issue=reason
	finish()
	return false

func advance(session,force:=false)->bool:
	if not active:return false
	if session.mode not in Relay.MODES or session.replaying or session.shift.rehearsal_mode:
		return _halt("Screening stopped before a change of activity.")
	var tick:=roundi(session.instant*60.)
	if tick>TICKS or cuts.size()>=LIMIT:return _halt("The local screening reached its time limit.")
	if session.history.is_empty() or tick<1 or (tick<wait_to and not force):return false
	if not latest.is_empty() and tick<=int(latest.end_tick):return false
	var packet:=validator.packet_from_session(session,cuts.size()+1)
	if not packet.has("schema"):return _halt("Screening stopped. This beat needs additional evidence.")
	if not latest.is_empty():
		if packet.mode!=latest.mode or packet.seed!=latest.seed or packet.events.slice(0,latest.events.size())!=latest.events:
			return _halt("Screening stopped before a new take.")
	var points:=cuts.duplicate()
	points.append([packet.end_tick,packet.count])
	var bytes:=serialize(packet,points,false)
	if not _write(bytes):return _halt("This local screening could not be saved.")
	cuts=points
	latest=packet
	wait_to=tick+PERIOD
	written+=1
	return true

func _number(v:Variant,max_value:int)->bool:
	return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(v) and v>0 and v<=max_value and float(v)==floorf(v)

func validate(data:Variant)->bool:
	if not data is Dictionary or data.size()!=5 or data.get("schema")!=SCHEMA:return false
	if typeof(data.get("ended"))!=TYPE_BOOL or not data.get("cuts") is Array or not data.get("packet") is Dictionary:return false
	if typeof(data.get("take"))!=TYPE_STRING or data.take.length()!=16:return false
	for c in data.take:
		if c not in "0123456789abcdef":return false
	var packet:Dictionary=data.packet
	if not validator.validate_packet(packet).get("accepted",false):return false
	if data.cuts.is_empty() or data.cuts.size()>LIMIT or int(packet.serial)!=data.cuts.size():return false
	var prev:=0
	var count:=0
	for item in data.cuts:
		if not item is Array or item.size()!=2 or not _number(item[0],TICKS) or not _number(item[1],packet.events.size()):return false
		if item[0]<=prev or item[1]<count:return false
		if packet.events[int(item[1])-1].tick>item[0]:return false
		if item[1]<packet.count and packet.events[int(item[1])].tick<item[0]:return false
		prev=int(item[0])
		count=int(item[1])
	return int(packet.count)==count and int(packet.end_tick)==prev

func read_next(serial:int)->Dictionary:
	if folder.is_empty() or serial<1 or serial>LIMIT+1:return {}
	var path:=folder.path_join(IN_NAME)
	if not FileAccess.file_exists(path):return {}
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>Relay.MAX_FILE_BYTES:
		issue="Oversized or unavailable screening held."
		return {}
	var raw:=f.get_as_text()
	f.close()
	var decoder:=JSON.new()
	if decoder.parse(raw)!=OK:
		issue="Waiting for the rest of the screening file."
		return {}
	var data:Variant=decoder.data
	if not validate(data):
		issue="Waiting for a complete screening file."
		return {}
	if not seen.is_empty() and data.take!=seen:
		issue="A new take arrived. Reopen Observer to watch it."
		return {}
	if serial!=_read_cuts.size()+1 or data.cuts.size()<_read_cuts.size() or data.cuts.slice(0,_read_cuts.size())!=_read_cuts:
		issue="Earlier screening or changed cuts held."
		return {}
	issue=""
	if serial>data.cuts.size():
		_read_completed=data.ended
		return {}
	if _read_completed:
		issue="The completed take is locked."
		return {}
	var points:Array=data.cuts[serial-1]
	var prefix:Dictionary=data.packet.duplicate(true)
	prefix.serial=serial
	prefix.end_tick=int(points[0])
	prefix.count=int(points[1])
	prefix.events=prefix.events.slice(0,prefix.count)
	return {"packet":prefix,"id":data.take,"cut":points,"finished":data.ended and serial==data.cuts.size()}

func consumed(row:Dictionary)->void:
	seen=row.id
	_read_cuts.append(row.cut)
	_read_completed=row.finished

func complete()->bool:
	return _read_completed
