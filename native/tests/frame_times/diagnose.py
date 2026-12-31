"""Read back RC8 post-draw diagnostics. No inference about scanout or attribution."""
import argparse
import csv
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path

EXPECTED = {"browser-room": {"root", "browser"}, "camera-two": {"root", "camera"},
            "movie": {"root"}, "studio-mix": {"root", "camera", "browser", "mix"},
            "portrait": {"root", "portrait"}}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def describe(data):
    if not data:
        return None
    ordered = sorted(data)
    return {k: round(ordered[math.ceil(len(ordered)*p)-1], 4) for k, p in
            (("p50", .50), ("p95", .95), ("p99", .99), ("max", 1))}


def analyze(directory):
    meta = json.loads((directory / "manifest.json").read_bytes())
    require(meta["schema"] == "wc-pacing/1" and not meta["errors"], "engine diagnostics")
    require(meta["actual_drawable"] == meta["actual_window"] == [1920, 1080], "1080p target")
    seen = set()
    groups = defaultdict(list)
    cases = []
    for c in meta["cases"]:
        group = c["name"], c["method"]
        ident = (*group, c["trial"])
        require(ident not in seen and ident[0] in EXPECTED and ident[1] in {"marks", "views", "rows"}, "unrecognized case")
        seen.add(ident)
        name, method, trial = ident
        expected = f"{method}-{trial}/{name}.csv"
        require(c["csv"] == expected and name in EXPECTED, "wrong trial")
        target = directory / expected
        if method == "views":
            require(set(c["measured_viewports"]) == EXPECTED[name], "missing viewport " + name)
            require(all(min(v) > 1 for v in c["measured_viewports"].values()), "bad viewport dimensions")
        if method == "rows":
            for label in ("mix_bad_frame_count", "portrait_bad_frame_count"):
                require(not c.get(label), "source changed")
        with target.open(newline="") as stream:
            rows = list(csv.DictReader(stream))
        require(len(rows) == c["sample_count"] >= 2, "sample count")
        elapsed = 0
        intervals = []
        counters = defaultdict(list)
        for row in rows:
            delta = int(row["interval_us"])
            elapsed += delta
            require(delta > 0 and elapsed == int(row["elapsed_us"]), "timeline")
            intervals.append(delta / 1000.0)
            for key, value in row.items():
                if method == "views" and key.endswith(("_gpu_ms", "_cpu_ms")):
                    v = float(value)
                    require(math.isfinite(v) and v >= 0, "counter")
                    if v > 0:
                        counters[key].append(v)
                    else:
                        counters[key]
        require(elapsed >= c["requested_seconds"]*1e6 - 1, "truncated trial")
        groups[group].extend(intervals)
        cases.append(dict(name=name, method=method, trial=trial, intervals=len(rows), elapsed_us=elapsed,
                          interval_ms=describe(intervals), csv=expected, sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
                          viewport_counters_ms={k: {"positive": len(v), "positive_ms": describe(v)} for k, v in counters.items()}))
    require(seen and len(seen) == len(groups)*meta["diagnostic"]["repetitions"], "missing repetitions")
    output = {k: meta[k] for k in ("adapter", "godot", "actual_drawable", "vsync_mode", "cap", "diagnostic",
                                  "duration_seconds_per_case", "warmup_seconds_per_case")}
    output.update(schema="wc-pacing-summary/1", trials=cases,
                  pooled=[dict(name=g[0], method=g[1], count=len(v), over_16667_us=sum(x > 16.667 for x in v),
                               over_33333_us=sum(x > 33.333 for x in v), interval_ms=describe(v))
                          for g, v in sorted(groups.items())])
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    report = analyze(args.directory)
    (args.directory / "summary.json").write_text(json.dumps(report, sort_keys=True, indent=2) + "\n")
    print(report["adapter"], report["diagnostic"]["screen_hz"], report["cap"], report["vsync_mode"])
    for s in report["pooled"]:
        print(s["name"], s["method"], *s["interval_ms"].values(), "over33", s["over_33333_us"])
