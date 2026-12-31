extends RefCounted
## Split the arcade stream on the pipe reader. Status and board messages remain
## in order. Only pictures are replaceable, before and after JPEG decoding.
## The decoder never touches a node, renderer, input, or the pipe itself.

var _left := PackedByteArray()
var _mutex := Mutex.new()
var _ready := Semaphore.new()
var _thread := Thread.new()
var _limit := 0
var _dimensions := Vector2i.ZERO
var _halt := false
var _error := ""
var _next := PackedByteArray()
var _arrival := 0
var _decoded := {}
var _skipped := 0

func start(limit:int, dimensions:Vector2i) -> bool:
	if _thread.is_started() or _halt or limit < 2 or dimensions.x<=0 or dimensions.y<=0:
		return false
	_limit=limit
	_dimensions=dimensions
	return _thread.start(_run)==OK

func _fault(message:String) -> void:
	_mutex.lock()
	if _error.is_empty():_error=message
	_halt=true
	_mutex.unlock()
	_ready.post()

# Only the pipe reader calls split(). Retain at most one incomplete record.
func split(bytes:PackedByteArray) -> PackedByteArray:
	var state:=PackedByteArray()
	_mutex.lock()
	var done:=_halt
	_mutex.unlock()
	if done:
		_left=PackedByteArray()
		return state
	if _left.size()+bytes.size()>_limit*2:
		_left=PackedByteArray()
		_fault("Frame queue exceeded its bound.")
		return state
	_left.append_array(bytes)
	var cursor:=0
	while _left.size()-cursor>=5:
		var count:=_left.decode_u32(cursor)
		if count<2 or count>_limit:
			_left=PackedByteArray()
			_fault("Invalid frame size.")
			return state
		var end:=cursor+4+count
		if end>_left.size():break
		if _left[cursor+4]==74:
			var jpg:=_left.slice(cursor+5,end)
			_mutex.lock()
			var notify:=_next.is_empty()
			if not notify:_skipped+=1
			_next=jpg
			_arrival=Time.get_ticks_usec()
			_mutex.unlock()
			if notify:_ready.post()
		else:
			state.append_array(_left.slice(cursor,end))
		cursor=end
	if cursor>0:_left=_left.slice(cursor)
	return state

func _run() -> void:
	while true:
		_ready.wait()
		_mutex.lock()
		if _halt:
			_mutex.unlock()
			return
		var jpg:=_next
		var queued:=_arrival
		_next=PackedByteArray()
		_mutex.unlock()
		var begin:=Time.get_ticks_usec()
		var image:=Image.new()
		if image.load_jpg_from_buffer(jpg)!=OK or image.get_size()!=_dimensions:
			_fault("Unsupported arcade picture.")
			return
		var usec:=Time.get_ticks_usec()-begin
		_mutex.lock()
		if not _decoded.is_empty():_skipped+=1
		_decoded={"image":image,"decode_us":usec,"bytes":jpg.size(),"arrival_us":queued}
		_mutex.unlock()

# Main thread acquires sole ownership of the finished Image.
func take() -> Dictionary:
	_mutex.lock()
	var frame:=_decoded
	_decoded={}
	if _error!="":
		frame={"error":_error}
	elif not frame.is_empty():
		frame.skipped=_skipped
		_skipped=0
	_mutex.unlock()
	return frame

# Join the pipe reader first. Wake an idle decoder as well as one processing.
func stop() -> void:
	_mutex.lock()
	_halt=true
	_mutex.unlock()
	_ready.post()
	if _thread.is_started():_thread.wait_to_finish()
	_next=PackedByteArray()
	_decoded={}
	_left=PackedByteArray()
