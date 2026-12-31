extends SceneTree

const VOICE_SCRIPT := "res://floor/voice.gd"
const PYTHON := "res://../partners/voice/.venv/bin/python"
const ADAPTER := "res://../partners/voice/voice_intent.py"
var checks: Array = []
var failures: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://../../out/voice")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var wav_silence := out_dir.path_join("synthetic-silence.wav")
	var wav_tone := out_dir.path_join("synthetic-tone.wav")
	var wav_ambiguous := out_dir.path_join("synthetic-two-commands.wav")
	var wav_resampled := out_dir.path_join("synthetic-resampled.wav")
	_write_wav(wav_silence, 0.8, false)
	_write_wav(wav_tone, 1.1, true)
	var speech_code := OS.execute("/usr/bin/say", ["-o", out_dir.path_join("synthetic-two-commands.aiff"), "show deck and pause"], [], true)
	var convert_code := OS.execute("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", out_dir.path_join("synthetic-two-commands.aiff"), wav_ambiguous], [], true) if speech_code == 0 else -1
	_check(FileAccess.file_exists(wav_silence) and FileAccess.file_exists(wav_tone) and convert_code == 0, "synthetic_pcm_wav_inputs_written")
	var script: Script = load(VOICE_SCRIPT)
	var voice: Node = script.new()
	root.add_child(voice)
	var frames := PackedVector2Array()
	for i in 48000:
		var value := sin(TAU * 233.0 * float(i) / 48000.0) * 0.2
		frames.append(Vector2(value, value))
	voice.call("_append_resampled", frames, 48000)
	var converted_bytes: int = voice.get("_pcm").size()
	var converted_ok: bool = voice.call("_write_wav", wav_resampled)
	_check(converted_bytes == 32000 and converted_ok, "48khz_input_resampled_to_16khz_pcm")
	voice.call("_reset_resampler")
	voice.set("_pcm", PackedByteArray())
	for chunk in 10:
		var chunk_frames := PackedVector2Array()
		for i in 4410:
			var sample_index := chunk * 4410 + i
			var value := sin(TAU * 233.0 * float(sample_index) / 44100.0) * 0.2
			chunk_frames.append(Vector2(value, value))
		voice.call("_append_resampled", chunk_frames, 44100)
	_check(voice.get("_pcm").size() == 32000, "chunked_44_1khz_input_resampled_to_16khz_pcm")
	voice.set("_pcm", PackedByteArray())
	voice.call("_reset_resampler")
	_check(FileAccess.file_exists(wav_resampled), "resampled_wav_written")

	# One invocation loads the local Vosk model once, then handles multiple inputs.
	var output: Array = []
	var exit_code := OS.execute(ProjectSettings.globalize_path(PYTHON), [ProjectSettings.globalize_path(ADAPTER), wav_silence, wav_tone, wav_ambiguous, wav_resampled], output, true)
	var rows: Array = []
	if not output.is_empty():
		for line in str(output[0]).split("\n", false):
			var parsed: Variant = JSON.parse_string(line)
			if parsed is Dictionary:
				rows.append(parsed)
	_check(exit_code == 0 and rows.size() == 4, "model_warmup_handles_four_wavs")
	if rows.size() == 4:
		_check(not bool(rows[0].get("match", true)) and rows[0].get("command") == null, "silence_is_rejected")
		_check(not bool(rows[1].get("match", true)) and rows[1].get("command") == null, "unknown_tone_is_rejected")
		_check(not bool(rows[2].get("match", true)) and rows[2].get("command") == null, "two_command_speech_is_rejected")
		_check(not bool(rows[3].get("match", true)) and rows[3].get("command") == null, "resampled_wav_is_valid_and_unknown")
		_check(rows[0].get("transcript", "").length() <= 120 and rows[1].get("transcript", "").length() <= 120 and rows[2].get("transcript", "").length() <= 120 and rows[3].get("transcript", "").length() <= 120, "transcripts_are_bounded")

	var emitted: Array = []
	voice.command.connect(func(action: String, target: String): emitted.append([action, target]))
	_check(voice.snapshot().state == "off", "capture_is_off_by_default")
	voice.set_focus(1, "right screen", false)
	voice.call("_dispatch", "show", "", "show screen")
	_check(emitted.size() == 1 and emitted[0] == ["show", "right screen"], "focused_device_resolves_target")
	voice.set_focus(1, "right screen", true)
	voice.call("_dispatch", "apply", "amber", "apply amber")
	_check(voice.snapshot().state == "confirming" and emitted.size() == 1, "scored_action_waits_for_confirmation")
	voice.confirm(false)
	_check(emitted.size() == 1 and voice.snapshot().state == "idle", "rejected_confirmation_does_not_dispatch")
	voice.call("_dispatch", "discard", "draft", "discard draft")
	voice.confirm(true)
	_check(emitted.size() == 2 and emitted[1] == ["discard", "draft"], "confirmed_scored_action_dispatches")
	voice.call("_handle_payload", {"match":true, "action":"category", "target":"show", "transcript":"show"})
	_check(voice.snapshot().state == "awaiting_target", "category_opens_target_turn")
	voice.call("_handle_payload", {"match":true, "action":"target", "target":"deck", "transcript":"target deck"})
	_check(emitted.size() == 3 and emitted[2] == ["show", "deck"], "category_then_target_resolves")

	var recovery_order: Array = []
	voice.recovery.connect(func(stage: String, _options: Array, _transcript: String): recovery_order.append(stage))
	voice.call("_reject", "ambiguous-speech", "show deck and pause")
	voice.step(1.4)
	voice.step(1.4)
	_check(recovery_order == ["buttons", "palette", "repeat"], "ambiguous_command_recovery_order")
	voice.set_suppressed(true)
	_check(voice.snapshot().suppressed, "host_playback_suppression_flag")
	voice.set("_state", "processing")
	voice.set_suppressed(true)
	voice.set_suppressed(false)
	_check(voice.get("_capture_suppressed"), "playback_suppression_latches_during_recognition")

	var report := {"schema":"world-circuit-voice-offline/1", "checks":checks, "failures":failures,
		"adapter_exit":exit_code, "model_inputs":rows.size(), "hardware_microphone_used":false, "audio_driver":"Dummy", "speech_fixture":"local synthetic TTS"}
	var report_file := FileAccess.open(out_dir.path_join("voice-offline.json"), FileAccess.WRITE)
	if report_file != null:
		report_file.store_string(JSON.stringify(report, "  ") + "\n")
		report_file.close()
	print(JSON.stringify(report))
	voice.queue_free()
	quit(0 if failures.is_empty() else 1)


func _check(ok: bool, name: String) -> void:
	checks.append({"name":name, "ok":ok})
	if not ok:
		failures.append(name)
		push_error("voice check failed: " + name)


func _write_wav(path: String, seconds: float, tone: bool) -> void:
	var count := int(16000.0 * seconds)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var sample := int(sin(TAU * 233.0 * float(i) / 16000.0) * 4200.0) if tone else 0
		pcm[i * 2] = sample & 0xff
		pcm[i * 2 + 1] = (sample >> 8) & 0xff
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + pcm.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(16000)
	file.store_32(32000)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(pcm.size())
	file.store_buffer(pcm)
	file.close()
