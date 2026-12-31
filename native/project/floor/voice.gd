extends Node
## Explicitly activated, local-only English speech input. The host owns the
## visible controls and must call set_suppressed() during animal playback.

signal command(action: String, target: String)
signal recovery(stage: String, options: Array, transcript: String)
signal confirmation_required(action: String, target: String, transcript: String)
signal state_changed(state: String)

const SAMPLE_RATE := 16000
const MAX_SECONDS := 5.0
const MIN_SECONDS := 0.32
const SILENCE_SECONDS := 0.72
const TIMED_SECONDS := 4.0
const MIN_RMS := 0.006
const PYTHON := "res://../partners/voice/.venv/bin/python"
const ADAPTER := "res://../partners/voice/voice_intent.py"
const SCORED_ACTIONS := ["apply", "discard", "restore", "hand-over", "score", "award", "finish", "win"]
const RECOVERY_OPTIONS := ["show deck", "show board", "pause", "resume", "stop rehearsal"]

## With a room host all phrase, seat and confirmation decisions are centralized.
var routed_by_host := false
var _mode := "hold"
var _state := "off"
var _enabled := false
var _suppressed := false
var _capture_suppressed := false
var _focus_seat := 0
var _focus_device := ""
var _scored := false
var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _bus_name := ""
var _pcm := PackedByteArray()
var _resample_pending := PackedFloat32Array()
var _resample_position := 0.0
var _resample_rate := 0
var _elapsed := 0.0
var _quiet_elapsed := 0.0
var _worker := Thread.new()
var _worker_mutex := Mutex.new()
var _worker_done := false
var _worker_result: Dictionary = {}
var _recovery_clock := 0.0
var _recovery_stage := 0
var _pending_action := ""
var _pending_target := ""
var _pending_transcript := ""
var _target_category := ""
var _last_transcript := ""
var _last_error := ""


func _exit_tree() -> void:
	_stop_audio_capture()
	if _worker.is_started():
		_worker.wait_to_finish()


func capture(mode: String, enabled: bool) -> void:
	if mode not in ["hold", "timed"]:
		_last_error = "unsupported-capture-mode"
		return
	_mode = mode
	if not enabled:
		_enabled = false
		if _state == "listening":
			_finish_capture("released")
		return
	_enabled = true
	if not _suppressed and _state in ["off", "idle", "recovery", "awaiting_target"]:
		_begin_capture()


func start() -> void:
	capture("timed", true)


func stop() -> void:
	capture(_mode, false)


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	if _state == "listening":
		if _suppressed or not _enabled:
			_finish_capture("suppressed" if _suppressed else "released")
			return
		_elapsed += dt
		if _mode == "timed" and _elapsed >= TIMED_SECONDS:
			_enabled = false
			_finish_capture("window-expired")
			return
		_read_capture()
		if _elapsed >= MAX_SECONDS:
			_enabled = false
			_finish_capture("maximum-duration")
	elif _state == "processing":
		_poll_worker()
	elif _state == "recovery":
		_recovery_clock += dt
		if _recovery_clock >= 1.35 and _recovery_stage < 2:
			_recovery_stage += 1
			_recovery_clock = 0.0
			_emit_recovery()
	elif _state == "confirming":
		# Pending scored actions expire without execution.
		_recovery_clock += dt
		if _recovery_clock > 8.0:
			_clear_pending()
			_set_state("idle")


func confirm(yes: bool) -> void:
	if _state != "confirming":
		return
	if yes:
		command.emit(_pending_action, _pending_target)
	_clear_pending()
	_set_state("idle")


func set_focus(seat: int, device: String, scored: bool) -> void:
	_focus_seat = maxi(0, seat)
	_focus_device = device.strip_edges().to_lower().substr(0, 64)
	_scored = scored


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	if suppressed:
		if _state in ["listening", "processing"]:
			_capture_suppressed = true
		if _state == "listening":
			_enabled = false
			_finish_capture("suppressed")


func choose(action: String, target: String) -> void:
	var safe_action := action.strip_edges().to_lower().substr(0, 48)
	var safe_target := target.strip_edges().to_lower().substr(0, 64)
	if safe_action.is_empty() or _suppressed:
		return
	_dispatch(safe_action, safe_target, "button selection")


func repeat() -> void:
	_recovery_stage = 0
	_recovery_clock = 0.0
	_enabled = true
	_begin_capture()


func snapshot() -> Dictionary:
	return {
		"state": _state,
		"mode": _mode,
		"enabled": _enabled,
		"suppressed": _suppressed,
		"seat": _focus_seat,
		"device": _focus_device,
		"scored": _scored,
		"transcript": _last_transcript,
		"error": _last_error,
		"pending_action": _pending_action,
		"pending_target": _pending_target,
	}


