extends Node
## Isolated, read-only projection of one bounded public rehearsal packet.
## Gallery owns the 3D stage and its private SubViewports; this wrapper only
## advances that stage and exposes the clean program texture.
const Gallery = preload("res://floor/gallery.gd")
const Relay = preload("res://floor/public_relay.gd")
const MAX_PACKET_BYTES := 65536

var player: Control
var fault := ""
var _low := false

func start(packet: Dictionary, low: bool) -> bool:
	stop()
	fault = ""
	if packet.is_empty():
		fault = "No public take was supplied."
		return false
	var encoded := JSON.stringify(packet).to_utf8_buffer()
	if encoded.size() > MAX_PACKET_BYTES:
		fault = "The public take exceeds the size limit."
		return false
	var checked: Dictionary = Relay.new().validate_packet(packet)
	if not bool(checked.get("accepted", false)):
		fault = "The public take is invalid: %s" % str(checked.get("reason", "invalid packet"))
		return false
	_low = low
	player = Gallery.new()
	add_child(player)
	player.visible = false
	if not player.open_stage(checked.packet, low, false):
		fault = player.note if not player.note.is_empty() else "The public take could not be opened."
		player.queue_free()
		player = null
		return false
	player.visible = false
	set_process(true)
	return true

func _process(delta: float) -> void:
	if is_instance_valid(player):
		player.advance(delta)

func stop() -> void:
	set_process(false)
	if is_instance_valid(player):
		if is_instance_valid(player.theatre) and player.theatre.running:
			player.theatre.close_set()
		player.queue_free()
	player = null

func hold(value: bool) -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.theatre):
		fault = "No public take is active."
		return
	player.held = value
	player.queue_redraw()

func turn() -> void:
	if not is_instance_valid(player):
		fault = "No public take is active."
		return
	if not player.direct("camera"):
		fault = "The screening camera could not turn."
	else:
		fault = ""

func restart() -> void:
	if not is_instance_valid(player):
		fault = "No public take is active."
		return
	player.restart()
	fault = player.note

func picture() -> Texture2D:
	if not is_instance_valid(player) or not is_instance_valid(player.theatre):
		return null
	return player.theatre.program.get_texture()

func status() -> String:
	if not is_instance_valid(player):
		return "Fault" if not fault.is_empty() else "Stopped"
	if player.stopped:
		return "Stopped"
	if player.held:
		return "Paused"
	if player.ended():
		return "Complete"
	return "Playing"

func ended() -> bool:
	return is_instance_valid(player) and player.ended()
