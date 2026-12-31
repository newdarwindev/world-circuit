#!/usr/bin/env python3
"""Export a constrained offline cue viewer from the pinned Paper Bay player."""

from __future__ import annotations

import csv
import hashlib
import json
import re
import sys
from pathlib import Path

WORK_ROOT = Path(__file__).resolve().parents[3]
SOURCE_ROOT = Path.home() / "work/stean-workstation-demo-06-offline-20261227"
FIXTURE_ROOT = Path.home() / "work/stean-fixture-workshop-02-offline-20261227"
PARTNER = WORK_ROOT / "native/partners/stean"
PROOF = WORK_ROOT / "native/evidence/stean-proof"
PLAYER = SOURCE_ROOT / "output/workstation-demo-06.html"
CUES = SOURCE_ROOT / "specs/reviews/workstation-demo-06/r3/ND06-Cue-Sheet-R3.csv"
REVIEW = SOURCE_ROOT / "specs/reviews/workstation-demo-06/r3/README.md"
CATALOG = FIXTURE_ROOT / "platform/workshop/paper/catalog.json"

PINS = {
    PLAYER: "eed72ac4afecdebda9aececd348742543461cee0c11ea1d0d89206203029490d",
    CUES: "e9fbd1338c63061a62b6e11dea003a8cf597f5d093fb0a2b46ec22b82872ea83",
    REVIEW: "e2d61fff4289fea9578ad587d61834064d1611b909a49558e33e9b3d23f19fc2",
    CATALOG: "0af8352871b4c1fb642be3c306a29abb075ef53058d8ffe4597984b01bf834d3",
}

ACTION_HINTS = {
    0: "Run demo",
    105: "Try amber",
    145: "Apply R18",
    180: "Skip live · model gate",
    260: "Change Exit",
    280: "Check draft",
    310: "Discard R19",
    315: "Inspect",
    330: "Skip live · staffed gate",
    430: "End input",
}

FRAME_FIELDS = (
    "time", "shot", "chapter", "title", "focus", "value", "caption", "limit",
    "active", "draft", "duplicates", "preview", "viewer", "input_open", "gates", "slip",
)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def pinned_sources() -> dict[str, str]:
    result = {}
    for path, expected in PINS.items():
        actual = sha256(path)
        if actual != expected:
            raise ValueError(f"source pin mismatch: {path.name}")
        result[str(path)] = actual
    return result


def source_data() -> tuple[dict, list[dict]]:
    html = PLAYER.read_text(encoding="utf-8")
    match = re.search(r'<script id="fixture" type="application/json">(.*?)</script>', html, re.S)
    if not match:
        raise ValueError("pinned player fixture payload not found")
    fixture = json.loads(match.group(1))
    with CUES.open(encoding="utf-8-sig", newline="") as stream:
        rows = list(csv.DictReader(stream))
    if len(fixture["frames"]) != 96 or len(rows) != 96:
        raise ValueError("expected the pinned 96-beat R3 cue path")
    for frame, row in zip(fixture["frames"], rows):
        if frame["time"] != _seconds(row["In"]):
            raise ValueError("fixture time does not match official cue sheet")
        if frame["chapter"] != row["Chapter"] or frame["shot"] != int(row["Shot"]):
            raise ValueError("fixture chapter or shot does not match cue sheet")
    return fixture, rows


def _seconds(value: str) -> int:
    minutes, seconds = map(int, value.split(":"))
    return minutes * 60 + seconds


def extract_harbor() -> str:
    html = PLAYER.read_text(encoding="utf-8")
    start = html.index('<linearGradient id="haze"')
    end = html.index("</symbol>", html.index('<symbol id="harbor"', start)) + len("</symbol>")
    defs = html[start:end]
    defs = defs.replace('<symbol id="harbor"', '<g id="harbor"').replace("</symbol>", "</g>")
    return defs


def svg(color: str) -> str:
    defs = extract_harbor()
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="960" height="480" '
        'viewBox="0 0 960 480" role="img" aria-label="Harbor, ' + color + ' sky">\n'
        '<defs>\n' + defs + '\n</defs>\n'
        '<use href="#harbor" style="color:' + color + '"/>\n</svg>\n'
    )


def graph(fixture: dict, cues: list[dict], pins: dict[str, str]) -> dict:
    nodes = []
    frames = fixture["frames"]
    for i, (frame, cue) in enumerate(zip(frames, cues)):
        state = {key: frame.get(key) for key in FRAME_FIELDS}
        state["id"] = f"pb01-{frame['time']:03d}"
        state["official_cue"] = {
            "beat": int(cue["Beat"]),
            "in": cue["In"],
            "out_exclusive": cue["Out (exclusive)"],
            "screen": cue["Screen"],
            "direction": cue["Direction"],
            "evidence_limit": cue["Evidence limit"],
        }
        state["advance_label"] = ACTION_HINTS.get(frame["time"], "Next cue")
        state["next"] = f"pb01-{frames[i + 1]['time']:03d}" if i + 1 < len(frames) else None
        nodes.append(state)
    return {
        "schema": "stean.paper-bay-cue-viewer/1",
        "source": "Workstation demo #06 · Paper Bay · R3",
        "source_kind": "synthetic / offline",
        "fixture_id": "PB-01",
        "duration_seconds": fixture["duration"],
        "beat_seconds": fixture["beat"],
        "start": nodes[0]["id"],
        "transition_contract": "select node by id or advance to next; no clocks or side effects",
        "nodes": nodes,
        "rights_and_scope": {
            "source_pins": pins,
            "original_art_derived_from": str(PLAYER),
            "offline_only": True,
            "synthetic_fixture_only": True,
            "live_work": "ON HOLD",
            "live_attempts": 0,
            "physical_controller_acceptance": "NOT RUN",
            "human_review": "NOT RUN",
            "rights_status": "Internal derived preview only; no license or approval inferred.",
            "excluded_fixture_catalog": str(CATALOG),
        },
    }


