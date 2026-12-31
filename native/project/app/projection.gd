extends VideoStreamPlayer
## A local, read-only video deck. Its textures can be projected into the room.
## Only RC6 game previews loop. R1 recordings end until expressly replayed.
const Catalog = preload("res://app/catalog.gd")
const SIZE := Vector2(1280,720)
var id := ""
var kind := 0
var ended := false
var live := false
var recorded_frame := 0
var failed := false
var rehearsal:=preload("res://plinth/rehearsal.gd").new()
var booth:SubViewport
var stage_preview:=false
var was_live:=false

func _ready() -> void:
	expand = true
	volume = 0.0
	size = Vector2.ONE
	modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.connect(func(): ended = true)

func clear() -> void:
	rehearsal.close()
	stage_preview=false
	was_live=false
	if stream:
		stop()
		stream = null
	id = ""
	live = false
	ended = false
	failed = false
	kind = 0
	recorded_frame = 0

func cue(source: int, artist: String, mode: String) -> bool:
	var item := mode if source == 4 else artist
	if source==kind and id==item and (stream or stage_preview): return true
	clear()
	if not (source == 4 and item in Catalog.MODES or source == 5 and item in Catalog.ARTISTS): return false
	if source==4 and booth and rehearsal.open(booth,item):
		id=item
		kind=source
		stage_preview=true
		paused=false
		return true
	return film(source,item)

func film(source:int,item:String)->bool:
	var file := "res://%s/%s.ogv" % ["highlights" if source==4 else "reels",item]
	if not FileAccess.file_exists(file):
		failed = true
		return false
	id = item
	kind = source
	var feed := VideoStreamTheora.new()
	feed.file = file
	stream = feed
	loop = kind == 4
	paused = false
	play()
	return true

func restart() -> void:
	if stream:
		ended = false
		paused = false
		play()

func current(hold: bool) -> Texture2D:
	if stage_preview:
		var texture:=rehearsal.image(hold)
		if texture:
			live=was_live
			was_live=true
			recorded_frame=rehearsal.step
			paused=hold
			return texture if live else null
		stage_preview=false
		if not film(kind,id):return null
	if not stream: return null
	var image := get_video_texture()
	if image and image.get_size()==SIZE and stream_position>0.005:
		live = true
	paused = hold and live
	recorded_frame = 191 if ended else clampi(floori(stream_position*24),0,191)
	return image if live else null
