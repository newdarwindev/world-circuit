extends "res://floor/ink.gd"
## UI uses the same measured rectangles for rendering, focus and touch.
const PANEL := Color("101d28")
const LIGHT := Color("d9e4e3")
const DIM := Color("758d9c")
const HAIR := Color("304454")
const HOVER := Color("2c4453")
const CINEMA := Color("07101bd0")
const TOUCH_HEIGHT := 44.
const TOUCH_GAP := 7.
var room
var k := 1.
var width := 1440.
var height := 900.
var mobile := false
var narrow := false
var hover := Vector2(-1,-1)
var targets := []
var keys := []
var rows := []
var selected := [-1,-1]
var main_view := Rect2()
var second_view := Rect2()
var glass := Rect2()
var card_views := {}
var card_region := Rect2(0,0,1,1)
var card_zoomed := false
var credit_text := ""
var credit_rect := Rect2()
var game_region := Rect2(0,0,1,1)
var _game_close := false
var _game_center := Vector2(.5,.5)
var article := Rect2()
var direct := Rect2()
var source_uv:=Rect2(0,0,1,1)
var pan_fraction:=0.
var selected_signature := ""
var saved_uv := Vector2.ZERO
var scroll := 0
var page_text := 0
var _last_panel := ""
var _capture := false
var _origin := Vector2.ZERO

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func scaled(r:Rect2) -> Rect2:
	return Rect2(r.position*k,r.size*k)

func compact_actions() -> bool:
	# Logical width grows as the studio scales down on a landscape phone.
	return mobile or width<=1000 or room.presenter \
		or ((narrow or size.y<540) and (room.screens.kind in ["arcade","take"] or room.panel=="compare"))

func hit(pt:Vector2) -> String:
	for i in range(targets.size()-1,-1,-1):
		if targets[i].r.has_point(pt):return targets[i].id
	return ""

func seat_for(pt:Vector2) -> int:
	for i in range(targets.size()-1,-1,-1):
		if targets[i].r.has_point(pt) and targets[i].seat>=0:return targets[i].seat
	if room.panel:return room.focus_seat
	if second_view.has_point(pt) and room.split:return 1
	if main_view.has_point(pt) and room.split:return 0
	return room.focus_seat

func browser_at(pt:Vector2) -> Vector2:
	if direct.has_area() and direct.has_point(pt):return source_uv.position+((pt-direct.position)/direct.size)*source_uv.size
	return Vector2(-1,-1)

func game_uv(point:Vector2) -> Vector2:
	if not glass.has_point(point):return Vector2(-1,-1)
	return game_region.position+((point-glass.position)/glass.size)*game_region.size

func _can_read_game() -> bool:
	if not mobile or not room.magnify or room.panel or room.presenter or room.s.paused:return false
	if room.screens.kind!="arcade" or not room.screens.arcade.active:return false
	var picture:Texture2D=room.screens.arcade.picture()
	return picture!=null and picture.get_width()>size.x

func game_lens_action(id:String) -> bool:
	if not _can_read_game() or room.circuit_input.pointer!=-2:return false
	match id:
		"game-lens-zoom","game-lens-fit":
			_game_close=id=="game-lens-zoom"
			_game_center=Vector2(.5,.5)
		"game-lens-left","game-lens-up","game-lens-down","game-lens-right":
			if not _game_close:return false
			var step:Vector2={"left":Vector2.LEFT,"up":Vector2.UP,"down":Vector2.DOWN,"right":Vector2.RIGHT}[id.trim_prefix("game-lens-")]
			var half:=game_region.size*.5
			# Keep a fifth of the previous view for following lines across the cut.
			_game_center=(game_region.get_center()+step*game_region.size*.8).clamp(half,Vector2.ONE-half)
		_:return false
	queue_redraw()
	return true

func move(direction:int,seat:int) -> void:
	if keys.is_empty():return
	var index:int = selected[seat]
	for n in keys.size():
		index=posmod(index+direction,keys.size())
		if keys[index].seat in [-1,seat] or room.coop==0:
			selected[seat]=index
			return

func choose(seat:int) -> void:
	if keys.is_empty():return
	if selected[seat]<0 or selected[seat]>=keys.size(): move(1,seat)
	if selected[seat]>=0:room.command(keys[selected[seat]].id,seat)

func number(index:int,seat:int) -> void:
	if index>=0 and index<rows.size(): room.command(rows[index],seat,"keyboard")

func add_target(id:String,r:Rect2,seat:int=-1,numbered:bool=false,pad:bool=true) -> void:
	var info := {"id":id,"r":scaled(r),"seat":seat}
	targets.append(info)
	if pad: keys.append(info)
	if numbered: rows.append(id)

func is_hot(r:Rect2) -> bool:
	return scaled(r).has_point(hover)

func btn(id:String,label:String,r:Rect2,selected_now:bool=false,numbered:bool=false,seat:int=-1,pad:bool=true,sz:int=17) -> void:
	var face := BRASS if selected_now else (HOVER if is_hot(r) else DUSK)
	var fg := INK if selected_now else FOAM
	box(r,face,9,BRASS if selected_now else (ASH if is_hot(r) else HAIR),1)
	var body:=r
	if numbered and not compact_actions() and r.size.x>112:
		var key := Rect2(r.position.x+12,r.get_center().y-13,26,26)
		box(key,Color("0000001c"),5,Color("0d253749") if selected_now else Color("e4fff148"))
		center(str(rows.size()+1),key,14,INK if selected_now else ASH)
		body.position.x+=37
		body.size.x-=44
	var minimum:=ceili(14./k) if compact_actions() else 14
	var fsize:=maxi(sz,minimum)
	while length_of(label,fsize,true)>body.size.x-14 and fsize>minimum:fsize-=1
	center(label,body,fsize,fg)
	add_target(id,r,seat,numbered,pad)

func paragraph(value:String,r:Rect2,sz:int,c:Color=FOAM,heavy:bool=false,max_rows:int=2) -> void:
	var f:=bold if heavy else regular
	var px:=sz
	var text:=value.replace("\n"," ")
	while px>15 and f.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,r.size.x,px).y>r.size.y+2: px-=1
	draw_multiline_string(f,Vector2(r.position.x,r.position.y+px),text,HORIZONTAL_ALIGNMENT_LEFT,r.size.x,px,max_rows,c)

func logo(at:Vector2,r:float) -> void:
	for i in 3:
		draw_arc(at+Vector2((i-1)*r*.78,0),r,deg_to_rad(-52.),deg_to_rad(222.),38,[BRASS,FOAM,LIME][i],r*.245,true)
		draw_arc(at+Vector2((i-1)*r*.78,0),r,deg_to_rad(249.),deg_to_rad(277.),8,[BRASS,FOAM,LIME][i],r*.245,true)

