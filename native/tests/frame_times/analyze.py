#!/usr/bin/env python3
"""Analyze frame_times.gd raw per-frame CSVs without inferring causality."""
import argparse
import csv
import json
import math
import statistics
from pathlib import Path

REFRESH_US = 16667
LONG_US = 33333


def nearest_rank(values, p):
    if not values:
        return None
    ordered = sorted(values)
    rank = max(1, math.ceil(p * len(ordered)))
    return ordered[rank - 1]


def stats(values):
    if not values:
        return {"count": 0, "min": None, "p50_nearest_rank": None,
                "p95_nearest_rank": None, "p99_nearest_rank": None, "max": None}
    return {"count": len(values), "min": min(values),
            "p50_nearest_rank": nearest_rank(values, 0.50),
            "p95_nearest_rank": nearest_rank(values, 0.95),
            "p99_nearest_rank": nearest_rank(values, 0.99),
            "max": max(values), "mean": statistics.fmean(values)}


def number(row, key):
    value = row.get(key, "").strip()
    if not value:
        return None
    try:
        return float(value)
    except ValueError:
        return None


def pearson(xs, ys):
    if len(xs) < 2 or len(xs) != len(ys):
        return None
    mean_x = statistics.fmean(xs)
    mean_y = statistics.fmean(ys)
    dx = [x - mean_x for x in xs]
    dy = [y - mean_y for y in ys]
    denom = math.sqrt(sum(x * x for x in dx) * sum(y * y for y in dy))
    return None if denom == 0 else sum(x * y for x, y in zip(dx, dy)) / denom


