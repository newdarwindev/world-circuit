extends "res://qa/meeting_lab.gd"
## Two virtual controllers and keyboard Q. No physical-controller claim.
func pad(id:int,button:JoyButton) -> void:
	for pressed in [true,false]:
		var p:=InputEventJoypadButton.new()
		p.device=id
		p.button_index=button
		p.pressed=pressed
		root.push_input(p,true)
	await frame(2)

func keypress(code:Key) -> void:
	for down in [true,false]:
		var k:=InputEventKey.new()
		k.keycode=code
		k.pressed=down
		root.push_input(k,true)
	await frame(2)

func layout() -> void:
	await tap("menu")
	await tap("workspace")
	if not await wait_until(func():return room.seat.last_confirmed==0 and room.browser.received>=1,17000):
		check("Paper Bay",false)
		return
	await tap("tools")
	await tap("set-control")
	await tap("set-control")
	await tap("back")
	await tap("settings")
	await tap("co-op")
	await tap("duet")
	await tap("back")
	var w=room.seat.writers
	if not check("matched initial view",await wait_until(func():return w.enabled and w.current>0 and room.split,2700),{"serial":w.current,"mode":room.control_mode,"seats":room.coop}):return
	await tap("stean")
	await settle(.5)
	await snap("01-joined")
	await pad(9,JOY_BUTTON_DPAD_RIGHT)
	await pad(11,JOY_BUTTON_DPAD_RIGHT)
	await pad(11,JOY_BUTTON_DPAD_RIGHT)
	check("separate gamepad focus",room.hud.selected[0]==0 and room.hud.selected[1]==1 and room._pad(12)==-1,{"selection":room.hud.selected})
	await keypress(KEY_Q)
	check("keyboard back to A",room.focus_seat==0)
	# Both operations reach the owner before any browser result can arrive.
	var first:bool=room.command("seat-preview",0,"player")
	var second:bool=room.command("seat-accept",1,"player")
	check("first accepted only",first and not second and room.seat.request==115)
	if not check("confirmed preview",await wait_until(func():return w.accepted==1 and room.seat.last_confirmed==115,5000),{"pending":w.pending,"edits":w.edits,"revision":w.current,"reason":w.refusal}):return
	check("B must sync",w.seen[1]!=w.current and w.seen[0]==w.current)
	var before:int=room.browser.input_seq
	await tap("seat-accept")
	check("stale B edit never submitted",w.blocked>0 and room.browser.input_seq==before and room.seat.request==-1 and room.seat.last_revision=="R17",{"status":w.refusal})
	await snap("02-stale")
	await tap("seat-sync")
	await tap("seat-accept")
	if not check("B accepted after sync",await wait_until(func():return w.accepted==2 and room.seat.last_confirmed==150,4300),{"pending":w.pending,"edits":w.edits,"revision":w.current,"reason":w.refusal}):return
	check("A now stale",w.seen[1]==w.current and w.seen[0]<w.current and w.edits.back().seat==1)
	await snap("03-accepted")
	await keypress(KEY_Q)
	await tap("seat-sync")
	await tap("seat-reject")
	await wait_until(func():return w.accepted==3,4300)
	await tap("seat-discard")
	await wait_until(func():return w.accepted==4,4300)
	await tap("seat-restore")
	await wait_until(func():return w.accepted==5,4300)
	check("trace returned to R17",room.seat.passed and room.seat.last_revision=="R17" and w.accepted==5,{"edits":w.edits,"ledger":room.seat.revision_ledger})
	check("first R17 token is still stale",w.current>w.seen[1] and not w.ready(1))
	await snap("04-restored")
