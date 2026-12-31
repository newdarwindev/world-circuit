extends Node
## Local character speech. Text stays in memory and crosses process stdin only.

const MAX_LINE_CHARS := 6000
const MAX_QUEUE := 8
const METER_WINDOW_MS := 25
const METER_GATE := 0.008
const METER_FULL := 0.19
const CAST_VOICES := {
	"lion":"Samantha", "eagle":"Daniel", "bear":"Ralph", "owl":"Albert",
	"fox":"Fred", "cat":"Karen", "tiger":"Moira", "wolf":"Tessa",
	"bat":"Daniel", "frog":"Karen", "panda":"Samantha", "leopard":"Fred",
	"otter":"Moira", "beetle":"Albert", "ganesha":"Ralph"
}
const ESPEAK_VOICES := {
	"lion":"en-us+m2", "eagle":"en-gb+f3", "bear":"en-us+m1", "owl":"en-gb+m2",
	"fox":"en-us+m3", "cat":"en-gb+f2", "tiger":"en-ie+m2", "wolf":"en-za+m2",
	"bat":"en-gb+m3", "frog":"en-us+f3", "panda":"en-us+f2", "leopard":"en-us+m4",
	"otter":"en-gb+f3", "beetle":"en-us+m2", "ganesha":"en-us+m1"
}

var enabled := false
var output_muted := true
var speaking: bool:
	get: return _busy or (_player != null and is_instance_valid(_player) and _player.playing)

var _queue: Array[Dictionary] = []
var _busy := false
var _pid := -1
var _pipe: FileAccess
var _stderr: FileAccess
var _player: AudioStreamPlayer
var _root := ""
var _aiff := ""
var _wav := ""
var _actor := ""
var _private := false
var _current_key := ""
var _last_key := ""
var _generated := 0
var _played := 0
var _last_status := "muted"
var _backend := "unavailable"
var _fallback_voice := false
var _meter := PackedFloat32Array()
var _meter_actor := ""
var _meter_rate := 0
var _meter_bin_frames := 0
var _meter_duration := 0.0

func _ready() -> void:
	set_process(true)

## Queue one line for a cast actor. Private text is never exposed by snapshot.
func say(actor: String, line: String, private: bool = false) -> bool:
	if not enabled or line.is_empty() or line.length() > MAX_LINE_CHARS:
		return false
	var name := actor.strip_edges().to_lower()
	if name.is_empty(): name = "lion"
	var key := "%s:%s" % [name, line.sha256_text()]
	if key == _last_key or key == _current_key:
		return false
	if _queue.size() >= MAX_QUEUE:
		return false
	_queue.append({"actor":name, "line":line, "private":private, "key":key})
	_last_key = key
	_last_status = "queued"
	_start_next()
	return true

func stop() -> void:
	_queue.clear()
	_last_key = ""
	if _player != null and is_instance_valid(_player):
		_player.stop()
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_cleanup_current()
	_clear_meter()
	_last_status = "stopped"

func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		stop()
		_last_status = "muted"
	else:
		_last_status = "enabled"
		_start_next()

## Leave true in unattended builds and all local QA. Speech then generates a
## transient local audio file and imports it without sending audio to a device.
func set_output_muted(muted: bool) -> void:
	output_muted = muted
	if muted and _player != null and is_instance_valid(_player):
		_player.stop()
	if muted: _clear_meter()

## Return only live amplitude metadata. No line text or retained transcript is
## exposed by the animation hook.
func mouth_cue() -> Dictionary:
	if output_muted or _player == null or not is_instance_valid(_player) or not _player.playing:
		return {}
	if _meter.is_empty() or _meter_actor.is_empty() or _meter_duration <= 0.0:
		return {}
	var stream: AudioStream = _player.stream
	var duration := stream.get_length()
	if duration <= 0.0: return {}
	var progress := clampf(_player.get_playback_position() / duration, 0.0, 1.0)
	return {"actor":_meter_actor, "amount":_meter_amount(progress), "progress":progress}

