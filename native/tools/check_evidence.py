"""Reconcile the claims in an extracted Studio release against saved measurements."""
import csv
import hashlib
import json
import math
import sys
from pathlib import Path
from check_outputs import validate_output


def need(ok, why):
    if not ok:
        raise ValueError(why)


def load(path):
    return json.loads(path.read_text())


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def timing(evidence):
    directory = evidence/"Timing"
    with (directory/"frames.csv").open() as stream:
        rows = list(csv.DictReader(stream))
    names = {"browser-room", "camera-two", "movie", "studio-mix", "portrait"}
    todo = {(t, h, w) for t in ("Default", "RC7-default") for h in ("Lion", "Strix") for w in names}
    for row in rows:
        label, host, name = row["run"], row["desktop"], row["workload"]
        todo.remove((label, host, name))
        base = directory/label/host
        manifest = load(base/"manifest.json")
        need(manifest["actual_drawable"] == [1920,1080] and not manifest["errors"], "timing dimensions")
        need(manifest["duration_seconds_per_case"] == 120 and manifest["warmup_seconds_per_case"] == 10,
             "timing protocol")
        with (base/(name+".csv")).open() as data:
            values = []
            for i,item in enumerate(csv.DictReader(data)):
                need(i == int(item["sequence"]) and item["case"] == name, "timing identity or gap")
                values.append(int(item["interval_us"]))
        values.sort()
        n = len(values)
        need(n == int(row["samples"]) and values[0]>0, "sample count")
        for q in (50,95,99):
            observed = values[math.ceil(n*q/100)-1]
            need(observed == round(1000*float(row[f"p{q}_ms"])), "p"+str(q))
        for budget in (16667,33333):
            count = sum(gap>budget for gap in values)
            need(count == int(row[f"over_{budget//1000}_{budget%1000}ms"]), "over-budget count")
        need(row["strict_outcome"] == ("FAIL" if values[-1]>16667 else "PASS"), "frame qualification")
        missed = sum(max(0,gap//16667-1) for gap in values)
        need(missed == int(row["approx_missed_refresh_slots"]), "refresh slot estimate")
    need(not todo, "missing timing workloads")


def check(kit):
    evidence = kit/"Evidence"
    expected = {}
    for line in (evidence/"Payload.sha256").read_text().splitlines():
        value, path = line.split("  ",1)
        need(path not in expected, "duplicate payload key")
        expected[path] = value
    # The preview tree additionally has source control ignore rules.
    del expected["bridge/.gitignore"]
    runtime = load(kit/"Runtime.json")["files"]
    installed = {p:r[1] for p,r in runtime.items() if p.startswith(("project/","bridge/"))}
    need(installed==expected, "preview and kit payload differ")
    project = {p[len("project/"):]:v for p,v in installed.items() if p.startswith("project/")}
    key = hashlib.sha256(json.dumps(project, sort_keys=True).encode()).hexdigest()
    for group, size in (("Headless",12),("Rendered",13),("Rounds",10)):
        directory = evidence/"Lion"/group
        summary = load(directory/"outputs.json")
        need(summary["passed"] and summary["project_sha256"]==key, group+" project identity")
        need(len(summary["results"]) == size, group+" count")
        for job,row in summary["results"].items():
            need(row["passed"] and row["exit"]==0 and not row["problems"], job)
            if job in ("desk","desk-render"):
                continue
            report, = list((directory/job).glob("*.json"))
            need(sha(report)==row["outputs"][report.name], job+" record")
            need(not validate_output(job,load(report)), job+" contract")
    checks = 0
    for group,jobs in (("render",{"gallery","relay","scouting","portrait","confidence"}),
                       ("rounds",{"switching","compact","phones","guests"})):
        batch=load(evidence/"Strix"/(group+"-outputs.json"))
        need(batch["passed"] and batch["project_sha256"]==key and set(batch["results"])==jobs, "Strix "+group)
        for job in jobs:
            path=evidence/"Strix"/(job+".json")
            report=load(path)
            row=batch["results"][job]
            need(row["passed"] and row["exit"]==0 and not row["problems"], "Strix "+job)
            need(sha(path) in row["outputs"].values(), "Strix digest "+job)
            need(not validate_output(job, report), job+" second renderer")
            checks+=len(report.get("checks",[]))
    need(checks==229, "Strix checks")
    gestures=load(evidence/"Art/gestures.json")
    need(len(gestures["actors"])==12 and gestures["passed"] and not gestures["failures"] and
         all(len(row)==10 and all(v is True for v in row.values()) for row in gestures["actors"].values()), "gestures")
    measures=load(evidence/"Art/windows.json")["meshes"]
    need(len(measures)==30 and len({(x["actor"],x["lite"]) for x in measures})==30 and
         all(0<x["draws"]<=6 and 0<x["triangles"]<1000 for x in measures), "window geometry")
    for n in "abc":
        need(not validate_output("confidence", load(evidence/"Recovery"/("Repeat-"+n+".json"))), "repeat "+n)
    lost=load(evidence/"Recovery/Prior-failure.json")
    need("return_to_room" in lost["failures"] and not lost["passed"], "prior failure must remain visible")
    reviews = load(evidence/"Blender/workshop.json")
    need(reviews["all_valid"] and len({r["actor"] for r in reviews["reviews"]})==17, "workshop")
    for row in reviews["reviews"]:
        need(expected[row["source"].removeprefix("native/")]==row["source_sha256"], "rig source")
    for item in load(kit/"Images/index.json").values():
        need(sha(kit/"Images"/item["image"])==item["sha256"], "playtest image")
    timing(evidence)
    print("Evidence matches 35 Lion groups, 229 Strix checks plus 12 portraits, 17 Blender source rigs and 20 frame traces.")


if __name__ == "__main__":
    check(Path(sys.argv[1]))
