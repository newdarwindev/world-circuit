extends Control
## One physical room, two cameras, two independent video participants and a
## single embedded workstation. The desktop itself never becomes a texture.
const Kit = preload("res://arena/kit.gd")
const Salon = preload("res://floor/salon.gd")
const LineActing=preload("res://floor/line_acting.gd")
var mouth_sample:Dictionary={}
var spoken_age:=0.
const Ensemble = preload("res://floor/ensemble.gd")
const Deck = preload("res://floor/deck_prop.gd")
const Cards = preload("res://floor/cards.gd")
const InkPen = preload("res://floor/scribe.gd")
const Partner = preload("res://floor/partner.gd")
const Monitor = preload("res://floor/monitor.gd")
const ShiftBoard = preload("res://floor/shift_board.gd")
const Workspace = preload("res://floor/workspace.gd")
const Session = preload("res://floor/session.gd")
const Interview = preload("res://floor/interview.gd")
var s := Session.new()
var take := Interview.new()
var kit := Kit.new()
var salon := Salon.new()
var ensemble := Ensemble.new()
var deck := Deck.new()
var cards := Cards.new()
var scribe := InkPen.new()
var feeds := [Partner.new(),Partner.new()]
var browser := Workspace.new()
var portrait_phone:=preload("res://floor/phone_camera.gd").new()
var portrait_vp:SubViewport
var rushes:=preload("res://floor/duel_rushes.gd").new()
var board := ShiftBoard.new()
var board_vp:SubViewport
var program:SubViewport
var receiver:SubViewport
var lens:Camera3D
var return_lens := Camera3D.new()
var projection_desk = null
var audience:=preload("res://floor/arcade_acting.gd").new()
var monitor := Monitor.new()
var monitor_vp:SubViewport
var call := Monitor.new()
var call_vp:SubViewport
var wall_plane := MeshInstance3D.new()
var wall_material := StandardMaterial3D.new()
var paper := {}
var in_booth := false
var running := false
var lite := false
var cover_mode := 0
var feed_layout := 0
var surface_kind := 0
var backing := ""
var saved_view:Texture2D
var paper_page := ""
var written := false
var current_shot := 0
var freeze_motion := false
var reduced_fx := false
var pulse := ""
var holding := false
var eased_target := Vector3(0,1.57,.35)
var wall_browser := false
var nested_return := false
var split := false
var cut_now := true
var mail_face:Texture2D
var browser_focused := false
var live_frames := 0
var allow_witness:=true
var _feed_beat:=""
var _voice_cue:=-1
var shot_names := ["Two shot","Receiver","Device","Speaker"]
var live_time := 0.0
var original_deck_id := 0
var _last_acts := ""
var _paper_was := false
var _sample := 0
var _prev_ink := false

func _viewport(dims:Vector2i,world:bool,shared:World3D=null) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = dims
	vp.disable_3d = not world
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if world:
		if shared: vp.world_3d = shared
		else: vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_DISABLED if lite else Viewport.MSAA_2X
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	add_child(vp)
	return vp

func _panel(node:Control) -> SubViewport:
	var vp := _viewport(Vector2i(1024,576),false)
	vp.add_child(node)
	node.size = Vector2(1024,576)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return vp

func build_set(low:bool) -> void:
	lite = low
	for i in 2:
		add_child(feeds[i])
		feeds[i].setup(["lion","eagle"][i],low,384 if low else 576,216 if low else 324)
	feeds[1].viewport.get_node("Room/PartnerSet").set_palette("study")
	add_child(browser)
	portrait_phone.show=self
	portrait_phone.mouse_filter=Control.MOUSE_FILTER_IGNORE
	portrait_vp=_viewport(Vector2i(324,576),false)
	portrait_phone.size=Vector2(324,576)
	portrait_vp.add_child(portrait_phone)
	portrait_vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
	board_vp = _panel(board)
	monitor.show = self
	monitor_vp = _panel(monitor)
	call.wall = false
	call.show = self
	call_vp = _panel(call)
	# Do not render a second call feed while the tablet projects a browser,
	# the film, a Gnus page or an already printed card.
	call_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	program = _viewport(Vector2i(1280,720),true)
	program.add_child(kit)
	kit.start(lite)
	kit.sky(Color("415270"),Color("e8d7ac"),Color("422a20"))
	lens = kit.lens
	lens.current = true
	lens.position = Vector3(0,1.91,5.35)
	lens.fov = 34.
	for item in [salon,deck,ensemble,cards,scribe]:
		kit.add_child(item)
		item.setup(kit,lite)
	original_deck_id = deck.get_instance_id()
	_create_wall()
	receiver = _viewport(Vector2i(480,270) if lite else Vector2i(768,432),true,program.find_world_3d())
	receiver.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	receiver.add_child(return_lens)
	return_lens.environment = kit.environment
	return_lens.current = true
	return_lens.near = .035
	return_lens.fov = 34.
	running = true
	camera_update(.016)

