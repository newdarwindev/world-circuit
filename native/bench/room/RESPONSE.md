# Window Ball keyboard response in Meeting Studio

Across 24 alternating W/S presses per run, the native paddle’s **press-to-post-draw p95 was 58.752 ms with worker decoding and 61.806 ms with synchronous decoding**. The difference was 3.054 ms in this pair of runs. Both completed every movement in the requested direction, kept Owl still and released the keys. One run per setting is too little evidence to attribute the difference to the decoder.

| Interval | JPEG decoding | p50 ms | p95 ms | p99 ms |
|---|---|---:|---:|---:|
| Press to observed Cat movement | [01 worker](evidence/response/response-01/response.json) | 36.240 | 46.058 | 46.641 |
| Press to observed Cat movement | [02 synchronous](evidence/response/response-02/response.json) | 39.078 | 48.668 | 56.217 |
| Press to native post-draw | 01 worker | 49.112 | 58.752 | 60.493 |
| Press to native post-draw | 02 synchronous | 50.094 | 61.806 | 68.568 |
| Observation to native post-draw | 01 worker | 13.161 | 16.621 | 18.553 |
| Observation to native post-draw | 02 synchronous | 12.351 | 16.253 | 17.120 |

The last two rows use the timestamp difference **within each press**. Subtracting percentiles would mix different presses. With 24 samples, nearest rank selects the 12th, 23rd and 24th sorted durations. The p99 is simply the slowest press in that run.

## What the test follows

The [response harness](../../project/qa/arcade_response.gd) opens the original offline game in the studio lens, chooses local two-player mode through the dropdown, starts play, closes the lens, enables the native board and selects Game keys. It sends 12 W and 12 S presses through the room’s keyboard route. Both runs keep Chromium and the pipe reader active. Only run 02 requests `--sync-images`.

1. `press_us` comes from Godot’s monotonic clock immediately before `root.push_input` injects a key-down event.
2. `observed_us` marks the first game process sample showing Cat’s paddle moving in the requested direction. The probe runs after the game receives the browser observation and before the native board updates.
3. `post_draw_us` marks the following `RenderingServer.frame_post_draw` callback. The test checks both [native paddle positions](../../project/arena/windowball.gd) against the game coordinates and requires a new native view update. A JPEG arrival alone cannot pass.

Each press starts after at least 70 ms of stationary paddles and two fresh observations, with the ball away from the goal lines. The test rejects a score reset during a movement. Both traces show a goal between trials 12 and 13. The harness took no screenshots during measurement.

The capture logs reported Godot 4.5.1, Vulkan 1.3.277, an NVIDIA GeForce RTX 3070 Ti Laptop GPU and no DRI3 presentation support under Xvfb. Both traces report the `mobile` renderer and a 60 FPS cap. These timings include game observation and frame scheduling. They exclude physical keyboard polling, monitor scanout and any remote display path. The renderer name gives no evidence about phone performance. For frame intervals see [the separate cadence measurements](ARCADE.md).

## Verify the two traces

The archive contains only the two byte-for-byte `response.json` files. Each contains game labels, flags, counters, positions and process-relative timings. The original QA summaries each passed all 13 checks. Logs and ancillary files are outside this archive.

Run from the repository root with Python 3. The verifier checks the original hashes, verifies the movement and release records, recomputes the six rows from integer timestamps and checks the four stored percentile sets. To analyze a fresh capture pair, supply its directory as the first Python argument after `-`. Fresh captures skip the original hash comparison.

