extends "res://qa/meeting_lab.gd"
## Compare the two live print textures and exercise the optional public cast line.

func touch_action(id:String) -> bool:
	for target in room.hud.targets:
		if target.id!=id:continue
		var ev:=InputEventScreenTouch.new()
		ev.position=target.r.get_center()
		ev.pressed=true
		root.push_input(ev,true)
		await frame(2)
		ev=ev.duplicate()
		ev.pressed=false
		root.push_input(ev,true)
		await frame(3)
		return true
	return false

func ink(im:Image,view:Rect2,part:Rect2) -> float:
	# Sample the actual frame inside a known patch of the printed ticket.
	var crop:Rect2=room.hud.card_region
	var dark:=0
	for x in 48:
		for y in 16:
			var uv:=part.position+part.size*Vector2((x+.5)/48.,(y+.5)/16.)
			var pos:=view.position+view.size*(uv-crop.position)/crop.size
			var c:=im.get_pixelv(Vector2i(pos))
			if c.r<.4 and c.g<.5:dark+=1
	return dark/768.

func verify_print(label:String) -> float:
	var views:Dictionary=room.hud.card_views
	if not check(label+" both printed tickets present",views.has("A") and views.has("B")):return 0.
	var a:Rect2=views.A
	var b:Rect2=views.B
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	if root.size.x>root.size.y:check(label+" tickets side by side",a.end.x<=b.position.x and absf(a.position.y-b.position.y)<1.)
	var clean:=screen.encloses(a) and screen.encloses(b) and a.has_area() and b.has_area() and not a.intersects(b)
	var observed:={}
	for t in room.hud.targets:
		var r:Rect2=t.r
		clean=clean and not observed.has(t.id) and screen.encloses(r) and r.size.x>=40 and r.size.y>=40
		clean=clean and not r.intersects(a) and not r.intersects(b) and room.hud.hit(r.get_center())==t.id
		for other in observed.values():
			clean=clean and not r.intersects(other)
		observed[t.id]=r
	clean=clean and observed.has("back") and observed.has("quiet") and observed.has("card-zoom")
	var crop:Rect2=room.hud.card_region
	var source:Vector2=room.cards.texture("A").get_size()*crop.size
	if not check(label+" equal undistorted prints with reachable controls",clean and a.size.is_equal_approx(b.size)
		and absf(a.size.aspect()-source.aspect())<.002,{"A":a,"B":b,"controls":observed,"crop":crop}):return 0.
	var image:=root.get_texture().get_image()
	var times:=Rect2(.097,.318,.28,.152)
	var label_patch:=Rect2(.50,.57,.40,.14)
	var numbers_a:=ink(image,a,times)
	var numbers_b:=ink(image,b,times)
	var blank:=ink(image,a,label_patch)
	var marked:=ink(image,b,label_patch)
	check(label+" actual frame shows both times and only B has departure ink",
		numbers_a>.04 and numbers_b>.04 and blank<.1 and marked>.48,
		{"time_a":numbers_a,"time_b":numbers_b,"label_a":blank,"label_b":marked})
	return a.size.x/crop.size.x

func compare_at(dimensions:Vector2i,name:String) -> void:
	root.size=dimensions
	await frame(10)
	check(name+" actual render dimensions",root.get_texture().get_size()==Vector2(dimensions))
	var original:=verify_print(name+" fit")
	await snap(name+"-fit")
	var before:int=room.s.score
	check(name+" touch magnifies both prints",await touch_action("card-zoom") and room.hud.card_zoomed and room.panel=="compare")
	var enlarged:=verify_print(name+" detail")
	check(name+" larger legible print",enlarged>original*1.12 and original>0.,{"fit":original,"zoom":enlarged})
	await snap(name+"-zoom")
	check(name+" Fit restores both tickets without advancing",await touch_action("card-zoom") and not room.hud.card_zoomed
		and room.hud.card_region==Rect2(0,0,1,1) and room.panel=="compare" and room.s.scene=="ask-dot"
		and room.s.score==before and is_equal_approx(room.hud.card_views.get("A",Rect2()).size.x,original))

func layout() -> void:
	root.size=Vector2i(1440,900)
	await frame(8)
	await tap("menu")
	await tap("start-meeting")
	check("role and animal shown by default without credits",not room.credit and room.hud.credit_text.is_empty()
		and room.hud._speaker_label().contains("LION") and room.hud._speaker_label().contains("REQUESTER"))
	await snap("01-role")
	await tap("settings")
	await tap("set-credit")
	await tap("back")
	await frame(4)
	var line:String=room.hud.credit_text
	var rect:Rect2=room.hud.credit_rect
	var image:=root.get_texture().get_image()
	var letters:=0
	for x in range(ceili(rect.position.x),floori(rect.end.x)):
		for y in range(ceili(rect.position.y),floori(rect.end.y)):
			var color:=image.get_pixel(x,y)
			if color.r>.82 and color.g>.56 and color.b<.50:letters+=1
	check("optional cast line has both roles, names and rendered lettering",room.credit and letters>40
		and line.contains("Lion") and line.contains("Requester") and line.contains("Eagle") and line.contains("Board owner"),
		{"line":line,"letter_pixels":letters,"rect":rect})
	await snap("02-credits")
	await tap("settings")
	await tap("set-credit")
	await tap("back")
	check("hiding credits preserves speaker name",not room.credit and not room.hud.credit_rect.has_area()
		and room.hud._speaker_label().contains("LION"))
	for id in ["agree","request","switch-board","inspect-log","mail-question","continue","continue","close-a"]:
		if not await tap(id):return
	if not check("witness ready",await wait_until(func():return room.s.witness>=40,8000)):return
	for id in ["confirm","show-screen","hand-over","wave","show-card-a","compare"]:
		if not await tap(id):return
	if not check("public Ferry 7 comparison opened",room.panel=="compare" and room.s.scene=="ask-dot"):return
	check("both print surfaces preserve the original times and labels",
		room.cards.faces.A.time_rows==["18:10","18:40"] and room.cards.faces.A.row_labels.is_empty()
		and room.cards.faces.B.time_rows==["18:10","18:40"] and room.cards.faces.B.row_labels==["BOARDING","DEPARTURE"])
	await compare_at(Vector2i(1440,900),"03-wide")
	await compare_at(Vector2i(844,390),"04-landscape")
	await compare_at(Vector2i(390,844),"05-portrait")
	check("continue with B closes comparison",await touch_action("quiet") and room.panel.is_empty()
		and room.s.scene=="paper" and room.hud.card_views.is_empty())
	check("printed copy reaches the camera",await tap("show-page") and await wait_until(func():return room.s.scene=="read-card",5300)
		and room.cards.active_card=="B" and room.hud._speaker_label().contains("EAGLE"))
	await snap("06-return")
