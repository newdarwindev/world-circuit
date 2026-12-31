extends "res://qa/meeting_lab.gd"
## A synthetic swatch on the physical glass measures obstruction by the
## actor, sleeves and housing. No points or game actions are synthesized.
const CAST:=["fox","eagle","lion","bear","owl","ganesha","frog","cat","tiger","bat","wolf","panda"]
var atlas:ImageTexture
var rows:=[]
var stats:={}

func probe(actor:String,side:int,kind:String,angle:float,write_still:bool)->void:
	var stage=room.ensemble
	var deck=room.deck
	deck.present(kind,atlas,"",1.,false)
	stage.perform([actor,"bear"] if side==0 else ["fox",actor],side,side,"",0.,1.,deck,true)
	var center:Vector3=deck.screen_point(Vector2(.5,.5))
	var eye:Camera3D=room.return_lens
	eye.position=center+deck.global_basis*Vector3(angle,.18,1.44)
	eye.look_at(center)
	eye.fov=34.
	await frame(3)
	var image:Image=room.receiver.get_texture().get_image()
	var visible:=0
	var points:=0
	var inside:=0
	var around:=0
	var marks:=0
	for i in 35:
		for j in 25:
			var uv:=Vector2((i+.5)/35.,(j+.5)/25.)
			var px:=Vector2i(eye.unproject_position(deck.screen_point(uv)))
			points+=1
			if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(px):continue
			inside+=1
			var c:=image.get_pixelv(px)
			var good:=c.g>.50 and c.g-c.r>.29 and c.g-c.b>.26
			if good:visible+=1
			if uv.x>.15 and uv.x<.85 and uv.y>.1 and uv.y<.84:
				around+=1
				if good:marks+=1
	var hit:=float(visible)/points
	var core:=float(marks)/maxi(1,around)
	var g:Dictionary=stage.grip_metrics()
	rows.append({"actor":actor,"seat":side,"prop":kind,"angle":angle,"visible":hit,"core":core,"inside":inside,"coverage":visible,"samples":points,"error":g.max_error})
	if not stats.has(kind):stats[kind]={"min":1.,"core":1.,"total":0.,"center":0.,"n":0,"grip":0.}
	var stat:Dictionary=stats[kind]
	stat.min=minf(stat.min,hit)
	stat.core=minf(stat.core,core)
	stat.total+=hit
	stat.center+=core
	stat.grip=maxf(stat.grip,g.max_error)
	stat.n+=1
	if write_still and absf(angle)>.1:
		image.save_png(out.path_join("%s-%s-%d.png"%[kind,actor,side]))

func layout()->void:
	await tap("menu")
	await tap("free-studio")
	room.set_process(false)
	room.receiver.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var im:=Image.create(256,256,false,Image.FORMAT_RGBA8)
	im.fill(Color("12ec38"))
	atlas=ImageTexture.create_from_image(im)
	for kind in (["phone","handheld","tablet"] if not args.has("--phone") else ["phone"]):
		for who in CAST:
			for side in 2:
				for angle in [0.,(.52 if side==0 else -.52)]:
					await probe(who,side,kind,angle,who in ["fox","eagle","lion","bear","owl","ganesha"] or args.has("--still"))
		var v:Dictionary=stats[kind]
		v["mean"]=v.total/v.n
		v["center_mean"]=v.center/v.n
		print("DEVICE ",kind," ",v)
		check(kind+" grid",v.n==CAST.size()*4 and v.grip<=.035,v)
	check("all marks in frame",rows.all(func(r):return r.inside==875))
	FileAccess.open(out.path_join("occlusion.json"),FileAccess.WRITE).store_string(JSON.stringify({"schema":"wc-prop-readability/1","measurements":rows,"stats":stats},"  "))
