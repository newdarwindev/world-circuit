extends Node3D
## A single render stage. Game frames, a local studio browser and the secondary
## camera are interchangeable sources on exactly one device.
const Grasp=preload("res://app/grasp.gd")
const ProgramFrame=preload("res://studio/program_frame.gd")
const Catalog = preload("res://app/catalog.gd")
const Production = preload("res://app/production.gd")
const Device = preload("res://app/device.gd")
const Lights = preload("res://app/lights.gd")
const Desk = preload("res://studio/desk.gd")
const Cinema = preload("res://app/cinema.gd")
const Deck = preload("res://app/deck.gd")
const Card = preload("res://app/card.gd")
const OverlayPanel = preload("res://app/panel.gd")
const Stream = preload("res://app/game_surface.gd")
const Motion = preload("res://app/motion.gd")
const ProjectionDeck = preload("res://app/projection.gd")
const CAMERAS := ["A","B","C","D"]
var call_page:=preload("res://studio/call.gd").new()
const Portrait=preload("res://portrait/booth.gd")
var portrait:Portrait
const Panorama=preload("res://app/lookaround.gd")
var lookaround:Panorama
var scout_return:="room"
var before_scout:=0
var before_portrait:=0
var portrait_return:="room"
var program := Camera3D.new()
var lights := Lights.new()
var optics := CameraAttributesPractical.new()
var unit: Production
var device: Device
var program_frame:ProgramFrame
var weather:ShaderMaterial
var desk := Desk.new()
var surface := SubViewport.new()
var alternate := SubViewport.new()
var confidence:=preload("res://app/confidence.gd").new()
var relay:=preload("res://app/relay.gd").new()
var camera_two := Camera3D.new()
var layer := CanvasLayer.new()
var cinema := Cinema.new()
var deck := Deck.new()
var circuit := preload("res://circuit/lobby.gd").new()
var return_circuit := false
var prior_pause := false
var room_feed := 0
var return_view := "room"
var card := Card.new()
var game := Stream.new()
var tabletop:=preload("res://arena/view.gd").new()
var request_table:=false
var player := ProjectionDeck.new()
const Exhibit=preload("res://app/exhibit.gd")
var exhibit:Exhibit
var board:=preload("res://app/switchboard.gd").new()
var mix_return_pause:=false
var before_map_mix:=""
var mix_lens:=-1
var mix_tape:=-1
var host_view := preload("res://app/companion.gd").new()
var spot := ""
var last_projected: Texture2D
var warm_frames := 0
var fill := ColorRect.new()
var focus := TextureRect.new()
var screen_rect := Rect2()
var artist := "owl"
var clock := 0.0
var paused := false
var args := OS.get_cmdline_user_args()
var proof := ""
var take: Dictionary
var direction := preload("res://app/direction.gd").new()
var camera_id := "A"
var lens := 42.0
var focus_m := 2.52
var last_draw := -1
var lite := false
var ready_for_stage := false
var view_mode := "room"
var previous_view := "room"
var feed_id := 0
const SHOWS:=["windowball","camera-tag","director-cut","portal-arcade","world-anarchy","zoo-shift","game-mutation","perspective-break"]
var worlds:=false
var reel := false
var reel_time := 0.0
var visit := 0
var granted := true
var mixing := OverlayPanel.new()
var card_layer := SubViewport.new()
var scrub := false
var flags := {}
var gaming := false
var testing := false
var saved_frame := false
var grab := false
var last_position := Vector2.ZERO
var orbit := Vector2.ZERO
var acting := Motion.new()
var expression := ""
var pose := ""
var intensity := 0.85
var reward_stamp := ""
var outcome_stamp := ""
var from_meeting := false
var studio_results := 0

func option(label: String, fallback := "") -> String:
	var i := args.find(label)
	return args[i+1] if i >= 0 and i+1 < args.size() else fallback

func _ready() -> void:
	proof = option("--proof")
	testing = "--qa" in args or not proof.is_empty()
	reel = "--reel" in args
	worlds=reel and "--worlds" in args
	lite = "--lite" in args
	paused = "--freeze" in args
	from_meeting = Engine.has_meta("wc_arcade")
	if from_meeting:
		studio_results = int(Engine.get_meta("wc_arcade").get("results",0))
		Engine.remove_meta("wc_arcade")
	get_window().min_size = Vector2i(824,534)
	add_child(lights)
	lights.setup(lite)
	add_child(program)
	program.current = true
	program.near = 0.036
	program.far = 35.0
	program.attributes = optics
	surface.disable_3d = true
	surface.gui_disable_input = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface)
	surface.add_child(desk)
	desk.launch_requested.connect(desk_request)
	call_page.prepare(self)
	desk.cast_page=call_page
	desk.cast_requested.connect(toggle_guests)
	mount_camera_two()
	board.prepare(self)
	add_child(game)
	add_child(tabletop)
	tabletop.setup(lite)
	request_table="--classic" not in args
	tabletop.fitted="--table" not in args
	game.first_frame.connect(game_picture)
	game.failed.connect(game_failure)
	game.status_changed.connect(react)
	add_child(layer)
	layer.add_child(player)
	if request_table and (reel or "--native-highlights" in args):
		player.booth=tabletop
	layer.add_child(cinema)
	cinema.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.color = Color("09080e")
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fill)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	focus.stretch_mode = TextureRect.STRETCH_SCALE
	layer.add_child(focus)
	layer.add_child(host_view)
	host_view.setup(get_world_3d(),lite)
	card_layer.disable_3d = true
	card_layer.gui_disable_input = true
	card_layer.transparent_bg = true
	card_layer.size = Vector2i(800,450)
	card_layer.size_2d_override = Vector2i(400,225)
	card_layer.size_2d_override_stretch = true
	add_child(card_layer)
	card_layer.add_child(card)
	card_layer.render_target_update_mode = SubViewport.UPDATE_ONCE
	layer.add_child(mixing)
	deck.host = self
	layer.add_child(deck)
	deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deck.clean = "--clean" in args
	circuit.host=self
	layer.add_child(circuit)
	circuit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	circuit.reduced="--reduced" in args
	if not direction.bind(self):
		get_tree().quit(2)
		return
	if not select_artist(option("--artist","owl")):
		get_tree().quit(2)
		return
	ready_for_stage = true
	clock = fposmod(float(option("--frame","0"))/24.0,8.0)
	camera_id = option("--cam","A")
	change_view(option("--view","cinema" if reel else "room"))
	if "--take" in args and not direction.load_take(option("--take")):
		push_error(direction.book.error)
		if testing:
			get_tree().quit(3)
			return
	if "--take" in args and "--frame" in args: clock = clampi(int(option("--frame")),0,191)/24.0
	if "--tools" in args:
		direction.controls=true
		change_view("director")
	if "--alt" in args: select_source(1)
	if "--spot" in args:
		spot = option("--spot","")
		select_source(4)
	if "--movie" in args: select_source(5)
	if "--guests" in args: toggle_guests()
	if "--portrait" in args:
		select_source(6)
		if portrait and not "--view" in args: change_view("screen")
	if "--scout" in args:
		select_source(7)
		if lookaround and not "--view" in args: change_view("screen")
	if "--play" in args: play_game(option("--play","hub"))
	if "--mix" in args: begin_mix("game" if gaming or feed_id in [4,5] else "camera" if feed_id in [1,6,7] else "desk")
	update_take()
	if worlds and not gaming:
		show_game()
	elif from_meeting and not gaming:
		open_circuit(clampi(int(Engine.get_meta("wc_stop",0)),0,7),false)
		if Engine.has_meta("wc_badges"):circuit.update_badges(Engine.get_meta("wc_badges"))
	elif "--circuit" in args and not gaming:
		open_circuit(clampi(int(option("--stop","1"))-1,0,7),reel)
	if proof: proof_capture.call_deferred()
	if "--preview" in args: preview_capture.call_deferred()

