extends SceneTree
## Render the private screening cut from the real stage, one GPU view at a
## time. No desktop capture, web input, album stills or camera access.
## Use --fixed-fps 24. Each game image comes from the bundled RC6 highlights.
const Stage = preload("res://app/stage.gd")
const Catalog = preload("res://app/catalog.gd")
const FPS := 24
# Name, rig, lens, projected source, duration in frames, first cast frame.
const EDIT := [
	["The key study","owl","C","browser",60,50],
	["Circuit map","owl","A","map",96,0],
	["The review desk","cat","A","portal-arcade",64,31],
	["Bear checks in","bear","A","guests",72,26],
	["Wave back","bear","B","guests",50,65],
	["The mountain post","eagle","A","zoo-shift",60,46],
	["Desk insert","eagle","B","zoo-shift",36,106],
	["The river studio","otter","A","browser",54,49],
	["From the mailroom","frog","C","browser",49,24],
	["A letter home","frog","A","portrait",54,45],
	["The language garden","panda","A","browser",55,39],
	["The scribe","ganesha","A","browser",69,47],
	["The crown","ganesha","C","portrait-full",57,0],
	["Lantern gallery","fox","A","camera",52,51],
	["Velvet turntable","fox","T","gallery",86,7],
	["Dusk workshop","wolf","A","game-mutation",61,23],
	["Garden arcade","beetle","A","camera-tag",58,39],
	["The workshop","tiger","A","world-anarchy",56,42],
	["The skyline suite","lion","A","windowball",66,24],
	["A greeting","lion","C","portrait-full",60,0],
	["City workshop","leopard","A","perspective-break",57,34],
	["Midnight observatory","bat","A","director-cut",74,34],
	["The empty study","owl","S","panorama",64,0],
	["Under the moon","owl","A","mix",80,29],
	["Last call","owl","C","portrait-full",68,0],
	["Pick a door","owl","A","map",72,0],
]
var stage:=Stage.new()
var target:=""
var frame:=0
var preview:=false
var failures:=[]
var shots:=[]
var dimension:=Vector2i.ZERO

func _initialize() -> void:
	work.call_deferred()

func work() -> void:
	target=stage.option("--out")
	if not target.is_absolute_path() or "--qa" not in stage.args or DisplayServer.get_name()=="headless":
		print("Render to an empty absolute folder using -- --qa --clean --portrait-hd --out ...")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(target)
	if DirAccess.get_files_at(target).size()>0:
		print("Use an empty image destination")
		quit(2)
		return
	preview="--proofcuts" in stage.args
	root.add_child(stage)
	stage.set_process(false)
	stage.set_process_input(false)
	stage.deck.clean=true
	stage.deck.hide()
	stage.paused=false
	dimension=root.size
	var requested:=stage.option("--shots","").split(",",false)
	for i in EDIT.size():
		if not requested.is_empty() and not str(i) in requested: continue
		var shot:Array=EDIT[i]
		await render_cut(i,shot)
		if failures: break
	var summary:={"schema":"wc-screening/1","engine":Engine.get_version_info().string,
		"fps":FPS,"size":[dimension.x,dimension.y],"count":frame,"proofcuts":preview,
		"game_source":"recorded RC6 excerpts","shots":shots,"failures":failures}
	var file:=FileAccess.open(target.path_join("cut.json"),FileAccess.WRITE)
	if not file: quit(2);return
	file.store_string(JSON.stringify(summary,"\t")+"\n")
	file.close()
	print("CUT_DONE ",frame," ",shots.size()," ",failures)
	quit(0 if not failures and frame>0 else 1)