```sh
python3 - <<'PY'
import hashlib
import json
import sys
from decimal import Decimal
from pathlib import Path

base = Path(sys.argv[1] if len(sys.argv) > 1 else "native/bench/room/evidence/response")
hashes = [
    "12ae9b9b6cc58ff5d2d3778e66f16a97a6298de361ea4b336e7ee7387f071bbd",
    "82f6543ff06839adb8690938091211436901ea3707631d153cfe83f9c780854f",
]
for n, digest in enumerate(hashes, 1):
    data = (base / f"response-{n:02d}" / "response.json").read_bytes()
    if len(sys.argv) == 1:
        assert hashlib.sha256(data).hexdigest() == digest
    doc = json.loads(data, parse_float=Decimal)
    rows = doc["raw"]
    assert doc["schema"] == "wc-arcade-response/1" and doc["errors"] == []
    assert doc["mode"] == "windowball" and doc["variant"] == "classic-two"
    assert doc["renderer"] == "mobile" and doc["fps_cap"] == 60
    assert doc["decode_worker"] is (n == 1) and doc["sync_images"] is (n == 2)
    assert len(rows) == doc["target_samples"] == 24
    for i, r in enumerate(rows, 1):
        sign = -1 if i % 2 else 1
        assert r["trial"] == i and r["key"] == ("KeyW" if sign < 0 else "KeyS")
        assert r["variant"] == "classic-two" and r["released"] is True
        assert r["press_us"] < r["observed_us"] < r["post_draw_us"]
        assert r["tick_before"] < r["tick_after"]
        if i > 1:
            prev = rows[i - 2]
            assert prev["post_draw_us"] < r["press_us"]
            assert prev["view_count"] < r["view_count"]
        for axis in ("y", "z"):
            assert sign * (r[f"cat_{axis}_after"] - r[f"cat_{axis}_before"]) > 0
            assert r[f"owl_{axis}_after"] == r[f"owl_{axis}_before"]
        for side in ("cat", "owl"):
            for point in ("before", "after"):
                z = (r[f"{side}_y_{point}"] - 210) * Decimal("0.015")
                assert abs(z - r[f"{side}_z_{point}"]) < Decimal("0.0001")
    for metric, first, last in [
        ("game", "press_us", "observed_us"),
        ("native_post_draw", "press_us", "post_draw_us"),
        ("observation_to_draw", "observed_us", "post_draw_us"),
    ]:
        times = [r[last] - r[first] for r in rows]
        if first == "press_us":
            assert all(r[metric + "_ms"] * 1000 == us for r, us in zip(rows, times))
        times.sort()
        values = {f"p{p}_ms": Decimal(times[(p * len(times) - 1) // 100]) / 1000
                  for p in (50, 95, 99)}
        if first == "press_us":
            assert doc[metric] == dict(samples=len(times), **values)
        print(n, metric, *(f"{v:.3f}" for v in values.values()))
PY
```

## Repeat the captures

Use a prepared Linux checkout with the imported Godot project, Xvfb, X11, Vulkan and the [local bridge dependencies](../../bridge/README.md). Set `GODOT_BIN`, `WC_NODE` and `CHROMIUM` to the installed executables. This Bash example gives each capture a fresh output directory and keeps audio disabled. The virtual display permits rendering callbacks. Godot’s headless driver can check syntax only for this test.

```bash
set -euo pipefail
export GODOT_BIN WC_NODE CHROMIUM
"$GODOT_BIN" --headless --audio-driver Dummy --path native/project --check-only \
  -s res://qa/arcade_response.gd
mkdir -p "$PWD/out"
pair=$(mktemp -d "$PWD/out/response.XXXXXX")
capture_response() {
  local dest="$pair/response-$1"
  shift
  mkdir "$dest"
  python3 tools/browser_slot.py --exclusive \
    xvfb-run -a -s '-screen 0 1680x1050x24 -nolisten tcp' "$GODOT_BIN" \
    --path native/project --audio-driver Dummy --display-driver x11 \
    --rendering-driver vulkan --rendering-method mobile --resolution 1440x900 \
    --max-fps 60 -s res://qa/arcade_response.gd \
    -- --qa --out "$dest" "$@" 2>&1 | tee "$dest/run.log"
}
capture_response 01
capture_response 02 --sync-images
printf 'Capture pair %s\n' "$pair"
```