func _draw() -> void:
	if not room or not room.running or size.x<16 or size.y<16:return
	mobile=size.x<size.y*.99
	narrow=size.x<930 or mobile
	k=clampf(minf(size.x/1350.,size.y/850.),.72,2.0)
	if mobile:k=clampf(size.x/554.,.655,1.85)
	if size.y<460 and not mobile:k=maxf(.51,size.y/690.)
	var side_controls:bool=room.magnify and not room.presenter and room.panel.is_empty() \
		and room.screens.kind in ["arcade","take"] and not room.s.paused and not room._linked \
		and size.x>=690 and size.y>=320 and size.y<540
	if side_controls:k=1.
	width=size.x/k
	height=size.y/k
	draw_set_transform(Vector2.ZERO,0,Vector2(k,k))
	targets.clear()
	keys.clear()
	rows.clear()
	second_view=Rect2()
	direct=Rect2()
	source_uv=Rect2(0,0,1,1)
	article=Rect2()
	glass=Rect2()
	card_views.clear()
	if room.panel!="compare":card_zoomed=false
	credit_text=""
	credit_rect=Rect2()
	game_region=Rect2(0,0,1,1)
	if not _can_read_game():_game_close=false
	if _last_panel!=room.panel:scroll=0;page_text=0;_last_panel=room.panel
	box(Rect2(0,0,width,height),INK)
	if room.panel=="shield":
		_panel()
		return
	var top:=66. if not mobile else 72.
	var foot:=215. if not mobile else clampf(height*.33,280.,386.)
	if height<727. and not mobile:top=54;foot=179
	if room.presenter:foot=83.;top=0.
	var choices:Array=room.choices()
	var columns:=maxi(1,choices.size())
	if mobile:columns=mini(2,columns)
	elif (width<990 or size.x<690) and columns>4:columns=3
	var lines:=maxi(1,ceili(float(choices.size())/columns))
	if compact_actions():
		# Reserve space in actual pixels for every row, including in presenter mode.
		if not room.presenter:top=maxf(top,54./k)
		var cue_space:=0. if room.presenter else (105. if mobile else 60.)
		foot=maxf(foot,(cue_space+lines*(TOUCH_HEIGHT+TOUCH_GAP)+9.)/k)
	if side_controls:
		top=0.
		_landscape_lens(choices)
	else:
		var viewport := Rect2(0,top,width,maxf(152,height-top-foot))
		_picture(viewport)
		if not room.presenter:_header(top)
		_strip(height-foot,foot,choices,columns,lines)
		if room.s.mode=="zoo-shift" and room.s.scene=="duel" and room.s.shift.turn>=3 and not room.presenter:
			if not room.magnify:_takes(viewport)
		elif room.magnify:_lens(viewport)
	if room.panel:
		keys.clear();targets.clear();rows.clear()
		direct=Rect2()
		article=Rect2()
		_panel()
	if room.message_time>0 and room.panel not in ["shield","prologue","epilogue"]:
		var w:=minf(width-42,maxf(275.,length_of(room.message,16,true)+44))
		var h:=64. if length_of(room.message,16,true)>w-24 else 45.
		var rect:=Rect2((width-w)*.5,top+14,w,h)
		box(rect,Color("0b1724f5"),14,Color("977747"))
		if h>46:paragraph(room.message,rect.grow(-10),16,BRASS,true,2)
		else:center(room.message,rect,16,BRASS)
	var signature:=str(room.panel)+"/"+str(room.s.scene)+str(keys.map(func(x):return x.id))
	if selected_signature!=signature:
		selected=[-1,-1]
		selected_signature=signature
	for i in 2:
		if selected[i]>=0 and selected[i]<keys.size():
			var r:Rect2=keys[selected[i]].r
			box(Rect2(r.position/k,r.size/k).grow(3),Color.TRANSPARENT,11,LIME if i==0 else AZURE,3)

func _header_actions() -> Array:
	var names:=[["menu","Scenes",96],["settings","Controls",108],["view","Cameras",116],["pause","Resume" if room.s.paused else "Pause",94]]
	if mobile:names=[["menu","Scenes",100],["pause","Play" if room.s.paused else "Pause",95]]
	elif narrow:names=[names[0],names[1],names[2]]
	if room._linked:
		if mobile:names[1]=["stean","Stean",94]
		else:names.append(["stean","Task" if room.entered_from=="task" else "Stean",83])
	if compact_actions() and room.screens.kind in ["arcade","take"]:
		if mobile and not room._linked:names[1]=["pause","Resume set" if room.s.paused else "Pause set",125]
		if not mobile and size.x>=720:
			names.append(["voice","Speak" if room.permissioned_voice else "Commands",165])
			if room.screens.kind=="arcade" and room.screens.arcade.ready_for_input():
				names.append(["film-input","Release keys" if room.circuit_input.focused else "Game keys",175])
	return names

func _header(h:float) -> void:
	var y:=h*.5
	box(Rect2(0,0,width,h),PANEL)
	var right:=width-18.
	var bh:=maxf(44.,TOUCH_HEIGHT/k) if compact_actions() else 44.
	for item in _header_actions():
		var bw:=float(item[2])
		if compact_actions():bw=maxf(bw,length_of(item[1],ceili(14./k),true)+24.)
		right-=bw
		var rect:=Rect2(right,y-bh*.5,bw,bh)
		btn(item[0],item[1],rect,item[0]=="menu",false,-1,false,16)
		right-=9.
	if right>76:logo(Vector2(44,y),13.)
	if right>245:txt("WORLD CIRCUIT",83,y+7,19,FOAM,true)
	if right>590:
		draw_line(Vector2(275,17),Vector2(275,h-17),HAIR,1.5)
		txt(room.subtitle_text(),302,y+5,15,BRASS,true,right-332)
		if right>780:
			var state:="PRIVATE" if room.private_active() else ("SHOWCASE" if room.demo else ("REPLAY" if room.ledger.playback else "ON SET"))
			if room.tape.active:state="LOCAL RELAY"
			var active:=LIME if not room.private_active() else SPARK
			draw_circle(Vector2(right-127,y),5,active)
			txt(state,right-110,y+5,14,active,true)

