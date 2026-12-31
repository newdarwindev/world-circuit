#!/usr/bin/env python3
"""Create sanitized room-timing evidence in this directory from one or more runs."""
from __future__ import annotations
import argparse, csv, json, re, statistics, sys
from pathlib import Path
ROOM_BENCH = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOM_BENCH))
import report  # noqa: E402
OUT = Path(__file__).resolve().parent
COLUMNS = ["run", "workload", "sample_index", "process_interval_us", "post_draw_interval_us", "process_to_post_us", "feed_a_frames", "feed_b_frames", "desk_frames", "desk_drops", "film_frames", "film_drops", "draw_calls", "primitives"]
SOURCE_COLUMNS = {"process_interval_us":"process_interval_us", "post_draw_interval_us":"post_draw_interval_us", "process_to_post_us":"process_to_post_us", "feed_a_frames":"actor_a", "feed_b_frames":"actor_b", "desk_frames":"desk_frames", "desk_drops":"desk_drops", "film_frames":"film_frames", "film_drops":"film_drops", "draw_calls":"draw_calls", "primitives":"primitives"}

def parse_run(item):
    if "=" not in item: raise argparse.ArgumentTypeError("run must be TAG=directory")
    tag, directory = item.split("=", 1)
    if not re.fullmatch(r"[A-Z0-9_-]{1,16}", tag): raise argparse.ArgumentTypeError("run tag must be a short uppercase label")
    return tag, Path(directory)

def parse_setting(item):
    try:
        tag, value = item.split("=", 1)
        vsync_state, fps_text = value.split(",", 1)
        if not re.fullmatch(r"[A-Z0-9_-]{1,16}", tag): raise ValueError()
        if vsync_state not in ("enabled", "disabled", "unknown"): raise ValueError()
        fps_cap = int(fps_text) if fps_text else None
        if fps_cap is not None and fps_cap <= 0: raise ValueError()
        return tag, {"requested_vsync_state": vsync_state, "requested_fps_cap": fps_cap}
    except ValueError as error:
        raise argparse.ArgumentTypeError("setting must be TAG=enabled|disabled|unknown,FPS") from error