func select_artist(who: String) -> bool:
	if who not in Catalog.ARTISTS or not FileAccess.file_exists("res://cast/%s.glb" % who): return false
	var next := Production.new()
	next.detail_level = clampi(int(option("--lod","2" if lite else "0")),0,2)
	add_child(next)
	if not next.populate(who):
		push_error(next.last_error)
		next.queue_free()
		return false
	if next.detail_level == 0:
		var tailoring := preload("res://app/tailoring.gd").new()
		next.puppet.add_child(tailoring)
		if not tailoring.fit(next): tailoring.queue_free()
	if unit:
		unit.visible = false
		unit.queue_free()
		device.visible = false
		device.queue_free()
	if call_page.opened: call_page.close()
	artist = who
	warm_frames = 4
	spot = ""
	unit = next
	acting.bind(artist,unit.rig)
	lights.relight(who)
	card.configure(who)
	card_layer.render_target_update_mode = SubViewport.UPDATE_ONCE
	surface.size = Vector2i(540,940) if Catalog.SETS[who][1] == "phone" else Vector2i(1024,576)
	desk.size = Vector2(surface.size)
	desk.configure(who,Catalog.room(who),Vector2(surface.size))
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	device = Device.new()
	add_child(device)
	device.build(artist,surface.get_texture())
	var bay:=preload("res://casement/casement.gd").build(artist,lite or unit.detail_level>0)
	weather=null
	if bay:
		unit.add_child(bay)
		if bay.has_meta("weather"):weather=bay.get_meta("weather")
		unit.stats["casement"]={"draws":bay.get_meta("casement_draws"),"triangles":bay.get_meta("casement_triangles")}
	program_frame=null
	if device.kind=="phone" and not lite and DisplayServer.get_name()!="headless":
		program_frame=ProgramFrame.new()
		device.holder.add_child(program_frame)
	orbit = Vector2.ZERO
	clock = 0.0
	select_source(feed_id)
	get_window().title = "World Circuit Studio   ·   " + artist.capitalize() + "   /   " + Catalog.room(artist)
	last_draw = -1
	print("WC_SET ", JSON.stringify(unit.stats).left(640))
	return true


func toggle_guests() -> void:
	if call_page.opened:
		call_page.close()
		return
	if gaming and not board.enabled: return
	if board.enabled and board.primary!="desk": choose_monitor("desk")
	if not gaming and feed_id!=0: select_source(0)
	desk.active_tab=0
	if not call_page.open(): deck.info("This cast visit could not be loaded.")

func desk_request(mode: String) -> void:
	if gaming and board.enabled:
		deck.info("End your current game before choosing another")
		return
	play_game(mode)

func begin_mix(role: String) -> void:
	board.start(role,Catalog.SETS[artist][1]=="phone")
	select_source(feed_id)
	update_mix()
	if device: device.project(board.monitor(),Vector2(board.sink.size))

func close_mix() -> void:
	if not board.enabled: return
	if gaming: choose_monitor("game")
	board.stop()
	mix_lens=-1
	mix_tape=-1
	select_source(feed_id)

func camera_input()->int:
	if board.enabled and mix_lens!=-1:return mix_lens
	var selected:=int(flags.get("source",0)) if gaming else feed_id
	return selected if selected in [6,7] else 1

func tape_input()->int:
	if board.enabled and mix_tape!=-1:return mix_tape
	return 5 if feed_id==5 else 4

func mix_tool(id:String)->void:
	if not board.enabled or id not in ["lens","tape"]:return
	stop_tour()
	if id=="lens":
		var available:=[1,6,7] if Portrait.supported(artist) else [1,7]
		var current:=camera_input()
		mix_lens=available[(available.find(current)+1)%available.size()]
		if lookaround:lookaround.dragging=false
		var wide:=scout_camera(mix_lens==7)
		var visitor:=portrait_camera(mix_lens==6)
		if not wide or not visitor:
			scout_camera(false)
			portrait_camera(false)
			mix_lens=1
			deck.info("Using Camera 2. The selected view is unavailable.")
		alternate.render_target_update_mode=SubViewport.UPDATE_ALWAYS if mix_lens==1 else SubViewport.UPDATE_DISABLED
		# A camera edit never changes the focused pane, the arcade, or the
		# recording's transport. Existing game input stays on its own surface.
	elif not gaming:
		var new_record:=4 if tape_input()==5 else 5
		var file:="res://reels/%s.ogv"%artist if new_record==5 else "res://highlights/%s.ogv"%spot
		if not FileAccess.file_exists(file):
			deck.info("Recording unavailable")
			return
		if not player.cue(new_record,artist,spot):
			deck.info("Could not load the selected recording.")
			return
		last_projected=null
		mix_tape=new_record
	else:return
	update_mix()
	last_draw=-1
	deck.queue_redraw()

func choose_monitor(role: String) -> void:
	if role not in board.KEYS or role==board.primary: return
	if gaming:
		if role!="game" and board.primary=="game":
			if not game.last.get("ready",false): return
			game.release_inputs()
			mix_return_pause=not game.last.get("paused",false) and game.last.get("mode")!="hub"
			if mix_return_pause: game.send({"op":"pause","value":true})
		elif role=="game" and mix_return_pause:
			mix_return_pause=false
			game.send({"op":"pause","value":false})
	if lookaround: lookaround.dragging=false
	board.swap(role)

