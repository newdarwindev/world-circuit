# Local character speech

`native/project/floor/speech.gd` provides local character speech for fictional
scenes and reviewed interview playback. Add the Node to a scene, then opt in
with `set_enabled(true)`. Audio stays muted by default; set
`set_output_muted(false)` only when the player explicitly enables character
audio. Captions remain the caller's responsibility and work without a speech
backend.

```gdscript
var speech := preload("res://floor/speech.gd").new()
add_child(speech)
speech.set_enabled(true)
speech.say("lion", "Welcome to the fictional meeting.")
speech.say("eagle", reviewed_line, true)
speech.stop()
```

`say(actor, line, private=false)` queues at most eight lines and suppresses
consecutive duplicates. Cast members map to distinct local macOS `say` or
Linux `espeak` voices. Synthesis input goes to the local process through stdin;
the line is not placed in process arguments or `snapshot()`. On macOS, `say`
writes an AIFF file; `afconvert` makes a temporary WAV for Godot's
`AudioStreamPlayer`. On Linux, `espeak` writes the temporary WAV directly.
Temporary audio is removed after import or cancellation. No transcript or audio
is saved as a replay, log or user setting.

To check the adapter with synthetic text while preventing sound output:

```sh
"${WC_GODOT:-godot}" --headless --audio-driver Dummy --path native/project -s res://qa/speech_check.gd
```

The check keeps synthesis file only, verifies that no text appears in the
observable snapshot, and confirms zero calls to audio playback.
