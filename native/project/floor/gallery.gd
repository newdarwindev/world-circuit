extends "res://floor/ink.gd"
## Detached read-only 3D stage. No workstation, speech, score or input pipeline.
const Stage=preload("res://floor/studio.gd")
const Relay=preload("res://floor/public_relay.gd")
const MAX_VIEW_TICKS:=60*60*5
var theatre
var relay:=Relay.new()
var tape:=preload("res://floor/relay_tape.gd").new()
var transport:=""
var sheet:Dictionary={}
var cursor:=0
var tick:=0
var phase:=0.
var stopped:=false
var held:=false
var view:=0
var left:=false
var note:=""
var hit_rects:={}
var last_id:=""
var poll_left:=.0
var follow:=false
var waiting_for:=1
var changed:=0
var last_tick_drawn:=-1

func open_stage(packet:Dictionary,low:bool,follow_inbox:=false)->bool:
	follow=follow_inbox
	relay.reset_receiver()
	tape.reset(relay.slot_dir)
	transport=""
	if not packet.is_empty() and not accept(packet):return false
	theatre=Stage.new()
	add_child(theatre)
	theatre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theatre.build_set(low)
	theatre.allow_witness=false
	if low:theatre.set_detail(2)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if not sheet.is_empty():restart()
	else:
		theatre.s.setup("director-cut",0)
		theatre.update_set(.0)
	return true

func accept(packet:Dictionary)->bool:
	if not relay.validate_packet(packet).get("accepted",false) or int(packet.end_tick)>MAX_VIEW_TICKS:
		note="Choose a complete rehearsal under five minutes."
		return false
	if not sheet.is_empty() and packet.events.size()>sheet.events.size() and int(packet.events[sheet.events.size()].tick)<int(sheet.end_tick):
		note="Out-of-order update held."
		return false
	var response:=relay.receive(packet)
	if not response.get("accepted",false):
		note="Sequence held. Use the next update from this take."
		return false
	sheet=packet.duplicate(true)
	waiting_for=int(sheet.serial)+1
	changed+=1
	note=""
	return true

func restart()->void:
	if sheet.is_empty():return
	theatre.s.setup(str(sheet.mode),int(sheet.seed))
	theatre.s.replaying=true
	cursor=0
	tick=0
	phase=0.
	last_tick_drawn=-1
	held=false
	stopped=false
	note=""
	last_id=""
	theatre.live_time=0.
	theatre.cut_now=true
	theatre.written=false
	_due()
	_pose(0.)

func _due()->void:
	while cursor<sheet.events.size() and int(sheet.events[cursor].tick)==tick:
		var e:Dictionary=sheet.events[cursor]
		if theatre.s.scene!=e.scene or not theatre.s.handle(str(e.cue),"public-relay") or theatre.s.scene!=e.after:
			stopped=true
			note="A cue did not match this edition. Playback stopped."
			return
		last_id=str(e.cue)
		cursor+=1

func ended()->bool:
	return not sheet.is_empty() and cursor==sheet.events.size() and tick==int(sheet.end_tick)

func _pose(step:float)->void:
	var source_shot:int=theatre.s.shot
	if view:theatre.s.shot=[0,0,1,3][view]
	theatre.update_set(step)
	theatre.s.shot=source_shot
	last_tick_drawn=tick
	queue_redraw()

func advance(delta:float)->void:
	if follow:
		poll_left-=delta
		if poll_left<=0.:
			poll_left=.28
			var row:Dictionary={} if transport=="slot" else tape.read_next(waiting_for)
			if row:
				var first:=sheet.is_empty()
				if accept(row.packet):
					transport="tape"
					tape.consumed(row)
					if first:restart()
				queue_redraw()
			elif tape.issue:
				note=tape.issue
				queue_redraw()
			elif transport!="tape":
				var read:=relay.read_slot("inbox")
				if read.get("accepted",false) and int(read.packet.serial)>=waiting_for:
					var first:=sheet.is_empty()
					if accept(read.packet):
						transport="slot"
						if first:restart()
					queue_redraw()
			elif tape.complete():
				queue_redraw()
	if held or stopped or sheet.is_empty():return
	var before:=tick
	_due()
	if stopped:return
	if tick<int(sheet.end_tick):
		phase+=clampf(delta,0.,.12)
		while phase>=Relay.STEP and tick<int(sheet.end_tick):
			phase-=Relay.STEP
			theatre.s.advance(Relay.STEP)
			tick+=1
			_due()
			if stopped:break
	if tick>=int(sheet.end_tick):phase=0.
	if tick!=last_tick_drawn or before!=tick:_pose((tick-before)*Relay.STEP)