func update_mix() -> void:
	if not board.enabled: return
	var medium:="live" if gaming else "film" if tape_input()==5 else "preview"
	var footage:=program_texture() if gaming else last_projected
	var tag:=Catalog.label_for(str(game.last.get("mode",""))) if gaming else Catalog.label_for(spot)
	var hold:bool=game.last.get("paused",false) if gaming else paused or player.ended
	var camera_source:=lookaround.get_texture() if lookaround else portrait.get_texture() if portrait else alternate.get_texture()
	board.update(surface.get_texture(),camera_source,footage,artist.capitalize(),medium,tag,hold,portrait!=null,lookaround!=null)

func scout_camera(active:bool)->bool:
	if lookaround and (not active or lookaround.artist!=artist):
		lookaround.queue_free()
		lookaround=null
	if not active: return true
	if not lookaround:
		var fresh:=Panorama.new()
		add_child(fresh)
		if not fresh.prepare(artist,device.kind=="phone",lite):
			fresh.queue_free()
			return false
		lookaround=fresh
	lookaround.compose(view_mode in ["screen","split"] and not board.enabled)
	return true

func room_tour()->void:
	if gaming: return
	close_mix()
	if feed_id==7:
		select_source(before_scout if before_scout!=7 else 0)
		change_view(scout_return)
	else:
		before_scout=feed_id
		scout_return=view_mode
		select_source(7)
		if lookaround: change_view("screen")

func portrait_camera(active:bool) -> bool:
	if portrait and (not active or portrait.artist!=artist):
		portrait.render_target_update_mode=SubViewport.UPDATE_DISABLED
		portrait.queue_free()
		portrait=null
	if not active: return true
	if not Portrait.supported(artist): return false
	if portrait: return true
	var fresh:=Portrait.new()
	add_child(fresh)
	if not fresh.prepare(artist,unit.detail_level,"--portrait-hd" in args) or not fresh.has_outfit:
		fresh.queue_free()
		return false
	portrait=fresh
	return true

func greet() -> void:
	if gaming: return
	close_mix()
	if feed_id==6:
		select_source(before_portrait if before_portrait!=6 else 0)
		change_view(portrait_return)
		return
	if not Portrait.supported(artist):
		deck.info("No approved portrait for "+artist.capitalize()+". Choose another cast member.")
		return
	before_portrait=feed_id
	portrait_return=view_mode
	select_source(6)
	if portrait:
		change_view("screen")
		deck.info("Move to catch their eye   ·   Click to wave   ·   P to return",4.)

func mount_camera_two()->void:
	alternate.size = Vector2i(704,396) if lite else Vector2i(1024,576)
	alternate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	alternate.gui_disable_input = true
	alternate.world_3d = get_world_3d()
	add_child(alternate)
	alternate.add_child(camera_two)
	camera_two.cull_mask = Production.ACTOR_LAYER | Production.BUILDING_LAYER
	camera_two.current = true
	camera_two.position = Vector3(-0.362,1.47,1.947)
	camera_two.look_at(Vector3(-.64,1.332,.112))
	camera_two.fov = 37.25

func reset_camera_two()->void:
	# This offscreen world has its own render target. Recreate only that target
	# and its lens. The game, main shot, animation clock and bindings stay live.
	var old:=alternate
	var previous_size:=old.size
	var order:=old.get_index()
	old.render_target_update_mode=SubViewport.UPDATE_DISABLED
	old.queue_free()
	alternate=SubViewport.new()
	camera_two=Camera3D.new()
	mount_camera_two()
	move_child(alternate,order)
	alternate.size=previous_size
	alternate.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	relay.small_world=null

func select_source(index: int) -> void:
	confidence.close()
	feed_id = clampi(index,0,7)
	if gaming: feed_id = 3
	if feed_id == 3 and not gaming: feed_id = 0
	if call_page.opened and feed_id!=0 and not (gaming and board.enabled): call_page.close()
	if board.enabled and camera_input()==6 and not Portrait.supported(artist):mix_lens=1
	var capture:=camera_input() if board.enabled else feed_id
	if not scout_camera(capture==7) and not gaming:
		feed_id=0
		deck.info("No 360° room for "+artist.capitalize()+". Showing the studio browser.")
	var request:=capture==6
	if not portrait_camera(request) and not gaming:
		feed_id=0
		deck.info("No portrait available for "+artist.capitalize()+". Showing the studio browser.")
	last_projected = null
	if feed_id in [4,5] or (board.enabled and not gaming):
		if not spot in Catalog.MODES: spot = Catalog.MODES[Catalog.SETS[artist][3]]
		if not player.cue(tape_input(),artist,spot):
			feed_id = 0
			deck.info("This recording is unavailable")
	else:
		player.clear()
	if feed_id == 2: desk.active_tab = 2
	elif feed_id == 0 and desk.active_tab == 2: desk.active_tab = 0
	alternate.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (feed_id==1 and not board.enabled) or (board.enabled and not portrait and not lookaround) else SubViewport.UPDATE_DISABLED
	if device:
		var texture: Texture2D = surface.get_texture()
		if feed_id == 1: texture = alternate.get_texture()
		if feed_id==6 and portrait: texture=portrait.get_texture()
		if feed_id==7 and lookaround: texture=lookaround.get_texture()
		if gaming and game.pixels: texture = program_texture()
		if board.enabled:
			if board.tall!=(device.kind=="phone"): board.start(board.primary,device.kind=="phone")
			update_mix()
			texture=board.monitor()
		device.project(texture, texture.get_size())
	last_draw = -1

func feed_title() -> String:
	if board.enabled: return "Studio mix"
	if call_page.opened: return "Cast room"
	return ["Browser","Live camera","Catalog","Game","Preview","R1 film","Portrait","Room 360°"][feed_id]

func step_artist(direction: int) -> void:
	var candidate := Catalog.ARTISTS.find(artist)
	for k in Catalog.ARTISTS.size():
		candidate = posmod(candidate+direction,Catalog.ARTISTS.size())
		if select_artist(Catalog.ARTISTS[candidate]): break

func change_view(value: String) -> void:
	if not value in ["room","cinema","director","screen","split","gallery"]: return
	if value=="gallery":
		if gaming:return
		if not exhibit:
			exhibit=Exhibit.new()
			add_child(exhibit)
		if call_page.opened:call_page.close()
		if board.enabled:close_mix()
		if feed_id!=0: select_source(0)
		grab=false
		exhibit.present(artist)
	elif exhibit and exhibit.visible:
		exhibit.finish(program)
	if view_mode not in ["screen","split"]: previous_view = view_mode
	if value != "cinema": cinema.close()
	if value == "room" and view_mode == "director": camera_id = "A"
	view_mode = value
	if lookaround and not board.enabled:
		lookaround.dragging=false
		lookaround.compose(view_mode in ["screen","split"])
		device.project(lookaround.get_texture(),lookaround.size)
	fill.visible = value in ["screen","split"]
	if value!="split": host_view.close()
	focus.visible = fill.visible
	if view_mode != "room": orbit = Vector2.ZERO
	last_draw = -1

