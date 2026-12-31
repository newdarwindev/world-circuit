# Studio headless QA

`run_studio.py` runs a fixed allowlist of Godot checks. It always launches Godot with `--headless --audio-driver Dummy`, gives each run a temporary project shadow and isolated user-data name, and writes a JSON report under ignored `out/studio-qa/`.

```sh
python3 native/qa/run_studio.py --suite core
python3 native/qa/run_studio.py --suite logic
python3 native/qa/run_studio.py --suite full
python3 native/qa/run_studio.py --list
```

Set `WC_GODOT` to select a maintained Godot executable. Otherwise the runner checks `godot` on `PATH`, then its local app fallback. `--test NAME` selects one allowlisted check; repeated `--test` options select several. The runner fails a check on a nonzero exit, missing pass marker, Godot `ERROR`/`SCRIPT ERROR`, RID or resource leaks, launch failure, or timeout.

## Allowlisted checks

`core` runs synthetic interview playback, take-reader schema/checksum, shift-board model, Zoo Shift contest state, and proposal desk checks.

`logic` runs printed itinerary card state, line-card layout, synthetic interview-duet state transitions, deterministic line acting across the cast, two-character gesture/contact smoke, silent insert player, voice routing and named voice targets, synthetic PCM speech-level metering, the local synthetic Gnus challenge, deterministic Zoo Shift replay, public packet validation, late joins and interrupted take files, Duel slips, both partner-room palettes, camera-comparison panels with in-memory textures, Director Cut state transitions, and proposal-only partner behavior.

`full` combines both tiers. The cards check uses a small geometry host instead of constructing the full stage kit, which creates unparented camera and light nodes before setup. This keeps the isolated check's cleanup bounded and avoids renderer RID leaks.

The logic tier also runs `game-pads` for synthetic controller routing and key-edge deduplication, `director-lens` for numerical framing across the three Director angles, and `panda-grip` for two-LOD tablet wrist alignment and repeated-seek stability. Each runs as a headless SceneTree check with the Dummy audio driver; none opens a window, captures a viewport, or plays audio. To run just these new cases:

```sh
python3 native/qa/run_studio.py \
  --test game-pads --test director-lens --test panda-grip
```

## Exclusions

The allowlist does not run `speech_check.gd` or `voice_offline.gd`: the former starts host TTS executables and the latter synthesizes and converts audio. `speech_level.gd` uses generated in-memory PCM/WAV fixtures only; it never plays audio or captures a microphone. `gnus_challenge.gd` writes a synthetic reviewed-excerpt fixture into the isolated run tree and exercises the local offline service. It does not use the owner's default excerpts or send mail; that check requires the pinned local Emacs/Gnus dependency and the checked-in vendor capsule. It excludes `private_room.gd` because it reads the owner's local roleplay and mail library. `meeting_lab.gd` and its derived booth/shift/paired-input/workshop checks reject the headless display server or exercise a rendered browser seat. Browser/network/bridge checks (`partner_feed`, `projection_room`, `pipe`, `conduit_desk`, and related render checks), GPU timing/benchmark and image-capture checks, long studies, and scripts with optional model/WAV inputs are also outside these tiers.

This is the explicit deterministic headless subset, not a blanket runner for every file in `native/project/qa`; diagnostic scripts without a reliable pass marker are not eligible.