func direct(id:String)->bool:
	if id=="close":
		left=true
		return true
	if not theatre or sheet.is_empty():return false
	match id:
		"toggle":
			if ended():restart()
			else:held=not held
		"camera":
			view=(view+1)%4
			theatre.cut_now=true
			_pose(0.)
		"again":restart()
		_:return false
	queue_redraw()
	return true

func process_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE,KEY_BACKSPACE:direct("close")
			KEY_SPACE,KEY_P:direct("toggle")
			KEY_C:direct("camera")
			KEY_R:direct("again")
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B:direct("close")
			JOY_BUTTON_A:direct("toggle")
			JOY_BUTTON_X:direct("camera")
			JOY_BUTTON_Y:direct("again")
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and event.device!=InputEvent.DEVICE_ID_EMULATION:
		for action in hit_rects:
			if hit_rects[action].has_point(event.position):
				direct(action)
				return

func _button(action:String,label:String,rect:Rect2,hot:=false)->void:
	hit_rects[action]=rect
	box(rect,BRASS if hot else DUSK,9,Color("425662") if not hot else BRASS)
	center(fit(label,16,rect.size.x-12,true),rect,16,INK if hot else FOAM)

func _draw()->void:
	if not is_instance_valid(theatre):return
	hit_rects.clear()
	var w:=size.x
	var h:=size.y
	var narrow:=w<780.
	var right:=minf(.28*w,426.)
	box(Rect2(Vector2.ZERO,size),INK)
	txt("WORLD CIRCUIT" if w>560 else "CIRCUIT",20,37,17,BRASS,true)
	var x:=179. if w>560 else 98.
	txt("RELAY VIEW" if follow else "SCREENING",x,37,15,AZURE,true)
	_button("close","Close",Rect2(w-101,10,83,43))
	if sheet.is_empty():
		center("Waiting for a public take",Rect2(0,h*.38,w,50),22,FOAM)
		center(fit(note if note else "Copy a public take into the local screening folder.",16,w-26),Rect2(0,h*.49,w,46),16,ASH)
		return
	var body:=Rect2(14.,63.,w-28.,maxf(120.,h-213.))
	var main:=Rect2(body.position,Vector2(body.size.x-right-12.,body.size.y))
	if narrow:main.size=Vector2(body.size.x,body.size.y*.55)
	var second:=Rect2(main.end.x+12.,body.position.y,right,body.size.y)
	if narrow:second=Rect2(body.position.x,main.end.y+8.,body.size.x,body.size.y-main.size.y-8.)
	box(main,DUSK,11)
	box(second,DUSK,11)
	photo(theatre.program.get_texture(),main)
	photo(theatre.receiver.get_texture(),second)
	for details in [[main,["Director","Wide","Object","Speaker"][view]],[second,"Receiver"]]:
		var tag:=Rect2(details[0].position+Vector2(9,8),Vector2(105.,28.))
		box(tag,Color("09131cde"),6)
		center(str(details[1]),tag,14,LIME)
	var r:=Rect2(20,h-136,w-40,36)
	var state:String="Waiting" if follow and ended() and not tape.complete() else "Complete" if ended() else "Paused" if held else "Playing"
	var word:=last_id.replace("-"," ").capitalize()
	var stamp:="%02d:%02d"%[tick/3600,(tick/60)%60]
	txt(fit("%s   /   %s   /   %s"%[stamp,state,word],20,w-42,true),20,r.position.y+23,20,FOAM,true)
	var line:String="%s   ·   %d of %d cues   ·   Read only"%[theatre.s.title(),cursor,sheet.events.size()]
	txt(fit(note if note else line,15,w-40),20,h-90,15,SPARK if note else ASH)
	meter(Rect2(20,h-78,w-40,5),float(tick)/maxf(1.,sheet.end_tick))
	var labels:=["Replay" if ended() else "Resume" if held else "Pause","Camera","Restart"]
	var bw:=(w-56.)/3.
	for i in 3:_button(["toggle","camera","again"][i],labels[i],Rect2(20+i*(bw+8.),h-61,bw,47),i==0)

func _exit_tree()->void:
	if theatre and theatre.running:theatre.close_set()