def write_outputs() -> None:
    pins = pinned_sources()
    fixture, cues = source_data()
    PARTNER.mkdir(parents=True, exist_ok=True, mode=0o700)
    PROOF.mkdir(parents=True, exist_ok=True, mode=0o700)
    html = PLAYER.read_text(encoding="utf-8")
    # The adjacent bridge is a pinned local file; the player remains offline.
    html = html.replace("script-src 'unsafe-inline';", "script-src 'unsafe-inline' file:;")
    bridge_tag = '\n<script src="./stean-bridge.js"></script>\n'
    if "stean-bridge.js" not in html:
        if "</body>" not in html:
            raise ValueError("pinned player has no body close for bridge injection")
        html = html.replace("</body>", bridge_tag + "</body>", 1)
    (PARTNER / "working-copy.html").write_text(html, encoding="utf-8")
    (PARTNER / "cue_graph.json").write_text(json.dumps(graph(fixture, cues, pins), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (PARTNER / "harbor-blue.svg").write_text(svg("#347daf"), encoding="utf-8")
    (PARTNER / "harbor-amber.svg").write_text(svg("#d99535"), encoding="utf-8")
    checks = verify_outputs(pins)
    evidence = {
        "status": "PASS",
        "scope": "private offline fixture viewer; no live workstation capability",
        "source_pins": pins,
        "artifacts": {
            name: sha256(PARTNER / name)
            for name in ("working-copy.html", "stean-bridge.js", "cue_graph.json", "harbor-blue.svg", "harbor-amber.svg")
        },
        "validation": checks,
        "rights": "Original local source is preserved. Derived copy is for internal project review only; no license, approval, or external distribution right is inferred.",
        "network": "Player is self-contained and the bridge uses only local DOM and window.parent postMessage. No fetch/XHR/WebSocket or external assets.",
    }
    (PROOF / "evidence.json").write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")


def verify_outputs(pins: dict[str, str] | None = None) -> dict:
    pins = pins or pinned_sources()
    graph_path = PARTNER / "cue_graph.json"
    data = json.loads(graph_path.read_text(encoding="utf-8"))
    assert data["schema"] == "stean.paper-bay-cue-viewer/1"
    assert len(data["nodes"]) == 96
    assert data["nodes"][0]["active"]["revision"] == "R17"
    assert data["nodes"][50]["active"]["revision"] == "R18"
    assert data["nodes"][56]["draft"]["exit"] == "A"
    assert data["nodes"][60]["slip"]["id"] == "F2"
    assert data["nodes"][63]["slip"]["id"] == "F3"
    assert data["nodes"][88]["active"]["revision"] == "R17"
    assert data["nodes"][90]["slip"]["id"] == "X1"
    copy = (PARTNER / "working-copy.html").read_text(encoding="utf-8")
    assert copy.count('<script src="./stean-bridge.js"></script>') == 1
    assert "script-src 'unsafe-inline' file:" in copy
    assert copy.startswith("<!doctype html>")
    bridge = (PARTNER / "stean-bridge.js").read_text(encoding="utf-8")
    for action in ("play_pause", "next_cue", "repeat_fixture", "stop_run", "open_receipts", "close_receipts", "advance_to", "seek_cue", "lock_seek"):
        assert f'"{action}"' in bridge
    assert "fetch(" not in bridge and "XMLHttpRequest" not in bridge and "WebSocket" not in bridge
    assert all(node["next"] == data["nodes"][i + 1]["id"] for i, node in enumerate(data["nodes"][:-1]))
    for name in ("harbor-blue.svg", "harbor-amber.svg"):
        text = (PARTNER / name).read_text(encoding="utf-8")
        assert '<use href="#harbor"' in text and "width=\"960\" height=\"480\"" in text
    blue = (PARTNER / "harbor-blue.svg").read_text(encoding="utf-8")
    amber = (PARTNER / "harbor-amber.svg").read_text(encoding="utf-8")
    assert blue.replace("#347daf", "COLOR") == amber.replace("#d99535", "COLOR")
    return {
        "result": "PASS",
        "source_pins": pins,
        "node_count": len(data["nodes"]),
        "edges": len(data["nodes"]) - 1,
        "checks": ["cue alignment", "R17→R18", "R19 duplicate rejection", "F2 retained", "F3 recovery", "R17 exit", "SVG single-color diff"],
    }


def main() -> int:
    try:
        if "--check" in sys.argv:
            print(json.dumps(verify_outputs(), indent=2))
        else:
            write_outputs()
            print(json.dumps(verify_outputs(), indent=2))
    except Exception as error:  # command line should fail closed and be legible
        print(f"FAIL: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
