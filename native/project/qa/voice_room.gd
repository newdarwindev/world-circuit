extends "res://qa/meeting_lab.gd"
## The adapter can supply normalized results from synthetic speech.
## No live audio, raw text, microphone, OS keyboard, or desktop capture.

func submit_word(text:String) -> void:
	for i in text.length():
		var ev:=InputEventKey.new()
		ev.unicode=text.unicode_at(i)
		ev.keycode=text.to_upper().unicode_at(i)
		ev.pressed=true
		root.push_input(ev,true)
	var enter:=InputEventKey.new()
	enter.keycode=KEY_ENTER
	enter.pressed=true
	root.push_input(enter,true)
	await frame(3)

func route(item:Dictionary) -> void:
	room.cues.capture(room)
	room.voice._handle_payload(item)
	await frame(2)

func layout() -> void:
	var samples:Dictionary={}
	for pair in [["gesture","wave"],["apply","amber"],["discard","draft"],["restore","blue"],["category","show"]]:
		samples[pair[0]]={"match":true,"action":pair[0],"target":pair[1]}
	if args.has("--normalized"):
		var pack=JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--normalized")+1]))
		if not check("offline adapter fixture loaded",typeof(pack)==TYPE_DICTIONARY and pack.size()==samples.size()):return
		for key in samples:
			if not check("offline pair "+key,pack.has(key) and pack[key].match and pack[key].action==key and pack[key].target==samples[key].target and float(pack[key].confidence)>=.76):return
		samples=pack
	check("silent opt-out",not room.permissioned_voice and room.voice.snapshot().state=="off")
	await tap("menu")
	await tap("workspace")
	if not check("original player received",await wait_until(func():return room.seat.last_confirmed==0 and room.browser.received>=1,17000)):return
	var cue=room.cues
	await tap("palette")
	await snap("01-commands")
	var start:int=room.browser.input_seq
	await route(samples.category)
	check("category waits without dispatch",room.panel=="voice-target" and cue.category=="show" and room.browser.input_seq==start)
	await snap("02-category")
	await tap("back")
	check("return to workspace",room.panel=="stean")
	await route(samples.gesture)
	check("spoken wave from workspace",await wait_until(func():return room.s.act=="wave" and cue.received==1 and room.panel=="",4800),{"echo":cue.last_id,"panel":room.panel,"route":room.route(),"reason":cue.reason})
	await settle(.46)
	await snap("03-wave")
	check("duplicate fixture receipt inert",not cue.echo(room,"wave",cue.next_request))
	await wait_until(func():return not room.s.blocked())
	await tap("stean")
	await tap("palette")
	await tap("cue-type")
	await submit_word("show paper")
	check("typed cue reached the stage",await wait_until(func():return room.s.act=="show-page" and cue.last_id=="show-page",4800))
	await wait_until(func():return not room.s.blocked())
	await tap("stean")
	await route(samples.apply)
	check("recognized apply reached original R18",await wait_until(func():return room.seat.last_confirmed==150 and room.seat.last_revision=="R18" and room.seat.request==-1,5400),{"echo":cue.last_id,"reason":cue.reason,"at":room.seat.last_confirmed})
	await snap("04-accepted")
	check("blue cannot mean amber",not cue.phrase(room,"apply blue") and cue.waiting.is_empty())
	await route(samples.discard)
	check("discard reflected in original player",await wait_until(func():return room.seat.last_confirmed==315 and room.seat.request==-1,5400))
	await route(samples.restore)
	check("restore reflected in original player",await wait_until(func():return room.seat.last_confirmed==440 and room.seat.last_revision=="R17",5400))
	await snap("05-restored")
	var issued:int=cue.sent
	await route(samples.apply)
	check("forward only prevents stale reissue",room.seat.last_confirmed==440 and room.seat.last_revision=="R17" and room.seat.request==-1 and cue.sent==issued and cue.reason=="forward-only")
	await wait_until(func():return not room.s.blocked())
	room.enter("director-cut")
	await frame(6)
	var idx:int=room.s.owner
	check("scored cue requests confirmation",cue.phrase(room,"pass the deck") and not cue.pending.is_empty() and room.s.owner==idx)
	await snap("06-confirm")
	check("other seat cannot authorize",not room.command("confirm-voice",1) and not cue.pending.is_empty())
	await tap("cancel-voice")
	check("cancel leaves game intact",cue.pending.is_empty() and room.s.owner==idx)
	cue.phrase(room,"pass the deck")
	room.focus_seat=1
	await frame(3)
	check("seat change invalidates",not room.command("confirm-voice",1) and room.s.owner==idx and cue.pending.is_empty())
	room.focus_seat=0
	cue.phrase(room,"pass the deck")
	cue.clock_step(room,Time.get_ticks_msec()+6100)
	check("timed out cue rejected",cue.pending.is_empty() and not room.command("confirm-voice"))
	room.enter("stage")
	room.speech_target=1
	check("named command awaits a real station",cue.phrase(room,"wave") and cue.awaiting_station and room.panel=="voice-target" and room.s.act!="wave")
	cue.clock_step(room,Time.get_ticks_msec()+12000)
	check("expired station held",not cue.awaiting_station and not cue.pending and room.s.act!="wave")
	check("named shot",cue.phrase(room,"show eagle") and room.s.active_role==1 and room.s.shot==3)
	await settle(.7)
	await snap("07-eagle")
	room.speech_target=2
	room.focus_seat=0
	check("station A cannot take B",not cue.phrase(room,"show eagle"))
	cue.capture(room)
	room.focus_seat=1
	room.voice._handle_payload(samples.gesture)
	check("late ASR payload inert",cue.reason=="capture-changed" and room.s.act!="wave")
	check("unknown combination rejected",not cue.phrase(room,"wave and bow"))
	check("no microphone or playback",not room.voice.snapshot().enabled and not room.speech.speaking)
	room.speech_target=1
	room.focus_seat=0
	check("screen A shot",cue.phrase(room,"show left screen") and room.s.shot==1)
	check("screen B shot",cue.phrase(room,"show right screen") and room.s.shot==2)
	room.enter("director-cut")
	room.speech_target=1
	room.focus_seat=0
	check("named confirmation request",cue.phrase(room,"pass the deck") and cue.awaiting_station)
	await tap("cue-pick-eagle")
	var headline:String=cue.menu(room)[0]
	check("B confirms even with A focused",room.panel=="voice-yes" and cue.pending.get("seat",-1)==1 and headline.begins_with("Seat B") and room.focus_seat==0 and not room.command("confirm-voice",0))
	await tap("cancel-voice")
	check("correct seat cancellation",cue.pending.is_empty() and room.panel!="voice-yes")
	room.enter("stage")
	if not check("Paper Bay resumes original restored state",room.open_seat() and await wait_until(func():return room.seat.last_confirmed==440 and room.seat.last_revision=="R17" and room.browser.received>0,8000)):return
	room.speech_target=1
	room.focus_seat=0
	room.command("back",0)
	var before:int=cue.received
	check("name required before workspace dispatch",cue.phrase(room,"wave") and cue.awaiting_station and cue.waiting.is_empty())
	await snap("08-choose")
	await tap("cue-pick-eagle")
	check("Eagle receives the named workspace cue with A focused",await wait_until(func():return cue.received==before+1 and room.s.act=="wave",5200) and room.s.active_role==1 and room.s.owner==0 and room.focus_seat==1,{"reason":cue.reason,"seat":room.focus_seat,"active":room.s.active_role})
	await settle(.43)
	await snap("09-eagle-wave")
	check("old browser echo inert",not cue.echo(room,"wave",cue.next_request) and cue.received==before+1)
	await wait_until(func():return not room.s.blocked())
	room.focus_seat=0
	check("stage accepts timed rehearsal",cue.phrase(room,"wave") and cue.awaiting_station)
	var prior:int=cue.received
	check("second seat queued",cue.button(room,"pick-eagle") and not cue.waiting.is_empty() and cue.waiting.who==1)
	room.focus_seat=1
	await settle(.85)
	check("focus change invalidates delayed echo",cue.waiting.is_empty() and cue.received==prior and room.s.act!="wave")