func _create_wall() -> void:
	var plane := QuadMesh.new()
	plane.size = Vector2(3.24,1.824)
	wall_plane.mesh = plane
	wall_plane.position = Vector3(0,1.98,-1.337)
	wall_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	wall_material.albedo_texture = monitor_vp.get_texture()
	wall_plane.material_override = wall_material
	kit.add_child(wall_plane)

func route() -> String:
	return backing if not backing.is_empty() else s.route

func screen_source() -> Texture2D:
	if surface_kind == 1 and not browser_focused and saved_view: return saved_view
	return browser.pixels

func freeze_browser() -> void:
	if browser.pixels and surface_kind == 1:
		saved_view = ImageTexture.create_from_image(browser.pixels.get_image())

func device_texture() -> Texture2D:
	if s.mode=="zoo-shift" and s.scene=="duel" and s.shift.turn>=3:
		return portrait_vp.get_texture()
	if projection_desk and projection_desk.opened:
		var screen:Texture2D=projection_desk.picture(false)
		if screen:return screen
	match route():
		"stean":
			# Stop the mirror at its terminal level. A child cannot sample
			# its own returned video through a screen in the set.
			if nested_return:return call_vp.get_texture()
			if browser.pixels and surface_kind != 2: return screen_source()
			return monitor_vp.get_texture()
		"mail":
			if mail_face: return mail_face
		"call":
			if s.mode != "zoo-shift" or s.scene=="relay" and s.shift.turn%2==0:
				return call_vp.get_texture()
		"notes":
			if written or s.act == "write": return scribe.viewport.get_texture()
	if s.mode == "zoo-shift": return board_vp.get_texture()
	if in_booth: return call_vp.get_texture()
	return monitor_vp.get_texture()

func set_detail(cost_level:int) -> void:
	reduced_fx = cost_level > 0
	kit.sun.shadow_enabled = not reduced_fx
	kit.environment.glow_enabled = not lite and not reduced_fx
	kit.environment.ssao_enabled = not lite and not reduced_fx and RenderingServer.get_current_rendering_method()=="forward_plus"
	for p in salon.practicals: p.visible = not reduced_fx
	program.msaa_3d = Viewport.MSAA_DISABLED if lite or reduced_fx else Viewport.MSAA_2X
	receiver.msaa_3d = program.msaa_3d
	for i in 2:
		var dims := Vector2i(320,180) if cost_level > 1 else (Vector2i(384,216) if lite else Vector2i(576,324))
		feeds[i].viewport.size = dims