def analyze_case(root, meta, unit):
    path = root / meta["csv"]
    with path.open(newline="") as source:
        rows = list(csv.DictReader(source))
    if unit == "seconds":
        # Legacy v1 reports used the raw Godot Performance second counters
        # under two millisecond labels. Frame intervals and viewport clocks
        # are separate and were always in microseconds and ms respectively.
        for row in rows:
            for key in ("app_process_ms", "physics_process_ms"):
                if row.get(key):
                    row[key] = str(float(row[key])*1000.0)
    elif unit != "ms":
        raise ValueError("Unknown monitor clock unit")
    errors = []
    if not rows:
        return {"name": meta["name"], "csv": meta["csv"], "errors": ["no frame rows"]}
    intervals, process_ms, physics_ms, fps = [], [], [], []
    draws, primitives, video_mem, texture_mem, viewport_cpu, viewport_gpu, gpu_raw, timestamps = [], [], [], [], [], [], [], []
    seqs, elapsed = [], []
    for row in rows:
        seq = int(row["sequence"])
        seqs.append(seq)
        elapsed.append(int(row["elapsed_us"]))
        dt = int(row["interval_us"])
        if dt <= 0:
            errors.append(f"nonpositive interval at sequence {seq}: {dt}")
        intervals.append(dt)
        for key, bucket in (("app_process_ms", process_ms), ("physics_process_ms", physics_ms),
                            ("fps_monitor", fps), ("draw_calls", draws), ("primitives", primitives),
                            ("video_mem_bytes", video_mem), ("texture_mem_bytes", texture_mem),
                            ("viewport_cpu_ms", viewport_cpu), ("viewport_gpu_ms", viewport_gpu)):
            value = number(row, key)
            if value is not None:
                bucket.append(value)
        raw_gpu = number(row, "gpu_timestamp_raw")
        if raw_gpu is not None:
            gpu_raw.append(raw_gpu)
            timestamps.append((seq, raw_gpu, row.get("gpu_timestamp_name", "")))
    if seqs != list(range(len(seqs))):
        errors.append("sequence numbers are not contiguous from zero")
    if any(b <= a for a, b in zip(elapsed, elapsed[1:])):
        errors.append("elapsed_us is not strictly increasing")
    if sum(intervals) != elapsed[-1] or elapsed[-1] < meta["requested_seconds"] * 1_000_000:
        errors.append("sample intervals do not cover the specified duration")
    if any(r["case"] != meta["name"] or r["feed_id"] != str(meta["feed_id"]) for r in rows):
        errors.append("measured workload or projection changed")
    cpu = [v for r in rows if (v := number(r,"viewport_cpu_ms")) is not None]
    gpu = [v for r in rows if (v := number(r,"viewport_gpu_ms")) is not None]
    projected = {r.get("projected_frame","") for r in rows}
    if meta["name"] == "movie" and len(projected)<2:
        errors.append("recorded feed did not advance")
    mix_frame_evidence = None
    if meta["name"] == "studio-mix":
        bad_mix_rows = [row for row in rows if row.get("mix_enabled") != "true"
                        or row.get("mix_primary") != "desk"
                        or int(row.get("mix_panel_count", "0")) != 3
                        or row.get("mix_source_kind") != "4"
                        or row.get("mix_recording_id") != "camera-tag"
                        or row.get("mix_device_projected") != "true"
                        or int(row.get("external_game_pid", "-1")) > 0]
        mix_frame_evidence = {"measured_frames": len(rows), "frames_with_all_three_panels": len(rows) - len(bad_mix_rows),
                              "bad_frame_count": len(bad_mix_rows), "recorded_highlight_id": "camera-tag"}
        if bad_mix_rows:
            errors.append(f"Studio Mix panel/source/projection evidence failed on {len(bad_mix_rows)} frames")
        restore = meta.get("restore_evidence") or {}
        if not restore or not all(bool(value) for value in restore.values()):
            errors.append("Studio Mix did not restore the prior source/device state")
    portrait_frame_evidence = None
    if meta["name"] == "portrait":
        bad_portrait_rows = [row for row in rows if row.get("feed_id") != "6"
                             or row.get("portrait_projected") != "true"
                             or row.get("portrait_paused") != "false"
                             or number(row, "portrait_frame_count") is None
                             or int(row.get("portrait_frame_count", "-1")) < 0
                             or int(row.get("portrait_texture_w", "0")) <= 0
                             or int(row.get("portrait_texture_h", "0")) <= 0]
        distinct_portrait_frames = len({r.get("portrait_frame_count", "") for r in rows})
        distinct_portrait_times = len({r.get("portrait_shown_time", "") for r in rows})
        portrait_frame_evidence = {"measured_frames": len(rows), "active_projected_frames": len(rows) - len(bad_portrait_rows),
                                   "bad_frame_count": len(bad_portrait_rows),
                                   "distinct_portrait_frame_counts": distinct_portrait_frames,
                                   "distinct_portrait_shown_times": distinct_portrait_times}
        if bad_portrait_rows:
            errors.append(f"Portrait was inactive, paused, or unprojected on {len(bad_portrait_rows)} frames")
        if distinct_portrait_frames < 2 or distinct_portrait_times < 2:
            errors.append("Portrait did not progress during the measured interval")
        restore = meta.get("restore_evidence") or {}
        required = ("portrait_reference_released", "portrait_feed_exited", "feed_restored", "room_restored", "device_no_longer_portrait")
        if not restore or not all(bool(restore.get(key)) for key in required):
            errors.append("Portrait return did not restore the browser or release the portrait")
    if len({r["stage_frame"] for r in rows}) < 2:
        errors.append("animation did not advance")
    worst = sorted(range(len(rows)), key=intervals.__getitem__, reverse=True)[:10]
    missed_slots = [max(0, math.floor(dt / REFRESH_US) - 1) for dt in intervals]
    counters = {"app_process_ms": process_ms, "physics_process_ms": physics_ms, "fps_monitor": fps,
                "draw_calls": draws, "primitives": primitives, "video_mem_bytes": video_mem,
                "texture_mem_bytes": texture_mem, "viewport_cpu_ms": viewport_cpu,
                "viewport_gpu_ms": viewport_gpu}
    correlations = {}
    for key in ("app_process_ms", "physics_process_ms", "fps_monitor", "draw_calls", "primitives",
                "video_mem_bytes", "texture_mem_bytes", "viewport_cpu_ms", "viewport_gpu_ms"):
        pairs = [(int(row["interval_us"]), number(row, key)) for row in rows]
        pairs = [(x, y) for x, y in pairs if y is not None]
        correlations[key] = {"pair_count": len(pairs), "pearson_r_with_interval_us": pearson([p[0] for p in pairs], [p[1] for p in pairs]),
                             "meaning": "concurrent association only; not causal attribution"}
    long_frame_medians = {}
    for threshold, label in ((REFRESH_US, "over_16_667_ms"), (LONG_US, "over_33_333_ms")):
        subset = [row for row in rows if int(row["interval_us"]) > threshold]
        long_frame_medians[label] = {"count": len(subset), "counter_medians": {
            key: statistics.median(vals) if vals else None for key, vals in {
                metric: [number(row, metric) for row in subset if number(row, metric) is not None]
                for metric in counters
            }.items()}}
    return {
        "name": meta["name"], "label": meta.get("label", meta["name"]), "csv": meta["csv"],
        "sample_count": len(rows), "measured_elapsed_us": elapsed[-1] if elapsed else 0,
        "actual_window": [int(rows[-1]["window_w"]), int(rows[-1]["window_h"])],
        "actual_drawable": [int(rows[-1]["drawable_w"]), int(rows[-1]["drawable_h"])],
        "frame_interval_us": stats(intervals),
        "strict_over_16_667_ms_count": sum(dt > REFRESH_US for dt in intervals),
        "strict_over_33_333_ms_count": sum(dt > LONG_US for dt in intervals),
        "approx_missed_refresh_slots_total": sum(missed_slots),
        "longest_intervals": [rows[i] for i in worst],
        "strict_60fps_every_interval": max(intervals) <= REFRESH_US,
        "distinct_stage_samples": len({r["stage_frame"] for r in rows}),
        "distinct_projection_samples": len(projected),
        "main_viewport_cpu_ms": stats(cpu), "main_viewport_gpu_ms": stats(gpu),
        "app_process_ms": stats(process_ms), "physics_process_ms": stats(physics_ms),
        "fps_monitor": stats(fps), "draw_calls": stats(draws), "primitives": stats(primitives),
        "video_mem_bytes": stats(video_mem), "texture_mem_bytes": stats(texture_mem),
        "viewport_cpu_ms": stats(viewport_cpu), "viewport_gpu_ms": stats(viewport_gpu),
        "counter_correlations_with_interval": correlations,
        "long_frame_counter_medians": long_frame_medians,
        "mix_source_evidence": meta.get("mix_source_evidence"),
        "mix_frame_evidence": mix_frame_evidence,
        "portrait_source_evidence": meta.get("portrait_source_evidence"),
        "portrait_frame_evidence": portrait_frame_evidence,
        "restore_evidence": meta.get("restore_evidence"),
        "gpu_timestamp_raw_count": len(gpu_raw),
        "gpu_timestamp_raw_range": [min(gpu_raw), max(gpu_raw)] if gpu_raw else None,
        "gpu_timestamp_note": "Raw Godot RenderingDevice timestamp markers are diagnostic device timeline points, not per-frame GPU duration.",
        "errors": errors,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("run_dir", type=Path, help="folder containing manifest.json and per-case CSVs")
    args = parser.parse_args()
    root = args.run_dir.expanduser().resolve()
    manifest_path = root / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    unit = manifest.get("monitor_clock_unit","seconds")
    cases = [analyze_case(root, meta, unit) for meta in manifest.get("cases", [])]
    errors = list(manifest.get("errors", []))
    if not cases or len({row["name"] for row in cases}) != len(cases):
        errors.append("missing or duplicate workload")

    errors += [f"{row['name']}: {error}" for row in cases for error in row.get("errors", [])]
    output = {
        "input_monitor_unit": unit, "schema": "wc-frame-times-analysis/1", "source_manifest": manifest_path.name,
        "thresholds": {"refresh_us": REFRESH_US, "long_frame_us": LONG_US,
                       "strict_comparisons": True, "nearest_rank_percentiles": [0.50, 0.95, 0.99],
                       "missed_slot_formula": "max(0, floor(interval_us / 16667) - 1); approximate only"},
        "engine": manifest.get("godot"), "renderer": manifest.get("renderer"),
        "adapter": manifest.get("adapter"), "requested_window": manifest.get("requested_window"),
        "actual_window": manifest.get("actual_window"), "actual_drawable": manifest.get("actual_drawable"),
        "gpu_timestamp_api": manifest.get("gpu_timestamp_api", False), "cases": cases, "errors": errors,
        "interpretation": "Intervals are post-draw wall-clock gaps. Same-row CPU and renderer counters are concurrent observations; this report does not claim any metric caused a long frame. GPU timestamp markers are diagnostic, not frame-duration attribution.",
    }
    output_path = root / "analysis.json"
    output_path.write_text(json.dumps(output, indent=2) + "\n")
    print("case,samples,p50_ms,p95_ms,p99_ms,>16.667ms,>33.333ms,approx_missed_slots,draws_p50,primitives_p50,gpu_marks")
    for row in cases:
        intervals = row.get("frame_interval_us", {})
        vals = [intervals.get(k) for k in ("p50_nearest_rank", "p95_nearest_rank", "p99_nearest_rank")]
        percentiles = [f"{value / 1000:.3f}" if value is not None else "" for value in vals]
        draws = row.get("draw_calls", {}).get("p50_nearest_rank")
        prims = row.get("primitives", {}).get("p50_nearest_rank")
        print(",".join([row["name"], str(row.get("sample_count", 0)), *percentiles,
                        str(row.get("strict_over_16_667_ms_count", 0)),
                        str(row.get("strict_over_33_333_ms_count", 0)),
                        str(row.get("approx_missed_refresh_slots_total", 0)),
                        f"{draws:.0f}" if draws is not None else "",
                        f"{prims:.0f}" if prims is not None else "",
                        str(row.get("gpu_timestamp_raw_count", 0))]))
    print(f"Analysis: {output_path}")
    if errors:
        print("ERRORS:", json.dumps(errors))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
