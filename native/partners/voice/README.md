# Offline voice intent adapter

This adapter uses Vosk 0.3.44 and the official `vosk-model-small-en-us-0.15` English model. It accepts only mono, signed PCM16, 16 kHz WAV files up to five seconds. It emits one JSON object per WAV. It has no microphone, network, shell, or arbitrary-command interface. Callers must obtain speech only after their own explicit user action.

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

The allowlist is exact phrase matching with a minimum average word confidence of 0.76:

- `start meeting` → `start-meeting`; `show deck` → `show-deck`; `show mail` → `show-mail`
- `close feed A` → `close-a`; `close feed B` → `close-b`; `switch board` → `switch-board`
- `pass the deck` → `hand-over`; `wave` → `wave`; `bow` → `bow`
- `apply amber` → `apply-18`; `discard draft` → `discard-19`; `restore blue` → `restore-17`
- `next cue` → `next`; `pause` → `pause`; `resume` → `resume`; `stop rehearsal` → `stop`
- `show paper` → `show-page`; `write a note` → `write`; `show screen` → `show-screen`; `count beads` → `beads`

Unknown, multi-phrase, low-confidence, or silent speech returns `match:false` and `command:null`. Transcripts are bounded to 120 characters. Model and Python dependencies are local to this directory. Vosk and the small English model are Apache-2.0; see `LICENSES.md` and the upstream model catalog.