func snapshot() -> Dictionary:
	return {
		"enabled":enabled, "speaking":speaking, "muted":output_muted,
		"queued":_queue.size(), "backend":_backend, "status":_last_status,
		"generated":_generated, "played":_played, "private_active":_private
	}

func _process(_dt: float) -> void:
	if _busy and _pid > 0 and not OS.is_process_running(_pid):
		_pid = -1
		_close_pipe()
		_finish_synthesis()
	if not _busy:
		if _player != null and is_instance_valid(_player) and not _player.playing:
			_player.queue_free()
			_player = null
			_clear_meter()
		_start_next()

func _start_next() -> void:
	if not enabled or _busy or not _queue.is_empty() and _player != null and is_instance_valid(_player) and _player.playing:
		return
	if _queue.is_empty(): return
	_clear_meter()
	var item: Dictionary = _queue.pop_front()
	_actor = str(item.actor)
	_private = bool(item.private)
	_current_key = str(item.key)
	var line: String = item.line
	if not _prepare_paths():
		_finish_item(false)
		return
	var args: PackedStringArray = []
	var executable := ""
	if OS.get_name() == "macOS":
		executable = "/usr/bin/say"
		var voice: String = CAST_VOICES.get(_actor, "Samantha")
		args = PackedStringArray(["-f", "/dev/stdin", "-o", _aiff, "-v", voice])
		_backend = "macOS-say"
	elif OS.get_name() == "Linux":
		executable = "/usr/bin/espeak-ng" if FileAccess.file_exists("/usr/bin/espeak-ng") else "/usr/bin/espeak"
		var voice: String = ESPEAK_VOICES.get(_actor, "en-us+m2")
		args = PackedStringArray(["--stdin", "-w", _wav, "-v", voice])
		_backend = "espeak"
	else:
		_backend = "unavailable"
		_finish_item(false)
		return
	if executable.is_empty() or not FileAccess.file_exists(executable):
		_backend = "unavailable"
		_finish_item(false)
		return
	var child := OS.execute_with_pipe(executable, args, false)
	if child.is_empty() or not child.has("stdio"):
		_finish_item(false)
		return
	_pid = int(child.pid)
	_pipe = child.stdio
	_stderr = child.stderr
	_busy = true
	_pipe.store_buffer(line.to_utf8_buffer())
	_pipe.close()
	_pipe = null
	_last_status = "synthesizing"

func _prepare_paths() -> bool:
	_root = OS.get_temp_dir().path_join("wc-speech-%d-%d" % [OS.get_process_id(), get_instance_id()])
	if not DirAccess.dir_exists_absolute(_root) and DirAccess.make_dir_recursive_absolute(_root) != OK:
		_last_status = "temporary-audio-unavailable"
		return false
	var nonce := str(Time.get_ticks_usec())
	_aiff = _root.path_join("line-%s.aiff" % nonce)
	_wav = _root.path_join("line-%s.wav" % nonce)
	return true

func _finish_synthesis() -> void:
	var audio_path := _wav
	var success := false
	if OS.get_name() == "macOS" and FileAccess.file_exists(_aiff):
		var conversion_output: Array = []
		var code := OS.execute("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@22050", "-c", "1", _aiff, _wav], conversion_output, true)
		if code == 0 and FileAccess.file_exists(_wav): success = true
	elif OS.get_name() == "Linux" and FileAccess.file_exists(_wav):
		success = true
	if success:
		var stream := AudioStreamWAV.load_from_file(audio_path)
		if stream != null:
			_generated += 1
			_last_status = "ready-muted" if output_muted else "playing"
			if not output_muted:
				_set_meter_from_wav(_actor, stream)
				if _player != null and is_instance_valid(_player): _player.queue_free()
				_player = AudioStreamPlayer.new()
				_player.name = "LocalCharacterSpeech"
				_player.stream = stream
				add_child(_player)
				_player.play()
				_played += 1
		else:
			_last_status = "audio-import-failed"
			_clear_meter()
	else:
		_last_status = "speech-unavailable"
	_cleanup_files()
	_finish_item(success)

