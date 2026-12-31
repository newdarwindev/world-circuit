#!/usr/bin/env python3
"""Validate four Windowball rehearsal captures and report CPU-observed timings."""
from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import io
import itertools
import json
import sys
import zlib
from pathlib import Path

ARCHIVE = Path(__file__).resolve().parent / "evidence" / "arcade"
# FPS cap, vsync mode, worker decode, --lite
PROFILES = {
    "arc-time-04": (60, 1, True, False),
    "arc-time-05": (60, 1, False, False),
    "arc-time-06": (120, 0, True, False),
    "arc-time-07": (120, 0, True, True),
}
CONTROL, BROWSER, BOARD = CASES = (
    "room-only-control", "windowball-original-browser", "windowball-native-3d-board"
)
FIELDS = """case sample process_observed_usec post_draw_usec process_interval_us
post_draw_interval_us browser_received browser_received_delta browser_receipt_interval_ms
native_view_count native_view_count_delta native_view_interval_ms game_tick game_phase
device_is_browser wall_is_browser device_is_native_board wall_is_native_board
projection_path_ok decode_us publish_us arrival_to_texture_us jpeg_bytes""".split()
CHECKS = {
    "room rendered", "meeting room ready", "projection source desk opened",
    "Windowball selected", "Windowball browser source started",
    "four original browser frames arrived before play", "lens opened for live input",
    "Windowball play state advanced", "original browser is the room and wall texture",
    "native 3D board toggle accepted", "native 3D board reaches device and wall",
    "fresh Windowball source before native timing", "fresh Windowball advanced for native board",
    "fresh native board projected before timing", "browser original toggle restored",
    "all cadence cases recorded",
    *(case + " expected projection path" for case in CASES),
    *(case + " fixed camera" for case in CASES),
    *(case + " live Windowball tick advanced" for case in (BROWSER, BOARD)),
}
INTERVALS = {
    "post_draw": "post_draw_interval_ms",
    "browser_receipt": "browser_receiver_observed_interval_ms",
    "native_view": "native_view_count_interval_ms",
}
RECEIPT = {"decode_us": "decode_ms", "publish_us": "publish_ms",
           "arrival_to_texture_us": "parse_to_texture_ms"}
COUNTERS = {
    "browser": ("browser_received", "browser_receipt_interval_ms", "browser_receipt"),
    "native": ("native_view_count", "native_view_interval_ms", "native_view"),
}


def require(ok, label):
    if not ok:
        raise ValueError(f"invalid or inconsistent {label}")


def unique_fields(pairs):
    fields = dict(pairs)
    require(len(fields) == len(pairs), "duplicate JSON keys")
    return fields


def reject_nonfinite(value):
    raise ValueError(f"invalid JSON number {value}")


def read_json(raw):
    return json.loads(raw, object_pairs_hook=unique_fields, parse_constant=reject_nonfinite)


