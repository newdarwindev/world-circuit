extends Node
## Silent, local-only intercut player for the Director's Cut room.
## Sources are allowlisted and hash checked. A caller may also supply a still texture.

signal source_started(source: Dictionary)
signal source_finished(source: Dictionary)
signal source_failed(reason: String)

const REEL_INDEX := "res://reels/sources.json"
const HIGHLIGHT_INDEX := "res://highlights/index.json"
const CANONICAL_ACTORS := ["bat", "bear", "cat", "eagle", "fox", "frog", "ganesha", "lion", "owl", "panda", "tiger", "wolf"]
const HIGHLIGHTS := ["camera-tag", "director-cut", "game-mutation", "perspective-break", "portal-arcade", "windowball", "world-anarchy", "zoo-shift"]
const NATIVE_SIZE := Vector2i(1280, 720)

var viewport: SubViewport
var video: VideoStreamPlayer
var still: TextureRect
var cover: ColorRect
var low_detail := false
var source_id := ""
var source_label := ""
var source_title := ""
var source_kind := "none"
var playing := false
var paused := false
var ended := false
var failed := false
var failure := ""
var fade_alpha := 0.0
var _fade_target := 0.0
var _fade_rate := 0.0
var _skip_after_fade := false
var _live_frames := 0


func setup(host: Node, low: bool) -> void:
	low_detail = low
	if viewport:
		return
	if host and not get_parent() and host != self:
		host.add_child(self)
	viewport = SubViewport.new()
	viewport.name = "Silent cinematic insert"
	viewport.size = Vector2i(640, 360) if low_detail else NATIVE_SIZE
	viewport.transparent_bg = false
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	video = VideoStreamPlayer.new()
	video.name = "Muted local clip"
	video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	video.expand = true
	video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	video.volume_db = -80.0
	video.loop = false
	video.finished.connect(_on_video_finished)
	viewport.add_child(video)
	still = TextureRect.new()
	still.name = "Explicit reference still"
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	still.visible = false
	viewport.add_child(still)
	cover = ColorRect.new()
	cover.name = "Cinematic fade to black"
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.color = Color(0.0, 0.0, 0.0, 1.0)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(cover)
	set_process(true)


## Convenience dispatcher. Accepted dictionaries:
## {"kind":"reel","id":"lion"}, {"kind":"highlight","id":"zoo-shift"},
## or {"kind":"still","texture":Texture2D,"title":"..."}.
func cue(source: Dictionary) -> bool:
	var kind := str(source.get("kind", ""))
	var ident := str(source.get("id", ""))
	match kind:
		"reel":
			return cue_reel(ident)
		"highlight":
			return cue_highlight(ident)
		"still":
			var image: Variant = source.get("texture")
			return cue_reference(image as Texture2D, str(source.get("title", "Reference still")))
	_fail("Unsupported insert source")
	return false


## Play an existing approved silent character reel. R1-only concepts without a
## verified identity are deliberately absent from CANONICAL_ACTORS.
func cue_reel(actor: String) -> bool:
	var who := actor.strip_edges().to_lower()
	if who not in CANONICAL_ACTORS:
		_fail("No approved silent reel for that performer")
		return false
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(REEL_INDEX))
	if not index is Array:
		_fail("Character reel index is unavailable")
		return false
	var row: Dictionary = {}
	for item in index:
		if item is Dictionary and str(item.get("actor", "")) == who:
			row = item
			break
	if row.is_empty() or row.get("silent", false) != true or int(row.get("fps", 0)) != 24 or int(row.get("frames", 0)) != 192:
		_fail("Character reel is not a supported silent 24 fps source")
		return false
	if not str(row.get("identity", "")).begins_with("Canonical portrait verified"):
		_fail("Character reel identity is not verified")
		return false
	var file := "res://reels/" + who + ".ogv"
	if str(row.get("file", "")) != who + ".ogv":
		_fail("Character reel path does not match its allowlist entry")
		return false
	return _load_clip(file, str(row.get("sha256", "")), who, "Approved silent character reel", who.capitalize() + " · recorded performance")


## Play a source-verified silent gameplay highlight. This is labeled as a game
## excerpt, never as a Blender animation or character close-up.
func cue_highlight(mode: String) -> bool:
	var item := mode.strip_edges().to_lower()
	if item not in HIGHLIGHTS:
		_fail("Unknown silent gameplay highlight")
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HIGHLIGHT_INDEX))
	if not data is Dictionary or not data.get("capture", {}) is Dictionary:
		_fail("Gameplay highlight index is unavailable")
		return false
	var capture: Dictionary = data.capture
	if capture.get("audio", true) != false or int(capture.get("fps", 0)) != 24 or int(capture.get("frames", 0)) != 192:
		_fail("Gameplay highlight format is not approved")
	var row: Dictionary = {}
	for entry in data.get("modes", []):
		if entry is Dictionary and str(entry.get("mode_id", "")) == item:
			row = entry
			break
	if row.is_empty() or str(row.get("file", "")) != item + ".ogv":
		_fail("Gameplay highlight path does not match its allowlist entry")
		return false
	return _load_clip("res://highlights/" + item + ".ogv", str(row.get("sha256", "")), item, "Silent gameplay highlight", item.replace("-", " ").capitalize() + " · game excerpt")


