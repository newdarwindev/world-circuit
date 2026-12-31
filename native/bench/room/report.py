#!/usr/bin/env python3
"""Offline report for wc-room-timing/1 JSON plus its paired timing.csv."""
from __future__ import annotations

import argparse
import csv
import json
import math
import sys
from pathlib import Path
from typing import Any

THRESHOLD_MS = 16.667
DOUBLE_THRESHOLD_MS = 33.334
UPLOAD_FIELDS = ("actor_a", "actor_b", "desk_frames", "desk_drops", "film_frames", "film_drops")


def percentile(values: list[float], fraction: float) -> float | None:
    ordered = sorted(values)
    if not ordered:
        return None
    return ordered[min(len(ordered) - 1, max(0, math.ceil(len(ordered) * fraction) - 1))]


def stats(values: list[float], target_ms: float = THRESHOLD_MS) -> dict[str, Any]:
    ordered = sorted(values)
    if not ordered:
        return {"samples": 0, "p50_ms": None, "p95_ms": None, "p99_ms": None,
                "over_16_667_ms": 0, "over_33_334_ms": 0,
                "approx_missed_intervals": 0}
    # Match room_timing.gd's nearest-slot estimate (round(interval / target) - 1).
    missed = sum(max(0, math.floor(value / target_ms + 0.5) - 1) for value in ordered)
    return {
        "samples": len(ordered),
        "p50_ms": percentile(ordered, .50),
        "p95_ms": percentile(ordered, .95),
        "p99_ms": percentile(ordered, .99),
        "over_16_667_ms": sum(value > THRESHOLD_MS for value in ordered),
        "over_33_334_ms": sum(value > DOUBLE_THRESHOLD_MS for value in ordered),
        "approx_missed_intervals": missed,
    }


def pearson(xs: list[float], ys: list[float]) -> float | None:
    if len(xs) != len(ys) or len(xs) < 2:
        return None
    mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
    dx, dy = [x - mx for x in xs], [y - my for y in ys]
    xx, yy = sum(x * x for x in dx), sum(y * y for y in dy)
    if xx == 0 or yy == 0:
        return None
    return sum(x * y for x, y in zip(dx, dy)) / math.sqrt(xx * yy)


def load_run(directory: str | Path) -> dict[str, Any]:
    root = Path(directory).expanduser().resolve()
    timing_path = root / "timing.json"
    csv_path = root / "timing.csv"
    results_path = root / "results.json"
    with timing_path.open(encoding="utf-8") as stream:
        timing = json.load(stream)
    if timing.get("schema") != "wc-room-timing/1":
        raise ValueError(f"{timing_path}: expected schema wc-room-timing/1")
    with csv_path.open(newline="", encoding="utf-8") as stream:
        raw_rows = list(csv.DictReader(stream))
    expected_columns = {"case", "post_draw_interval_us", "process_interval_us"}
    if not raw_rows or not expected_columns.issubset(raw_rows[0]):
        raise ValueError(f"{csv_path}: missing timing columns or has no sample rows")
    with results_path.open(encoding="utf-8") as stream:
        results = json.load(stream)

    workloads = []
    warnings = []
    for descriptor in timing.get("workloads", []):
        name = descriptor.get("workload")
        rows = [row for row in raw_rows if row.get("case") == name]
        post_us = [float(row["post_draw_interval_us"]) for row in rows if row.get("post_draw_interval_us") not in (None, "")]
        process_us = [float(row["process_interval_us"]) for row in rows if row.get("process_interval_us") not in (None, "")]
        post_ms = [value / 1000.0 for value in post_us]
        process_ms = [value / 1000.0 for value in process_us]
        target = float(timing.get("target_ms", THRESHOLD_MS))
        upload_totals = {field: sum(int(row.get(field) or 0) for row in rows) for field in UPLOAD_FIELDS}
        associations = {}
        # Same-row Pearson values are descriptive only: samples are temporally autocorrelated,
        # and the upload count is a simultaneous observation, not an independent treatment.
        for field in UPLOAD_FIELDS:
            pairs = [(interval, float(row[field] or 0)) for row, interval in zip(
                [row for row in rows if row.get("post_draw_interval_us") not in (None, "")], post_ms)]
            value = pearson([p[0] for p in pairs], [p[1] for p in pairs])
            if value is not None:
                associations[field] = {"pearson_r": value, "samples": len(pairs)}
        saved = descriptor.get("post_draw_ms", {})
        if int(saved.get("n", -1)) != len(post_ms):
            warnings.append(f"{name}: raw post-draw sample count {len(post_ms)} differs from timing.json n={saved.get('n')}")
        workloads.append({
            "workload": name,
            "duration_s": descriptor.get("seconds"),
            "render_detail": descriptor.get("detail"),
            "low_rigs": descriptor.get("low_rigs"),
            "viewport": descriptor.get("viewport"),
            "post_draw_interval": stats(post_ms, target),
            "process_interval": stats(process_ms, target),
            "upload_totals": upload_totals,
            "same_sample_interval_upload_associations": associations,
            "recorded_actions": descriptor.get("actions", []),
            "skipped_actions": descriptor.get("skipped", []),
            "desk_cue_requests": descriptor.get("cue_requests"),
            "desk_cues_first_last": [descriptor.get("first_cue"), descriptor.get("last_cue")],
            "recorded_simultaneous_uploads": descriptor.get("simultaneous_uploads"),
            "draw_calls_range": value_range(rows, "draw_calls"),
            "primitives_range": value_range(rows, "primitives"),
        })
    return {
        "source_directory": str(root),
        "renderer": timing.get("renderer"),
        "gpu": results.get("gpu"),
        "schema": timing.get("schema"),
        "target_ms": timing.get("target_ms"),
        "period_s": timing.get("period"),
        "warmup_s": timing.get("warmup"),
        "window": timing.get("window"),
        "limitations": timing.get("limitations"),
        "workloads": workloads,
        "warnings": warnings,
    }


