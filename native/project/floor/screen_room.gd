extends Node
## The wall and the shared handheld sample one texture. The participant
## cameras keep rendering underneath, including when a clip is paused.
const Insert = preload("res://floor/insert_player.gd")
const Film = preload("res://floor/http_film.gd")
const PORTS := ["Wall + device", "Wall only", "Device only"]
var movie := Insert.new()
var stream := Film.new()
var arcade := preload("res://floor/pocket_circuit.gd").new()
var screening := preload("res://floor/screen_take.gd").new()
var _low := false
var output := 0
var kind := ""
var headline := ""
var fault := ""
var paused := false
var scene_hold := false
var manual_hold := false
var target_actor := 0
var target_mode := 0
var opened := false
var epoch := 0
var paused_at := 0.
var seen := 0

func setup(host:Node, low:bool) -> void:
	host.add_child(self)
	movie.setup(self,low)
	_low=low
	add_child(screening)
	add_child(arcade)
	arcade.setup(low, host.verification)
	arcade.original_pause.connect(_original_pause)
	add_child(stream)
	stream.failed.connect(_failure)
	movie.source_failed.connect(_failure)
	stream.frame_ready.connect(_received)
	movie.source_finished.connect(_finished)

func _received(_pixels:Texture2D,_metadata:Dictionary) -> void:
	if kind=="stream":seen+=1

func _failure(reason:String) -> void:
	fault=reason
	opened=false

func _finished(_state:Dictionary) -> void:
	if kind=="video":opened=false

func end() -> void:
	epoch+=1
	opened=false
	if arcade.active or kind=="arcade":arcade.stop()
	if kind=="take":screening.stop()
	kind=""
	headline=""
	manual_hold=false
	scene_hold=false
	paused=false
	if stream.active or stream.server_pid>0:stream.stop()
	if movie.source_kind!="none":movie._clear_source()

func start(source:String) -> bool:
	if source not in ["arcade","stream","highlight","reel","cinema"]:return false
	end()
	fault=""
	seen=0
	if source=="arcade":
		kind="arcade"
		headline=title()
		opened=arcade.start(mode_id())
		if not opened:fault=arcade.trouble
	elif source=="stream":
		kind="stream"
		headline="HTTP  ·  local film"
		opened=stream.start()
	else:
		kind="video"
		if source=="highlight":
			opened=movie.cue_highlight(mode_id())
		elif source=="reel":
			opened=movie.cue_reel(actor_id())
		else:
			opened=_cinema()
		headline=movie.source_title
	if not opened:
		end()
		return false
	return true

func project(packet:Dictionary, title_text:String) -> bool:
	# Normalize the sequence number only in the detached playback copy.
	# A received snapshot already includes all the earlier events.
	var local:=packet.duplicate(true)
	local.serial=1
	end()
	fault=""
	opened=screening.start(local,_low)
	if not opened:
		fault=screening.fault
		screening.stop()
		return false
	kind="take"
	headline=title_text
	return true

func _cinema() -> bool:
	const CLIP="res://cinema/relay.ogv"
	const INDEX="res://cinema/relay.json"
	if not FileAccess.file_exists(INDEX) or not FileAccess.file_exists(CLIP):
		fault="The optional rendered insert is not in this bundle."
		return false
	var meta:Variant=JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not meta is Dictionary or meta.get("schema")!="wc-cinema/1" or meta.get("id")!="relay" or meta.get("silent")!=true:
		fault="The insert's local manifest is incomplete."
		return false
	return movie._load_clip(CLIP,str(meta.get("sha256","")),"relay","Blender render","Lion and Eagle  /  Relay")

func actor_id() -> String:
	return Insert.CANONICAL_ACTORS[target_actor]

func mode_id() -> String:
	return Insert.HIGHLIGHTS[target_mode]

func title() -> String:
	return {"world-anarchy":"Floor Is Lava","windowball":"Window Ball","director-cut":"Director’s Cut"}.get(mode_id(),mode_id().replace("-"," ").capitalize())

func next_actor() -> void:
	target_actor=(target_actor+1)%Insert.CANONICAL_ACTORS.size()

func next_mode() -> void:
	target_mode=(target_mode+1)%Insert.HIGHLIGHTS.size()

func _original_pause(value:bool) -> void:
	if not opened or kind!="arcade":return
	manual_hold=value
	paused=value
	hold(scene_hold)

func toggle() -> bool:
	if not opened:return false
	manual_hold=not manual_hold
	hold(scene_hold)
	return true

func hold(is_paused:bool) -> void:
	scene_hold=is_paused
	if not opened:return
	var stop_now:=scene_hold or manual_hold
	if stop_now==paused:return
	if kind=="arcade" and arcade.complete():return
	paused=stop_now
	if kind=="take":screening.hold(paused)
	elif kind=="arcade":arcade.set_hold(paused)
	elif kind=="stream":
		if paused:stream.suspend_stream()
		else:stream.resume_stream()
	elif paused:
		paused_at=movie.state().position
		movie.pause()
	else: movie.resume()

func picture(wall:bool) -> Texture2D:
	if not opened or (output==1 and not wall) or (output==2 and wall):return null
	if kind=="take":return screening.picture()
	if kind=="arcade":return arcade.picture()
	if kind=="stream":return stream.pixels if seen>0 else null
	if movie.fade_alpha<.01:return null
	return movie.get_texture()

# monitor.photo aspect-fits its picture to a fixed 16:9 wall. The deck
# itself has a UV-mapped screen and the lens already excludes its bars.
func arcade_wall_uv(uv:Vector2) -> Vector2:
	var frame:=picture(true)
	if not frame:return Vector2(-1,-1)
	var fill:=frame.get_size().aspect() / (16./9.)
	var size:=Vector2(minf(1.,fill),minf(1.,1./fill))
	return (uv-Vector2(.5,.5))/size+Vector2(.5,.5)

func status() -> String:
	if kind=="take":return screening.status()
	if kind=="arcade":return arcade.status()
	if fault:return fault
	if not opened:return "Choose a live game, a recorded scene or a local film. Both cameras stay on the set."
	if paused:return headline+"   /   held"
	if kind=="stream":
		if stream.warning:return "Reconnecting to the local film"
		return "%s   /   %d frames   /   %d dropped"%[headline,stream.received,stream.dropped] if seen else "Waiting for the first local film frame"
	return "%s   /   %.1f s"%[headline,movie.state().position]

func _exit_tree() -> void:
	end()
