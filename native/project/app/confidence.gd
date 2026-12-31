extends RefCounted
## Bounded post-bind check for a Camera 2 view on the physical 3D monitor.
## The two textures belong to this scene. No desktop capture, no stored pixels,
## no readback in steady state. A change of selection cancels pending checks.
var ticks:=-1
var status:="off"
var attempts:=0
var reads:=0
var recovery_count:=0
var camera_restarts:=0
var measured:={}
var source:={}
var host_id:=0
var size:=Vector2i.ZERO
var armed:=false
var serial:=0
var endpoint:=Vector2i.ZERO

static func scan(image:Image,device=null,cam:Camera3D=null)->Dictionary:
	var samples:=0
	var black:=0
	var peak:=0.
	var low:=1.
	var mean:=0.
	if not image or image.is_empty():return {"seen":0,"dark":0,"signal":false,"blackout":false}
	var dim:=Vector2(image.get_size())
	var bounds:=Rect2(Vector2.ONE,dim-Vector2.ONE*2.)
	for row in 13:
		for col in 21:
			var uv:=Vector2(.09+.82*(col+.5)/21.,.1+.8*(row+.5)/13.)
			var p:Vector2=device.position_on_screen(cam,uv) if device else uv*dim
			if not bounds.has_point(p):continue
			var c:=image.get_pixelv(Vector2i(p))
			var v:=.2126*c.r+.7152*c.g+.0722*c.b
			if v<=.035:black+=1
			samples+=1
			mean+=v
			peak=maxf(peak,v)
			low=minf(low,v)
	return {"seen":samples,"dark":black,"mean":mean/maxi(1,samples),"range":peak-low,
		"signal":samples>=32 and peak-low>.06 and black<samples*.97,
		"blackout":samples>=32 and black>=samples*.985 and mean/maxi(1,samples)<.019}

func close()->void:
	if status=="off":return
	status="off"
	serial+=1
	ticks=-1
	host_id=0
	size=Vector2i.ZERO
	armed=false

func follow(stage)->void:
	if stage.feed_id!=1 or stage.board.enabled or stage.view_mode!="room" or stage.camera_id!="A" or DisplayServer.get_name()=="headless":
		close()
		return
	var display:Vector2i=stage.get_window().size
	if host_id!=stage.device.get_instance_id() or size!=stage.alternate.size or endpoint!=display:
		host_id=stage.device.get_instance_id()
		size=stage.alternate.size
		endpoint=display
		attempts=0
		serial+=1
		status="warming"
		ticks=3
		armed=false
	if ticks<0 or armed:return
	if ticks>0:
		ticks-=1
		return
	armed=true
	RenderingServer.frame_post_draw.connect(inspect.bind(weakref(stage),serial),CONNECT_ONE_SHOT)

func inspect(weak:WeakRef,stamp:int)->void:
	if stamp!=serial:return
	armed=false
	ticks=-1
	var stage=weak.get_ref()
	if not stage or not stage.is_inside_tree() or stage.feed_id!=1 or stage.view_mode!="room" or stage.camera_id!="A" or stage.board.enabled or stage.circuit.active:
		close()
		return
	if host_id!=stage.device.get_instance_id() or stage.alternate.size!=size:
		close()
		return
	reads+=1
	measured=scan(stage.get_viewport().get_texture().get_image(),stage.device,stage.program)
	if not measured.blackout:
		status=("recovered" if attempts else "ready") if measured.signal else "unmeasured"
		if status=="recovered":recovery_count+=1
		return
	# Distinguish loss of the source from loss of the binding. Never redraw
	# a cached still and never infer success from the material assignment.
	source=scan(stage.alternate.get_texture().get_image())
	if attempts>=2:
		status="no-signal"
		stage.deck.info("Camera 2 isn’t visible. Choose another source.",4.)
		return
	attempts+=1
	status="rebinding"
	if not source.signal:
		camera_restarts+=1
		stage.reset_camera_two()
	stage.device.rebind(stage.alternate.get_texture())
	ticks=2
