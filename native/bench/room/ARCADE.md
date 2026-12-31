# Window Ball on the set

At the 60 FPS cap, the run with worker decoding had lower post-draw p95 than the synchronous run. The browser projection measured **19.955 vs 23.437 ms** and the native 3D board measured **20.651 vs 26.714 ms**. Both remained above the 16.667 ms target. Even the room alone exceeded it in roughly half its intervals. No post-draw interval exceeded 33.334 ms, but gaps between source updates did.

These are single, sequential trials on Xvfb at 1440×900 with Godot 4.5.1, Vulkan 1.3.277 and an NVIDIA GeForce RTX 3070 Ti Laptop GPU. Godot’s `mobile` setting names its renderer. All runs used a laptop GPU. The logs reported no DRI3 support for presentation. **These measurements cannot establish sustained 60 FPS, phone performance, physical scanout, remote desktop performance or input latency.** There are no repeated trials to quantify run-to-run variation.

## Post-draw intervals

Each run used a fixed Meeting Studio camera for three 15-second windows. The room control ran without Chromium. A lens click and Space started a fresh match for each projection. Both the handheld and wall used the selected texture. The native board kept the browser source live. The final check switched back to the original game. No screenshots were taken during timing.

Runs 04 and 05 used a 60 FPS cap and vsync mode 1. Run 05 passed `--sync-images`. Runs 06 and 07 probed rendering headroom with a 120 FPS cap and vsync disabled. Only 07 passed `--lite`. Comparing the two cap groups changes both vsync and the cap. The full and Lite labels come from the recorded launch instructions because these older captures omit the quality flag.

Intervals run from one Godot `RenderingServer.frame_post_draw` callback to the next. Each window has one more observation than interval. Thresholds count strict exceedances in integer microseconds. Percentiles select `sorted[ceil(n*p)-1]`.

| Run | Surface | Intervals | p50 ms | p95 ms | p99 ms | >16.667 ms | >33.334 ms |
|---|---|---:|---:|---:|---:|---:|---:|
| 04 worker 60 | Room | 900 | 16.663 | 18.971 | 20.598 | 447 | 0 |
| 04 worker 60 | Browser | 899 | 16.624 | 19.955 | 21.671 | 436 | 0 |
| 04 worker 60 | Board | 898 | 16.619 | 20.651 | 23.067 | 445 | 0 |
| 05 sync 60 | Room | 900 | 16.687 | 18.808 | 20.345 | 459 | 0 |
| 05 sync 60 | Browser | 839 | 17.262 | 23.437 | 25.650 | 525 | 0 |
| 05 sync 60 | Board | 732 | 19.942 | 26.714 | 28.369 | 687 | 0 |
| 06 worker 120 | Room | 1691 | 8.508 | 11.455 | 12.944 | 1 | 0 |
| 06 worker 120 | Browser | 1219 | 12.004 | 16.167 | 17.329 | 27 | 0 |
| 06 worker 120 | Board | 1004 | 14.553 | 19.361 | 21.640 | 256 | 0 |
| 07 worker 120 Lite | Room | 1794 | 8.304 | 10.144 | 11.264 | 0 | 0 |
| 07 worker 120 Lite | Browser | 1359 | 10.777 | 15.031 | 16.364 | 7 | 0 |
| 07 worker 120 Lite | Board | 1244 | 11.817 | 16.115 | 17.507 | 32 | 0 |

## Browser receipts, texture publication and native view requests

A receipt is a change in the decoded image counter observed at a Godot process sample. A view request is a change in the native board update counter. Neither clock measures presentation. For example, the Lite board had a 16.115 ms post-draw p95, yet its view-request p95 was 30.863 ms and 14 of its 710 view-request intervals exceeded 33.334 ms.

| Run | Surface | Receipts | JPEG bytes | Discarded | Receipt p95 ms | View p95 ms | Decode p95 ms | Publish p95 ms | Parse to texture p95 ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 04 worker 60 | Browser | 863 | 92,173,141 | 31 | 18.585 | — | 7.405 | 2.827 | 22.205 |
| 04 worker 60 | Board | 870 | 92,787,675 | 14 | 20.114 | 33.847 | 7.066 | 2.739 | 20.559 |
| 05 sync 60 | Browser | 806 | 86,084,788 | 89 | 24.640 | — | 7.135 | 2.719 | 9.807 |
| 05 sync 60 | Board | 709 | 75,620,379 | 169 | 27.652 | 35.908 | 7.097 | 2.679 | 9.683 |
| 06 worker 120 | Browser | 889 | 94,956,793 | 5 | 26.265 | — | 7.230 | 2.757 | 18.502 |
| 06 worker 120 | Board | 852 | 90,883,159 | 42 | 28.807 | 33.252 | 7.173 | 2.803 | 21.490 |
| 07 worker 120 Lite | Browser | 892 | 95,276,646 | 3 | 25.568 | — | 7.445 | 2.887 | 17.962 |
| 07 worker 120 Lite | Board | 894 | 95,367,213 | 1 | 26.061 | 30.863 | 7.085 | 2.746 | 19.050 |

