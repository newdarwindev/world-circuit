# Meeting Studio R2 · qualification

**1 January 2027 · owner review**
[Game source](https://github.com/newdarwindev/world-circuit/tree/meeting-studio-r2) · [Playtest guide](MEETING-STUDIO.md) · [24-second film](images/studio-r2/Meeting-04.mp4) · [Evidence index](../native/qa/evidence/studio-r2/manifest.json)

The tagged candidate is `1b72ae02cce4a3fd12eb4fd3e8275e5f2c3e8ccc`. This report and the evidence index follow the playable tag. The base products remain available at `rc8-source` and `studio-pilot-source`. The eight-mode browser build and studio bridge both retain SHA-256 `7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e`.

![A second 3D performance plays on the tablet held by Eagle.](images/studio-r2/recipient.jpg)

## What the candidate does

Godot renders the room and projects game-owned pictures onto the tablet, wall and recipient view. Local Chromium runs the original games and Paper Bay. Inputs map from the selected surface into the active page, including a panned close-up. A public take reconstructs a second 3D stage. A local MJPEG source supplies a separate silent-film exercise. This build has no general remote desktop or arbitrary URL client.

The operator can move from Director’s Cut into a new, fictional Gnus exchange. The cast passes the tablet, verifies a local receipt and closes the reader before launching the original PB-01 fixture. The next answer depends on the **new** departure and a completed revision sequence. The conditions prevent counting the first card again. A missed edit requires a fresh review. Raw correspondence and private roleplay recordings are excluded from the public assets, film and archives.

## Observations

The following checkpoints use simulated inputs, real game state and offscreen rendering. The test groups overlap. Counts refer to the named run only. The [case files](../native/qa/evidence/studio-r2/) include observed values and errors.

| Gate | Result | Evidence |
|---|---|---|
| Full second call | 37 checks, including the original meeting, receipt, restored player texture, answer and moving 3D replay | [linked-04](../native/qa/evidence/studio-r2/linked-04.json) |
| Isolated relay | 161 checks. Six confirmed views, deliberate missed edit, restart, both wrong answers rejected, no double credit | [air-03](../native/qa/evidence/studio-r2/air-03.json) |
| Offline Gnus | 212 checks, 5 fictional messages, 3 local receipts and 6 transfers | [fleet-02](../native/qa/evidence/studio-r2/fleet-02.json) |
| Projected games | 123 checks across eight modes. Director’s Cut finished 600–0 and Monster Mimic 1200–0 with input from displayed cues | [sweep](../native/qa/evidence/studio-r2/sweep-05.json) · [director](../native/qa/evidence/studio-r2/movie-07.json) · [mimic](../native/qa/evidence/studio-r2/mimic-06.json) |
| Layout and input | 50 magnification checks, 43 printed-card and cast checks, 25 simulated two-seat checks | [zoom](../native/qa/evidence/studio-r2/orient-06.json) · [cards](../native/qa/evidence/studio-r2/cards-03.json) · [seats](../native/qa/evidence/studio-r2/seats-03.json) |
| Escape and recovery | 13 complete tour checks, 11 without Paper Bay, 12 map returns and transition checks, 28 cover checks on a simulated private state | [tour](../native/qa/evidence/studio-r2/tour-01.json) · [fallback](../native/qa/evidence/studio-r2/tour-lite-02.json) · [map](../native/qa/evidence/studio-r2/travel-02.json) · [cover](../native/qa/evidence/studio-r2/shield-01.json) |
| Local components | 26 headless cases and 24 component cases passed with no skipped component. 41 packaging tests and 13 Node tests passed | [studio](../native/qa/evidence/studio-r2/headless.json) · [components](../native/qa/evidence/studio-r2/components.json) |

An early combined test advanced during a reading gesture, then waited for a transient receipt step. Another run expected repeated frames from a stationary player. The final check waits for the hand to settle, verifies the receipt, and checks that the actual PB-01 texture is present on the prop with the initial commands acknowledged. The original fallback test omitted the Meetings Lab data and emitted engine errors. Restoring the required file and leaving out only the optional seat produced a clean run.

## Performance is still open

On the RTX 3070 Ti Laptop GPU, 1440 × 900, virtual display and 60 FPS cap, the measured post-draw intervals in milliseconds were as follows.

| Concurrent decoding | p50 | p95 | p99 | Above 16.667 ms | Above 33.334 ms |
|---|---:|---:|---:|---:|---:|
| Room only | 16.663 | 18.971 | 20.598 | 447 / 900 | 0 |
| Browser | 16.624 | 19.955 | 21.671 | 436 / 899 | 0 |
| Native board | 16.619 | 20.651 | 23.067 | 445 / 898 | 0 |

The [frame comparison](../native/bench/room/ARCADE.md) preserves the synchronous control and source update gaps. The [keyboard trace](../native/bench/room/RESPONSE.md) measured 58.752 ms p95 over 24 input-to-post-draw samples with worker decoding. Neither test measures a physical display. Human co-op, real controller separation, microphone accuracy, mobile devices, balance, simultaneous writers and scale remain unqualified.

## Recheck locally

From a prepared checkout set `WC_GODOT`, `WC_NODE` and `WC_CHROME` to the existing executables. The two Gnus cases need the pinned local Workbench. A missing prerequisite makes the component report incomplete.

```sh
python3.13 -B native/qa/run_studio.py --suite full
python3.13 -B native/qa/verify_studio_r2.py
python3.13 -B -m unittest discover -s native/release -p 'test_*.py'
node --test native/bridge/{observer,owned-browser,workspace-lifecycle}.test.cjs
python3.13 -B native/partners/observer/verify.py
```

For a rendered rehearsal in the prepared Linux environment set `WC_GODOT` to Godot 4.5.1. The connected route requires the local PB-01 player, browser bridge and pinned Gnus package. Each take requires a fresh directory.

```sh
out=$(mktemp -d)
xvfb-run -a -s '-screen 0 1680x1050x24 -nolisten tcp' "$WC_GODOT" \
  --path native/project --audio-driver Dummy --rendering-method forward_plus \
  --resolution 1440x900 -s res://qa/meeting_lab.gd -- --qa --out "$out" \
  --story --confirm-pass --mail-next
```

Only the supplied engine signature was verified. A separate disposable launch of the extracted Mac kit produced the meeting opening, one PB-01 frame and 15 Camera Tag frames. Network-blocked Emacs read the five fictional messages and verified three paired receipts and returns. The [builder](../native/release/LOCAL-KIT.md) and [smoke test](../native/release/SMOKE.md) specify which dependencies must already be present. No deployment, distribution signing or human acceptance is implied.
