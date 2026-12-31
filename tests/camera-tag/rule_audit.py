#!/usr/bin/env python3
"""Static contract audit for the G04 source; no game state is injected."""
import hashlib
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/camera-tag/index.html"
OUT = Path(__file__).resolve().parent / "rule-audit.json"


def require(label, condition):
    if not condition:
        raise AssertionError(label)
    return {"check": label, "status": "pass"}


def main():
    source = APP.read_text()
    checks = [
        require("launch marker remains unchanged", "/*C1_LAUNCH*/null" in source),
        require("only finite fixed-step state advances", "STEP=1/60" in source),
        require("sight lock is exactly 90 ticks at 60 Hz", "LOCK=90/60" in source),
        require("capture immunity is 120 ticks at 60 Hz", "TAG_IMMUNITY=120/60" in source),
        require("spawn shield remains three seconds", "immune:3" in source),
        require("same-tick final endpoint blocks capture", "reachedGoal&&s.index===s.goals.length-1&&s.time===0" in source),
        require("standard and challenge require active gates", "minimumGates:2" in source and "minimumGates:3" in source),
        require("approachable keeps the no-floor timeout", "minimumGates:0" in source),
        require("CPU tuning preserves line-of-sight gate", "state==='In frame'" in source and "clear(a,s.runner,s.room)" in source),
        require("guest/full presets remain 45/90 seconds", "time:guest?45:90" in source),
        require("assist message remains boolean", "assisted:wcAssisted" in source),
        require("new opaque retry token parser uses nonce and counter", "/^r-([0-9a-f]{32})-([1-9][0-9]*)$/" in source and "newRun.counter>oldRun.counter" in source),
        require("legacy numeric run IDs remain supported", "/^r([1-9][0-9]*)$/" in source),
        require("full identity guard remains intact", all(token in source for token in ("e.source===parent", "next?.entryId===wcIdentity.entryId", "next.modeVersion===wcIdentity.modeVersion", "next.route===wcIdentity.route"))),
        require("no wall clock or network API in game", not any(re.search(r"\b(?:fetch|XMLHttpRequest|WebSocket|Date\.now|setInterval)\b", source) for _ in [0])),
    ]
    result = {
        "source": APP.name,
        "source_sha256": hashlib.sha256(APP.read_bytes()).hexdigest(),
        "checks": checks,
        "status": "pass",
    }
    OUT.write_text(json.dumps(result, indent=2) + "\n")
    print("PASS", len(checks), "static rule/contract checks", result["source_sha256"])


if __name__ == "__main__":
    main()