func _begin_capture() -> void:
	if _suppressed or _state in ["listening", "processing", "confirming"]:
		return
	if not _start_audio_capture():
		_reject("microphone-unavailable", "")
		return
	_pcm.clear()
	_reset_resampler()
	_capture_suppressed = false
	_elapsed = 0.0
	_quiet_elapsed = 0.0
	_last_error = ""
	_set_state("listening")


func _start_audio_capture() -> bool:
	if _player != null and is_instance_valid(_player):
		return true
	var stream := AudioStreamMicrophone.new()
	_bus_name = "WorldCircuitVoiceInput_%s" % str(get_instance_id())
	AudioServer.add_bus()
	var bus_index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus_index, _bus_name)
	AudioServer.set_bus_volume_db(bus_index, -80.0)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus_index, _capture)
	_player = AudioStreamPlayer.new()
	_player.name = "VoiceCapture"
	_player.stream = stream
	_player.bus = _bus_name
	add_child(_player)
	_player.play()
	return true


func _read_capture() -> void:
	if _capture == null:
		return
	var frames: PackedVector2Array = _capture.get_buffer(_capture.get_frames_available())
	if frames.is_empty():
		return
	var mix_rate := AudioServer.get_mix_rate()
	if mix_rate <= 0:
		return
	var sum_square := 0.0
	for frame in frames:
		var mono := (frame.x + frame.y) * 0.5
		sum_square += mono * mono
	var rms := sqrt(sum_square / float(frames.size()))
	_append_resampled(frames, mix_rate)
	_quiet_elapsed = _quiet_elapsed + float(frames.size()) / float(mix_rate) if rms < MIN_RMS else 0.0
	if _elapsed >= MIN_SECONDS and _quiet_elapsed >= SILENCE_SECONDS:
		_enabled = false
		_finish_capture("silence")


func _reset_resampler() -> void:
	_resample_pending.clear()
	_resample_position = 0.0
	_resample_rate = 0


func _append_resampled(frames: PackedVector2Array, input_rate: int) -> void:
	if input_rate <= 0:
		return
	if _resample_rate != input_rate:
		_resample_pending.clear()
		_resample_position = 0.0
		_resample_rate = input_rate
	for frame in frames:
		_resample_pending.append((frame.x + frame.y) * 0.5)
	var source_step := float(input_rate) / float(SAMPLE_RATE)
	while _resample_position < float(_resample_pending.size() - 1):
		var left := int(floor(_resample_position))
		var right := mini(left + 1, _resample_pending.size() - 1)
		var fraction := _resample_position - float(left)
		var mono := lerpf(_resample_pending[left], _resample_pending[right], fraction)
		var sample := clampi(roundi(mono * 32767.0), -32768, 32767)
		_pcm.append(sample & 0xff)
		_pcm.append((sample >> 8) & 0xff)
		_resample_position += source_step
	var consumed := mini(int(floor(_resample_position)), _resample_pending.size())
	if consumed > 0:
		_resample_pending = _resample_pending.slice(consumed)
		_resample_position -= float(consumed)


func _finish_capture(_reason: String) -> void:
	_stop_audio_capture()
	if _state != "listening":
		return
	if _suppressed or _capture_suppressed:
		_capture_suppressed = false
		_set_state("idle")
		return
	if _pcm.size() < int(MIN_SECONDS * SAMPLE_RATE * 2):
		_reject("empty-or-too-short", "")
		return
	var temp_dir := OS.get_temp_dir().path_join("world-circuit-voice")
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var wav_path := temp_dir.path_join("capture-%s.wav" % str(Time.get_ticks_usec()))
	if not _write_wav(wav_path):
		_reject("wav-write-failed", "")
		return
	_set_state("processing")
	_worker_done = false
	_worker_result = {}
	if _worker.start(_recognize.bind(wav_path)) != OK:
		_remove_temp_capture(wav_path)
		_reject("worker-start-failed", "")


func _stop_audio_capture() -> void:
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.bus = "Master"
		_player.queue_free()
	_player = null
	_capture = null
	if not _bus_name.is_empty():
		var bus_index := AudioServer.get_bus_index(_bus_name)
		if bus_index >= 0:
			AudioServer.remove_bus(bus_index)
		_bus_name = ""


func _write_wav(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var data_size := _pcm.size()
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data_size)
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(SAMPLE_RATE)
	file.store_32(SAMPLE_RATE * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data_size)
	file.store_buffer(_pcm)
	file.close()
	return true


