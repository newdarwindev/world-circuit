extends RefCounted
## Only the public studio supplies frames. Capture both perspectives together
## before showing the two frozen views to prevent a live viewport cycle.

var step:=-1
var pending:Array[SubViewport]=[]
var held:Array[ImageTexture]=[]
var untitled:ImageTexture
var wait_draws:=0
var build_image:ImageTexture
var frozen:ImageTexture
var source:=""
var frozen_seq:=-1
var ready:=false
var exposure_generation:=0
var written:=-1

func clear_cameras()->void:
	for cam in pending:
		if is_instance_valid(cam):cam.queue_free()
	pending.clear()
	exposure_generation+=1
	written=-1

func reset(board,keep_build:=false)->void:
	clear_cameras()
	held.clear()
	untitled=null
	wait_draws=0
	frozen=null
	frozen_seq=-1
	ready=false
	step=-1
	source=""
	board.clear_duel_views()
	board.duel_credit=""
	if not keep_build:build_image=null

func remember_slip(surface:Texture2D,proof:Dictionary)->bool:
	# Only the confirmed fictional Desk Raid fixture supplies a thumbnail.
	if proof.get("fixture")!="PB-01" or proof.get("cue")!=34 or proof.get("slip")!="F1" or proof.get("revision")!="R18" or proof.get("result")!="APPLIED":return false
	if DisplayServer.get_name()=="headless" or not surface:return false
	var image:=surface.get_image()
	if image==null or image.is_empty():return false
	if image.get_width()>960:
		image.resize(960,maxi(1,roundi(960.*image.get_height()/image.get_width())),Image.INTERPOLATE_BILINEAR)
	build_image=ImageTexture.create_from_image(image)
	return true

func _expose(studio)->void:
	var prop=studio.deck
	var center:Vector3=prop.to_global(Vector3(prop.screen_center.x,prop.screen_center.y,prop.SCREEN_Z))
	var frame:Basis=prop.global_basis.orthonormalized()
	var side:float=1. if studio.s.owner==0 else -1.
	for i in 2:
		var shot:SubViewport=studio._viewport(Vector2i(384,216) if studio.lite else Vector2i(640,360),true,studio.program.find_world_3d())
		var camera:=Camera3D.new()
		shot.add_child(camera)
		camera.environment=studio.kit.environment
		camera.current=true
		camera.near=.04
		var dx:float=(-.84 if i==0 else .61)*side
		var depth:float=1.86 if i==0 else 1.40
		camera.position=center+frame*Vector3(dx,.36 if i==0 else .23,depth)
		camera.look_at(center+Vector3(0,.14 if i==0 else .03,0))
		camera.fov=38. if i==0 else 32.
		shot.render_target_update_mode=SubViewport.UPDATE_ONCE
		pending.append(shot)
	RenderingServer.frame_post_draw.connect(_develop.bind(exposure_generation),CONNECT_ONE_SHOT)

func _develop(generation:int)->void:
	if generation==exposure_generation:written=generation

func _collect()->bool:
	if pending.size()!=2:return false
	if written!=exposure_generation:return false
	var frames:Array[ImageTexture]=[]
	for shot in pending:
		var frame:=shot.get_texture().get_image()
		if not frame or frame.is_empty():return false
		frames.append(ImageTexture.create_from_image(frame))
	held=frames
	clear_cameras()
	return true

func advance(studio)->void:
	var s=studio.s
	var board=studio.board
	if s.mode!="zoo-shift" or s.scene!="duel" or s.shift.turn<3:
		if step>=0:reset(board,s.mode=="zoo-shift" and s.scene=="retry")
		return
	if DisplayServer.get_name()=="headless":return
	if step!=s.shift.turn-3:
		step=s.shift.turn-3
		ready=false
		source=""
		board.duel_credit=""
		clear_cameras()
		board.clear_duel_views()
		if step==1 and held.size()==2:untitled=held[1]
		held.clear()
		wait_draws=2
		if step==2:
			var partner:Texture2D=studio.feeds[1].texture()
			var image:=partner.get_image()
			if not image or image.is_empty():
				step=-1
				return
			frozen=ImageTexture.create_from_image(image)
			frozen_seq=studio.feeds[1].sequence-1
			source="In the studio   /   %s live and held at frame %03d"%[str(s.cast[1]).capitalize(),frozen_seq]
			board.set_duel_views(null,partner,frozen)
			studio.feeds[1].cue("greet",.92,1.65)
			ready=true
	if ready:
		board.duel_credit=source
		return
	if wait_draws>0:
		wait_draws-=1
		return
	if held.size()!=2:
		if pending.is_empty():
			_expose(studio)
			return
		if not _collect():return
	if step==0:
		# First playable button is Receiver and second is Sender.
		board.set_duel_views(held[0],held[1])
		source="Same device   /   simultaneous camera stills"
	else:
		board.set_duel_views(untitled if untitled else studio.feeds[1].texture(),held[1])
		source="Desk Raid   /   PB-01   ·   F1   ·   R18 applied" if build_image else "Rehearsal slate   /   local build label only"
	board.duel_credit=source
	ready=true