def package(items, settings):
    if len({tag for tag, _ in items}) != len(items): raise ValueError("run tags must be unique")
    packed=[]
    with (OUT/"raw-timing.csv").open("w",newline="",encoding="utf-8") as output:
        writer=csv.DictWriter(output,fieldnames=COLUMNS,lineterminator="\n"); writer.writeheader()
        for tag,folder in items:
            timing=json.loads((folder/"timing.json").read_text(encoding="utf-8"))
            if timing.get("schema")!="wc-room-timing/1": raise ValueError(f"{tag}: unsupported timing schema")
            with (folder/"timing.csv").open(newline="",encoding="utf-8") as source: rows=list(csv.DictReader(source))
            result=json.loads((folder/"results.json").read_text(encoding="utf-8")); run_workloads=[]
            for desc in timing.get("workloads",[]):
                workload=desc["workload"]; sample_rows=[r for r in rows if r.get("case")==workload]
                for index,row in enumerate(sample_rows,1):
                    clean={"run":tag,"workload":workload,"sample_index":index}
                    for out_name,source_name in SOURCE_COLUMNS.items():
                        value=row.get(source_name,"")
                        if not value or not str(value).isdigit(): raise ValueError(f"{tag}/{workload}/{index}: non-numeric {source_name}")
                        clean[out_name]=value
                    writer.writerow(clean)
                loaded=report.load_run(folder); measured=next(w for w in loaded["workloads"] if w["workload"]==workload)
                p=measured["post_draw_interval"]; saved=desc["post_draw_ms"]
                raw_max=max(int(r["post_draw_interval_us"]) for r in sample_rows)/1000
                actual=(p["samples"],p["p50_ms"],p["p95_ms"],p["p99_ms"],p["over_16_667_ms"],p["over_33_334_ms"],p["approx_missed_intervals"],round(raw_max,3))
                expected=(saved["n"],saved["p50"],saved["p95"],saved["p99"],saved["over_16_667"],saved["over_33_334"],saved["intervals_past_next_slot"],saved["max"])
                if actual!=expected: raise ValueError(f"{tag}/{workload}: raw CSV statistics disagree with timing.json")
                process=measured["process_interval"]; process_saved=desc["process_ms"]
                process_actual=(process["samples"],process["p50_ms"],process["p95_ms"],process["p99_ms"],process["over_16_667_ms"],process["over_33_334_ms"],process["approx_missed_intervals"])
                process_expected=(process_saved["n"],process_saved["p50"],process_saved["p95"],process_saved["p99"],process_saved["over_16_667"],process_saved["over_33_334"],process_saved["intervals_past_next_slot"])
                if process_actual!=process_expected: raise ValueError(f"{tag}/{workload}: raw process intervals disagree with timing.json")
                draw=[int(r["draw_calls"]) for r in sample_rows]; prim=[int(r["primitives"]) for r in sample_rows]
                totals={name:sum(int(r[alias]) for r in sample_rows) for name,alias in (("feed_a_frames","actor_a"),("feed_b_frames","actor_b"),("desk_frames","desk_frames"),("desk_drops","desk_drops"),("film_frames","film_frames"),("film_drops","film_drops"))}
                run_workloads.append({"workload":workload,"duration_s":desc["seconds"],"viewport":desc["viewport"],"detail":desc["detail"],"low_rigs":desc["low_rigs"],"n":p["samples"],"post_draw_ms":{"max_ms":round(raw_max,3),**{k:p[k] for k in ("p50_ms","p95_ms","p99_ms","over_16_667_ms","over_33_334_ms","approx_missed_intervals")}},"process_ms":measured["process_interval"],"upload_totals":totals,"draw_calls_mean":round(statistics.mean(draw),3),"draw_calls_min":min(draw),"draw_calls_max":max(draw),"primitives_mean":round(statistics.mean(prim),3),"primitives_min":min(prim),"primitives_max":max(prim)})
            checks=result.get("checks",[])
            packed.append({"run":tag,"renderer":timing["renderer"],"target_ms":timing["target_ms"],"period_s":timing["period"],"warmup_s":timing["warmup"],"window":timing["window"],**settings.get(tag,{"requested_fps_cap":None,"requested_vsync_state":None}),"validated_checks_passed":sum(bool(c.get("passed")) for c in checks),"validated_checks_total":len(checks),"errors_count":len(result.get("errors",[])),"workloads":run_workloads})
    summary={"schema":"wc-room-timing-evidence/1","source_schema":"wc-room-timing/1","percentile_method":"nearest rank: sorted[ceil(n*p)-1]","raw_csv":"raw-timing.csv; allowlisted numeric fields only","run_settings_note":"requested_fps_cap and requested_vsync_state are caller-supplied; wc-room-timing/1 does not record them","runs":packed}
    (OUT/"summary.json").write_text(json.dumps(summary,indent=2,sort_keys=True)+"\n",encoding="utf-8")

def main():
    parser=argparse.ArgumentParser(description=__doc__); parser.add_argument("--run",action="append",type=parse_run,required=True,help="repeat as TAG=directory"); parser.add_argument("--setting",action="append",type=parse_setting,default=[],help="repeat as TAG=VSyncState,FPS; use blank FPS when unknown"); args=parser.parse_args()
    try:
        settings=dict(args.setting)
        if len(settings)!=len(args.setting): raise ValueError("run settings tags must be unique")
        unknown=settings.keys()-{tag for tag,_ in args.run}
        if unknown: raise ValueError(f"settings supplied for missing run tags: {', '.join(sorted(unknown))}")
        package(args.run,settings)
    except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError) as error: print(f"headroom-package: {error}",file=sys.stderr); return 2
    print("wrote sanitized raw-timing.csv and summary.json in evidence/headroom"); return 0
if __name__=="__main__": raise SystemExit(main())