def stats(values_us, legacy=False):
    """Exact nearest ranks in integer microseconds. Legacy captures indexed one late."""
    values = sorted(values_us)
    n = len(values)
    result = {"samples": n, "over_16_667_ms": sum(t > 16667 for t in values),
              "over_33_334_ms": sum(t > 33334 for t in values)}
    for p in (50, 95, 99):
        i = min(n - 1, (n * p + 99) // 100 - 1 + int(legacy))
        result[f"p{p}_ms"] = values[i] / 1000 if n else None
    return result


def validate_checks(results, legacy):
    require(results["schema"] == "wc-studio-checks/1" and results["errors"] == []
            and results["renderer"] == "mobile"
            and isinstance(results["gpu"], str) and bool(results["gpu"].strip()), "QA metadata")
    checks = results["checks"]
    observed = {x["case"]: x["observed"] for x in checks}
    require(len(checks) == len(CHECKS) and set(observed) == CHECKS
            and all(x["passed"] is True for x in checks), "QA checks")
    desk = observed["projection source desk opened"]
    require(desk["opened"] is False if legacy else desk["panel"] == "screen-room",
            "source desk observation")
    original = observed["original browser is the room and wall texture"]
    board = observed["native 3D board reaches device and wall"]
    require(observed["meeting room ready"]["running"] is True
            and observed["Windowball selected"]["mode"] == "windowball"
            and observed["four original browser frames arrived before play"]["received"] >= 4
            and observed["lens opened for live input"]["magnify"] is True,
            "room or game setup")
    require(original["device_matches_browser"] is True and original["wall_matches_browser"] is True
            and observed["native 3D board toggle accepted"]["wanted"] is True
            and board["active"] is True and board["device_matches_board"] is True
            and board["wall_matches_board"] is True
            and observed["fresh native board projected before timing"]["active"] is True
            and observed["all cadence cases recorded"]["cases"] == 3
            and observed["browser original toggle restored"]["device_matches_browser"] is True,
            "case count or projection switch")
    fresh = observed["fresh Windowball source before native timing"]
    require(fresh["fresh_ready"] is True and fresh["old_source_stopped"] is True
            and fresh["fresh_received"] >= 4, "fresh game")
    return observed


def validate_case(case, observed, worker, count):
    name = case["case"]
    active, board = name != CONTROL, name == BOARD
    route = {f"{surface}_is_{texture}": name == expected
             for surface in ("device", "wall")
             for texture, expected in (("browser", BROWSER), ("native_board", BOARD))}
    textures = dict(route, source_active=active, browser_texture_available=active,
                    native_board_active=board)
    require(case["textures"] == textures and case["projection_sample_mismatches"] == 0
            and observed[name + " expected projection path"] == {
                "sample_count": count, "mismatched_samples": 0, "textures": textures,
            }, "projection checks")
    require(case["decode_worker"] is (active and worker), "decode worker")
    camera = case["fixed_camera"]
    require(camera == observed[name + " fixed camera"] and camera["stable"] is True
            and camera["position"] == camera["end_position"]
            and camera["fov_degrees"] == camera["end_fov_degrees"]
            and camera["position_drift_m"] == camera["angle_drift_radians"] == 0,
            "camera")
    start, end = case["visible_game_state_start"], case["visible_game_state_end"]
    if active:
        for state in (start, end):
            require(state["mode"] == "windowball" and state["phase"] == "play"
                    and state["round_status"] == "playing" and state["paused"] is False
                    and state["offline"] is True and state["board_items"] > 0, "live game")
        require(0 <= start["tick"] < end["tick"] and
                observed[name + " live Windowball tick advanced"] == {
                    "start": start["tick"], "end": end["tick"]}, "live ticks")
    else:
        require(start == end == {}, "control state")
    return {k: str(v).lower() for k, v in route.items()}


def measure_rows(rows, case, route):
    """Check the two clock streams and reconstruct event intervals at process time."""
    active, board = case["case"] != CONTROL, case["case"] == BOARD
    series = {key: [] for key in (*INTERVALS.values(), "process_interval_ms", *RECEIPT.values())}
    previous = {"native": case["native_view_count_start"], "browser": None}
    last_event = {}
    tick = case["visible_game_state_start"].get("tick", -1)
    post = process = jpeg_bytes = 0
    for number, row in enumerate(rows, 1):
        require(None not in row and None not in row.values() and int(row["sample"]) == number,
                f"row {number}")
        require(row["projection_path_ok"] == "true" and all(row[k] == v for k, v in route.items()),
                f"route at row {number}")
        current = int(row["game_tick"])
        require(row["game_phase"] == ("play" if active else "")
                and (current >= tick if active else current == -1), f"phase/tick at row {number}")
        tick = current
        before, after = int(row["process_observed_usec"]), int(row["post_draw_usec"])
        require(post < before <= after, f"timestamps at row {number}")
        for key, now, prior in (("process", before, process), ("post_draw", after, post)):
            delta = now - prior if prior else -1
            require(int(row[key + "_interval_us"]) == delta, f"{key} interval at row {number}")
            if prior:
                series[key + "_interval_ms"].append(delta)
        process, post = before, after
        for kind, (field, interval, metric) in COUNTERS.items():
            value, delta = int(row[field]), int(row[field + "_delta"])
            enabled = active if kind == "browser" else board
            require(delta in (0, 1) and value >= delta and (enabled or value == 0)
                    and (previous[kind] is None or value - previous[kind] == delta),
                    f"{kind} counter at row {number}")
            previous[kind] = value
            elapsed_ms = -1.0
            if delta:
                if kind in last_event:
                    elapsed = before - last_event[kind]
                    elapsed_ms = elapsed / 1000
                    series[INTERVALS[metric]].append(elapsed)
                last_event[kind] = before
            require(float(row[interval]) == elapsed_ms, f"{kind} interval at row {number}")

        size = int(row["jpeg_bytes"])
        times = [int(row[field]) for field in RECEIPT]
        if int(row["browser_received_delta"]):
            require(size > 0 and min(times) >= 0 and times[2] >= times[0] + times[1],
                    f"receipt at row {number}")
            for key, value in zip(RECEIPT.values(), times):
                series[key].append(value)
            jpeg_bytes += size
        else:
            require(size == 0 and times == [-1, -1, -1], f"unexpected receipt at row {number}")
    require(tick == case["visible_game_state_end"].get("tick", -1)
            and (not active or tick > int(rows[0]["game_tick"])), "final game tick")
    require(jpeg_bytes == case["displayed_jpeg_bytes"], "JPEG byte count")
    return series, jpeg_bytes


def summarize(case, rows, observed, worker, legacy):
    name = case["case"]
    route = validate_case(case, observed, worker, len(rows))
    require(len(rows) >= 2 and len(rows) == case["samples"] + 1, "interval count")
    span = int(rows[-1]["post_draw_usec"]) - int(rows[0]["process_observed_usec"])
    duration = case["duration_s"]
    # Bound the unobserved time before the first row. A truncated run is unusable.
    require(15 <= duration < 16 and 0 <= round(duration * 1e6) - span < 1_000_000,
            "duration or CSV coverage")
    series, jpeg_bytes = measure_rows(rows, case, route)
    require(bool(series["browser_receiver_observed_interval_ms"]) == (name != CONTROL)
            and bool(series["native_view_count_interval_ms"]) == (name == BOARD),
            "missing or unexpected source events")
    for key, values in series.items():
        require(case[key] == stats(values, legacy), key)
    metrics = {key: stats(values) for key, values in series.items()}
    thresholds = {f"{prefix}_{key}": value for prefix, field in INTERVALS.items()
                  for key, value in metrics[field].items() if key.startswith("over_")}
    thresholds["reported_separately_from_projection_checks"] = True
    require(case["timing_threshold_failures"] == thresholds, "threshold counts")

    # JSON counters are read after the final draw. CSV counters precede that draw.
    receipts = len(series["decode_ms"])
    views = sum(int(row["native_view_count_delta"]) for row in rows)
    extra_receipts = case["browser_frames_received"] - receipts
    extra_views = case["native_view_count_delta"] - views
    require(0 <= extra_receipts <= int(name != CONTROL)
            and 0 <= extra_views <= int(name == BOARD)
            and case["unobserved_browser_frame_increments"] == 0
            and case["unobserved_native_view_count_increments"] == 0
            and case["native_view_count_end"] == int(rows[-1]["native_view_count"]) + extra_views,
            "end counters")
    discarded = case["discarded_pictures"]
    require(type(discarded) is int and discarded >= 0 and (name != CONTROL or discarded == 0),
            "discarded pictures")
    return {
        "case": name, "duration_s": duration, "observations": len(rows),
        "phase": rows[0]["game_phase"] or None,
        "tick_range": [int(rows[0]["game_tick"]), int(rows[-1]["game_tick"])] if name != CONTROL else None,
        "receipt_observations": receipts, "view_observations": views,
        "receipts_after_last_process_sample": extra_receipts,
        "views_after_last_process_sample": extra_views,
        "discarded_pictures": discarded, "observed_jpeg_bytes": jpeg_bytes,
        **metrics,
    }


def read_inputs(folder):
    path = folder / "arcade-cadence.csv"
    compressed = path.with_suffix(".csv.gz")
    require(path.exists() != compressed.exists(), "raw CSV selection")
    return {
        path.name: path.read_bytes() if path.exists() else gzip.decompress(compressed.read_bytes()),
        "arcade-cadence.json": (folder / "arcade-cadence.json").read_bytes(),
        "results.json": (folder / "results.json").read_bytes(),
    }


def analyze(inputs, profile, legacy):
    cap, vsync, worker, lite = profile
    data = read_json(inputs["arcade-cadence.json"])
    results = read_json(inputs["results.json"])
    expected = {
        "schema": "wc-arcade-cadence/1", "mode": "windowball", "duration_target_s": 15,
        "renderer": "mobile", "window_size": [1440, 900], "cadence_target_ms": 16.667,
        "twice_target_ms": 33.334, "failures": [], "fps_cap": cap, "vsync_mode": vsync,
    }
    require(all(data.get(k) == v for k, v in expected.items()), "capture metadata")
    if not legacy:
        require(data.get("percentile_method") == "nearest-rank" and data.get("lite") is lite,
                "percentile method or quality setting (unrecognized legacy files)")
    observed = validate_checks(results, legacy)
    reader = csv.DictReader(io.StringIO(inputs["arcade-cadence.csv"].decode("utf-8")), strict=True)
    require(reader.fieldnames == FIELDS, "CSV header")
    groups = [(name, list(group)) for name, group in itertools.groupby(reader, lambda r: r["case"])]
    cases = data["projection_cases"]
    require(tuple(name for name, _ in groups) == tuple(c["case"] for c in cases) == CASES,
            "case sequence")
    camera = cases[0]["fixed_camera"]
    summaries = []
    prior_end = 0
    for case, (name, rows) in zip(cases, groups):
        try:
            require(case["fixed_camera"] == camera, "camera across cases")
            require(int(rows[0]["process_observed_usec"]) > prior_end, "case order")
            summaries.append(summarize(case, rows, observed, worker, legacy))
            prior_end = int(rows[-1]["post_draw_usec"])
        except ValueError as exc:
            raise ValueError(f"{name}: {exc}") from exc
    return {
        "gpu": results["gpu"], "camera": camera, "checks_passed": len(observed),
        "fps_cap": cap, "vsync_mode": vsync, "decode_worker": worker,
        "lite": lite, "lite_source": "run instructions" if legacy else "capture",
        "legacy_capture": legacy, "cases": summaries,
    }


def compare(root):
    legacy_hashes = read_json((ARCHIVE / "legacy-sha256.json").read_text())
    runs = {}
    for name, profile in PROFILES.items():
        try:
            inputs = read_inputs(root / name)
            hashes = {key: hashlib.sha256(value).hexdigest() for key, value in inputs.items()}
            runs[name] = analyze(inputs, profile, hashes == legacy_hashes[name])
        except (ValueError, KeyError, TypeError, AttributeError, OSError, EOFError,
                csv.Error, zlib.error) as exc:
            raise ValueError(f"{name}: {exc}") from exc
    first = runs["arc-time-04"]
    for run in runs.values():
        for key in ("camera", "gpu", "legacy_capture"):
            require(run[key] == first[key], f"{key} across runs")
    warnings = []
    if first["legacy_capture"]:
        warnings = [
            "Archived JSON used one index past nearest rank, capped at the last sample. "
            "This report corrects the percentiles from CSV. All threshold counts agree.",
            "The source desk check passed with opened=false in each archive. "
            "That field describes source activity and cannot verify the panel opened.",
            "The archived inputs omit --lite. Quality labels come from the launch instructions.",
        ]
    return {
        "schema": "wc-arcade-comparison/1", "renderer": "mobile", "window_size": [1440, 900],
        "strict_thresholds_us": [16667, 33334], "percentile_method": "sorted[ceil(n*p)-1]",
        "boundary": "CPU observations of Godot frame_post_draw, receipts and view requests. "
                    "Physical presentation and end-to-end latency were not measured.",
        "warnings": warnings, "runs": runs,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, nargs="?", default=ARCHIVE,
                        help="parent of arc-time-04 through arc-time-07 (default: bundled evidence)")
    parser.add_argument("--check", action="store_true", help="verify against the archived summary")
    args = parser.parse_args(argv)
    try:
        report = compare(args.root)
        output = json.dumps(report, indent=2, sort_keys=True, allow_nan=False) + "\n"
        if args.check:
            require(output.encode() == (ARCHIVE / "summary.json").read_bytes(), "archived summary")
    except (OSError, ValueError) as exc:
        parser.exit(1, f"Arcade evidence rejected: {exc}\n")
    if args.check:
        print("Verified 4 runs and 12 windows against summary.json.")
        for warning in report["warnings"]:
            print(warning, file=sys.stderr)
    else:
        sys.stdout.write(output)


if __name__ == "__main__":
    main()
