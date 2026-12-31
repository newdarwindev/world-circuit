extends SceneTree
## No sockets, real footage or GPU. The input is a synthetic 96 × 64 chart.
const Worker = preload("res://app/picture_queue.gd")
const SIZE := Vector2i(96,64)
var errors := []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(name:String, ok:bool) -> void:
	checks+=1
	if not ok:errors.append(name)

func packet(kind:int,payload:PackedByteArray) -> PackedByteArray:
	var out:=PackedByteArray()
	out.resize(5)
	out.encode_u32(0,payload.size()+1)
	out[4]=kind
	out.append_array(payload)
	return out

func patch(color:Color,dim:=SIZE) -> PackedByteArray:
	var plane:=Image.create(dim.x,dim.y,false,Image.FORMAT_RGB8)
	plane.fill(color)
	return packet(74,plane.save_jpg_to_buffer(.92))

func next(queue,blue:=false) -> Dictionary:
	var until:=Time.get_ticks_msec()+2500
	while Time.get_ticks_msec()<until:
		var data:Dictionary=queue.take()
		if data.has("error"):return data
		if data.has("image") and (not blue or data.image.get_pixel(0,0).b>.9):return data
		await process_frame
	return {}

func _run() -> void:
	var queue=Worker.new()
	expect("worker started",queue.start(65536,SIZE))
	var status:=packet(83,"{\"offline\":true}".to_utf8_buffer())
	var shot:=packet(86,"{\"v\":1}".to_utf8_buffer())
	var red:=patch(Color.RED)
	var blue:=patch(Color.BLUE)
	var source:=status+red+shot
	var messages:=PackedByteArray()
	for n in range(0,source.size(),3):
		messages.append_array(queue.split(source.slice(n,n+3)))
	expect("partial headers and multiple tags keep metadata in order",messages==status+shot)
	var first:=await next(queue)
	expect("red pixels decoded",first.has("image") and first.image.get_pixel(10,10).r>.93 and first.image.get_size()==SIZE)
	expect("report dimensions and timings",first.get("bytes",0)==red.size()-5 and first.get("decode_us",-1)>=0 and first.get("arrival_us",-1)>0)
	expect("one retrieval only",queue.take().is_empty())
	var dropped:=0
	for k in 42:
		queue.split(red+red+blue)
	await create_timer(.16).timeout
	var last:=await next(queue,true)
	dropped+=int(last.get("skipped",-1))
	expect("latest image survives",last.has("image") and last.image.get_pixel(8,8).b>.93)
	expect("discarded records counted exactly",dropped==125)
	if first.has("image"):expect("immutable prior frame",first.image.get_pixel(0,0).b<.08)
	queue.stop()
	queue.stop()
	expect("no restart after stop",not queue.start(65536,SIZE))
	for malformed in [PackedByteArray([1,0,0,0,86]),PackedByteArray([90,255,5,0,83]),patch(Color.LIME,Vector2i(95,64))]:
		var bad=Worker.new()
		expect("error fixture started",bad.start(65536,SIZE))
		bad.split(malformed)
		var error:=await next(bad)
		expect("unsupported frame refused",error.has("error") and not error.has("image"))
		bad.stop()
	for k in 7:
		var trial=Worker.new()
		expect("shutdown fixture started",trial.start(65536,SIZE))
		if k%2:trial.split(red+red+blue)
		trial.stop()
		expect("idle or busy shutdown",trial.take().is_empty())
	print("PICTURE_QUEUE_QA ",checks," checks / ",errors.size()," failures ",errors)
	quit(0 if errors.is_empty() else 1)