func _picture(area:Rect2) -> void:
	var bounds:=area
	var split:bool=room.split
	var other:=Rect2()
	if split:
		if mobile:
			bounds.size.y*=.60
			other=Rect2(area.position.x,bounds.end.y+2,area.size.x,area.size.y-bounds.size.y-2)
		else:
			bounds.size.x=area.size.x*.625-2
			other=Rect2(bounds.end.x+3,area.position.y,area.size.x-bounds.size.x-3,area.size.y)
	var target_aspect:=clampf(bounds.size.x/bounds.size.y,.84,2.8)
	var phy:=scaled(bounds)
	var fit_w:=minf(1280. if room.lite else 1780.,maxf(460,phy.size.x))
	var dims:=Vector2i(roundi(fit_w*.5)*2,roundi(fit_w/target_aspect*.5)*2)
	if room.program.size!=dims:room.program.size=dims
	main_view=phy
	draw_texture_rect(room.program.get_texture(),bounds,false)
	if split and room.paired_window() and room.browser.pixels:
		box(other,Color("07111b"))
		var window:=aspect(other.grow(-5),16./9.)
		photo(room.browser.pixels,window)
		direct=scaled(window)
		if window.position.y>other.position.y+46:
			txt("STEAN    /    PINNED",other.position.x+22,window.position.y-16,15,LIME,true)
			btn("stean","Expand",Rect2(other.end.x-122,window.position.y-49,110,40),false,false,-1,false)
	elif split:
		second_view=scaled(aspect(other))
		box(other,Color("07111b"))
		photo(room.receiver.get_texture(),other)
		var label:="B    /    "+str(room.s.cast[1]).to_upper() if room.feed_layout==2 else "B    /    RECEIVER"
		var tag:=Rect2(other.position.x+14,other.position.y+15,197,34)
		box(tag,CINEMA,7)
		center(label,tag,14,AZURE)
	elif not room.presenter and not mobile and bounds.size.x>930 and room.s.scene not in ["invite","ask"] and bounds.size.y>=370:
		var w:=clampf(bounds.size.x*.193,194.,308.)
		var view:=Rect2(bounds.end.x-w-22,bounds.end.y-w*.5625-25,w,w*.5625)
		box(view.grow(4),CINEMA,8,Color("f5e6c384"))
		photo(room.receiver.get_texture(),view)
		second_view=scaled(view)
		var tag:=Rect2(view.position.x,view.position.y-28,view.size.x,25)
		box(tag,CINEMA,6)
		txt("RECIPIENT    /    LIVE",tag.position.x+10,tag.position.y+18,13,LIME,true)
	if room.presenter or room.magnify:return
	var top:=area.position.y+18
	var gutter:=20.
	if not mobile:
		var cam:=Rect2(gutter,top,188,34)
		box(cam,CINEMA,7)
		draw_circle(cam.position+Vector2(17,17),4.5,SPARK)
		txt("%02d    %s"%[room.current_shot+1,room.shot_names[room.current_shot].to_upper()],gutter+32,top+22,14,FOAM,true,144)
		if room.s.scene not in ["welcome","studio","shift"] and not split:
			var points:=Rect2(width-186,top,164,34)
			box(points,CINEMA,7)
			center("%04d    /    T A K E   %02d"%[room.s.score,room.s.takes],points,13,FOAM)
	var left_box:=Rect2(20,area.end.y-54,clampf(length_of(room.title_text(),21,true)+48,174,area.size.x*.8),40)
	box(left_box,CINEMA,7)
	box(Rect2(20,left_box.position.y+5,4,30),BRASS,2)
	txt(room.title_text(),39,left_box.end.y-13,21,FOAM,true,left_box.size.x-25)
	if room.credit and not room.private_active() and not room.panel:
		_cast_credit(left_box.position)
	if room.s.blocked():
		meter(Rect2(0,area.end.y-5,width,5),room.s.amount(),BRASS)
	if room.aim_mode==2:
		for seat in (2 if split else 1):
			var boxview:=second_view if seat==1 else main_view
			var p:Vector2=(boxview.position+boxview.size*room.aim[seat])/k
			draw_circle(p,14.,Color("0811248a"))
			draw_arc(p,14.,0.,TAU,48,AZURE if seat else BRASS,2.,true)
			draw_circle(p,3.,FOAM)

func _cast_credit(anchor:Vector2) -> void:
	var first:=str(room.s.cast[0]).capitalize()
	var second:=str(room.s.cast[1]).capitalize()
	if room.in_booth:
		first+=" · Interviewer"
		second+=" · Interviewee"
	elif room.s.mode=="director-cut" and room.s.cast.slice(0,2)==["lion","eagle"]:
		first+=" · Requester"
		second+=" · Board owner"
	credit_text="CAST    "+first+"    /    "+second
	var fs:=maxi(15,ceili(13./k))
	var w:=minf(width-anchor.x*2,length_of(credit_text,fs,true)+28)
	var h:=maxf(34.,30./k)
	if length_of(credit_text,fs,true)>w-12:h*=1.6
	var plate:=Rect2(anchor.x,anchor.y-h-6,w,h)
	credit_rect=scaled(plate)
	box(plate,CINEMA,7)
	if h>maxf(34.,30./k):paragraph(credit_text,plate.grow(-5),fs,BRASS,true,2)
	else:center(credit_text,plate,fs,BRASS)

func _speaker_label() -> String:
	var label:String=room.role_label()
	if label=="DIRECTOR" and room.s.mode=="director-cut" and room.s.cast.slice(0,2)==["lion","eagle"]:
		if room.s.scene in room.REVEAL or room.s.active_role==1:return "BOARD OWNER   /   EAGLE"
		return "REQUESTER   /   LION"
	return label

