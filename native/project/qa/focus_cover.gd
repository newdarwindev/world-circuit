extends "res://qa/meeting_lab.gd"
## Use only the public opening with a simulated private flag. No real inputs,
## private scenes, microphone, screenshots or desktop focus changes.
func layout() -> void:
	if not check("fictional opening only",room.verification and room.in_booth and not room.private_active() and not room.take.snapshot().private):return
	room.private_take=true
	room._pause_for_focus()
	await frame(5)
	check("pause hides the stage",room.panel=="shield" and room.s.paused and room.s.paused_for_focus and room.hud.glass.size==Vector2.ZERO)
	check("only resume or leave",room.hud.targets.map(func(t):return t.id)==["resume","home"])
	for key in [KEY_TAB,KEY_ESCAPE,KEY_F1,KEY_F12,KEY_V,KEY_C,KEY_W,KEY_P,KEY_1]:
		var ev:=InputEventKey.new()
		ev.pressed=true
		ev.keycode=key
		root.push_input(ev,true)
		await frame()
		check("ignored shortcut "+str(key),room.panel=="shield" and room.s.paused and room.held_keys.is_empty())
	for id in ["menu","back","settings","lens","voice","camera","relay-go","demo","workspace","take-next","confirm-voice","pause"]:
		check("refused "+id,not room.command(id) and room.panel=="shield")
	room._recovery("palette",["wave"],"")
	room.spoken("gesture","wave")
	check("blocked delayed voice and queued exits",not room.listen("timed",true) and not room.command("home",0,"queue") and not room.command("resume",0,"fixture") and room.panel=="shield" and room.s.paused)
	await tap("resume")
	check("explicit resume",room.panel.is_empty() and not room.s.paused and room.private_active())
	room._pause_for_focus()
	await frame(5)
	await tap("home")
	check("explicit exit",not room.private_active() and room.panel.is_empty() and room.in_booth and not room.s.paused)
