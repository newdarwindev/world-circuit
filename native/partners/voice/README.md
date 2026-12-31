# Offline voice intent adapter

This adapter uses Vosk 0.3.44 and the official `vosk-model-small-en-us-0.15` English model. It accepts only mono, signed PCM16, 16 kHz WAV files up to five seconds. It emits one JSON object per WAV. It has no microphone, network, or arbitrary-command interface. Callers must obtain speech only after their own explicit user action.

Single input:

```sh
native/partners/voice/.venv/bin/python \
  native/partners/voice/voice_intent.py path/to/16khz-mono-pcm16.wav
```

Warm JSONL mode (one `{"wav":"..."}` object per line on stdin):

```sh
native/partners/voice/.venv/bin/python \
  native/partners/voice/voice_intent.py --serve
```

The allowlist is a bounded English grammar with a minimum average word confidence of 0.76. It supports a small alias family for the commands below and category-then-target turns (`show`, followed by `target deck`, for example). Results contain `action` and `target` fields; the legacy `command` field is retained as `action:target`.

- `show deck` → `action=show, target=deck`; `close feed A` → `action=close, target=feed-a`
- `pass the deck` → `action=hand-over, target=deck`; `wave` → `action=gesture, target=wave`
- `apply amber` → `action=apply, target=amber`; `discard draft` → `action=discard, target=draft`
- `restore blue` → `action=restore, target=blue`; `next cue` → `action=cue, target=next`
- `pause` / `resume` / `stop rehearsal` → `action=transport` with the matching target
- `show paper`, `write a note`, `show screen`, and `count beads` map to `show/paper`, `write/note`, `show/screen`, and `count/beads`

Unknown, multi-phrase, low-confidence, or silent speech returns `match:false` and `command:null`. Transcripts are bounded to 120 characters. Model and Python dependencies are local to this directory. Vosk and the small English model are Apache-2.0; see `LICENSES.md` and the upstream model catalog.

The Godot `floor/voice.gd` node is opt-in and starts microphone capture only after `start()` or `capture(mode, true)`. Use `capture("hold", true)` while the hold control is down and `capture("hold", false)` on release; `start()` opens the four-second timed window. Call `set_suppressed(true)` during animal playback. Captured frames are resampled from `AudioServer.get_mix_rate()` to the adapter's 16 kHz PCM format. The node creates and removes its capture bus at runtime and stores bounded WAV captures temporarily under the operating system temp directory, deleting each file after local recognition.

The checked-in project keeps `audio/driver/enable_input=false`. On macOS, open `native/launch/Voice.command` to opt in for one game session. It creates a temporary project overlay, enables input only in that copy, and removes it when the game exits. The ordinary `Play.command` launch keeps voice input disabled. This capture path has not been exercised with a real microphone.