func camera_update(dt:float) -> void:
	var focus := Vector3(0,1.57,.42)
	var pos := Vector3(0,1.91,5.35)
	var aspect := float(program.size.x)/program.size.y
	var fov := 33.5
	var center := deck.screen_point(Vector2(.5,.5)) if deck.visible else deck.global_position
	if paper_page: center = deck.global_position
	if center.y < .01: center = Vector3(.15,1.3,.48)
	var hand := 1. if s.owner == 0 else -1.
	var rx := center + Vector3(hand*.48,.30,1.22)
	var extent := maxf(deck.screen_width,.62)
	if paper_page: extent = 1.07
	var desired := rad_to_deg(2*atan((extent*.56+.06)/1.28*9./16.))
	if s.act == "write":
		rx = center + Vector3(.23,1.12,.79)
	elif s.act == "beads" or s.flags.has("bead_count"):
		center = ensemble._bead_center(s.owner)-Vector3(0,.12,0)
		rx = center + Vector3(.14,.12,1.31)
		desired = 30.
	if split and feed_layout == 2:
		rx = Vector3(1.12,2.08,3.48)
		return_lens.position = rx
		return_lens.look_at(Vector3(-.76,1.64,.59))
		return_lens.fov = 35.
	else:
		return_lens.position = rx
		return_lens.look_at(center)
		return_lens.fov = clampf(desired,23.,52.)
	current_shot = s.shot
	if (s.act=="beads" or s.flags.has("bead_count")) and current_shot==2:current_shot=1
	if cover_mode == 2 and s.scene == "witness": current_shot = 1
	if current_shot == 0:
		if aspect < 1.68: pos.z = .4+4.95*1.68/maxf(aspect,.64)
	elif current_shot == 1:
		pos = rx
		focus = center
		fov = return_lens.fov + 6.
	elif current_shot == 2:
		focus = center
		pos = focus + deck.global_basis.z.normalized()*1.9
		fov = 33. if not paper_page else 39.
		if s.act == "write":
			focus = Vector3(-1.1,1.52,1.1)
			pos = Vector3(-1.1,3.25,3.45)
			fov = 38.
	elif current_shot == 3:
		var sign_x := -1.0 if s.active_role == 0 else 1.0
		focus = Vector3(sign_x*1.23,1.83,.44)
		pos = Vector3(sign_x*.52,1.99,3.87)
		fov = 29.
	var ease := 1.0 if cut_now or freeze_motion else 1.-exp(-dt*9.)
	eased_target = eased_target.lerp(focus,ease)
	lens.position = lens.position.lerp(pos,ease)
	lens.fov = lerpf(lens.fov,fov,ease)
	if lens.position.distance_squared_to(eased_target)>.01: lens.look_at(eased_target)
	cut_now = false

