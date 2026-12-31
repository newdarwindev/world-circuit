#!/usr/bin/env python3
"""Build the local Stean fixture selector from its pinned workshop catalog."""
from __future__ import annotations

import hashlib
import importlib.util
import json
from pathlib import Path
import os
import sys

WORKSHOP = Path.home() / "work/stean-workstation-demo-06-offline-20261227/platform/fixture_workshop.py"
PARTNER = Path(__file__).resolve().parent
OUTPUT = PARTNER / "fixture-selector.json"
TEMPLATE = PARTNER / "seat.template.html"
PAGE_OUTPUT = PARTNER / "seat.html"
WORKSHOP_SHA256 = "9297ef4e185848c43a633ba845f3369c714ad340c08c25c1a8b4a880ab9a33f6"
WORLDS = [
    {
        "id": "paper-bay/PB-01",
        "title": "Paper Bay · PB-01",
        "kind": "stean-player",
        "launchable": True,
        "source": "native/partners/stean/working-copy.html",
    },
    {
        "id": "world-circuit/play-shift",
        "title": "World Circuit · Play Shift",
        "kind": "local-godot-fixture",
        "command_id": "play-shift",
        "launchable": True,
    },
    {
        "id": "world-circuit/free-studio",
        "title": "World Circuit · Free Studio",
        "kind": "local-godot-fixture",
        "command_id": "free-studio",
        "launchable": True,
    },
]


def build() -> dict:
    if not WORKSHOP.is_file() or WORKSHOP.is_symlink():
        raise ValueError("Pinned fixture workshop is unavailable")
    workshop_hash = hashlib.sha256(WORKSHOP.read_bytes()).hexdigest()
    if workshop_hash != WORKSHOP_SHA256:
        raise ValueError("Fixture workshop pin mismatch")
    spec = importlib.util.spec_from_file_location("wc_fixture_workshop", WORKSHOP)
    if spec is None or spec.loader is None:
        raise ValueError("Could not load pinned fixture workshop")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    catalog = module.build_catalog("strix")
    selected = [catalog.rows[key] for key in ("game/2048", "game/gltron")]
    return {
        "schema": "wc-seat.fixture-selector/1",
        "source": {
            "kind": "Stean fixture_workshop source catalog",
            "path": str(WORKSHOP),
            "sha256": workshop_hash,
            "catalog_sha256": catalog.digest,
            "target": catalog.target,
            "catalog_entries": catalog.fixture_count,
            "host_runtime_checked": False,
        },
        "fixtures": WORLDS,
        "workshop_examples": [
            {**row, "launchable": False, "notice": "Catalog metadata only; no command is run."}
            for row in selected
        ],
    }


def main() -> int:
    data = build()
    template = TEMPLATE.read_text(encoding="utf-8")
    marker = "__FIXTURE_SELECTOR__"
    if template.count(marker) != 1:
        raise ValueError("Seat HTML template marker is missing or ambiguous")
    catalog_json = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    page = template.replace(marker, catalog_json)
    temp = OUTPUT.with_suffix(".json.pending")
    page_temp = PAGE_OUTPUT.with_suffix(".html.pending")
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    temp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(temp, OUTPUT)
    page_temp.write_text(page, encoding="utf-8")
    os.replace(page_temp, PAGE_OUTPUT)
    print(json.dumps({"output": PAGE_OUTPUT.name, "catalog": OUTPUT.name, "fixtures": len(data["fixtures"]), "workshop_examples": len(data["workshop_examples"]), "catalog_sha256": data["source"]["catalog_sha256"]}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