func _finish_item(success: bool) -> void:
	_busy = false
	_pid = -1
	_private = false
	_current_key = ""
	if not success:
		_cleanup_files()
		_clear_meter()
	_start_next()

func _close_pipe() -> void:
	if _pipe != null:
		_pipe.close()
	_pipe = null
	if _stderr != null:
		_stderr.close()
	_stderr = null

func _cleanup_current() -> void:
	_close_pipe()
	_cleanup_files()
	_busy = false
	_pid = -1
	_private = false
	_current_key = ""

func _cleanup_files() -> void:
	for path in [_aiff, _wav]:
		if not path.is_empty() and FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if not _root.is_empty() and DirAccess.dir_exists_absolute(_root):
		DirAccess.remove_absolute(_root)
	_aiff = ""
	_wav = ""
	_root = ""

func _set_meter_from_wav(actor: String, stream: AudioStreamWAV) -> bool:
	if stream == null:
		_clear_meter()
		return false
	var bits := 8 if stream.format == AudioStreamWAV.FORMAT_8_BITS else (16 if stream.format == AudioStreamWAV.FORMAT_16_BITS else 0)
	if bits == 0:
		_clear_meter()
		return false
	return _meter_from_pcm(stream.data, stream.mix_rate, 2 if stream.stereo else 1, bits, actor)

## Build short RMS bins from uncompressed little-endian PCM, including every
## channel. This consumes audio bytes in memory and persists nothing.
func _meter_from_pcm(pcm: PackedByteArray, sample_rate: int, channels: int, bits: int, actor: String) -> bool:
	_clear_meter()
	if sample_rate <= 0 or channels <= 0 or bits not in [8, 16, 24, 32]: return false
	var bytes_per_sample := bits / 8
	var frame_bytes := bytes_per_sample * channels
	if frame_bytes <= 0 or pcm.is_empty() or pcm.size() % frame_bytes != 0: return false
	var frames := pcm.size() / frame_bytes
	if frames <= 0: return false
	_meter_bin_frames = maxi(1, int(sample_rate * float(METER_WINDOW_MS) / 1000.0))
	var sum_square := 0.0
	var sample_count := 0
	for frame in frames:
		for channel in channels:
			var base := frame * frame_bytes + channel * bytes_per_sample
			var value := 0
			if bits == 8:
				value = int(pcm[base]) - 128
			else:
				for byte_i in bytes_per_sample:
					value |= int(pcm[base + byte_i]) << (byte_i * 8)
				if value & (1 << (bits - 1)):
					value -= 1 << bits
			var normalized := float(value) / float(1 << (bits - 1))
			sum_square += normalized * normalized
			sample_count += 1
		if (frame + 1) % _meter_bin_frames == 0 or frame == frames - 1:
			_meter.append(sqrt(sum_square / float(maxi(1, sample_count))))
			sum_square = 0.0
			sample_count = 0
	_meter_actor = actor
	_meter_rate = sample_rate
	_meter_duration = float(frames) / float(sample_rate)
	return true

func _meter_amount(progress: float) -> float:
	if _meter.is_empty() or _meter_duration <= 0.0: return 0.0
	var frame := clampf(progress, 0.0, 1.0) * _meter_duration * float(_meter_rate)
	var bin_position := frame / float(maxi(1, _meter_bin_frames))
	var left := clampi(int(floor(bin_position)), 0, _meter.size() - 1)
	var right := mini(left + 1, _meter.size() - 1)
	var weight := clampf(bin_position - float(left), 0.0, 1.0)
	var rms := lerpf(_meter[left], _meter[right], weight)
	return clampf((rms - METER_GATE) / (METER_FULL - METER_GATE), 0.0, 1.0)

func _clear_meter() -> void:
	_meter.clear()
	_meter_actor = ""
	_meter_rate = 0
	_meter_bin_frames = 0
	_meter_duration = 0.0
