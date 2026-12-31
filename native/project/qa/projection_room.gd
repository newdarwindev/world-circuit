extends "res://qa/meeting_lab.gd"
## A source must advance the actual game texture. Ports must be independently
## switchable. This test never records reviewed reels, mail or interview turns.
func signature(t:Texture2D) -> PackedByteArray:
	if not t:return PackedByteArray()
	var im:=t.get_image()
	im.resize(76,42,Image.INTERPOLATE_BILINEAR)
	return im.get_data()

func layout() -> void:
	await tap("menu")
	await tap("screen-room")
	await snap("01-desk")
	var desk=room.screens
	if not check("inactive by default",not desk.opened and desk.stream.server_pid<0):return
	if args.has("--inspect"):
		await inspect()
		return
	var film:bool=args.has("--stream")
	var selected:="stream" if film else ("cinema" if args.has("--cinema") else "highlight")
	await tap("film-"+selected)
	if not check("moving image source",await wait_until(func():return desk.picture(false)!=null and (desk.seen>=6 if film else desk.movie.state().position>.36),6900),{"failure":desk.fault,"state":desk.status()}):return
	var source=desk.picture(false)
	var image:=signature(source)
	var one:=signature(room.monitor_vp.get_texture())
	var feed:int=room.feeds[1].sequence
	await snap("02-live")
	await settle(.42)
	var on_wall:=signature(room.monitor_vp.get_texture())
	check("same surface on device",room.device_texture()==source and source==desk.picture(true))
	check("decoded image changed",image!=signature(source) and not image.is_empty())
	check("projected wall moved",one!=on_wall and not one.is_empty())
	var coord:Vector2=room.project_deck(Vector2(.50,.50))
	if not check("cast view has physical screen",room.world_click(coord).get("where","")=="deck"):return
	await click(room.hud.main_view.position+room.hud.main_view.size*coord)
	await settle(.2)
	var paused:=signature(room.device_texture())
	var last:int=room.feeds[1].sequence
	await settle(.46)
	check("click on mesh held exact pixels",desk.paused and paused==signature(room.device_texture()))
	check("other camera advances through hold",room.feeds[1].sequence>last and last>feed)
	await snap("03-held")
	await tap("hand-over")
	var changed:=await wait_until(func():return not room.s.blocked() and room.s.owner==1,5000)
	check("image transferred while paused",changed and paused==signature(room.device_texture()) and room.s.handover_count==1)
	await snap("04-recipient")
	await tap("screen-room")
	await tap("film-aperture")
	check("wall output",desk.picture(false)==null and desk.picture(true)!=null and room.device_texture()!=source)
	await tap("film-aperture")
	check("handheld output",desk.picture(false)!=null and desk.picture(true)==null and room.device_texture()==source)
	await tap("film-aperture")
	await tap("film-hold")
	if not check("new pixels after resume",await wait_until(func():return not desk.paused and signature(room.device_texture())!=paused,5200),{"state":desk.status()}):return
	await settle(.38)
	await snap("05-play")
	if film:
		check("HTTP stream",desk.stream.server_pid>0 and desk.stream.received>11 and desk.stream.source_sequence>0,{"seen":desk.stream.received,"drops":desk.stream.dropped,"reconnects":desk.stream.reconnects,"decode_us":desk.stream.decode_usec})
	else:
		var clock:float=desk.movie.state().position
		await settle(.33)
		check("local film clock",desk.movie.state().position>clock+.1)
	await tap("film-stop")
	await settle(.22)
	check("stopped with ownership intact",room.s.owner==1 and not desk.opened and desk.stream.server_pid<0 and room.device_texture()!=source and not desk.movie.playing)
	await snap("06-live-feed")

func inspect() -> void:
	await tap("back")
	await tap("menu")
	await tap("conduit")
	await tap("inspect-handoff")
	var c=room.conduit
	var msg:Dictionary=c.last_report
	check("real room payload",c.last_payload.get("inputKind")=="room-state" and c.last_payload.get("frame",-1)>0 and int(msg.get("payloadBytes",99999))<=4096,{"message":c.message,"bytes":msg.get("payloadBytes",0)})
	var dest:Dictionary=msg.get("destination",{}).get("frame",{})
	var lkl:Dictionary=msg.get("checks",{}).get("lkl",{})
	check("Wasm checked projected surface",dest.get("width",0)==room.monitor_vp.size.x and dest.get("height",0)==room.monitor_vp.size.y and dest.get("surfaceId")==3 and lkl.get("exactReadback",false) and lkl.get("shortCapacityRejected",false),{"monitor":dest,"window":[root.size.x,root.size.y]})
	await snap("11-conduit")
	await tap("back")
	await tap("menu")
	await tap("review")
	await tap("proposals")
	var proposals=room.proposals
	await tap("card-review-compare")
	await tap("card-review-stage")
	check("source checked and staged",proposals.entries.size()==8 and proposals.staged.get("revision")=="P02" and proposals.staged.get("proposal_id")=="director-cut",{"sources":proposals.source_status,"msg":proposals.message})
	await snap("12-proposal")
	var count:int=proposals.receipts.size()
	await tap("card-review-observe")
	check("wrong mode produces no observation",count==proposals.receipts.size())
	await tap("card-review-open")
	await settle(.4)
	await tap("menu")
	await tap("review")
	await tap("proposals")
	await tap("card-review-observe")
	var last:Dictionary=proposals.receipts.back() if proposals.receipts.size() else {}
	check("receipt from live room only",last.get("frame",0)>0 and last.get("mode")=="director-cut" and last.get("kind")=="host-reported in-game state" and proposals.receipts.size()==count+1)
	await snap("13-observed")
