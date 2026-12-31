extends "res://qa/meeting_lab.gd"
## Compare the same static camera/time with and without material batching.
## The actual rendered pigment is the acceptance criterion.
const Salon=preload("res://floor/salon.gd")

func capture(v:Node3D,label:String)->Image:
	room.salon.visible=room.salon==v
	other.visible=other==v
	await frame(14)
	var pic:Image=room.program.get_texture().get_image()
	pic.convert(Image.FORMAT_RGB8)
	pic.save_png(out.path_join(label+".png"))
	print("PIXEL_REF ",label," ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return pic

var other:=Salon.new()
func layout()->void:
	room.enter("stage")
	room.auto_detail=false
	room.s.shot=0
	room.cut_now=true
	await frame(12)
	room.set_process(false)
	room.kit.add_child(other)
	other.setup(room.kit,room.lite,not room.salon.batch_static)
	other.advance(room.live_time,room.s.beat,false)
	for shot in [0,3]:
		room.s.shot=shot
		room.cut_now=true
		room.camera_update(.016)
		var suffix:=str(shot)
		var reference:=await capture(other if room.salon.batch_static else room.salon,"reference-"+suffix)
		var tested:=await capture(room.salon if room.salon.batch_static else other,"batched-"+suffix)
		var a:=reference.get_data()
		var b:=tested.get_data()
		if not check("same frame size "+suffix,a.size()>0 and b.size()==a.size()):return
		var total:=0
		var marked:=0
		var peak:=0
		for i in range(0,a.size(),3):
			var delta:=maxi(absi(a[i]-b[i]),maxi(absi(a[i+1]-b[i+1]),absi(a[i+2]-b[i+2])))
			peak=maxi(peak,delta)
			total+=delta
			if delta>10:marked+=1
		var mean:=3.*total/a.size()
		var percent:=300.*marked/a.size()
		var stats:={"peak_channel_diff":peak,"mean_max_channel":mean,"percent_over_10":percent}
		check("pigment "+suffix,mean<1.0 and percent<1.0,stats)
		print("PIGMENT ",JSON.stringify(stats))