func open_circuit(slot := -1, showcase := false) -> void:
	if gaming:
		deck.info("End the current game to return to the map")
		return
	if not showcase: stop_tour()
	if call_page.opened: call_page.close()
	grab=false
	scrub=false
	previous_view="room"
	if not circuit.active:
		prior_pause=paused
		room_feed=feed_id
		before_map_mix=board.primary if board.enabled else ""
		if board.enabled: board.stop()
		return_view=view_mode
	paused=false
	deck.expanded=""
	deck.clean=false
	deck.hide()
	mixing.stop("off")
	select_source(0)
	change_view("room")
	program.cull_mask=0
	circuit.enter(slot)

func leave_circuit() -> void:
	if not circuit.active: return
	stop_tour()
	circuit.close()
	paused=prior_pause
	deck.show()
	get_window().title="World Circuit Studio   ·   "+artist.capitalize()+"   /   "+Catalog.room(artist)
	select_source(room_feed)
	if before_map_mix!="": begin_mix(before_map_mix)
	before_map_mix=""
	change_view(return_view)
	update_take()
	deck.queue_redraw()

func launch_stop(mode: String) -> void:
	if not circuit.active: return
	leave_circuit()
	return_circuit=true
	paused=false
	change_view("room")
	change_view("split" if mode!="hub" else "screen")
	play_game(mode)

func play_game(mode: String) -> void:
	if mode != "hub" and mode not in Catalog.MODES: return
	reel = false
	if not gaming: flags["source"] = feed_id
	gaming = true
	if board.enabled: choose_monitor("game")
	deck.expanded = ""
	select_source(3)
	if view_mode == "director": change_view("room")
	if "--in-room" not in args and view_mode!="split": change_view("screen")
	if not game.pixels: deck.info("Opening "+Catalog.label_for(mode)+"…")
	game.connect_game(mode,testing)

func react(status: Dictionary) -> void:
	if status.get("save",{}).get("state")=="conflict":
		circuit.stored_badges.clear()
		if Engine.has_meta("wc_badges"):Engine.remove_meta("wc_badges")
		circuit.badge_text="Reopen to refresh"
		deck.clean=false
		deck.info("Save reset in another window. End and reopen the game to reload.",5.)
		return
	if status.get("badges") is Dictionary:
		circuit.update_badges(status.badges)
		Engine.set_meta("wc_badges",status.badges.duplicate(true))
	var result: Dictionary = status.get("round",{})
	var stamp := JSON.stringify(result)
	if stamp != outcome_stamp and result.get("status")=="complete":
		match str(result.get("outcome","")).to_lower():
			"won","win","success":
				acting.cue("delight")
				if portrait: portrait.outcome(true)
			"lost","loss","failed","failure":
				acting.cue("concern")
				if portrait: portrait.outcome(false)
	outcome_stamp = stamp
	var save: Dictionary=status.get("save",{})
	if save.get("state") in ["load-failed","failed"]:
		deck.info("Progress is temporary   ·   Can’t save this run")
		deck.queue_redraw()
		return
	var reward: Variant = status.get("lastReward")
	if reward is Dictionary and JSON.stringify(reward)!=reward_stamp:
		reward_stamp = JSON.stringify(reward)
		acting.cue("delight")
		deck.info("Badge earned   ·   "+str(reward.get("label","World Circuit")).trim_suffix(" · earned"))
	deck.queue_redraw()

func program_texture()->Texture2D:
	return tabletop.get_texture() if tabletop.active else game.pixels

func live_table()->void:
	var previous:=tabletop.active
	var scene:=game.scene_frame()
	var selected:bool=request_table and game.pixels!=null and not game.last.get("paused",false) and game.last.get("round",{}).get("status","")!="complete" and Time.get_ticks_msec()-game.sensed_at<690
	if selected:tabletop.source(game.pixels,game.received)
	var drawing:=tabletop.update(scene,selected,get_process_delta_time(),"--study" in args)
	if previous!=drawing:
		if game.dragging: game.release_inputs()
		game.target=Device.INVALID
		deck.queue_redraw()
	if not board.enabled and game.pixels and device.active!=program_texture():
		var texture:=program_texture()
		device.project(texture,texture.get_size())

func game_picture(texture: Texture2D) -> void:
	if not gaming: return
	if board.enabled: update_mix()
	elif not tabletop.active: device.project(texture,texture.get_size())
	deck.note_until = 0
	deck.queue_redraw()

func game_failure(reason: String) -> void:
	deck.info(reason,7.0)
	stop_game.call_deferred()

func stop_game() -> void:
	gaming = false
	tabletop.off()
	mix_return_pause=false
	game.close()
	select_source(flags.get("source",0))
	if view_mode in ["screen","split"]: change_view(previous_view)
	deck.clean = false
	if return_circuit:
		return_circuit=false
		open_circuit()

func _process(delta: float) -> void:
	if not ready_for_stage: return
	if saved_frame: demo_status()
	if circuit.active:
		if reel:
			reel_time+=delta
			if reel_time>7.25:
				leave_circuit()
				reel=true
				reel_time=0.
				select_source(0)
				change_view("cinema")
		return
	if call_page.opened: call_page.advance(delta)
	if gaming:
		acting.follow(game.scene_frame() if view_mode!="director" else {},delta)
	elif not acting.observation.is_empty(): acting.follow({},0.0)
	if deck.note_until and deck.note_until<=Time.get_ticks_msec():
		deck.note_until = 0
		deck.queue_redraw()
	if not paused:
		clock = fposmod(clock+delta,8.0)
		if reel: advance_tour(delta)
	update_take()

func show_game()->void:
	spot=SHOWS[visit%SHOWS.size()]
	reel_time=0.
	select_source(4)
	change_view("screen")
	tabletop.fitted=true
	tabletop.slope=true