func _strip(y:float,h:float,choices:Array,columns:int,lines:int) -> void:
	var pad:=20. if mobile else 31.
	var bh:=62. if mobile else 54.
	if h<192:bh=47.
	if lines>=3:bh=52. if mobile else 43.
	var gap:=10.
	var row_gap:=9.
	var bottom:=12. if mobile else 15.
	if compact_actions():
		pad=12./k
		bh=TOUCH_HEIGHT/k
		gap=TOUCH_GAP/k
		row_gap=gap
		bottom=2./k
	var base:=height-(bh+row_gap)*lines-bottom
	var reading:=_can_read_game()
	var reading_row:=Rect2(pad,base-row_gap-bh,width-pad*2,bh)
	box(Rect2(0,y,width,h),PANEL)
	draw_line(Vector2(0,y),Vector2(width,y),HAIR,1.)
	if not room.presenter:
		var label:=_speaker_label()
		var compact:bool=compact_actions() and room.screens.kind in ["arcade","take"]
		var baseline:=y+18./k if compact else y+32.
		txt(label,pad,baseline,ceili(13./k) if compact else 16,BRASS,true,width-pad*2 if compact else width-225)
		if room.in_booth and not room._outro:
			var turn:Dictionary = room.take.snapshot()
			var count:="%02d  /  %02d"%[turn.index+1,turn.total]
			txt(count,width-pad-86,y+32,17,ASH,true,86,HORIZONTAL_ALIGNMENT_RIGHT)
			meter(Rect2(width-pad-223,y+22,117,6),float(turn.index+1)/maxi(1,turn.total),LIME)
		elif room.s.mode=="director-cut":
			for n in 7:
				box(Rect2(width-pad-(7-n)*23.,y+21.,17.,6.),BRASS if n<=room.s.beat else HAIR,3)
		var span:=width-pad*2
		if not compact_actions():
			span-=251.
			var lens_label:="Reduce" if room.magnify else "Enlarge"
			if room.s.scene=="duel" and room.s.shift.turn>=3:lens_label="Compare" if room.magnify else "Studio"
			btn("lens",lens_label,Rect2(width-pad-228,y+45,108,46),room.magnify,false,-1,false,16)
			var voice:String="Speak" if room.permissioned_voice else "Commands"
			if room.voice.snapshot().state=="listening":voice="Listening"
			btn("voice",voice,Rect2(width-pad-113,y+45,113,46),false,false,-1,false,16)
		var area:=Rect2(pad,y+44,span,maxf(40,base-y-52))
		if compact:
			area=Rect2(pad,baseline+4./k,span,base-baseline-9./k)
			if reading:area.size.y=reading_row.position.y-area.position.y-4./k
			var full_caption:=mobile and not reading
			paragraph(room.cue_text(),area,ceili(16./k) if full_caption else ceili(14./k),FOAM,false,4 if full_caption else 2)
		elif room.s.mode=="zoo-shift" and room.s.scene in ["relay","raid","answer","reveal","duel","conceal"]:
			_contest(area)
		elif room.captions or not room.in_booth or room.private_take:
			paragraph(room.cue_text(),area,23 if mobile or h<196 else 26,FOAM,false,5 if mobile else 3)
		else:paragraph("Cue the next animal when ready.",area,23,ASH)
	var item_w:=(width-pad*2-(columns-1)*gap)/columns
	for i in choices.size():
		var item:Array=choices[i]
		var row_index:=int(i/float(columns))
		var r:=Rect2(pad+(i%columns)*(item_w+gap),base+row_index*(bh+row_gap),item_w,bh)
		var seat_id:=-1
		if room.in_booth and room.take.duet_mode and room.coop==1 and str(item[0]).begins_with("duet-") and item[0]!="duet-normal":
			seat_id=int(room.take.duet.snapshot().actor)
		if room.coop==1 and room.s.mode=="zoo-shift" and room.s.scene in ["conceal","answer"]:seat_id=room.s.owner
		if room.s.scene=="raid" and room.coop==1:
			seat_id=1 if item[0] in ["lock-b","other-left","other-right"] else 0
		btn(item[0],str(item[1]).replace("\n"," "),r,i==0,true,seat_id,true,18 if not mobile else 19)
	if reading:_game_lens_controls(reading_row,gap)

func _game_lens_controls(row:Rect2,gap:float) -> void:
	if not _game_close:
		btn("game-lens-zoom","Zoom in to read",row)
		return
	var labels:=["Left","Up","Fit","Down","Right"]
	var w:=(row.size.x-gap*(labels.size()-1))/labels.size()
	for i in labels.size():
		var r:=Rect2(row.position.x+i*(w+gap),row.position.y,w,row.size.y)
		btn("game-lens-"+labels[i].to_lower(),labels[i],r,labels[i]=="Fit")

func _contest(r:Rect2) -> void:
	var s=room.s
	var sh=s.shift
	var text:String=room.cue_text()
	var row:=Rect2(r.position,r.size)
	if s.scene in ["reveal","answer"]:
		text+="   "+("   ".join(sh.board_snapshot().ordered.map(func(n):return sh.SHAPES[n])))
	if s.scene=="raid":
		var job:Array=sh.JOBS[sh.turn]
		if not sh.waiting:
			var a:String=str(job[2][sh.cursor[0]])
			var b:String=str(job[3][sh.cursor[1]])
			if sh.desk_phase==0:
				a=sh.RIG_NAMES[sh.cursor[0]]
				b=sh.RIG_NAMES[sh.cursor[1]]
			text+= "    A   "+a+("  ✓" if sh.ready[0] else "")+"    /    B   "+b+("  ✓" if sh.ready[1] else "")
	if s.scene=="duel" and sh.turn>=3:text=s.line()
	if s.scene=="duel" and sh.turn<3: text=str(sh.receipt()[1])+"    "+str(sh.receipt()[2])+"   /   "+str(sh.receipt()[3])
	if s.scene in ["duel","relay"]:
		var track:=Rect2(r.position.x,r.end.y-13,r.size.x,10)
		box(track,HAIR,5)
		var zone:=Rect2(track.position.x+track.size.x*clampf(sh.target-sh.threshold,0,1),track.position.y,track.size.x*minf(sh.threshold*2,1.-maxf(0.,sh.target-sh.threshold)),track.size.y)
		box(zone,Color("4fad82"),5)
		draw_circle(Vector2(track.position.x+sh.marker*track.size.x,track.get_center().y),9,BRASS)
		row.size.y-=23
	paragraph(text,row,20,FOAM,true,3)

func _takes(area:Rect2)->void:
	var board=room.board
	var pair:Dictionary=board.duel_comparison_model()
	if not pair.active:return
	# Keep the studio visible around the inserts. The timing strip stays playable.
	box(area,Color("030b14c4"))
	var both:=area.grow(-13.)
	var portrait:=both.size.y>both.size.x*.98
	var total:=aspect(both, .82 if portrait else 2.19)
	var pad:=10.
	var w:=total.size.x if portrait else (total.size.x-pad)*.5
	var h:=(total.size.y-pad)*.5 if portrait else total.size.y
	main_view=Rect2()
	second_view=Rect2()
	direct=Rect2()
	for i in 2:
		var start:=total.position+Vector2(0 if portrait else i*(w+pad),i*(h+pad) if portrait else 0)
		var bg:=Rect2(start,Vector2(w,h))
		var label:=str(pair.left_label if i==0 else pair.right_label)
		var tex:Texture2D=pair.left_texture if i==0 else pair.right_texture
		box(bg,INK,11,HAIR)
		var title_h:=minf(48.,h*.17)
		var fs:=clampi(floori(title_h*.45),12,20)
		center(("A    /    " if i==0 else "B    /    ")+label,Rect2(start,Vector2(w,title_h)),fs,FOAM)
		var body:=Rect2(start+Vector2(10,title_h),Vector2(w-20,h-title_h-30))
		if room.rushes.ready and tex and body.size.y>4:photo(tex,body)
		else:center("Waiting for camera",body,14,ASH)
		var credit:String=board.duel_credit
		if pair.step==1:
			if i==0:credit="No build label"
			elif not room.rushes.build_image:credit="R18   /   local rehearsal slate"
		if pair.step==2:credit=("Live   /   "+str(room.feeds[1].sequence) if i==0 else "Still   /   "+str(room.rushes.frozen_seq))
		if h>150:center(credit,Rect2(Vector2(start.x,start.y+h-29),Vector2(w,29)),13,ASH)
	if room.rushes.ready and not portrait and not mobile:
		var rim:=Rect2(area.position.x+8,area.position.y+10,area.size.x-16,5)
		if room.s.blocked():meter(rim,room.s.amount(),BRASS)

