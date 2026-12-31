# Frame timing harness

`native/project/qa/frame_times.gd` uses the existing Stage API to measure five sequential Owl workloads:

- `browser-room`: 8-second Stage animation with the local studio browser on the device.
- `camera-two`: the secondary camera rendered on the device inside the Owl room.
- `movie`: the local Owl R1 recording looped to keep its playback path active and repeatable.
- `studio-mix`: actual Switchboard Mix, primary `desk`, with the local browser viewport, Camera 2 viewport, and the looping `camera-tag.ogv` highlight in the third panel. No browser or game child process and no input are used. Before timing, the harness verifies all three textures, the recording ID/kind, Mix output projected to the device, and no game process. Every measured row records panel count and projection state. After timing it closes Mix and verifies the previous browser/device state is restored and Mix texture references are cleared.
- `portrait`: the live Owl portrait Booth rendered through its own viewport, projected onto the device while the device remains visible inside the 3D room. Setup and outfit construction occur before timing. The harness verifies the complete outfit, active texture projection, and unpaused Stage before measurement. Every measured row records portrait frame count, shown time, target dimensions, projection, pause state, plus the shared draw/primitive/video/texture memory counters. The analyzer rejects inactive, paused, unprojected or static portrait samples. After timing it calls the normal portrait return action and verifies the portrait reference is released, browser feed restored, room restored, and device no longer uses the portrait texture.

Each case gets its own warmup, then records every interval between consecutive `RenderingServer.frame_post_draw` signals with `Time.get_ticks_usec()`. The harness requests a 1920×1080 window and records the actual window and drawable dimensions. Each CSV row also carries same-frame Godot process/physics monitor values, FPS, draw calls, primitives, video/texture memory, optional main-viewport CPU/GPU render-time monitors, Stage clock/frame, camera/feed/view IDs, Mix evidence, and optional raw GPU timestamp fields. Same-row metrics are concurrent observations, not causal attributions.

`analyze.py` checks sequence continuity, positive intervals, requested duration coverage, and workload identity. It reports nearest-rank p50/p95/p99, strict counts for intervals greater than 16,667µs and 33,333µs, the 10 longest measured rows, and approximate missed refresh slots using `max(0, floor(interval_us / 16667) - 1)`. It reports counter medians on long frames and Pearson correlations of supported counters with interval length. Correlations are labeled concurrent associations only. Raw data remains in the per-case CSVs.

## Final run on Lion and Strix

Set these values to the local checkout and Godot 4.5.1 executable on each machine. Use a fresh output folder on each host so prior runs, including legacy pilot5 analysis, remain untouched. This run is sequential, with a 10-second warmup and 120 seconds of capture per case (about 10 minutes 50 seconds total).

```sh
export WORKTREE=/absolute/path/to/nd-wc01-continuous-20261230
export GODOT_BIN=/absolute/path/to/Godot-4.5.1
export RUN_DIR="$WORKTREE/private/dec31/atelier/frame-times/final-run"
"$GODOT_BIN" --path "$WORKTREE/native/project" -s res://qa/frame_times.gd -- \
  --qa --duration 120 --warmup 10 \
  --cases browser-room,camera-two,movie,studio-mix,portrait --out "$RUN_DIR"
python3 "$WORKTREE/native/tests/frame_times/analyze.py" "$RUN_DIR"
```

The harness rejects durations below 120 seconds unless `--validate` is present. For a short local smoke run, add `--validate --duration 2 --warmup 1` and choose another output folder. It writes `manifest.json`, one raw CSV per case, and later `analysis.json` from the analyzer.

## Validation and limits

A short local validation used Godot 4.5.1 / Metal 3.2 / Apple M1 Pro. Requested and actual window/drawable sizes were 1920×1080. The original four cases produced contiguous timing rows and nonzero draw/primitive/memory counters. Studio Mix reported three active textures, `camera-tag` recording kind 4, device projection enabled, no game child, zero bad measured frames, and successful state restoration. A separate brief portrait smoke run checks active progression and release; neither smoke run qualifies performance.

The RenderingDevice exposes timestamp methods on this host but yielded no continuous per-frame GPU samples (`gpu_timestamp_matches` was zero). Optional main-viewport CPU/GPU monitors are recorded only when the engine exposes them. The harness leaves unavailable values blank and does not infer GPU render time from device timestamps. `frame_post_draw` wall-clock gaps include scheduling and presentation waits, not just GPU execution. The test does not characterize other display refresh rates, OS load, thermal state, or driver versions. Godot printed a Metal sampler LOD-bias warning during validation; no production file or machine setting was changed.

## Monitor units and the concurrent demo run

[Godot Performance](https://docs.godotengine.org/en/4.5/classes/class_performance.html) reports process and physics monitors in seconds. [RenderingServer](https://docs.godotengine.org/en/4.5/classes/class_renderingserver.html) reports viewport time in milliseconds. The earlier simultaneous demo capture wrote the two Performance values under millisecond column labels without converting them. The analyzer reads those unmodified CSVs as seconds if `monitor_clock_unit` is absent and multiplies just the two affected counters by 1000. The current recorder writes `monitor_clock_unit=ms` and converts them at collection. Frame post-draw intervals always use monotonic microseconds. Percentiles, strict over-budget counts and estimated missed slots are unchanged by the monitor fix.