func advance_tour(delta: float) -> void:
	reel_time += delta
	if worlds:
		if reel_time>=6.15:
			visit+=1
			show_game()
		elif reel_time>3.15 and tabletop.fitted:
			tabletop.change_angle()
		return
	if view_mode=="cinema" and reel_time>4.1 and reel_time<7.6 and not board.enabled:
		begin_mix("desk")
	if view_mode=="cinema" and (cinema.ended or reel_time >= 8.5):
		close_mix()
		reel_time = 0.0
		change_view("room")
		camera_id = "A"
		clock = 0.0
		if artist=="bear":
			select_source(0)
			if not call_page.open(): select_source(4)
		else: select_source(4)
	elif view_mode=="room":
		if reel_time>=7.75:
			begin_mix("game")
			change_view("screen")
		elif reel_time>=5.45: camera_id = "C"
		elif reel_time>=3.45: camera_id = "B"
	elif view_mode=="screen" and feed_id==7 and lookaround:
		lookaround.view(Vector2(-.85+1.7*smoothstep(20.45,25.6,reel_time),.03),68.)
		if reel_time>=25.6:next_stop()
	elif view_mode=="screen" and feed_id==6:
		if reel_time>=25.5: next_stop()
	elif view_mode=="screen":
		if reel_time>=12.2:
			close_mix()
			change_view("split")
		elif reel_time>=10.1 and board.primary=="game":
			choose_monitor("camera")
	elif view_mode=="split" and reel_time>=15.85:
		change_view("gallery")
		exhibit.reset()
		exhibit.yaw=-1.03
	elif view_mode=="gallery":
		var travel_t:=smoothstep(15.85,20.45,reel_time)
		exhibit.yaw=lerpf(-1.03,.73,travel_t)
		exhibit.zoom=smoothstep(16.95,20.45,reel_time)*.91
		if reel_time<20.45:return
		exhibit.reset()
		if Portrait.supported(artist):
			select_source(6)
			if portrait:
				clock=0.
				portrait.wave()
				change_view("screen")
				return
		select_source(7)
		if lookaround:
			change_view("screen")
			return
		next_stop()

func next_stop() -> void:
	reel_time=0.
	visit+=1
	camera_id="A"
	select_source(0)
	step_artist(1)
	if visit%2==1: open_circuit(((visit+1)/2)%8,true)
	else: change_view("cinema")

func update_take() -> void:
	if circuit.active: return
	var f := clampi(floori(clock*24.0),0,191)
	var cue: Dictionary = take.cues[f]
	if weather: weather.set_shader_parameter("phase",f*TAU/192.)
	if gaming:live_table()
	if portrait:
		portrait.follow(acting.observation if gaming and board.enabled and board.primary=="game" else {})
		portrait.evaluate(clock,get_process_delta_time(),paused)
	if warm_frames > 0:
		warm_frames -= 1
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if feed_id in [4,5] or (board.enabled and not gaming):
		var current := player.current(paused)
		if current and current != last_projected:
			last_projected = current
			if not board.enabled: device.project(current,ProjectionDeck.SIZE)
	if board.enabled: update_mix()
	var rect := deck.content()
	var directing := view_mode == "director"
	acting.reset()
	var phase := float(cue.clip_time)*float(cue.get("speed",1.)) if directing else clock
	unit.puppet.position.x=-.64
	if directing and cue.get("root_path","locked")=="desk-slide-v1" and cue.get("contact","none")=="none" and artist!="ganesha":
		unit.puppet.position.x+=.026*sin(TAU*float(f)/192.)
	var showing:=view_mode=="gallery"
	var held_pose:=exhibit.gesture if showing else pose
	var held_mood:=exhibit.mood if showing else expression
	if held_pose in Motion.POSES: phase = [0.74,3.48,5.86][Motion.POSES.find(held_pose)]
	if not directing: phase=Motion.performance_time(artist,phase)
	unit.pose(phase)
	acting.held_focus = gaming
	acting.perform(take.cues,f,directing,held_pose,held_mood,intensity)
	Grasp.fit(acting,device.holder,artist,f)
	unit.lids.evaluate(phase,acting)
	if last_draw != f:
		if feed_id in [0,2] or board.enabled:
			desk.seek(float(cue.clip_time))
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		last_draw = f
		deck.current_frame = f
		deck.queue_redraw()
	if directing: camera_id = cue.camera
	direction.compose(f,cue,rect,directing)
	if showing:
		optics.dof_blur_near_enabled=false
		optics.dof_blur_far_enabled=false
		exhibit.present(artist)
		exhibit.aim(program,rect,get_process_delta_time(),paused)
		return
	configure_camera(rect,f)
	relay.fit(self,rect)
	confidence.follow(self)
	if portrait:
		var wide:=view_mode in ["screen","split"] and not board.enabled
		var pixels:=minf(rect.size.x,rect.size.y*16./9.)
		if not wide:
			if board.enabled: pixels=1100. if board.primary=="camera" else 480.
			elif view_mode=="cinema": pixels*=.56
			else:
				var left:=device.position_on_screen(program,Vector2(0,.5))
				var right:=device.position_on_screen(program,Vector2(1,.5))
				pixels=left.distance_to(right)
		portrait.fit_output(pixels,wide,"--portrait-hd" in args)
	if view_mode == "cinema":
		cinema.paused = paused
		cinema.present(artist,rect,device.active,gaming or board.enabled or feed_id in [1,4,5,6,7])
	elif view_mode in ["screen","split"]:
		if view_mode=="split": rect = host_view.compose(artist,rect,game.scene_frame() if gaming else {})
		var dim := device.active.get_size()
		dim *= minf(rect.size.x/dim.x,rect.size.y/dim.y)
		screen_rect = Rect2((rect.get_center()-dim*0.5).round(),dim.round())
		focus.position = screen_rect.position
		focus.size = screen_rect.size
		focus.texture = device.active
	if program_frame:
		var title:=Catalog.room(artist)
		if gaming: title=Catalog.label_for(str(game.last.get("mode","")))
		elif feed_id==4: title=Catalog.label_for(spot)
		program_frame.refresh(device,artist,feed_title(),title)

func travel(config: Dictionary,t: float) -> float:
	match config.get("ease","smooth"):
		"linear": return t
		"ease-in": return t*t
		"ease-out": return t*(2.0-t)
	return smoothstep(0.0,1.0,t)

func vec3(value: Array) -> Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