func _landscape_lens(choices:Array) -> void:
	# Keep the short axis available to the game. The controls occupy the margins
	# beside the picture, in the same order as the header and numbered actions.
	var side:=clampf((width-(height-60.)*5./3.)*.5,128.,168.)
	var pitch:=minf(60.,(height-10.)/6.)
	var first:=(height-pitch*6.+TOUCH_GAP)*.5
	var names:=_header_actions()
	var skip:=6-names.size()
	box(Rect2(0,0,side,height),PANEL)
	box(Rect2(width-side,0,side,height),PANEL)
	if skip>0:logo(Vector2(side*.5,first+(pitch*skip-TOUCH_GAP)*.5),12.)
	for i in names.size():
		var r:=Rect2(8,first+(i+skip)*pitch,side-16,pitch-TOUCH_GAP)
		btn(names[i][0],names[i][1],r,false,false,-1,false,15)
	for i in choices.size():
		var r:=Rect2(width-side+8,first+i*pitch,side-16,pitch-TOUCH_GAP)
		btn(choices[i][0],choices[i][1],r,i==0,true,-1,true,15)
	var area:=Rect2(side,0,width-2*side,height-60)
	_picture(area)
	_lens(area,8.)
	txt(room.role_label(),side+10,area.end.y+16,13,BRASS,true,area.size.x-20)
	paragraph(room.cue_text(),Rect2(side+10,area.end.y+20,area.size.x-20,38),14,FOAM,false,2)

func _lens(area:Rect2,inset:float=18.) -> void:
	box(area,Color("060e18e5"))
	var tex:Texture2D=room.device_texture()
	if room.screens and room.screens.kind=="take":
		tex=room.screens.screening.picture()
	elif room.screens and room.screens.kind=="arcade":
		tex=room.screens.arcade.picture()
	elif room.paper_page:tex=room.cards.texture(room.paper_page)
	if not tex:return
	if _game_close:
		_game_detail(tex,area.grow(-inset))
		return
	var bounds:=aspect(area.grow(-inset),float(tex.get_width())/tex.get_height())
	glass=scaled(bounds)
	if room.route()=="stean" and room.browser.online and room.surface_kind!=2:direct=glass
	box(bounds.grow(6),DUSK,10,BRASS)
	photo(tex,bounds)
	# A second lens target over the image steals input from the game.
	if compact_actions() and not rows.has("lens"):
		btn("lens","Close",Rect2(area.end.x-88./k,area.position.y+6./k,80./k,44./k),false,false,-1,false)

func _game_detail(tex:Texture2D,area:Rect2) -> void:
	# One screen pixel per texel. The exact same crop maps touch and drag input.
	var pixels:=tex.get_size()
	var available:=scaled(area)
	var extent:=available.size.floor().min(pixels)
	var origin:=(_game_center*pixels-extent*.5).round().clamp(Vector2.ZERO,pixels-extent)
	game_region=Rect2(origin/pixels,extent/pixels)
	glass=Rect2((available.get_center()-extent*.5).round(),extent)
	var bounds:=Rect2(glass.position/k,glass.size/k)
	box(bounds.grow(5),DUSK,8,HAIR)
	draw_texture_rect_region(tex,bounds,Rect2(origin,extent))
	var track:=Rect2(bounds.position.x,bounds.end.y+6./k,bounds.size.x,3./k)
	box(track,HAIR,2)
	box(Rect2(track.position.x+track.size.x*game_region.position.x,track.position.y,
		track.size.x*game_region.size.x,track.size.y),BRASS,2)
	track=Rect2(bounds.end.x+6./k,bounds.position.y,3./k,bounds.size.y)
	box(track,HAIR,2)
	box(Rect2(track.position.x,track.position.y+track.size.y*game_region.position.y,
		track.size.x,track.size.y*game_region.size.y),BRASS,2)

func toggle_card_zoom() -> bool:
	if room.panel!="compare":return false
	card_zoomed=not card_zoomed
	queue_redraw()
	return true

func _compare_cards() -> void:
	# Both views sample the printed tickets. Use the same crop on A and B so
	# magnifying the evidence never invents a label for the unmarked copy.
	card_region=Rect2(.062,.278,.876,.476) if card_zoomed else Rect2(0,0,1,1)
	var paper:Texture2D=room.cards.texture("A")
	var pixels:=paper.get_size()*card_region.size
	var ratio:=pixels.aspect()
	var margin:=(6. if card_zoomed else 16.)/k
	var pad:=(8. if card_zoomed else 16.)/k
	var gap:=12./k
	var bh:=maxf(TOUCH_HEIGHT/k,48.)
	var label_h:=maxf(27./k,34.)
	var chrome:=2.*(bh+pad+gap)
	var w:=width-margin*2
	if not card_zoomed:w=minf(w,1120.)
	var h:=height-margin*2
	if mobile:h=minf(h,chrome+gap+2.*(label_h+(w-pad*2)/ratio))
	var panel:=Rect2((width-w)*.5,(height-h)*.5,w,h)
	box(panel,PANEL,16,HAIR)
	var inner:=panel.grow(-pad)
	var back_w:=maxf(72./k,92.)
	var heading:="Ferry 7" if size.x<520 else "Ferry 7    /    Compare the printouts"
	var title_size:=maxi(25,ceili(19./k))
	txt(heading,inner.position.x,inner.position.y+bh*.5+title_size*.34,title_size,FOAM,true,inner.size.x-back_w-gap)
	btn("back","Back",Rect2(inner.end.x-back_w,inner.position.y,back_w,bh),false,false,-1,false)
	var body:=Rect2(inner.position+Vector2(0,bh+gap),Vector2(inner.size.x,h-chrome))
	var column:=(body.size.x-gap)*.5
	var row:=(body.size.y-gap)*.5
	var stacked:=size.x<size.y and minf(body.size.x,(row-label_h)*ratio)>minf(column,(body.size.y-label_h)*ratio)
	var slot:=Vector2(body.size.x,row) if stacked else Vector2(column,body.size.y)
	for i in 2:
		var id:="A" if i==0 else "B"
		var pos:=body.position+(Vector2(0,row+gap) if stacked else Vector2(column+gap,0))*i
		var window:=aspect(Rect2(pos+Vector2(0,label_h),slot-Vector2(0,label_h)),ratio)
		var caption:=Rect2(window.position-Vector2(0,label_h),Vector2(window.size.x,label_h))
		center("CARD    "+id,caption,maxi(16,ceili(14./k)),BRASS)
		var tex:Texture2D=room.cards.texture(id)
		draw_texture_rect_region(tex,window,Rect2(card_region.position*tex.get_size(),card_region.size*tex.get_size()))
		card_views[id]=scaled(window)
	var zoom_w:=minf(inner.size.x*.44,190./k)
	var y:=inner.end.y-bh
	btn("card-zoom","Fit cards" if card_zoomed else "Zoom print",Rect2(inner.position.x,y,zoom_w,bh),false,true)
	btn("quiet","Use Card B" if mobile else "Frame the labeled copy",Rect2(inner.position.x+zoom_w+gap,y,inner.size.x-zoom_w-gap,bh),true,true)