## Reference stills are caller supplied and remain clearly labeled as stills.
func cue_reference(image: Texture2D, title: String = "Reference still") -> bool:
	if not viewport or not still:
		_fail("Insert player is not initialized")
		return false
	if not image:
		_fail("Reference still is missing")
		return false
	_clear_source()
	still.texture = image
	still.visible = true
	source_id = "reference-still"
	source_kind = "still"
	source_label = "Reference still · not animation"
	source_title = title.strip_edges() if not title.strip_edges().is_empty() else "Reference still"
	playing = true
	paused = false
	ended = false
	failed = false
	failure = ""
	_live_frames = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fade_in()
	source_started.emit(state())
	return true


func _load_clip(path: String, expected_sha256: String, ident: String, label: String, title: String) -> bool:
	if not viewport or not video:
		_fail("Insert player is not initialized")
		return false
	if expected_sha256.length() != 64 or not FileAccess.file_exists(path):
		_fail("Approved insert media is missing")
		return false
	if FileAccess.get_sha256(path) != expected_sha256:
		_fail("Approved insert media failed its source check")
		return false
	_clear_source()
	var stream := VideoStreamTheora.new()
	stream.file = path
	video.stream = stream
	video.loop = false
	video.volume_db = -80.0
	still.visible = false
	source_id = ident
	source_kind = "video"
	source_label = label
	source_title = title
	playing = true
	paused = false
	ended = false
	failed = false
	failure = ""
	_live_frames = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	video.play()
	_fade_in()
	source_started.emit(state())
	return true


func play() -> bool:
	if failed or source_kind == "none":
		return false
	if source_kind == "video":
		if ended:
			video.stop()
			video.play()
			ended = false
		else:
			video.paused = false
	playing = true
	paused = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fade_in()
	return true


func pause() -> void:
	if source_kind == "none" or ended:
		return
	if source_kind == "video":
		video.paused = true
	playing = false
	paused = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func resume() -> bool:
	if source_kind == "none" or failed:
		return false
	if source_kind == "still":
		return play()
	if ended:
		return play()
	video.paused = false
	playing = true
	paused = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fade_in()
	return true


func skip(fade_seconds: float = 0.22) -> void:
	if source_kind == "none":
		return
	_skip_after_fade = true
	_fade_to(0.0, fade_seconds)


func fade_to_visible(visible: bool, seconds: float = 0.28) -> void:
	_fade_to(1.0 if visible else 0.0, seconds)


func get_texture() -> Texture2D:
	return viewport.get_texture() if viewport else null


func state() -> Dictionary:
	return {"id": source_id, "kind": source_kind, "label": source_label, "title": source_title,
		"playing": playing, "paused": paused, "ended": ended, "failed": failed,
		"failure": failure, "fade": fade_alpha, "position": video.stream_position if video and source_kind == "video" else 0.0}


func _process(delta: float) -> void:
	advance(delta)


## Optional manual clock for deterministic callers and headless tests.
func advance(delta: float) -> void:
	if _fade_rate > 0.0 and not is_zero_approx(fade_alpha - _fade_target):
		var step := maxf(delta, 0.0) * _fade_rate
		fade_alpha = move_toward(fade_alpha, _fade_target, step)
		cover.color.a = 1.0 - fade_alpha
		if is_equal_approx(fade_alpha, _fade_target):
			_fade_rate = 0.0
			if _skip_after_fade:
				_finish_skip()
	if source_kind == "video" and playing and not video.paused:
		if video.get_video_texture() and video.stream_position > 0.01:
			_live_frames += 1
		elif _live_frames > 24 and video.stream_position > 1.0:
			_fail("Silent insert did not produce a video frame")


func _fade_in() -> void:
	_skip_after_fade = false
	_fade_to(1.0, 0.32)


func _fade_to(target: float, seconds: float) -> void:
	_fade_target = clampf(target, 0.0, 1.0)
	var distance := absf(_fade_target - fade_alpha)
	_fade_rate = distance / maxf(seconds, 0.001)
	if _fade_rate <= 0.0:
		cover.color.a = 1.0 - fade_alpha


func _finish_skip() -> void:
	_skip_after_fade = false
	if source_kind == "video":
		video.stop()
	playing = false
	paused = false
	ended = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	source_finished.emit(state())


func _on_video_finished() -> void:
	playing = false
	paused = false
	ended = true
	_fade_to(0.0, 0.42)
	source_finished.emit(state())


func _clear_source() -> void:
	if video and video.stream:
		video.stop()
		video.stream = null
	if still:
		still.texture = null
		still.visible = false
	if cover:
		cover.color.a = 1.0
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	source_id = ""
	source_label = ""
	source_title = ""
	source_kind = "none"
	playing = false
	paused = false
	ended = false
	failed = false
	failure = ""
	fade_alpha = 0.0
	_fade_target = 0.0
	_fade_rate = 0.0
	_skip_after_fade = false
	_live_frames = 0


func _fail(reason: String) -> void:
	_clear_source()
	failed = true
	failure = reason
	source_failed.emit(reason)