func configure_camera(rect: Rect2, f: int) -> void:
	var full := get_viewport().get_visible_rect().size
	var correction := full.y/rect.size.y
	var dist := 2.716*maxf(1.0,1.615/rect.size.aspect())
	var point := Vector3(-0.374 if artist == "ganesha" else 0.0,1.189,0.20)
	var look := Vector3(0.035,1.39,dist)
	var up_axis := Vector3.UP
	if artist=="ganesha":
		look = Vector3(-0.565,2.040,dist)
		point = Vector3(-0.622,1.122,0.285)
	var drag_focus := false
	var directing := view_mode=="director"
	var config: Dictionary = take.cameras[camera_id] if directing else {}
	var aperture := float(config.get("fStop",4.0))
	var movement := Vector2i(72,120)
	if directing:
		movement=direction.book.segment(take,f)
		while movement.x>0 and take.cues[movement.x-1].camera==camera_id: movement.x-=1
		while movement.y<192 and take.cues[movement.y].camera==camera_id: movement.y+=1
	lens = 42
	focus_m = 2.52
	match camera_id:
		"B":
			lens = 70
			if artist=="ganesha": up_axis = Vector3.FORWARD
			var t := clampf(float(f-movement.x)/maxi(1,movement.y-movement.x-1),0,1)
			var v := travel(config,t)
			var meters: Array=config.get("focusM",[1.1,.85])
			focus_m = lerpf(meters[0],meters[1],v)
			if directing:
				if config.get("path","desk-slide-v1")=="locked": v = .5
				point = device.holder.to_global(Vector3((-0.215+0.33*v)*device.extent.x,0.034,0.003))
				look = point + device.holder.global_basis.z*focus_m
				drag_focus = true
			else:
				point = device.holder.global_position
				var distance := maxf(device.extent.y,device.extent.x/rect.size.aspect())*3.10
				look = point+device.holder.global_basis.z*distance
		"C":
			lens = 53
			point = Vector3(-0.606,1.325,0.145)
			look = Vector3(-0.224,1.454,2.41)
		"D":
			lens = 38
			look = Vector3(-0.895+0.46*sin(clock*PI*0.25),1.63,2.323)
			point = Vector3(-0.22,1.187,0.1)
	if view_mode=="room" and reel and not circuit.active:
		# Small dolly arcs for the live tour. The editor and interactive
		# cameras stay at calibrated poses, including the insert lens.
		if camera_id=="A":
			var sweep:=smoothstep(0.,3.45,reel_time)
			look=point+(look-point).rotated(Vector3.UP,lerpf(-.105,.055,sweep))*(1.045-.058*sweep)
			look.y+=.093*(1.-sweep)
		elif camera_id=="C":
			var c:=smoothstep(5.45,7.75,reel_time)
			look=point+(look-point).rotated(Vector3.UP,.135*(c-.5))*(1.-.048*c)
	if view_mode == "room":
		look = point+(look-point).rotated(Vector3.UP,orbit.x)
		look.y += orbit.y
	if directing:
		lens = config.mm
		if camera_id=="A" and config.get("path")=="desk-slide-v1":
			var t := clampf(float(f-movement.x)/maxi(1,movement.y-movement.x-1),0.,1.)
			look.x += (travel(config,t)-.5)*.45
		if config.has("position"): look=vec3(config.position)
		if config.has("target"): point=vec3(config.target)
		if look.distance_to(point)<.05: look.z=point.z+.3
		if absf(up_axis.dot((point-look).normalized()))>.999:
			up_axis=Vector3.RIGHT if absf(point.x-look.x)<.01 else Vector3.FORWARD
	program.position = look
	program.fov = rad_to_deg(2.0*atan(13.65*correction/lens))
	program.look_at(point,up_axis)
	if directing: program.rotate_object_local(Vector3.BACK,deg_to_rad(float(config.get("roll",0))))
	program.cull_mask = 0 if view_mode in ["screen","cinema","split"] else 7
	optics.dof_blur_far_enabled = drag_focus and lights.cinematic
	optics.dof_blur_far_distance = focus_m+0.02
	optics.dof_blur_far_transition = 0.20
	optics.dof_blur_near_enabled = drag_focus and lights.cinematic
	optics.dof_blur_near_distance = focus_m-0.02
	optics.dof_blur_near_transition = 0.16
	optics.dof_blur_amount = clampf(.26/aperture,.012,.17)
	if lights.cinematic and not directing and view_mode=="room" and camera_id in ["A","C","D"]:
		# Keep the performer and the device in the same focus band.
		# Only the distant room has a very shallow circle of confusion.
		optics.dof_blur_far_enabled=true
		optics.dof_blur_far_distance=look.distance_to(point)+.35
		optics.dof_blur_far_transition=.98
		optics.dof_blur_amount=.048 if camera_id!="C" else .085

func proof_capture() -> void:
	var start := Time.get_ticks_msec()
	if gaming:
		while game.received<18 or game.last.get("mode","") != option("--play"):
			await RenderingServer.frame_post_draw
			if Time.get_ticks_msec()-start>14000 or not gaming:
				push_error("Game launch timed out")
				get_tree().quit(4)
				return
	for i in 15: await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	var result := picture.save_png(proof)
	print("WC_SAVED ",picture.get_size()," ",error_string(result)," ",unit.fingerprint()," ",view_mode," ",cinema.frame," ",cinema.projection)
	if gaming: game.close()
	get_tree().quit(0 if result == OK else 3)

func preview_capture() -> void:
	var path := option("--preview")
	for i in 45: await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("WC_NATIVE ",artist," ","circuit" if circuit.active else view_mode," ",error_string(err))
	saved_frame = err == OK

func stop_tour() -> void:
	if reel:
		reel = false
		reel_time = 0.0
		deck.queue_redraw()

func handle_action(id: String) -> void:
	if id.is_empty(): return
	var was_tour := reel
	stop_tour()
	deck.expanded = ""
	match id:
		"circuit": open_circuit()
		"prev","next": step_artist(-1 if id=="prev" else 1)
		"cinema","room","director","screen","split": change_view(id)
		"reel":
			if not was_tour:
				if gaming: stop_game()
				if circuit.active: leave_circuit()
				close_mix()
				select_source(0)
				paused = false
				if request_table:player.booth=tabletop
				reel = true
				reel_time = 0
				cinema.close()
				change_view("cinema")
		"source","arcade","help","cast": deck.expanded = id
		"gallery": change_view("room" if view_mode=="gallery" else "gallery")
		"scout": room_tour()
		"greet": greet()
		"portrait":
			close_mix()
			if Portrait.supported(artist):
				if feed_id!=6:
					before_portrait=feed_id
					portrait_return=view_mode
				select_source(6)
			else: deck.info("No approved portrait for "+artist.capitalize())
		"mix":
			if board.enabled: close_mix()
			else: begin_mix("game" if gaming or feed_id in [4,5] else "camera" if feed_id in [1,6,7] else "desk")
		"desk","camera_feed","library","highlight","film":
			close_mix()
			if call_page.opened: call_page.close()
			select_source({"desk":0,"camera_feed":1,"library":2,"highlight":4,"film":5}[id])
		"hub": play_game("hub")
		"pause":
			if player.ended:
				paused = false
				player.restart()
			elif cinema.visible and cinema.ended:
				paused = false
				cinema.rewind()
			else: paused = not paused
		"camera":
			orbit = Vector2.ZERO
			camera_id = CAMERAS[(CAMERAS.find(camera_id)+1)%CAMERAS.size()]
		"clean","wide","full": deck.clean = true
		"inset": direction.accept_source()
		"frame-angle":
			tabletop.change_angle()
			deck.queue_redraw()
		"table":
			game.release_inputs()
			request_table=not request_table
			if request_table and not game.scene_frame().has("board"):
				deck.info("The 3D camera opens when play starts.",3.)
		"game_pause":
			if board.enabled and board.primary!="game":
				choose_monitor("game")
				return
			game.release_inputs()
			game.send({"op":"pause","value":not game.last.get("paused",false)})
		"leave": stop_game()
		_:
			if id.begins_with("statue-") and view_mode=="gallery": exhibit.handle(id.substr(7))
			elif id.begins_with("dir-"): direction.action(id.substr(4))
			elif id.begins_with("play-"): play_game(id.substr(5))
			elif id.begins_with("cast-"): select_artist(id.substr(5))
	update_take()
	deck.queue_redraw()

