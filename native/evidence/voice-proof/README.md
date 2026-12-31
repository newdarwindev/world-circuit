# Voice intent proof

All speech fixtures were generated locally with macOS `say` and converted with `afconvert` to mono 16 kHz PCM16 WAV. The silence fixture was generated as zero PCM in Python. No microphone, user recording, network recognizer, or personal speech was used. Runtime recognition is local via Vosk 0.3.44 and the official small English model; model archive SHA-256 is recorded in `results.json` and `native/partners/voice/model/SHA256SUMS`.

Run the repeatable checks from `the repository root`:

```sh
native/partners/voice/.venv/bin/python -B \
  native/evidence/voice-proof/verify.py
```

Observed: 20 accepted command fixtures (all 20 allowlisted intents, including `show-page`, `write`, `show-screen`, and `beads`) and six safe rejections. Rejections include unknown speech, two commands in one utterance, a fragment, silence, and two versions of `apply amber` without a clear leading pause. The same `apply amber` phrase with 250 ms leading silence was accepted. That indicates useful onset sensitivity for this short phrase; include a small pre-roll in an explicitly user-started capture and verify with the target microphone before relying on it. The four JSONL checks returned exactly one object each, with the expected accept/reject results.

`results.json` contains every fixture transcript, match, command, confidence, and the warmed JSONL outcomes. Six rejected WAVs are expected in this test set, including the two no-pause `apply amber` variants; all unknown, multi-command, fragment, and silent inputs returned `command:null`.
