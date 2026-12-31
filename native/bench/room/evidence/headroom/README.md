# Room timing headroom runs J and K

J and K are throughput-headroom experiments: both were run with vsync disabled and a 120 FPS cap at a 1440×900 window, with four 20-second workloads after 4 seconds of warmup. They are **not** evidence that the normal 60 FPS cadence goal passes. The cap and vsync settings came from the run instruction; `wc-room-timing/1` does not record them, so `summary.json` labels them as caller-supplied.

J is Lite Mobile (Mobile renderer, detail 2, low-rig mode, 1280×536 set/desk/film viewport). K is Full Forward+ (Forward+ renderer, detail 0, not low-rig, 1440×602 set/desk/film viewport). Both use 898×602 for two-seats. Each run’s five saved QA checks passed and its saved errors list is empty.

## Post-draw results

Statistics are computed from raw CSV microseconds using nearest-rank percentiles. Threshold counts are strict `>` at 16.667 ms and 33.334 ms. `approx missed` is the capture script’s nearest-target-slot estimate, not an observed dropped-frame count.

| Run | Workload | n | p50 ms | p95 ms | p99 ms | max ms | >16.667 ms | >33.334 ms | approx missed |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| J | set | 2382 | 8.356 | 10.314 | 11.291 | 16.983 | 1 | 0 | 0 |
| J | desk | 2382 | 8.360 | 10.362 | 11.716 | 21.194 | 1 | 0 | 0 |
| J | film | 2343 | 8.384 | 11.631 | 12.936 | 15.089 | 0 | 0 | 0 |
| J | two-seats | 2370 | 8.351 | 10.421 | 11.428 | 13.816 | 0 | 0 | 0 |
| K | set | 1999 | 9.583 | 12.858 | 14.394 | 17.685 | 3 | 0 | 0 |
| K | desk | 2100 | 9.117 | 12.252 | 13.491 | 17.571 | 1 | 0 | 0 |
| K | film | 2080 | 9.280 | 12.566 | 14.641 | 17.988 | 4 | 0 | 0 |
| K | two-seats | 2115 | 9.059 | 12.164 | 13.473 | 16.872 | 1 | 0 | 0 |

J’s p50 values are about 8.35 ms and K’s are 9.06–9.58 ms, consistent with the higher uncapped-by-vsync throughput configuration. Each workload still has some samples over 16.667 ms (except J film and J two-seats). None exceed 33.334 ms. This does not establish a sustained 60 FPS user-visible cadence: the measurement is CPU timing around post-draw on a virtual display, no physical scanout is measured, and this run uses a 120 FPS cap rather than the cadence-target configuration.

## Sanitized files and reproduction

`raw-timing.csv` preserves exact per-sample microsecond intervals and selected numeric workload counters. It omits action/owner fields and all machine identifiers. `summary.json` includes only renderer/workload settings, numeric metrics, QA pass counts, and the caller-supplied headroom flags. The packager recomputes each workload from the source CSV and refuses output if sample counts, percentiles, threshold counts, max, or approximate missed-interval counts disagree with `timing.json`.

From the repository root, refresh J/K evidence with:

```sh
python3 native/bench/room/evidence/headroom/package.py \
  --run J=out/rehearsal/timing-J \
  --run K=out/rehearsal/timing-K \
  --setting J=disabled,120 --setting K=disabled,120
```

The helper writes only `raw-timing.csv` and `summary.json` beside itself. It accepts additional run tags for earlier captures or later runs; pass per-run settings only when those are known, otherwise they remain `null`. For example, to package B, C, H, I, J, and K together, pass each `--run TAG=directory` and add one `--setting TAG=enabled,60` or `--setting TAG=disabled,120` for each run whose capture settings are known. Run the comparison CLI separately when you want its text report:

```sh
python3 native/bench/room/report.py out/rehearsal/timing-J out/rehearsal/timing-K
```

Limits: one trial per workload, no between-run confidence interval, no physical monitor or end-to-end input test, and no network/RDP transport. The two profiles also differ in renderer and detail, so J/K are not a controlled renderer-only comparison.
