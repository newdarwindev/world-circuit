# Room timing report

`report.py` reads an existing `wc-room-timing/1` run directory containing `timing.json`, `timing.csv`, and `results.json`. It does not run Godot or rewrite those files. The CSV is the source for reported post-draw and process interval percentiles and threshold counts. Percentiles use nearest rank (`sorted[ceil(n*p)-1]`). Thresholds use strict `>` comparisons at 16.667 ms and 33.334 ms.

The approximate missed-interval estimate reproduces `room_timing.gd`'s nearest target-slot calculation: `sum(max(0, round(interval_ms/target_ms)-1))`. It is an interval-span estimate, not an observed dropped-frame counter. Raw per-sample upload deltas are included as totals. Same-row Pearson correlations appear only when both the interval and upload columns vary; they are descriptive, temporally autocorrelated, and confounded by the workload. They do not identify a cause.

The B and C captures have matching workload names and share a GPU label, target interval, duration, warmup, and window size. They are still unlike render configurations: B uses `forward_plus`, detail 0, `low_rigs=false`, and 1440x602 viewports for set/desk/film; C uses `mobile`, detail 2, `low_rigs=true`, and 1280x536 viewports for those cases. The two-seats viewports match at 898x602, but renderer/detail settings still differ. This pair cannot isolate renderer performance. Each workload has one timed trial in each folder; the files do not provide repeated-run confidence intervals. They also do not test physical scanout, true user-input latency, or remote/RDP transport.

Run from the repository root (paths are supplied by the caller):

```sh
python3 native/bench/room/report.py out/rehearsal/timing-B out/rehearsal/timing-C
python3 native/bench/room/report.py out/rehearsal/timing-B out/rehearsal/timing-C --format json
python3 -m unittest discover -s native/bench/room -p 'test_*.py'
```