func _recognize(wav_path: String) -> void:
	var output: Array = []
	var python_path := ProjectSettings.globalize_path(PYTHON)
	var adapter_path := ProjectSettings.globalize_path(ADAPTER)
	var exit_code := OS.execute(python_path, [adapter_path, wav_path], output, true)
	var payload: Dictionary = {}
	if exit_code == 0 and not output.is_empty():
		var parsed: Variant = JSON.parse_string(str(output[0]).strip_edges())
		if parsed is Dictionary:
			payload = parsed
	if payload.is_empty():
		payload = {"match": false, "error": "recognizer-failed" if exit_code != 0 else "invalid-result"}
	_worker_mutex.lock()
	_worker_result = payload
	_worker_done = true
	_worker_mutex.unlock()
	_remove_temp_capture(wav_path)


func _remove_temp_capture(wav_path: String) -> void:
	DirAccess.remove_absolute(wav_path)
	var temp_dir := wav_path.get_base_dir()
	if DirAccess.get_files_at(temp_dir).is_empty():
		DirAccess.remove_absolute(temp_dir)


func _poll_worker() -> void:
	_worker_mutex.lock()
	var done := _worker_done
	var payload: Dictionary = _worker_result.duplicate(true)
	_worker_mutex.unlock()
	if not done:
		return
	_worker.wait_to_finish()
	_worker_done = false
	if _suppressed or _capture_suppressed:
		_capture_suppressed = false
		_set_state("idle")
		return
	_handle_payload(payload)


func _handle_payload(payload: Dictionary) -> void:
	_last_transcript = str(payload.get("transcript", "")).substr(0, 120)
	_last_error = str(payload.get("error", ""))
	if not bool(payload.get("match", false)):
		_reject(_last_error if not _last_error.is_empty() else "unrecognized", _last_transcript)
		return
	var action := str(payload.get("action", ""))
	var target := str(payload.get("target", ""))
	if routed_by_host:
		_dispatch(action, target, _last_transcript)
		return
	if action == "category":
		_target_category = target
		_set_state("awaiting_target")
		recovery.emit("target", _targets_for(target), _last_transcript)
		return
	if action == "target":
		if _target_category.is_empty() or not _target_allowed(_target_category, target):
			_reject("target-does-not-fit-category", _last_transcript)
			return
		action = _target_category
		_target_category = ""
	_dispatch(action, target, _last_transcript)


func _dispatch(action: String, target: String, transcript: String) -> void:
	if action.is_empty() or action.length() > 48 or target.length() > 64:
		_reject("invalid-command", transcript)
		return
	if routed_by_host:
		_set_state("idle")
		command.emit(action, target)
		return
	var resolved := target
	if resolved.is_empty():
		resolved = _focus_device
	if _scored and action in SCORED_ACTIONS:
		_pending_action = action
		_pending_target = resolved
		_pending_transcript = transcript
		_recovery_clock = 0.0
		_set_state("confirming")
		confirmation_required.emit(action, resolved, transcript)
		return
	command.emit(action, resolved)
	_set_state("idle")


func _targets_for(category: String) -> Array:
	match category:
		"show": return ["deck", "mail", "paper", "screen", "left-screen", "right-screen", "board", "lion", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "eagle", "owl", "ganesha"]
		"close": return ["feed-a", "feed-b", "screen-a", "screen-b", "left-screen", "right-screen"]
		"switch": return ["board"]
		"gesture": return ["wave", "bow"]
		"apply", "restore": return ["amber", "blue"]
		"discard": return ["draft"]
		"cue": return ["next"]
		"transport": return ["pause", "resume", "stop"]
		"count": return ["beads"]
	return []


func _target_allowed(category: String, target: String) -> bool:
	return target in _targets_for(category)


func _reject(reason: String, transcript: String) -> void:
	_last_error = reason.substr(0, 96)
	_last_transcript = transcript.substr(0, 120)
	_stop_audio_capture()
	_recovery_stage = 0
	_recovery_clock = 0.0
	_set_state("recovery")
	_emit_recovery()


func _emit_recovery() -> void:
	var stage := "buttons" if _recovery_stage == 0 else "palette" if _recovery_stage == 1 else "repeat"
	recovery.emit(stage, RECOVERY_OPTIONS if _recovery_stage < 2 else [], _last_transcript)


func _clear_pending() -> void:
	_pending_action = ""
	_pending_target = ""
	_pending_transcript = ""
	_recovery_clock = 0.0


func _set_state(value: String) -> void:
	_state = value
	state_changed.emit(value)