func _panel() -> void:
	var name:String=room.panel
	var shield:=name=="shield"
	box(Rect2(0,0,width,height),INK if shield else Color("020810ca"))
	if name in ["stean","mail"]:
		_work(name)
		return
	if name=="compare":
		_compare_cards()
		return
	var w:=minf(width-32,980.)
	var min_y:=14. if mobile else 23.
	var h:=minf(height-min_y*2,748.)
	var plate:=Rect2((width-w)*.5,(height-h)*.5,w,h)
	box(plate,PANEL,23,HAIR)
	if name=="lines":
		room.line_panel.paint(self,plate.grow(-10))
		return
	var heading:String={
		"menu":"Choose a scene","proposals":"Proposal review","screen-room":"Projection desk","rehearsals":"On-set replays","conduit":"Handoff inspector","more":"Direct a gesture","settings":"Control room","inputs":"Key bindings",
		"duel-brief":"Deadline Duel     /     Evidence","view":"Camera desk","compare":"Compare the printouts","log":"Turn log  /  04","library":"Interview and mail","sample-library":"Gnus rehearsal",
		"prologue":"Before the interview","epilogue":"After the interview","shield":"Private library paused",
		"co-op":"Two seats","review":"Screening room","palette":"Command panel","voice-type":"Type a cue","voice-groups":"Choose a command","voice-target":"Choose a target","voice-yes":"Confirm a cue","tools":"Stean controls",
		"extras":"More from the workshop","caption":"Caption desk"}.get(name,"World Circuit")
	var left:=plate.position.x+26
	var top:=plate.position.y+24
	txt(heading,left,top+32,27 if mobile else 32,FOAM,true,w-170)
	if not shield:
		btn("back","Back",Rect2(plate.end.x-117,top,92,44),false,false,-1,false)
	var body:=Rect2(left,top+74,w-52,h-114)
	if name=="duel-brief":
		_duel_brief(body)
		return
	var lead:=""
	var items:=[]
	match name:
		"menu":
			lead="Start with the interview. The same device carries your evidence into the next scene."
			items=[["home","Meeting 04","Lion interviews Eagle"],["start-meeting","Director’s Cut","Direct a review and prove the departure"],["play-shift","Zoo Shift","Four linked, two-seat contests"],["free-studio","Open studio","Cast, prop and movement rehearsal"],["workspace","Stean","Operate the original Paper Bay player"],["library","Interviews & mail","Gnus rehearsal and private takes"],["review","Screening room","Replay, checkpoints and results"],["open-circuit","Arcade wing",str(Engine.get_meta("wc_badges",{}).get("count","Eight original games"))],["demo","Watch a shift","Silent, fictional scenes"],["settings","Controls","Input, audio and accessibility"],["screen-room","Projection desk","Play live or project a film"],["conduit","Conduit","Check a handoff in Wasm"]]
		"screen-room":
			var feed=room.screens
			lead=feed.status()
			items=[["film-mode","Next game",feed.title()],["film-arcade","Play live",feed.title()],["film-highlight","Play game clip",feed.title()],["film-stream","Start HTTP film","Silent  /  local stream"],["film-aperture","Send to",feed.PORTS[feed.output]],["film-cinema","Lion and Eagle","Blender  /  Relay"],["film-hold","Play" if feed.manual_hold else "Hold frame","On the set"],["film-actor","Next performer",feed.actor_id().capitalize()],["film-reel","Play local reel","Optional  /  "+feed.actor_id().capitalize()],["film-stop","Live cameras","Return to the studio"],["film-signal","Signal Jam","Replay a 3D handoff"],["film-takes","Your takes","Saved and received scenes"]]
		"rehearsals":
			lead="Rebuild a scene from public game cues. Nothing is recorded from your display. The cast can pass the replay without changing either score."
			items=[["film-signal","Signal Jam","Watch both sides of a handoff"],["film-saved","Saved here","From the screening room"],["film-inbox","Received","From the local inbox"],["screen-room","Sources","Return to the projection desk"]]
		"proposals":
			var control_h:=minf(192.,body.size.y*.38)
			room.proposals.paint(Rect2(body.position,Vector2(body.size.x,body.size.y-control_h-12)))
			_grid([["card-review-next","Next mode"],["card-review-compare","Compare revisions"],["card-review-stage","Stage P02"],["card-review-open","Enter take"],["card-review-observe","Observe scene"],["card-review-clear","Clear staging"]],Rect2(body.position.x,body.end.y-control_h,body.size.x,control_h))
			return
		"conduit":
			room.conduit.paint(Rect2(body.position,Vector2(body.size.x,body.size.y-78)))
			btn("inspect-handoff","Inspect current take",Rect2(body.position.x,body.end.y-58,body.size.x,56),true,true)
			return
		"more":
			lead="Choose a gesture. The camera, screen and device stay live during the take."
			for id in ["wave","bow","show-screen","hand-over","show-page","write","beads","raise","nod","read"]:
				items.append(["gesture-"+id,id.replace("-"," ").capitalize()])
			items.append(["bead-open","Quiet practice","One bead at a time"])
			items.append(["swap-cast","Next pair"])
			items.append(["switch-board","Switch surface"])
		"view":
			lead="The receiver has a second camera. Use it to verify what can actually be read."
			for i in 4:items.append(["shot-"+str(i),room.shot_names[i],"Camera %02d"%(i+1)])
			items.append_array([["set-feed","Feed layout",room.VIEW[room.feed_layout]],["set-cover","When A closes",room.COVER[room.cover_mode]],["set-touch","Screen input",room.TOUCH[room.aim_mode]],["set-compact","Minimal controls","On" if room.presenter else "Off"],["set-quality","Scene detail",_quality()],["set-motion","Camera cuts","Instant" if room.freeze_motion else "Smooth"]])
		"settings":
			lead="Choose a button to cycle its setting. Keyboard and controllers can also navigate every panel."
			items=[["view","Cameras",room.VIEW[room.feed_layout]],["co-op","Players",room.COUCH[room.coop]],["tools","Stean controls",room.DEVICE[room.surface_kind]],["inputs","Keyboard","Remap actions"],["set-sound","Character voices","Speaking" if room.speech.enabled else "Muted"],["set-captions","Dialogue captions","On" if room.captions else "Off"],["palette","Voice and actions","Command panel"],["set-motion","Camera cuts","Instant" if room.freeze_motion else "Smooth"],["set-quality","Scene detail",_quality()],["set-credit","Cast credit","On" if room.credit else "Off"]]
		"inputs":
			lead="Select a control, then press a new key. Escape cancels. One key has one assignment."
			for key in room.binding:items.append(["bind-"+key,str(key).capitalize(),OS.get_keycode_string(room.binding[key])])
		"tools":
			lead="Choose a control policy. The original Stean player supplies every cue and revision."
			items=[["workspace","Open Stean","Paper Bay  /  96 cues"],["set-surface","Device content",room.DEVICE[room.surface_kind]],["set-touch","Small screen",room.TOUCH[room.aim_mode]],["set-control","Device ownership",room.CONTROL[room.control_mode]],["set-depth","Nested views",room.DEPTH[room.seat.recursion]],["seat-cue","Animation trigger",room.TRIGGERS[room.seat.trigger]],["seat-scoring","Timeline",room.SEEK[room.seat.season]],["seat-entry","Launch from",room.seat.entries[room.seat.current_entry].capitalize()]]
		"co-op":
			lead="Seat A uses A S D. Seat B uses J K L. Q switches the keyboard seat. Two gamepads can work independently."
			items=[["solo","Solo"],["duet","Two players"],["witness","Player + witness"],["partner","Solo partner","Suggestions on" if room.teammate.enabled else "Offer an action"],["set-control","Who controls the prop",room.CONTROL[room.control_mode]],["set-seat","Fixed operator",["Seat A","Seat B"][room.operator_seat]],["set-target","Voice target",room.TARGET[room.speech_target]]]
		"log":
			lead="Turn 1   /   Lion requested a change. Eagle, the board owner, chose amber. Two later views do not establish an action count. That count remains unknown."
			items=[["mail-question","Submit the question","Fictional follow-up only"],["close-board","Return to the board"]]
		"review":
			var results:Array=room.ledger.history
			lead="Complete a full episode to keep its replay." if not results else "Most recent take    /    %d points    ·    %d handoffs    ·    %d attempts to correct"%[results[0].points,results[0].handoffs,results[0].errors]
			items=[["replay","Play last take","Reconstruct the recorded actions"],["checkpoint","Last checkpoint","Resume near the end"],["demo","Director’s reel","Silent showcase"],["proposals","Proposal review","Check source and stage a card"]]
			if not room.private_active() and not room.demo and not room._linked:
				if room.s.mode in room.relay.MODES and not room.s.shift.rehearsal_mode:items.append(["relay-share","Save public take","Export game cues to the local outbox"])
				if room.permit_tape() or room.tape.active:
					items.append(["relay-go","End relay" if room.tape.active else "Start relay","Local choice updates   /   public scenes only"])
				items.append(["relay-view","View public take","Watch a detached rehearsal"])
				items.append(["relay-audience","Observer","Read incoming public cues"])
		"library":
			lead="Gnus rehearsal uses fictional messages. The other mail and interview exercises use the owner’s reviewed local library. None can be recorded."
			items=[["sample-library","Gnus rehearsal","Five fictional dispatches"],["practice","Long practice","Exact Roleplay Desk turns"],["question","One question","Separate interviewer exercise"],["mail","Fleet Workbench","Local Gnus, three selected threads"],["tutorial","Cue practice","Fictional lines only"],["dispatch-0","Bear  /  Lion","Check input evidence"],["dispatch-1","Eagle  /  Lion","Relay an offline result"],["dispatch-2","Lion  /  Cat","Show display evidence"]]
		"sample-library":
			lead="Pass the tablet, read the evidence and return the receipt. The real local Gnus Workbench uses five fictional messages. Nothing leaves this computer."
			items=[["sample-0","Bear  /  Lion","Two hands on one court"],["sample-1","Eagle  /  Lion","Paper Bay goes on air"],["sample-2","Lion  /  Cat","What reached the second screen?"]]
		"prologue":
			lead="New prologue   /   Lion and Eagle are about to rehearse a reviewed interview. The next scene uses the words of the original speakers in order. The material is private."
			items=[["begin","Open this take","Cue the original lines"],["duet-open","Two roles","Perform each turn in order"],["home","Return to public rehearsal"]]
		"epilogue":
			lead="New epilogue   /   The exact conversation has ended. You can now return to the fictional board review. No private lines will follow you."
			items=[["start-meeting","Open the fictional scene"],["home","Return to the opening"]]
		"shield":
			lead="Private material hidden. Choose whether to resume or leave the desk."
			items=[["resume","Resume privately"],["home","Close the private scene"]]
		"palette","voice-type","voice-yes","voice-target","voice-groups":
			var cue_menu:Array=room.cues.menu(room)
			lead=cue_menu[0]
			items=cue_menu[1]
	if lead:
		var lh:=minf(body.size.y*.3,122. if mobile else 86.)
		paragraph(lead,Rect2(body.position,Vector2(body.size.x,lh)),20,LIGHT,false,5 if mobile else 3)
		body.position.y+=lh+8
		body.size.y-=lh+8
	_grid(items,body)

