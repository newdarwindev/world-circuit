# Projection registration QA

Run the deterministic headless checks with the repository's Godot 4.5.1 binary:

```sh
umask 077
local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot --headless --path native/project -s res://qa/registration.gd
```

To retain the JSON report, append `-- --out /absolute/path`. The harness uses a generated in-memory texture and the production `Device` and `Cinema` scripts; it does not start a browser, game bridge, desktop, or media stream.

The device corpus covers all 15 artists, four camera placements, 16:9 and 9:16 source aspects, and landscape and portrait viewport sizes. It checks four exact projected corners through the edge-clamped mapping path, center/interior UV round-trips without clamping, and four known out-of-bounds UVs. The Studio mix switchboard maps each of its three source panes in both layouts and verifies stop clears its geometry. The local video deck check is intentionally limited to empty, invalid-mode, and clear/reset states; this harness does not decode media.

The cinema corpus evaluates frames 0 through 191 for all 15 recorded registrations in each viewport orientation. Numeric UV round-trips check the forward/inverse homography pair. Separately, all four projected plate corners in all frames are compared with expected source positions independently reconstructed from the authored keyframe corners and linear interpolation; exact authored keyframes are counted separately. These checks validate consistency against authored registration data; they are not independent visual ground truth or a new camera calibration. Each authored occlusion polygon is sampled at a point found inside its polygon and checked for pointer rejection.

Current 4.5.1 headless run: pass; device 2,880 cases, switchboard 24 mappings, cinema 5,760 frame/viewport registrations, 23,040 interpolated corner comparisons (5,880 at exact authored keys), 3,456 mask samples, and three local-deck state checks. Maximum UV round-trip error was 1.02e-6 for devices and 2.54e-6 for cinema. Maximum corner correspondence error was 2.52e-4 px. No source or engine changes are made by the harness.