JPEG bytes sum the compressed sizes of pictures with observed receipt details. These totals exclude discarded pictures. Discards come from the capture’s picture counter in JSON. They cannot be reconstructed from the CSV and do not count dropped display frames. Publication measures the CPU time spent creating or updating the texture. The worker’s parse-to-texture timer starts when the pipe reader queues a JPEG. The synchronous timer begins just before main-thread decode and excludes earlier buffering. The larger worker values include queue time and cannot quantify a change in end-to-end latency.

## Audit the archive

[The evidence directory](evidence/arcade/) contains each capture’s original JSON files, losslessly compressed CSV and [SHA-256 checksums](evidence/arcade/legacy-sha256.json) of the uncompressed inputs. [The comparison](evidence/arcade/summary.json) includes p50, p95, p99, samples and exceedances for all seven timing distributions, including process intervals. Run these commands from the repository root with Python 3.10 or later.

```sh
python3 native/bench/room/compare_arcade.py --check
python3 native/bench/room/compare_arcade.py
python3 -m unittest discover -s native/bench/room -p 'test_*.py'
```

The first command verifies the recomputed report byte for byte. The second prints that JSON. To check an original uncompressed capture set, supply its parent directory before `--check`. The script accepts one CSV or CSV.gz per run. It rejects missing or inconsistent samples, routes, phases, checks, counters, thresholds, metadata and timings. Successful verification means the evidence agrees with the comparison. It carries no frame-rate guarantee.

* All 13,491 rows matched their expected texture routes. All 8,202 game rows recorded `play` and the ticks advanced in each window. The saved QA results mark 24 checks passed per run. The old source-desk check records `opened=false` despite passing. It measured source activity before the game started and cannot confirm panel visibility. The current check records the panel itself.
* The original JSON indexed one sample past nearest rank, capped at the final sample. The comparison verifies that older calculation, preserves the originals and recomputes the tables from CSV. All saved threshold counts agree with the CSV. Only the archived input hashes qualify for these legacy checks.
* JSON reads the end counters after the final draw. CSV records them before that draw. Seven projected windows gained one more receipt and all four board windows gained one more view request in that gap. The report records those increments separately. A first receipt or view contributes no interval.

## Repeat the four captures

Use a prepared Linux checkout with the imported Godot project, Xvfb, X11, Vulkan, Node 20 or later, Chromium and the [local bridge dependencies](../../bridge/README.md). Set `GODOT_BIN`, `WC_NODE` and `CHROMIUM` to the corresponding executables. The following Bash commands use a fresh output directory, dummy audio and the repository’s exclusive browser slot. The current harness records the quality setting and uses nearest rank. Expect fresh measurements to vary.

```bash
set -euo pipefail
export GODOT_BIN WC_NODE CHROMIUM
"$GODOT_BIN" --headless --audio-driver Dummy --path native/project --check-only \
  -s res://qa/arcade_cadence.gd
mkdir -p "$PWD/out"
capture_root=$(mktemp -d "$PWD/out/arcade.XXXXXX")
capture_arcade() {
  local run_id=$1 cap=$2
  shift 2
  local -a flags=()
  if [[ $cap == 120 ]]; then flags+=(--disable-vsync); fi
  local destination="$capture_root/arc-time-$run_id"
  mkdir "$destination"
  python3 tools/browser_slot.py --exclusive \
    xvfb-run -a -s '-screen 0 1680x1050x24 -nolisten tcp' "$GODOT_BIN" \
    --path native/project --audio-driver Dummy --display-driver x11 \
    --rendering-driver vulkan --rendering-method mobile --resolution 1440x900 \
    --max-fps "$cap" "${flags[@]}" -s res://qa/arcade_cadence.gd \
    -- --qa --out "$destination" "$@" 2>&1 | tee "$destination/run.log"
}
capture_arcade 04 60
capture_arcade 05 60 --sync-images
capture_arcade 06 120
capture_arcade 07 120 --lite
python3 native/bench/room/compare_arcade.py "$capture_root" > "$capture_root/summary.json"
diff -u native/bench/room/evidence/arcade/summary.json "$capture_root/summary.json"
```

`diff` returns status 1 when the reports differ. Use the per-run fields to compare like workloads. A fresh report also records the updated capture format.
