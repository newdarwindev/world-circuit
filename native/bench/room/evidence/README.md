# Room timing evidence B, C, H, I

This directory contains a sanitized numeric snapshot and raw timing samples curated from four `wc-room-timing/1` captures. It contains no screenshots, free-form logs, host/GPU identifiers, absolute paths, gestures, or owner fields. The raw sample file is [raw-timing.csv](raw-timing.csv); [summary.json](summary.json) records metadata, computed interval statistics, and sample-count checks.

## Captured metadata

| Run | Renderer | Detail | Low rigs | Window | Per-workload viewports | Target | Timed period | Warmup | QA checks |
|---|---|---:|---:|---:|---|---:|---:|---:|---:|
| B | forward_plus | 0 | false | 1440×900 | set 1440×602, desk 1440×602, film 1440×602, two-seats 898×602 | 16.667 ms | 20 s | 4 s | 5/5 passed; 0 errors |
| C | mobile | 2 | true | 1440×900 | set 1280×536, desk 1280×536, film 1280×536, two-seats 898×602 | 16.667 ms | 20 s | 4 s | 5/5 passed; 0 errors |
| H | forward_plus | 0 | false | 1440×900 | set 1440×602, desk 1440×602, film 1440×602, two-seats 898×602 | 16.667 ms | 20 s | 4 s | 5/5 passed; 0 errors |
| I | mobile | 2 | true | 1440×900 | set 1280×536, desk 1280×536, film 1280×536, two-seats 898×602 | 16.667 ms | 20 s | 4 s | 5/5 passed; 0 errors |

Each timed workload has 1199 or 1200 raw post-draw intervals. B→H have the same saved renderer, detail, viewport, target, period, and warmup fields. C→I also match on those saved fields. These descriptors establish workload matching in the artifacts; they do not control background scheduling or other run-to-run variation.

## Post-draw interval measurements

Percentiles are nearest rank from raw `post_draw_interval_us` samples, converted to milliseconds. “> target” is a strict count above 16.667 ms. “> 2×” is a strict count above 33.334 ms. Approximate missed intervals use the QA estimate `sum(max(0, round(interval_ms / 16.667) - 1))`; this is a slot-span estimate, not an observed dropped-frame count.

| Run | Workload | n | p50 ms | p95 ms | p99 ms | >16.667 ms | >33.334 ms | Approx. missed intervals |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| B | set | 1199 | 16.658 | 18.943 | 20.388 | 591 | 0 | 0 |
| B | desk | 1200 | 16.659 | 18.895 | 21.097 | 598 | 0 | 0 |
| B | film | 1199 | 16.642 | 19.718 | 21.508 | 590 | 0 | 0 |
| B | two-seats | 1200 | 16.620 | 19.656 | 22.050 | 564 | 0 | 0 |
| C | set | 1200 | 16.658 | 18.457 | 19.394 | 593 | 0 | 0 |
| C | desk | 1200 | 16.681 | 18.563 | 19.815 | 617 | 0 | 0 |
| C | film | 1199 | 16.596 | 20.600 | 22.423 | 597 | 0 | 0 |
| C | two-seats | 1200 | 16.661 | 18.579 | 19.892 | 595 | 0 | 0 |
| H | set | 1200 | 16.640 | 19.295 | 20.541 | 588 | 0 | 1 |
| H | desk | 1199 | 16.696 | 19.176 | 21.342 | 603 | 0 | 1 |
| H | film | 1200 | 16.601 | 19.906 | 21.423 | 588 | 0 | 1 |
| H | two-seats | 1199 | 16.631 | 19.578 | 21.014 | 586 | 0 | 0 |
| I | set | 1200 | 16.640 | 18.699 | 19.816 | 584 | 0 | 0 |
| I | desk | 1200 | 16.671 | 18.625 | 19.540 | 603 | 0 | 1 |
| I | film | 1200 | 16.646 | 20.243 | 21.384 | 597 | 0 | 1 |
| I | two-seats | 1199 | 16.601 | 19.064 | 20.343 | 576 | 0 | 0 |

All four runs have zero post-draw intervals above 33.334 ms. Counts above the 16.667 ms target range from 564 to 617 per ~1200 samples. H has one interval above 25 ms in set, desk, and film; I has one in desk and film. Those correspond to the approximate slot estimate of 1 in those workloads.

## Matched-pair changes

Deltas below are later minus earlier: H−B and I−C. Draw-call change is the difference in mean per-sample draw calls. These are observed pair differences, not causal estimates.

| Pair | Workload | Δp50 ms | Δp95 ms | Δp99 ms | Δ count >16.667 | Δ count >33.334 | Δ approx. missed | Mean draw-call change |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| B→H | set | -0.018 | +0.352 | +0.153 | -3 | +0 | +1 | -7.52% |
| B→H | desk | +0.037 | +0.281 | +0.245 | +5 | +0 | +1 | -7.55% |
| B→H | film | -0.041 | +0.188 | -0.085 | -2 | +0 | +1 | -8.17% |
| B→H | two-seats | +0.011 | -0.078 | -1.036 | +22 | +0 | +0 | -7.34% |
| C→I | set | -0.018 | +0.242 | +0.422 | -9 | +0 | +0 | -22.27% |
| C→I | desk | -0.010 | +0.062 | -0.275 | -14 | +0 | +1 | -23.44% |
| C→I | film | +0.050 | -0.357 | -1.039 | +0 | +0 | +1 | -23.85% |
| C→I | two-seats | -0.060 | +0.485 | +0.451 | -19 | +0 | +0 | -20.09% |

Mean draw calls fell in every matched later capture: 7.34–8.17% in H versus B and 20.09–23.85% in I versus C. Mean primitive counts changed by +0.25–0.38% in H versus B and −0.58–0.67% in I versus C. This is compatible with fewer draw submissions while similar geometry was processed. The timing changes are mixed: p95 increased in three of four B→H workloads and three of four C→I workloads; p99 improved in some workloads and worsened in others. The artifacts do not record an isolated batching toggle or repeated randomized runs, so these observations do not establish that batching alone caused the draw-call changes or any timing change.

## Source and verification

Raw samples were selected from each source CSV by allowlist. The exported columns are run/workload/sample labels and numeric process interval, post-draw interval, process-to-post duration, feed/desk/film frame and drop deltas, draw calls, and primitives. Textual action and owner columns and all machine identifiers were omitted. Source JSON summary sample counts, p50/p95/p99, >16.667, >33.334, and approximate missed-interval counts were recomputed from each raw CSV and matched for all 16 workloads. All five saved QA checks passed in each capture.

Run the paired CLI reports from the repository root:

```sh
python3 native/bench/room/report.py out/rehearsal/timing-B out/rehearsal/timing-H
python3 native/bench/room/report.py out/rehearsal/timing-C out/rehearsal/timing-I
```

## Measurement limits

- These are CPU-observed deltas around `RenderingServer.frame_post_draw` on a virtual display. They are not compositor presentation or physical scanout timestamps.
- “Approximate missed intervals” is based on interval length and the 16.667 ms target. It does not prove a dropped frame or locate a bottleneck.
- The snapshots contain one 20-second trial per workload per run, not repeated samples of the experiment. Percentiles describe captured frames, not uncertainty between runs.
- Upload deltas and rendering metrics share per-frame sample rows; any association is observational and may reflect cadence or workload timing.
- No user-input latency, physical monitor, remote desktop, or network transport is tested.
