"""Offline acceptance driver. An empty destination isolates each run."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

from check_outputs import validate_output

NATIVE = Path(__file__).resolve().parents[1]
SOURCE = NATIVE.parent
PRACTICE = "room,cinema,face,feed,orbit,director,device,split,open,closed,delight,concern"
HEADLESS = ("poses", "features", "coats", "contacts", "clearance", "grip", "support", "optics", "registration",
            "navigation", "desk", "portrait-math")
RENDER = ("confidence", "overlays", "direction", "desk-render", "portrait", "gallery", "relay", "scouting", "scout-lite", "standard", "low", "survey", "turntable")
ROUNDS = ("map", "visits", "guests", "phones", "switching", "compact", "passport", "tracking", "playback", "observer")
GROUPS = dict(headless=HEADLESS, render=RENDER, rounds=ROUNDS, timing=("timing",))
ALIAS = {"scout-lite":"scouting","portrait-math":"portrait","desk-render":"desk","standard":"survey",
         "low":"survey","timing":"frame_times","compact":"switching"}
SUCCESS = {
    "confidence":"CONFIDENCE true",
    "relay":"RELAY true", "gallery":"GALLERY true", "scouting":"SCOUTING true", "support":"SUPPORT 2880 []",
    "features":"EXPRESSIONS ", "coats":"WC_COATS ", "contacts":"PAWS ", "grip":"GRIP ", "clearance":"DISPLAY ",
    "poses":"POSES_QA ", "optics":"OPTICS_RESULT ", "registration":"REGISTRATION_QA ",
    "navigation":"WC_NAV_REPORT ", "desk":"DESK CHECK PASS", "map":"MAP_DONE ",
    "visits":"VISITS true", "guests":"GUESTS true", "phones":"PHONES true", "switching":"MIX_DONE true",
    "direction":"DIRECTION_DONE ", "overlays":"OVERLAY_QA_RESULT ", "portrait":"PORTRAIT_TEST ",
    "turntable":"TURNTABLE ", "survey":"SURVEY_DONE ", "passport":"PASSPORT true",
    "tracking":"TRACKING_DONE ", "playback":"PLAYBACK_QA ", "observer":"OBSERVE_DONE ",
    "frame_times":"FRAME_TIMES_DONE ",
}
REPORT = {"features":"expressions", "navigation":"navigation", "switching":"mix",
          "overlays":"overlay-qa","portrait":"portraits","frame_times":"manifest"}
VIEWPORT = {"relay":"1490x920","direction":"1408x918", "map":"1410x896", "playback":"1272x832",
            "turntable":"576x576", "desk-render":"1024x576","overlays":"512x320",
            "survey":"1324x855","compact":"927x601","timing":"1920x1080",
            "portrait":"1140x642"}
EXTRA = {
    "confidence":["--clean"],
    "scout-lite":["--lite"],
    "direction":["--artist","eagle","--take", str(NATIVE/"tests/direction/eagle-desk-r1.godot-cues.json")],
    "map":["--start-game"],"tracking":["--artist","owl","--terminal"],
    "guests":["--artist","bear"],"portrait":["--hd","--shots","0,39,81,138"],
    "survey":["--sample","81","--views",PRACTICE],
    "standard":["--sample","68","--views","room,face","--lod","1"],
    "low":["--sample","68","--views","room,face","--lite"],
    "timing":["--duration","120","--warmup","10"],
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inventory(root):
    return {p.relative_to(root).as_posix(): sha(p) for p in sorted(root.rglob("*"))
            if p.is_file() and p.suffix not in (".uid",".import") and
            not any(part.startswith(".") for part in p.relative_to(root).parts)}


def command(args, job, folder):
    kind = ALIAS.get(job, job)
    entry = "res://qa/" + kind + ".gd"
    after = ["--qa", "--out", str(folder), *EXTRA.get(job, [])]
    if kind == "desk":
        entry = str(NATIVE/"tests/desk/desk_check.gd")
    if kind == "navigation":
        entry = str(NATIVE/"tests/navigation/navigation_smoke.gd")
        after = [str(folder/"navigation.json")]
    if kind == "coats":
        after = [str(folder/"coats.json")]
    headless = job in HEADLESS or kind == "observer"
    options = ["--headless"] if headless else ["--resolution",VIEWPORT.get(job,"1440x900")]
    if kind == "observer":
        options += ["--max-fps","120"]
    base = [str(args.engine),"--path",str(args.project),*options,"-s",entry,"--",*after]
    slot = SOURCE/"tools/browser_slot.py"
    if job in ROUNDS and slot.is_file():
        base = [sys.executable,"-B",str(slot), *base]
    return base


def validate(job, folder, log):
    kind = ALIAS.get(job, job)
    problems = []
    if SUCCESS[kind] not in log:
        problems.append("missing completion marker")
    if "ERROR:" in log:
        problems.append("engine or script error in log")
    if kind == "desk":
        return problems
    path = folder/(REPORT.get(kind, kind)+".json")
    if not path.is_file():
        return problems + ["missing " + path.name]
    try:
        body = json.loads(path.read_bytes())
    except ValueError:
        return problems + ["invalid " + path.name]
    problems.extend(validate_output(job,body))
    if isinstance(body, dict):
        for key in ("errors","failures","issues"):
            if body.get(key):
                problems.append(key)
        for key in ("passed","success","ok"):
            if body.get(key) is False:
                problems.append(key + " false")
    return problems


def run_job(args, job):
    folder = args.out/job
    folder.mkdir()
    cmd = command(args, job, folder)
    start = time.monotonic()
    logfile = folder/"engine.log"
    env = os.environ.copy()
    env.setdefault("WC_NODE", shutil.which("node") or "node")
    with logfile.open("wb") as stream:
        try:
            status = subprocess.run(cmd,cwd=SOURCE,env=env,stdout=stream,stderr=subprocess.STDOUT,
                                    timeout=900 if job == "timing" else 300).returncode
        except subprocess.TimeoutExpired:
            status = 124
    problems = validate(job,folder,logfile.read_text(errors="replace"))
    if status:
        problems.append("exit " + str(status))
    result = {"elapsed_s":round(time.monotonic()-start,3), "exit":status, "problems":problems,
              "outputs":inventory(folder), "passed":not problems}
    print(job, result["elapsed_s"], "FAILED " + str(problems) if problems else "OK", flush=True)
    return result


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine",type=Path,required=True,help="Godot 4.5.1 executable")
    parser.add_argument("--project",type=Path,default=NATIVE/"project")
    parser.add_argument("--group",choices=GROUPS,required=True)
    parser.add_argument("--jobs",help="Optional comma-separated subset within one group")
    parser.add_argument("--out",type=Path,required=True)
    args = parser.parse_args()
    args.engine, args.project, args.out = [p.resolve() for p in (args.engine, args.project, args.out)]
    if not args.engine.is_file() or not (args.project/"project.godot").is_file():
        parser.error("engine or project missing")
    if args.out.exists() or args.project == args.out or args.project in args.out.parents:
        parser.error("use a new destination outside the runtime project")
    group = GROUPS[args.group]
    jobs = args.jobs.split(",") if args.jobs else list(group)
    if not set(jobs).issubset(group) or len(jobs) != len(set(jobs)):
        parser.error("choose unique jobs from " + ", ".join(group))
    args.out.mkdir(parents=True)
    digest = hashlib.sha256(json.dumps(inventory(args.project),sort_keys=True).encode()).hexdigest()
    summary = {"schema":"wc-qualify/1","engine_sha256":sha(args.engine),"project_sha256":digest,
               "group":args.group,"selected":jobs,"results":{},"passed":False}
    output = args.out/"outputs.json"
    for job in jobs:
        print("Checking",job,flush=True)
        summary["results"][job] = run_job(args,job)
        summary["passed"] = len(summary["results"]) == len(jobs) and all(
            item["passed"] for item in summary["results"].values())
        output.write_text(json.dumps(summary,indent=2,sort_keys=True)+"\n",encoding="utf-8")
    # A successful measurement only means the samples were recorded.
    # Frame-time acceptance is an independent decision on the raw data.
    return 0 if summary["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