func project_pointer(pos: Vector2, clamp_edge := false) -> Vector2:
	var uv:=project_canvas(pos,clamp_edge)
	if board.enabled: uv=board.local_uv(uv,clamp_edge)
	if gaming and tabletop.active and (not board.enabled or board.primary=="game") and (uv.x>=0. or clamp_edge):
		return tabletop.pick(uv,clamp_edge)
	return uv

func project_canvas(pos: Vector2, clamp_edge := false) -> Vector2:
	if view_mode in ["screen","split"]:
		var uv := (pos-screen_rect.position)/screen_rect.size
		return uv.clamp(Vector2.ZERO,Vector2.ONE) if clamp_edge else uv if screen_rect.has_point(pos) else Device.INVALID
	if view_mode=="cinema": return cinema.hit(pos,clamp_edge)
	return device.hit(program,pos,clamp_edge)

func meeting_room() -> void:
	if gaming:game.close()
	Engine.set_meta("wc_stop",circuit.selected)
	Engine.set_meta("wc_back_from_arcade",true)
	get_window().min_size = Vector2i(350,320)
	get_tree().change_scene_to_file("res://floor/room.tscn")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F12:
		meeting_room()
		return
	if not ready_for_stage: return
	if circuit.active:
		if reel and ((event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed) or event is InputEventScreenTouch): stop_tour()
		if event is InputEventKey and event.keycode==KEY_F11: key_input(event)
		else: circuit.input_from_stage(event)
		return
	if event is InputEventKey:
		key_input(event)
		return
	if event is InputEventMouseMotion:
		motion(event.position,event.relative)
	if event is InputEventMouseButton:
		mouse_button(event.button_index,event.position,event.pressed,event.double_click)

func motion(p: Vector2, delta: Vector2) -> void:
	last_position = p
	if scrub:
		clock = deck.time_at(p)/24.0
		return
	if grab:
		orbit = (orbit+Vector2(-delta.x*0.0025,delta.y*0.0025)).clamp(Vector2(-0.41,-0.30),Vector2(0.41,0.48))
		return
	var over := deck.action(p)
	if deck.over != over:
		deck.over = over
		deck.queue_redraw()
	if view_mode=="gallery":
		if exhibit.spin_held:
			exhibit.move(delta)
			deck.queue_redraw()
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over!="" else Input.CURSOR_DRAG)
		return
	if lookaround and lookaround.dragging:
		lookaround.move(project_pointer(p,true))
		return
	var uv := project_pointer(p,game.dragging)
	if call_page.opened: call_page.hover(uv if (not board.enabled or board.primary=="desk") and over=="" else Device.INVALID)
	if portrait:
		portrait.watch(uv if (not board.enabled or board.primary=="camera") and over=="" else Device.INVALID)
	var pointer := (over!="" and over!="outside") or (uv.x>=0 and not gaming)
	if board.enabled and board.control(project_canvas(p))!="":pointer=true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if pointer else Input.CURSOR_ARROW)
	if gaming and (not board.enabled or board.primary=="game") and (over.is_empty() or game.dragging): game.target = uv

func mouse_button(button: int, p: Vector2, pressed: bool, twice := false) -> void:
	last_position = p
	if not pressed:
		if button == MOUSE_BUTTON_LEFT:
			scrub = false
			if exhibit:exhibit.spin_held=false
			if lookaround: lookaround.dragging=false
			if game.dragging: game.pointer("up",project_pointer(p,true))
			grab = false
		return
	if button == MOUSE_BUTTON_RIGHT:
		if deck.clean: deck.clean = false
		elif not gaming: change_view("room" if view_mode=="screen" else "screen")
		deck.queue_redraw()
		return
	var id := deck.action(p)
	if not id.is_empty():
		if button != MOUSE_BUTTON_LEFT: return
		if id=="scrub":
			stop_tour()
			scrub = true
			paused = true
			clock = deck.time_at(p)/24.0
		else: handle_action(id)
		return
	if view_mode=="gallery":
		if button==MOUSE_BUTTON_LEFT:
			if twice: exhibit.reset()
			else: exhibit.spin_held=true
		if button in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			exhibit.zoom=clampf(exhibit.zoom+(.12 if button==MOUSE_BUTTON_WHEEL_UP else -.12),0.,1.)
		deck.queue_redraw()
		return
	var uv := project_pointer(p)
	if lookaround and uv.x>=0 and (not board.enabled or board.primary=="camera"):
		if button in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			stop_tour()
			lookaround.view(lookaround.aim,lookaround.field+(-5. if button==MOUSE_BUTTON_WHEEL_UP else 5.))
			return
		if button==MOUSE_BUTTON_LEFT:
			stop_tour()
			if twice: lookaround.center()
			else: lookaround.begin(uv)
			return
	if gaming and (not board.enabled or board.primary=="game") and button in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if uv.x>=0:
			game.pointer("move",uv)
			game.send({"op":"wheel","dy":-120 if button==MOUSE_BUTTON_WHEEL_UP else 120})
		return
	if button!=MOUSE_BUTTON_LEFT: return
	stop_tour()
	if gaming and tabletop.active and (not board.enabled or board.primary=="game"):
		var inside:=project_canvas(p)
		if board.enabled:inside=board.local_uv(inside,false)
		var code:int=tabletop.title.quick_key(inside)
		if code:
			game.press_cue(code)
			return
	if board.enabled:
		var panel:=project_canvas(p)
		if panel.x>=0.:
			var control:=board.control(panel)
			if control!="":
				mix_tool(control)
				return
			var which:=board.choose(panel)
			if which!=board.primary:
				choose_monitor(which)
				return
			if uv.x<0.: return
			if which=="desk":
				desk.act(uv)
				last_draw=-1
			elif which=="camera":
				if portrait and not twice: portrait.wave()
				else: change_view("room" if view_mode=="screen" else "screen")
			elif gaming: game.pointer("down",uv)
			elif tape_input()==5:
				if player.ended: player.restart()
				else: paused=not paused
			else: play_game(spot)
			return
	if uv.x>=0:
		if gaming:
			game.pointer("down",uv)
		elif feed_id==4: play_game(spot)
		elif feed_id==5 and player.ended: player.restart()
		elif twice or feed_id==5: change_view("screen")
		elif feed_id==1: handle_action("source")
		elif feed_id==6 and portrait: portrait.wave()
		else:
			acting.cue("focus")
			desk.act(uv)
			if not gaming:
				feed_id = 2 if desk.active_tab==2 else 0
				last_draw = -1
	elif view_mode=="room":
		grab = true
	elif view_mode=="cinema" and cinema.ended: cinema.rewind()
	elif view_mode=="screen": change_view(previous_view)