def value_range(rows: list[dict[str, str]], field: str) -> dict[str, int] | None:
    values = [int(row[field]) for row in rows if row.get(field) not in (None, "")]
    return {"min": min(values), "max": max(values)} if values else None


def compare(left: dict[str, Any], right: dict[str, Any]) -> dict[str, Any]:
    fields = ("renderer", "gpu", "target_ms", "period_s", "warmup_s", "window")
    differences = [field for field in fields if left.get(field) != right.get(field)]
    left_by_name = {row["workload"]: row for row in left["workloads"]}
    right_by_name = {row["workload"]: row for row in right["workloads"]}
    common = sorted(left_by_name.keys() & right_by_name.keys())
    pairs = []
    for name in common:
        a, b = left_by_name[name], right_by_name[name]
        unlike = [field for field in ("render_detail", "low_rigs", "viewport") if a.get(field) != b.get(field)]
        pairs.append({"workload": name, "descriptor_differences": unlike,
                      "post_draw_interval": {"left": a["post_draw_interval"], "right": b["post_draw_interval"]},
                      "process_interval": {"left": a["process_interval"], "right": b["process_interval"]}})
    return {"metadata_fields_different": differences, "matched_workloads": pairs,
            "comparison_note": "These are paired labels, not a controlled engine-only comparison. Renderer, quality/detail, viewport, or other workload differences confound attribution."}


def build_report(left_path: str | Path, right_path: str | Path) -> dict[str, Any]:
    left, right = load_run(left_path), load_run(right_path)
    return {
        "schema": "wc-room-timing-report/1",
        "percentile_method": "nearest rank: sorted[ceil(n*p)-1]",
        "strict_thresholds_ms": [THRESHOLD_MS, DOUBLE_THRESHOLD_MS],
        "missed_interval_method": "approximate nearest target slots: sum(max(0, round(interval_ms/target_ms)-1)); not an observed dropped-frame count",
        "association_method": "same-row Pearson r between post-draw interval and raw per-sample upload delta; descriptive only, no causal interpretation",
        "runs": {"left": left, "right": right},
        "comparison": compare(left, right),
        "coverage_gaps": [
            "Each folder contains one timed trial per workload; there are no repeated-run confidence intervals.",
            "Renderer and quality/detail settings differ between these runs, so they do not isolate renderer cost.",
            "The capture does not measure physical scanout, end-to-end user input latency, or a remote/RDP transport.",
            "Upload-delta associations are reported only when both columns vary; no controlled upload-rate sweep is present.",
        ],
        "limits": [
            "Post-draw deltas are CPU-observed intervals around RenderingServer.frame_post_draw, not compositor presentation or physical scanout.",
            "Approximate missed intervals estimate how many target slots an interval spans; they do not identify which subsystem missed a frame.",
            "Same-row correlations are temporally autocorrelated and confounded by the workload; they do not establish cause.",
            "The runs use virtual display captures and are not RDP, physical-display, or user-input latency tests.",
        ],
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("left", help="first wc-room-timing/1 run directory")
    parser.add_argument("right", help="second wc-room-timing/1 run directory")
    parser.add_argument("--format", choices=("json", "text"), default="text")
    args = parser.parse_args(argv)
    try:
        report = build_report(args.left, args.right)
    except (OSError, ValueError, KeyError, TypeError, json.JSONDecodeError) as error:
        print(f"room-timing-report: {error}", file=sys.stderr)
        return 2
    if args.format == "json":
        print(json.dumps(report, indent=2, sort_keys=True))
    else:
        render_text(report)
    return 0


def render_text(report: dict[str, Any]) -> None:
    for label, run in report["runs"].items():
        print(f"{label}: {run['source_directory']} | {run['renderer']} | {run['gpu']}")
        print(f"  target {run['target_ms']} ms; period {run['period_s']} s; warmup {run['warmup_s']} s; window {run['window']}")
        for workload in run["workloads"]:
            p = workload["post_draw_interval"]
            print(f"  {workload['workload']}: post-draw n={p['samples']} p50/p95/p99={fmt(p['p50_ms'])}/{fmt(p['p95_ms'])}/{fmt(p['p99_ms'])} ms; >16.667={p['over_16_667_ms']}; >33.334={p['over_33_334_ms']}; approximate missed intervals={p['approx_missed_intervals']}")
            associations = workload["same_sample_interval_upload_associations"]
            if associations:
                rendered = ", ".join(f"{name} r={item['pearson_r']:+.3f} (n={item['samples']})" for name, item in sorted(associations.items()))
                print(f"    descriptive same-row upload association: {rendered}")
    print("Comparison:", report["comparison"]["comparison_note"])
    for workload in report["comparison"]["matched_workloads"]:
        if workload["descriptor_differences"]:
            print(f"  {workload['workload']} differs in: {', '.join(workload['descriptor_differences'])}")
    print("Coverage gaps:")
    for item in report["coverage_gaps"]:
        print(f"  - {item}")
    print("Limits: CPU post-draw timing; approximate missed intervals; no causation from correlations.")


def fmt(value: Any) -> str:
    return "n/a" if value is None else f"{value:.3f}"


if __name__ == "__main__":
    raise SystemExit(main())