func _quality() -> String:
	return ("Auto  /  " if room.auto_detail else "")+["Full","Soft light","Low detail"][room.level]

func _grid(items:Array,bounds:Rect2) -> void:
	if not items:return
	var cols:=1 if items.size()<4 else 2
	if items.size()>10 and not narrow:cols=3
	var count:=ceili(float(items.size())/cols)
	var gap:=11.
	var bh:=minf(103.,(bounds.size.y-gap*(count-1))/count)
	var bw:=(bounds.size.x-gap*(cols-1))/cols
	for i in items.size():
		var entry:Array=items[i]
		var r:=Rect2(bounds.position.x+(i%cols)*(bw+gap),bounds.position.y+floorf(i/float(cols))*(bh+gap),bw,bh)
		var active:=is_hot(r)
		box(r,HOVER if active else DUSK,13,BRASS if active else HAIR)
		if entry.size()>2 and bh>=60.:
			txt(fit(str(entry[1]),18,bw-36,true),r.position.x+16,r.get_center().y-2,18,FOAM,true)
			txt(fit(str(entry[2]),15,bw-35),r.position.x+16,r.get_center().y+21,15,LIME if active else ASH)
		else:center(str(entry[1]),r,18)
		var confirm_seat:int=int(room.cues.pending.get("seat",-1)) if entry[0] in ["confirm-voice","cancel-voice"] else -1
		add_target(entry[0],r,confirm_seat,true)

