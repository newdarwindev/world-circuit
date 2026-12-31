extends "res://floor/ink.gd"
## Fixed 16:9 scenic return. All imagery comes from independent local game feeds.
var show
var shot := 0
var wall := true

func _draw() -> void:
	if not show or not show.running: return
	var s = show.s
	var r := Rect2(0,0,1024,576)
	var live := [bool(s.live_a),bool(s.live_b)]
	box(r,INK)
	if wall and show.projection_desk and show.projection_desk.opened:
		var frame:Texture2D=show.projection_desk.picture(true)
		if frame:
			photo(frame,r)
			return
	if show.in_booth:
		var talk:Dictionary = show.take.snapshot()
		_link(talk.actor,r,true)
		return
	if s.mode == "zoo-shift" and wall:
		photo(show.board_vp.get_texture(),r)
		return
	if show.route() == "stean" and show.browser.pixels and not show.nested_return:
		if show.surface_kind == 2:
			_revision(show.paper)
		else:
			photo(show.screen_source(),r)
		return
	if s.scene in ["amber","close-turn","counter","board-log","board-mail"]:
		_edit(s)
		return
	if s.scene in ["card-a","ask-dot","explain-card","paper","read-card","quiet-take"] and wall:
		if s.card_compare and s.scene in ["ask-dot","explain-card","paper"]:
			photo(show.cards.texture("A"),Rect2(18,24,480,528))
			photo(show.cards.texture("B"),Rect2(526,24,480,528))
		else:
			photo(show.cards.texture("A" if s.scene == "card-a" else "B"),r.grow(-12))
		return
	if not live[0] and not live[1]:
		_slate()
		return
	if not wall:
		var guest := 1 if live[1] else 0
		_link(guest,r,live[guest])
		return
	if not live[0] and live[1] and show.cover_mode > 0:
		_link(1,r,true)
		box(Rect2(28,27,245,56),Color("17212ede"),12)
		txt("A    OFF AIR",46,66,30,ASH,true)
	elif show.feed_layout == 1:
		var large:int = clampi(s.active_role,0,1)
		_link(large,r,live[large])
		_link(1-large,Rect2(698,24,300,172),live[1-large],true)
	else:
		for i in 2: _link(i,Rect2(i*516,0,508,576),live[i])
	if s.scene == "witness":
		meter(Rect2(509,564,515,10),s.witness/40.,LIME)

func _link(i:int,r:Rect2,live:bool,small:bool=false) -> void:
	var c := LIME if i else BRASS
	if live:
		photo(show.feeds[i].texture(),r,true)
	else:
		box(r,Color("14232e"))
		for j in 9:
			var y := r.position.y + (j+1)*r.size.y/10.
			draw_line(Vector2(r.position.x,y),Vector2(r.end.x,y),Color("23383e"),2.)
		center("CLOSED",r,24 if small else 36,ASH)
	var h := 48 if small else 80
	var area := Rect2(r.position.x,r.end.y-h,r.size.x,h)
	box(area,Color("091521df"))
	draw_circle(area.position+Vector2(28,h*.5),9,c if live else ASH)
	var who := ("A   " if i==0 else "B   ")+str(show.s.cast[i]).to_upper()
	txt(who,area.position.x+50,area.get_center().y+(9 if small else 12),23 if small else 35,c if live else ASH,true)
	if not small and live:
		var code := "%03d" % (show.feeds[i].sequence%1000)
		txt(code,r.end.x-111,r.end.y-28,29,ASH)

func _slate() -> void:
	box(Rect2(0,0,1024,576),Color("163640"))
	for i in 5:
		draw_arc(Vector2(802,220),100.+i*48,0,TAU,96,Color("27505a"),3,true)
	for i in 3:
		draw_arc(Vector2(160+i*63,134),62.,.24,TAU-.24,48,[BRASS,FOAM,LIME][i],16,true)
	txt("MEETINGS  LAB",90,310,79,FOAM,true)
	txt("Rehearsal  /  04",96,389,49,BRASS)
	txt("LION    +    EAGLE",98,505,34,ASH,true)

func _edit(s) -> void:
	var known:bool = not s.evidence.board.handoff_log.is_empty()
	txt("04   /   MEETING BOARD",46,81,43,FOAM,true)
	draw_line(Vector2(48,113),Vector2(976,113),Color("445968"),2.)
	for i in 2:
		var r := Rect2(48+480*i,146,450,275)
		var accent := BRASS if i==0 else ASH
		box(r,accent if known and i==0 else DUSK,20,accent,3)
		var fg := INK if known and i==0 else accent
		txt(["01    EAGLE","02    LATER"][i],r.position.x+32,210,34,fg,true)
		center(["AMBER" if known else "Choose","?"][i],r,72,fg)
		txt(["OWNER","COUNT UNKNOWN"][i],r.position.x+32,387,29,fg)
	txt("Lion requested   /   Eagle chose" if known else "The owner edits the board.",48,514,43,FOAM)

func _revision(data:Dictionary) -> void:
	var n := int(float(data.get("time_seconds",0))/5)+1
	txt("STEAN     /     PAPER BAY",50,88,42,ASH,true)
	txt(show.s.stean_active,48,261,142,BRASS,true)
	txt("Cue  %02d  /  96"%n,56,347,52,FOAM,true)
	meter(Rect2(52,404,914,16),n/96.0,LIME)
	txt("Local rehearsal    •    Original fixture",54,504,33,LIME)
