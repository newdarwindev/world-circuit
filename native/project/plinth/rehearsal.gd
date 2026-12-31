extends RefCounted
## A read-only stage reel. The cast and geometry are drawn now, from one
## recorded game frame and one paired observation. No input or save handle.
const Catalog=preload("res://app/catalog.gd")
const Table=preload("res://arena/view.gd")
const ROOT:="res://screenings/"
const STEPS:=144
var screen:Table
var spool:FileAccess
var paper:ImageTexture
var cues:=[]
var time:=0.
var step:=-1
var old:={}
var loaded:=""
var label:=""
var at:=-1
var failure:=""
var last_us:=0

func open(view:Table,mode:String)->bool:
	if not view or not mode in Catalog.MODES:return false
	close()
	var path:=ROOT+mode
	var index:Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"index.json"))
	if not index is Dictionary or index.get("schema")!="wc-native-reels/1":return false
	var r:Dictionary=index.get("modes",{}).get(mode,{})
	if not r or FileAccess.get_sha256(path+".json")!=r.index or FileAccess.get_sha256(path+".frames")!=r.sha256:return false
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path+".json"))
	if not data is Dictionary or data.get("mode")!=mode or data.get("schema")!="wc-stage-record/1":return false
	if data.get("fps")!=24 or data.get("frames",[]).size()!=STEPS or not data.errors.is_empty():return false
	spool=FileAccess.open(path+".frames",FileAccess.READ)
	if not spool or spool.get_length()!=int(r.bytes):return false
	cues=data.frames
	screen=view
	old={"size":screen.size,"fitted":screen.fitted,"slope":screen.slope}
	screen.off()
	screen.fitted=false
	screen.slope=true
	screen.recorded=true
	screen.size=Vector2i(1280,720)
	screen.title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.interface_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label=mode
	step=-1
	at=-1
	time=0.
	last_us=0
	failure=""
	return true

func close()->void:
	if spool:spool.close()
	if is_instance_valid(screen) and not old.is_empty():
		screen.off()
		screen.recorded=false
		screen.size=old.size
		screen.fitted=old.fitted
		screen.slope=old.slope
		screen.title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		screen.interface_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cues=[]
	old.clear()
	screen=null
	spool=null
	paper=null
	label=""

func seek_frame(value:int)->bool:
	if not spool or not screen or value<0 or value>=STEPS:return false
	if step==value:return true
	var row:Array=cues[value]
	var offset:=int(row[0])
	var length:=int(row[1])
	if offset<0 or length<20 or length>1000000 or (offset+length)>spool.get_length():return false
	if offset!=at:
		spool.seek(offset)
		var source:=Image.new()
		if source.load_jpg_from_buffer(spool.get_buffer(length))!=OK or source.get_size()!=Vector2i(1200,720):return false
		if not paper:paper=ImageTexture.create_from_image(source)
		else:paper.update(source)
		at=offset
	screen.source(paper,value)
	if not screen.update(row[2],true,1./24.):return false
	step=value
	return true

func image(hold:bool)->Texture2D:
	if not spool:return null
	var now:=Time.get_ticks_usec()
	if not hold and last_us>0:
		time=fposmod(time+minf((now-last_us)*.000001,.18),6.)
	last_us=now
	if not seek_frame(clampi(floori(time*24.),0,STEPS-1)):
		failure="Unreadable performance"
		close()
		return null
	return screen.get_texture()