func key_input(event: InputEventKey) -> void:
	var code := event.keycode
	if event.echo: return
	if not event.pressed:
		if gaming: game.key(code,false)
		return
	if code==KEY_ESCAPE and direction.controls and view_mode=="director" and deck.expanded.is_empty() and not deck.clean:
		direction.controls=false
		deck.queue_redraw()
		return
	if code==KEY_F6 and deck.expanded.is_empty():
		open_circuit()
		return
	if code==KEY_F7 and deck.expanded.is_empty():
		stop_tour()
		change_view("screen" if view_mode=="split" else "split")
		update_take()
		deck.queue_redraw()
		return
	if code==KEY_F9 and deck.expanded.is_empty():
		if view_mode=="gallery":change_view("room")
		handle_action("mix")
		return
	if code==KEY_F11:
		var win := get_window()
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	if code==KEY_ESCAPE and (deck.clean or not deck.expanded.is_empty()):
		deck.clean = false
		deck.expanded = ""
		deck.queue_redraw()
		return
	if not deck.expanded.is_empty(): return
	if code==KEY_F3 and not gaming:
		handle_action("gallery")
		return
	if code==KEY_F2 and not gaming:
		handle_action("scout")
		return
	if lookaround and (not board.enabled or board.primary=="camera") and lookaround.key(code):
		stop_tour()
		return
	if board.enabled and code in [KEY_F4,KEY_F5]:
		mix_tool("lens" if code==KEY_F4 else "tape")
		return
	if board.enabled and code==KEY_F10:
		stop_tour()
		choose_monitor(board.KEYS[(board.KEYS.find(board.primary)+1)%board.KEYS.size()])
		return
	if board.enabled and board.primary!="game" and gaming and code!=KEY_F8:
		if code==KEY_ESCAPE: choose_monitor("game")
		elif board.primary=="desk":
			desk.key_action(code)
			last_draw=-1
		return
	if gaming:
		if code==KEY_F2:
			handle_action("table")
			return
		if code==KEY_F3 and request_table and game.pixels!=null:
			tabletop.change_angle()
			deck.queue_redraw()
			return
		if code==KEY_F8: change_view("room" if view_mode=="screen" else "screen")
		else: game.key(code,true)
		return
	stop_tour()
	if view_mode=="gallery":
		match code:
			KEY_A,KEY_D:exhibit.move(Vector2(24 if code==KEY_A else -24,0.))
			KEY_UP,KEY_DOWN:exhibit.zoom=clampf(exhibit.zoom+(.2 if code==KEY_UP else -.2),0.,1.)
			KEY_0,KEY_HOME:exhibit.reset()
			KEY_LEFT,KEY_RIGHT:step_artist(1 if code==KEY_RIGHT else -1)
			KEY_S:exhibit.handle("spin")
			KEY_ESCAPE,KEY_R:change_view("room")
			KEY_H:deck.clean=not deck.clean
			KEY_SPACE:paused=not paused
			KEY_P:handle_action("greet")
			KEY_F1:handle_action("help")
		deck.queue_redraw()
		return
	if code==KEY_V:
		toggle_guests()
		update_take()
		deck.queue_redraw()
		return
	if call_page.opened and code in [KEY_ESCAPE,KEY_TAB,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_SPACE,KEY_A,KEY_D,KEY_W,KEY_S,KEY_ENTER,KEY_KP_ENTER] and (not board.enabled or board.primary=="desk"):
		call_page.key_input(code)
		return
	if code==KEY_P:
		handle_action("greet")
		return
	if code==KEY_H:
		deck.clean = not deck.clean
		deck.queue_redraw()
		return
	if code==KEY_ESCAPE:
		if view_mode in ["screen","split"]: change_view(previous_view)
		else:
			camera_id = "A"
			change_view("room")
		return
	if board.enabled and view_mode in ["screen","split"]:
		if board.primary=="desk":
			desk.key_action(code)
			last_draw=-1
		elif board.primary=="game" and code in [KEY_ENTER,KEY_KP_ENTER]:
			if feed_id==5: player.restart()
			else: play_game(spot)
		return
	if view_mode in ["screen","split"] and feed_id in [0,2]:
		desk.key_action(code)
		if not gaming: feed_id = 2 if desk.active_tab==2 else 0
		last_draw = -1
		return
	match code:
		KEY_LEFT: step_artist(-1)
		KEY_RIGHT: step_artist(1)
		KEY_C: handle_action("camera")
		KEY_SPACE: handle_action("pause")
		KEY_ENTER, KEY_KP_ENTER:
			if feed_id==4: play_game(spot)
			else: change_view("screen")
		KEY_D: change_view("director")
		KEY_E: handle_action("dir-tools")
		KEY_R: change_view("room")
		KEY_F: change_view("cinema")
		KEY_G: handle_action("arcade")
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			paused = true
			clock = posmod(roundi(clock*24.0)+(-1 if code==KEY_BRACKETLEFT else 1),192)/24.0
		KEY_F1: handle_action("help")

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ready_for_stage:
		scrub = false
		grab = false
		if gaming: game.release_inputs()
		if lookaround: lookaround.dragging=false
		if exhibit:exhibit.spin_held=false
		if circuit.active: circuit.dais.held=false

var prev_check := -1
func demo_status() -> void:
	var tick := Time.get_ticks_msec()/1000
	if tick == prev_check: return
	prev_check = tick
	var status_path := option("--preview").get_base_dir()
	var ready := FileAccess.open(status_path.path_join("watch.json"),FileAccess.WRITE)
	if ready:
		ready.store_line(JSON.stringify({"pid":OS.get_process_id(),"reel":reel,"tour_index":visit,"artist":artist,"view":"circuit" if circuit.active else view_mode,"frame":last_draw,"game":gaming,"source":feed_title(),"mix":board.primary if board.enabled else "","projected_frame":player.recorded_frame,"preview":(circuit.movie.id if circuit.active and circuit.movie.stage_preview else player.id if player.stage_preview else ""),"native_board":tabletop.mode if tabletop.active else "","actors":tabletop.casting,"fps":Engine.get_frames_per_second()}))
		ready.close()
	if reel and not gaming and FileAccess.file_exists(status_path.path_join("retire-demo")):
		get_tree().quit()
