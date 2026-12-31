# Projected surface comparison

This directory contains the current Chromium WebGL2 comparison runner, the matching local source fixture, an older-name compatibility entry point, and an offline result summarizer. The WebGL receiver draws source images onto perspective quads. The Godot run uses a perspective camera and tilted textured meshes. Both use the same local 1280×720 page/video fixture in the CDP path and are exercised at 1, 2, and 3 concurrent surfaces.

These are local render-pipeline comparisons. Neither path uses an RDP endpoint, remote desktop, OS damage rectangles, or a real user desktop. Timestamp fields are host epoch estimates and JS/Godot frame or draw measurements; they do not measure physical scanout.

## Run the WebGL2 comparison

Start the fixed local fixture server first. It binds to loopback and serves only the synthetic page and silent local MP4. If `out/surfaces/motion.mp4` is absent, `serve.cjs` generates a testsrc2 fixture with the locally installed FFmpeg; it does not fetch media.

```sh
node native/bench/surfaces/serve.cjs --port 8765
```

In a second terminal, run the 60-second measurement. `benchmark.cjs` dispatches to the current `compare.cjs` runner; `WC_CHROME` can select an installed Chrome/Chromium binary.

```sh
WC_CHROME=/path/to/chromium SURFACE_OUT=rehearsal/webgl-r1 \
  node native/bench/surfaces/benchmark.cjs
```

`compare.cjs` first primes a muted local-video page, then runs 1, 2, and 3 surfaces for each transport: `cdp` (Playwright screencast bytes passed through the local Node source and decoded/uploaded by WebGL2) and `video` (direct muted HTMLVideoElement playback of the local MP4). The 30 fps clip carries an overlaid 60 Hz marker/sequence label. The WebGL canvas is 1600×900 and uses perspective quads corresponding approximately to the Godot panel size/placement. Both transports report upload/source latency and canvas frame intervals. Only `cdp` exercises UV pointer selection and input acknowledgment. `video` input is explicitly untested.

## Run the Godot comparison

Use the project's Godot QA consumer against the same loopback source server:

```sh
Godot --headless --audio-driver Dummy --path native/project \
  -s res://qa/surface_bench.gd -- \
  --out /absolute/path/to/godot-run
```

The consumer creates 1, 2, and 3 concurrent `res://floor/workspace.gd` instances, binds each `ImageTexture` to its own tilted 3D monitor, and raycasts projected marker points back to UV before sending clicks. It writes one raw JSONL per channel and a `godot-summary.json`. Its run cap is 60 Hz with vsync; the saved presentation summary contains frame interval percentiles, but this run did not persist raw presentation intervals.

For paired timing, run both paths on the same host and GPU with the same fixture and avoid overlapping timed runs. Godot source-to-render epochs and WebGL source-to-canvas epochs share the host wall clock. Renderer backends can differ (the supplied Godot run used Godot Mobile while Chromium used ANGLE/Vulkan), so engine and API comparisons remain host- and backend-specific.

## Summarize saved results

The aggregator reads raw JSONL/JSON files offline. Pass either a run directory or its summary file. It reports per-channel p50/p95/p99 for source-to-render latency, input round trip, and available presentation intervals; counts strict `>16.667 ms` samples; and counts actual boolean input misses separately from latency exceedances.

```sh
node native/bench/surfaces/summarize.cjs \
  --godot out/rehearsal/surface-r1 \
  --webgl out/rehearsal/webgl-r1 \
  --out out/rehearsal/surface-r1/comparison-summary.json
node --test native/bench/surfaces/summarize.test.cjs
```

The supplied Godot files do not include raw presentation intervals. The summary therefore reports Godot presentation p50/p95/p99 as saved and sets its exact `over_16_667_ms` count to `null`; it does not infer a count from percentiles. WebGL raw intervals do provide the exact count. Source sequence gaps and Godot decode drops are listed separately because they can overlap. The direct-video path has no input test and is labeled `not_exercised`, not zero misses.

## Workload differences and limits

- Both pipelines consume original synthetic local content, but the transport mechanisms differ: CDP/JPEG frames versus browser-native video decode.
- Godot decodes a JPEG into `Image` and updates an `ImageTexture`; WebGL uses browser `Image` decode and `texImage2D` for CDP, while local video uses the browser video texture upload path.
- Input is sent only for CDP and Godot sources. WebGL input acknowledgments are local page round trips; Godot input traverses its local WCS1 workspace pipe and page acknowledgment. Neither includes a network outside the host.
- WebGL canvas frame intervals are based on requestAnimationFrame submissions. Godot presentation intervals are based on its QA loop timing and vsync configuration. They are related frame cadence observations, not equal physical display timings. The direct-video source epoch comes from `requestVideoFrameCallback` presentation metadata; the CDP source epoch is sampled in the screencast callback from page timing. Their source-to-render boundaries differ and should not be treated as identical latency definitions.
- The displayed source marker updates at 60 Hz while the base video is 30 fps. Godot source sequence gaps therefore include skipped marker animation ticks and are not a count of missed encoded video frames; actual video advancement is recorded separately.
- The CDP harness captures browser screencasts in headless Chromium, not screen damage regions. Results do not establish RDP performance.