func _work(which:String) -> void:
	var desk:bool=which=="stean"
	var head:=Rect2(20,16,width-40,58)
	box(head,PANEL,13,HAIR)
	txt("Stean" if desk else "Gnus",42,52,24,BRASS,true)
	var reading:bool=desk and room.seat.active==room.seat.BAY and room.browser.last.get("layout","")=="focus"
	if desk and room.seat.active==room.seat.BAY:
		btn("seat-zoom","Fit page" if reading else "Read close",Rect2(head.end.x-(254 if mobile else 393),23,118,44),false,false,-1,true,16)
	if not mobile:
		var detail:String=("Paper Bay    /    "+room.s.stean_active+"     "+room.seat.observed) if desk else "Private exercise    /    No live delivery"
		if desk and room.seat.writers.enabled:detail=room.seat.writers.summary(room.focus_seat)+"    /    "+room.s.stean_active
		if desk and room.direct_focus:detail="Keyboard in player   /   F2 to release"
		txt(fit(detail,17,width-594,true),165,51,17,FOAM,true)
		if desk:btn("palette","Commands",Rect2(head.end.x-260,23,124,44),false,false,-1,true)
	btn("back","To set",Rect2(head.end.x-128,23,115,44),true,false,-1,true)
	var controls:=[]
	if desk:
		if room.seat.active!=room.seat.BAY:
			controls=[["seat-return","Go back" if room.seat.back_stack else "Back to PB-01"],["set-depth",room.DEPTH[room.seat.recursion]]]
			if room.seat.recursion==1:
				controls.append(["seat-studio","Open studio"] if room.seat.active==room.seat.SHIFT else ["seat-shift","Open Zoo Shift"])
		else:
			controls=[["seat-toggle","Play / pause"],["seat-step","Next"],["seat-preview","Preview"],["seat-accept","Accept"],["seat-reject","Reject R19"],["seat-discard","Discard"],["seat-restore","Restore"],["seat-slips","Receipts"],["seat-entry",room.seat.entries[room.seat.current_entry].capitalize()],["seat-shift","Zoo Shift"],["seat-studio","Open studio"],["tools","Options"]]
			if reading:
				controls[9]=["seat-up","Scroll up"]
				controls[10]=["seat-down","Scroll down"]
			if room.seat.writers.enabled:
				controls[8]=["seat-sync","Sync seat "+("A" if room.focus_seat==0 else "B")]
	else:
		controls=[["mail-task-0","Evidence"],["mail-task-1","Relay"],["mail-task-2","Display"],["mail-focus","Focus"],["mail-submit","Submit local"],["mail-receipts","Receipts"]]
		if room.fleet.active():controls=room.fleet.controls(room,true)
	if reading and mobile:
		controls=[["pan-left","Pan left"],["seat-up","Scroll up"],["pan-right","Pan right"],["seat-toggle","Play / pause"],["seat-down","Scroll down"],["seat-step","Next"],["palette","Commands"],["seat-slips","Receipts"],["tools","Options"]]
	var cols:=3 if mobile else mini(6,controls.size())
	var num:=ceili(float(controls.size())/cols)
	var y:=height-18-num*55
	var area:=Rect2(20,89,width-40,maxf(108,y-102))
	var fit_rect:=aspect(area)
	if reading and mobile:
		# Display the actual PB-01 iframe at approximately one screen pixel
		# per texel. Keep tap and drag coordinates in the same source region.
		var extent:=clampf(465.*area.size.x/area.size.y,347.,1008.)
		var x:=8.+(1008.-extent)*pan_fraction
		source_uv=Rect2(x/1024.,101./576.,extent/1024.,465./576.)
		fit_rect=aspect(area,extent/465.)
		var track:=Rect2(20,fit_rect.end.y+6,width-40,4)
		box(track,HAIR,1)
		box(Rect2(track.position+Vector2(track.size.x*source_uv.position.x,0),Vector2(track.size.x*source_uv.size.x,4)),BRASS,1)
	box(fit_rect.grow(4),PANEL,8,Color("587485"))
	if desk:
		if room.browser.pixels:
			if reading and mobile:
				var image_size:Vector2=room.browser.pixels.get_size()
				draw_texture_rect_region(room.browser.pixels,fit_rect,Rect2(source_uv.position*image_size,source_uv.size*image_size))
			else:photo(room.browser.pixels,fit_rect)
			direct=scaled(fit_rect)
		else:center(room.cue_text(),fit_rect,19,ASH)
	else:
		if room.mail_face:photo(room.mail_face,fit_rect)
		article=scaled(fit_rect)
	var w:=(width-40-(cols-1)*9)/cols
	for i in controls.size():
		var r:=Rect2(20+(i%cols)*(w+9),y+floorf(i/float(cols))*55,w,47)
		btn(controls[i][0],controls[i][1],r,i==0,true,-1,true,16)

func _duel_brief(body:Rect2)->void:
	var card:Dictionary=room.s.shift.inspection()
	if card.is_empty():return
	var tight:=body.size.y<440
	var x:=body.position.x+20
	var w:=body.size.x-40
	var y:=body.position.y
	var fs:=17 if tight else (20 if mobile else 24)
	var margin:=14. if tight else 24.
	var part:=body.size.y-70
	var brief:bool=room.s.shift.turn>=3
	var band:=Rect2(body.position.x,y,body.size.x,part*.35)
	box(band,INK,12,HAIR)
	txt(("CAMERA REQUEST" if brief else "CLAIM IN THE REPLY")+"     /     "+str(card.id),x,y+margin+10,14,BRASS,true,w)
	paragraph(str(card.claim),Rect2(x,y+margin+20,w,band.size.y-margin-20),fs+3,FOAM,true,2)
	y=band.end.y+10
	var note:=Rect2(body.position.x,y,body.size.x,part*.65-10)
	box(note,DUSK,12,HAIR)
	var revision:String=str(card.revision)
	txt(("TAKE NOTES" if brief else "SOURCE SLIP")+("     /     "+revision if revision else ""),x,y+margin+12,14,LIME,true,w)
	paragraph(str(card.detail),Rect2(x,y+margin+25,w,note.size.y-margin-63),fs,FOAM,false,5)
	txt(fit(str(card.source),15,w),x,note.end.y-18,15,ASH,false,w)
	btn("back","Return to the mark    ·    timer paused",Rect2(body.position.x,body.end.y-54,body.size.x,52),true,true)