func setup_cut(i:int,who:String,lens:String,source:String) -> void:
	if stage.circuit.active: stage.leave_circuit()
	stage.close_mix()
	if stage.call_page.opened: stage.call_page.close()
	stage.select_source(0)
	stage.change_view("room")
	stage.camera_id=lens
	stage.deck.hide()
	stage.deck.clean=true
	stage.paused=false
	if stage.artist!=who and not stage.select_artist(who):
		failures.append("No rig for "+who)
		return
	stage.orbit=Vector2.ZERO
	if source=="map":
		stage.open_circuit(0 if i==1 else 7)
		return
	if source=="gallery":
		stage.change_view("gallery")
		stage.exhibit.reset()
	elif source=="panorama":
		stage.select_source(7)
		if not stage.lookaround:failures.append("No 360 room")
		stage.change_view("screen")
	elif source=="guests":
		stage.toggle_guests()
		if not stage.call_page.opened: failures.append("Missing guests")
	elif source.begins_with("portrait"):
		stage.select_source(6)
		if not stage.portrait: failures.append("Missing portrait for "+who)
		if source=="portrait-full": stage.change_view("screen")
	elif source=="mix":
		stage.spot="camera-tag"
		stage.select_source(4)
		stage.begin_mix("desk")
	elif source in Catalog.MODES:
		stage.spot=source
		stage.select_source(4)
	elif source=="camera":
		stage.select_source(1)
	elif source!="browser":
		failures.append("No source: "+source)

func direct(i:int,k:int,cut:Array)->void:
	var t:float=k/float(FPS)
	var curve:=smoothstep(0.,float(cut[4]-1),k)
	var source:String=cut[3]
	if source=="map":
		if i==1 and k==24: stage.circuit.choose(1)
		return
	if source=="gallery":
		stage.exhibit.yaw=lerpf(1.18,-.68,curve)
		stage.exhibit.zoom=smoothstep(.20,1.,curve)*.86
		stage.clock=(float(cut[5])+k)/FPS
		stage.update_take()
		return
	if source=="panorama":
		stage.lookaround.view(Vector2(lerpf(-.96,.27,curve),.055),lerpf(73.,58.,curve))
		stage.update_take()
		return
	if stage.portrait:
		stage.portrait.reaction=t-.28
		stage.portrait.interest=Vector2(.21*sin(t*3.),-.06*cos(t*4.))
		if source=="portrait-full":
			stage.portrait.lens.fov=lerpf(21.1,19.9,curve)
	if stage.call_page.opened:
		if k==8: stage.call_page.greet(0 if cut[2]=="A" else 1)
		stage.call_page.advance(1./FPS)
	if source=="mix":
		if k==29: stage.choose_monitor("camera")
		if k==52: stage.choose_monitor("game")
	stage.clock=fposmod((float(cut[5])+k)/FPS,8.)
	# Small camera moves are made in the 3D scene before rendering.
	# Cut C follows the face, B looks straight down the screen normal.
	if cut[2]!="B":
		var sign_x:=1. if i%2==0 else -1.
		stage.orbit=Vector2(sign_x*lerpf(-.103,.071,curve),.088*(1.-curve))
	stage.update_take()
	if cut[2]=="C" and source!="portrait-full":
		stage.program.fov*=lerpf(.985,.94,curve)
	elif cut[2]=="A" and cut[1]!="ganesha":
		stage.program.fov*=lerpf(1.031,.994,curve)

func render_cut(i:int,cut:Array) -> void:
	var source:String=cut[3]
	var length:int=cut[4]
	var row:={"edit":i,"title":cut[0],"artist":cut[1],"camera":cut[2],"source":source,"first":frame}
	setup_cut(i,cut[1],cut[2],source)
	if failures: return
	for warm in 10:
		direct(i,0,cut)
		await RenderingServer.frame_post_draw
	var distinct:={}
	for k in length:
		direct(i,k,cut)
		await RenderingServer.frame_post_draw
		if dimension!=root.size or stage.gaming:
			failures.append("Viewport changed or game launched")
			return
		if source=="map":
			if stage.circuit.movie.live: distinct[stage.circuit.movie.recorded_frame]=true
		elif source in Catalog.MODES or source=="mix":
			if stage.player.live: distinct[stage.player.recorded_frame]=true
		if preview and k!=int(length/2): continue
		var image:=root.get_texture().get_image()
		var file:=target.path_join("%05d.jpg"%frame)
		if image.get_size()!=dimension or image.save_jpg(file,.975)!=OK:
			failures.append("Frame write failed at %d"%frame)
			return
		frame+=1
	if source in Catalog.MODES or source in ["map","mix"]:
		row["distinct_media_frames"]=distinct.size()
		if distinct.size()<length*.40: failures.append("Static highlight in "+str(i))
	row["count"]=frame-row.first
	shots.append(row)
	print("CUT ",i," ",cut[0]," ",frame)