func update_set(delta:float) -> void:
	if not running: return
	var active := s.active_role
	audience.advance(projection_desk,s.owner,delta,freeze_motion,s.blocked() or in_booth or s.mode!="stage")
	var act := s.act
	var p := s.amount()
	var talking := false
	var spoken_text:=""
	var spoken_fraction:=0.
	var volume:=-1.
	ensemble.count_start=int(s.flags.get("bead_count",0))
	ensemble.count_span=1 if s.flags.has("bead_count") else 5
	if s.flags.has("bead_count") and act.is_empty():
		act="beads"
		p=0.
	if in_booth:
		var cue := take.snapshot()
		active = cue.actor
		s.active_role = active
		talking = cue.speaking and cue.role!="OMITTED"
		spoken_fraction=cue.progress
		spoken_text=cue.line
		if talking and act.is_empty():
			act = "read"
			p = cue.progress
	elif act=="write" and s.cast[0]=="ganesha":
		active=0
		talking=true
		spoken_fraction=p
		spoken_text=LineActing.NOTES
	elif s.scene=="quiet-take" and s.spoken:
		active=1
		if not s.paused:spoken_age+=delta
		talking=spoken_age<2.55 and not s.caption
		spoken_fraction=clampf(spoken_age/2.55,0.,1.)
		spoken_text=s.spoken.get_slice("): ",1)
	else:spoken_age=0.
	if not spoken_text.is_empty() and mouth_sample.get("actor","")==s.cast[active]:
		spoken_fraction=float(mouth_sample.progress)
		volume=float(mouth_sample.amount)
		talking=true
	var packet:=LineActing.frame(spoken_text,spoken_fraction,volume) if talking else Vector4.ZERO
	ensemble.line_pose(active if talking else -1,packet,spoken_fraction,freeze_motion)
	if not s.paused:
		live_time += delta
		for i in 2:
			if feeds[i].actor_name!=s.cast[i]:feeds[i].switch_actor(s.cast[i])
		var beat:="%s/%d/%d/%s/%d"%[s.scene,s.visit,s.takes,act,active]
		if beat!=_feed_beat:
			_feed_beat=beat
			if act=="hand-over":
				feeds[s.origin].cue("pass_out",1.,s.act_duration)
				feeds[1-s.origin].cue("pass_in",.90,s.act_duration)
			elif act in ["show-screen","show-page","show-deck","write"]:
				feeds[active].cue("present",.84,s.act_duration)
				feeds[1-active].cue("react",.78,1.1)
			elif act in ["wave","bow"]:
				feeds[active].cue("greet" if act=="wave" else "react",.9,s.act_duration)
		if talking and _voice_cue!=active:
			feeds[1-active].cue("listen_left" if active==0 else "listen_right",.85,1.35)
		_voice_cue=active if talking else -1
		for i in 2:
			feeds[i].line_speaker=ensemble.speaker
			feeds[i].line_side=i
			feeds[i].line_pose=packet
			feeds[i].line_progress=spoken_fraction
			feeds[i].advance(live_time,act,active==i and (talking or act=="read" or act=="show-screen" and s.caption!=""),freeze_motion)
		if allow_witness and DisplayServer.get_name() != "headless" and live_frames>1 and is_visible_in_tree():
			s.observe(feeds[0].sequence-1,feeds[1].sequence-1)
	salon.advance(live_time,s.beat,s.paused)
	if s.mode=="zoo-shift":
		board_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		board.set_live_views(feeds[0].texture(),feeds[1].texture(),str(s.cast[0]).capitalize(),str(s.cast[1]).capitalize())
		board.present(s)
	else: board_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var present_phone:bool=s.mode=="zoo-shift" and s.scene=="duel" and s.shift.turn>=3
	portrait_vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS if present_phone else SubViewport.UPDATE_DISABLED
	if present_phone:portrait_phone.queue_redraw()
	monitor.queue_redraw()
	if route()=="call" or nested_return or in_booth:call.queue_redraw()
	paper_page = ""
	if s.show_card or act=="show-page": paper_page = "A" if s.paper=="ferry-a" else "B"
	var is_ink:bool = act=="write" and s.cast[0]=="ganesha"
	if _prev_ink and not is_ink:
		written = scribe.last_amount > .86
		scribe.stylus.visible = false
		if written: scribe.canvas.set_progress(1.0)
	if is_ink and not _prev_ink: scribe.reset()
	_prev_ink = is_ink
	var kind := "tablet" if paper_page else s.prop
	deck.present(kind,device_texture(),pulse,live_time,holding)
	ensemble.perform(s.cast,s.owner,active,"show-page" if paper_page else act,1.0 if paper_page and act!="show-page" else p,live_time,deck,act!="beads")
	if audience.active:
		for i in 2:
			audience.animate(ensemble.actors[i],i)
			if not s.paused:audience.animate(feeds[i].runner,i,true)
	if s.mode=="zoo-shift" and s.scene=="reveal":
		ensemble.relay_mark(board.trace,deck)
	if is_ink and ensemble.actors[0]:
		scribe.ink(ensemble.actors[0],deck,live_time,p)
		if ensemble.trunks[0]:ensemble.trunks[0].refresh()
	if paper_page:
		deck.position += deck.basis.z * .16
	cards.present(paper_page,deck,false)
	if paper_page: deck.hide()
	camera_update(delta)
	rushes.advance(self)
	live_frames += 1

func world_click(uv:Vector2,from_receiver:bool=false) -> Dictionary:
	if uv.x < 0 or uv.y < 0 or uv.x > 1 or uv.y > 1: return {}
	var cam := return_lens if from_receiver else lens
	var area := receiver if from_receiver else program
	var px := uv*Vector2(area.size)
	var origin := cam.project_ray_origin(px)
	var ray := cam.project_ray_normal(px)
	if deck.visible:
		var hit := deck.hit(origin,ray)
		if hit.x >= 0: return {"where":"deck","uv":hit}
		var key := deck.press(origin,ray)
		if key: return {"where":"button","key":key}
	if ray.z >= -.0001: return {}
	var at := origin+ray*((wall_plane.global_position.z-origin.z)/ray.z)-wall_plane.global_position
	var location := Vector2(at.x/3.24+.5,.5-at.y/1.824)
	if Rect2(0,0,1,1).has_point(location): return {"where":"wall","uv":location}
	return {}

func project_deck(uv:Vector2,from_receiver:bool=false) -> Vector2:
	var cam := return_lens if from_receiver else lens
	var area := receiver if from_receiver else program
	return cam.unproject_position(deck.screen_point(uv))/Vector2(area.size)

func close_set() -> void:
	running = false
	browser.stop()
	for feed in feeds: feed.close()
	monitor.show = null
	call.show = null
