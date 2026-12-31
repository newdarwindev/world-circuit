extends SceneTree

const Speech = preload("res://floor/speech.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run()

func check(name: String, passed: bool) -> void:
	if not passed: failures.append(name)
	print(("PASS " if passed else "FAIL ") + name)

func fixture(rate: int, channels: int, bits: int, pulse: bool = true) -> PackedByteArray:
	var frames := rate
	var bytes_per := bits / 8
	var out := PackedByteArray()
	out.resize(frames * channels * bytes_per)
	for frame in frames:
		var active := pulse and frame >= int(rate * 0.35) and frame < int(rate * 0.65)
		var base_amp := sin(TAU * 220.0 * float(frame) / float(rate)) * 0.55 if active else 0.0
		for channel in channels:
			var amp := base_amp if channel == 0 else (0.0 if channels > 1 else base_amp)
			var at := (frame * channels + channel) * bytes_per
			if bits == 8:
				out[at] = clampi(roundi(128.0 + amp * 127.0), 0, 255)
			else:
				var limit := 1 << (bits - 1)
				var value := clampi(roundi(amp * float(limit - 1)), -limit, limit - 1)
				if value < 0: value += 1 << bits
				for byte_i in bytes_per:
					out[at + byte_i] = (value >> (byte_i * 8)) & 0xff
	return out

func _run() -> void:
	var speech: Node = Speech.new()
	root.add_child(speech)
	var minimum_pulse := 1.0
	var maximum_quiet := 0.0
	var maximum_silence := 0.0
	check("speech remains disabled and muted by default", not speech.snapshot().enabled and speech.snapshot().muted)
	check("meter returns empty without live playback", speech.mouth_cue().is_empty())
	check("existing say API remains disabled without opt-in", not speech.say("lion", "Synthetic no-playback fixture.", true))

	for rate in [8000, 16000, 22050, 48000]:
		for channels in [1, 2]:
			for bits in [8, 16, 24, 32]:
				var pcm := fixture(rate, channels, bits, true)
				var loaded: bool = speech.call("_meter_from_pcm", pcm, rate, channels, bits, "lion")
				var silent := float(speech.call("_meter_amount", 0.10))
				var pulse := float(speech.call("_meter_amount", 0.50))
				var quiet := float(speech.call("_meter_amount", 0.90))
				minimum_pulse = minf(minimum_pulse, pulse)
				maximum_silence = maxf(maximum_silence, silent)
				maximum_quiet = maxf(maximum_quiet, quiet)
				check("PCM pulse/quiet envelope %d Hz %d ch %d-bit" % [rate, channels, bits], loaded and silent < 0.01 and pulse > 0.65 and quiet < 0.01)
	print("METER_METRICS combinations=32 pulse_min=%.3f quiet_max=%.3f silence_max=%.3f" % [minimum_pulse, maximum_quiet, maximum_silence])

	var silence := fixture(16000, 2, 16, false)
	check("zero/silence produces zero mouth amount", speech.call("_meter_from_pcm", silence, 16000, 2, 16, "eagle") and float(speech.call("_meter_amount", 0.5)) == 0.0)
	check("malformed PCM is rejected", not speech.call("_meter_from_pcm", PackedByteArray([0, 1, 2]), 16000, 2, 16, "lion"))
	check("invalid sample rate is rejected", not speech.call("_meter_from_pcm", silence, 0, 2, 16, "lion"))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = true
	stream.data = fixture(22050, 2, 16, true)
	check("actual WAV metadata supplies stereo envelope", speech.call("_set_meter_from_wav", "fox", stream) and int(speech.get("_meter_rate")) == 22050 and str(speech.get("_meter_actor")) == "fox")
	check("stereo side signal is measured", float(speech.call("_meter_amount", 0.5)) > 0.65)

	check("private meter state is temporary", int(speech.get("_meter").size()) > 0)
	speech.stop()
	check("stop clears all energy and actor data", speech.get("_meter").is_empty() and str(speech.get("_meter_actor")).is_empty())
	speech.call("_meter_from_pcm", fixture(16000, 1, 16, true), 16000, 1, 16, "lion")
	speech.set_output_muted(true)
	check("mute clears meter immediately", speech.get("_meter").is_empty() and speech.mouth_cue().is_empty())
	speech.call("_meter_from_pcm", silence, 16000, 2, 16, "eagle")
	speech.call("_clear_meter")
	check("utterance change clears prior energy", speech.get("_meter").is_empty() and str(speech.get("_meter_actor")).is_empty())
	speech.call("_meter_from_pcm", fixture(16000, 1, 16, true), 16000, 1, 16, "lion")
	speech.call("_clear_meter")
	check("completion clears retained energy", speech.get("_meter").is_empty() and int(speech.get("_meter_rate")) == 0)
	check("no player means no mouth cue after fixture processing", speech.mouth_cue().is_empty())
	speech.queue_free()
	if failures.is_empty():
		print("SPEECH_LEVEL_QA_OK")
		quit(0)
	else:
		print("SPEECH_LEVEL_QA_FAILED " + JSON.stringify(failures))
		quit(1)
