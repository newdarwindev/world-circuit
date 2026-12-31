#!/usr/bin/env python3
"""Read-only cross-check of a packaged World Circuit handoff's gameplay evidence.

This complements (and does not replace) verify.py. It checks result rows,
reload snapshots, replay observations, and per-run trace sidecars when present.
It never opens the app or changes the release folder.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import sys
from pathlib import Path

ALL_MODES = {
    "portal-arcade", "zoo-shift", "game-mutation", "camera-tag",
    "world-anarchy", "windowball", "perspective-break", "director-cut",
}
HEX = re.compile(r"^[0-9a-f]{64}$")


class Audit:
    def __init__(self, root: Path, require_full: bool):
        self.root = root.resolve()
        self.require_full = require_full
        self.findings: list[dict[str, str]] = []
        self.journeys: list[Path] = []
        self.stage = "A"

    def add(self, severity: str, where: str, message: str) -> None:
        self.findings.append({"severity": severity, "where": where, "message": message})

    def read_json(self, path: Path):
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:
            self.add("FAIL", str(path.resolve().relative_to(self.root)), f"invalid JSON: {exc}")
            return None

    def inspect(self) -> dict:
        manifest_path = self.root / "Manifest.json"
        if not manifest_path.is_file():
            self.add("FAIL", "Manifest.json", "missing handoff manifest")
            return self.result()
        manifest = self.read_json(manifest_path)
        if not isinstance(manifest, dict):
            return self.result()
        self.stage = str(manifest.get("stage", "A"))
        app_sha = manifest.get("app_sha256")
        app = self.root / "World-Circuit.html"
        if not app.is_file() or not isinstance(app_sha, str) or digest(app) != app_sha:
            self.add("FAIL", "World-Circuit.html", "app bytes do not match Manifest.json app_sha256")

        rows = manifest.get("tests")
        if not isinstance(rows, list):
            self.add("FAIL", "Manifest.json/tests", "expected evidence catalog array")
            rows = []
        catalog = {r.get("id"): r for r in rows if isinstance(r, dict)}
        try:
            table = list(csv.DictReader((self.root / "TESTS.csv").read_text().splitlines()))
            expected_rows = [{k: str(v) for k, v in r.items()} for r in rows if isinstance(r, dict)]
            if table != expected_rows:
                self.add("FAIL", "TESTS.csv", "catalog rows differ from Manifest.json/tests")
        except Exception as exc:
            self.add("FAIL", "TESTS.csv", f"cannot read evidence catalog: {exc}")

        for key, row in catalog.items():
            target = self.root / str(row.get("evidence", ""))
            if not target.exists() or not target.resolve().is_relative_to(self.root):
                self.add("FAIL", f"TESTS.csv/{key}", "catalog evidence path is missing or escapes the handoff")
                continue
            bucket = self.root / "Evidence" / str(key)
            packaged_count = sum(1 for p in bucket.rglob("*") if p.is_file()) if bucket.is_dir() else int(target.is_file())
            try:
                declared_count = int(row.get("files", "0"))
            except (TypeError, ValueError):
                declared_count = -1
            if packaged_count != declared_count:
                self.add("FAIL", f"TESTS.csv/{key}", f"file count says {declared_count}, packaged {packaged_count}")
            if target.suffix == ".json" and target.is_file():
                item = self.read_json(target)
                if row.get("outcome") == "PASS" and isinstance(item, dict) and item.get("status") != "PASS":
                    self.add("FAIL", f"TESTS.csv/{key}", f"catalog says PASS but summary status is {item.get('status')!r}")

        if not any((self.root / "Source.zip").is_file() for _ in (0,)):
            self.add("FAIL", "Source.zip", "missing source archive")
        else:
            self.inspect_source(manifest)

        evidence = self.root / "Evidence"
        if not evidence.is_dir():
            self.add("FAIL", "Evidence", "missing packaged evidence folder")
            return self.result()
        for report_path in sorted(evidence.rglob("*.json")):
            report = self.read_json(report_path)
            if not isinstance(report, dict):
                continue
            rel = report_path.relative_to(self.root).as_posix()
            if isinstance(report.get("modes"), list) and report.get("name") == "journey":
                self.journeys.append(report_path)
                self.inspect_journey(report_path, report, app_sha)
            if report.get("status") == "PASS":
                self.inspect_pass_summary(rel, report, app_sha, catalog)

        if self.require_full:
            full = [p for p in self.journeys if self.is_full_journey(self.read_json(p))]
            if not full:
                self.add("FAIL", "Evidence", "no PASS journey report proves all eight distinct modes")
        elif not self.journeys:
            self.add("OPEN", "Evidence", "no packaged hub journey JSON found")

        return self.result()

    def inspect_source(self, manifest: dict) -> None:
        # The archive is already checked by the built-in verifier. This check
        # catches omissions of the independently reviewed acceptance harnesses.
        import zipfile
        try:
            with zipfile.ZipFile(self.root / "Source.zip") as zf:
                names = set(zf.namelist())
        except Exception as exc:
            self.add("FAIL", "Source.zip", f"cannot inspect archive: {exc}")
            return
        if "tests/hub/journey.py" not in names:
            self.add("FAIL", "Source.zip", "integrated journey harness is absent")
        if "tests/stages/depth.py" not in names:
            self.add("OPEN", "Source.zip", "tests/stages/depth.py is absent; G07 deep recovery/13-angle assertions are not packaged")
        if not any(n.startswith("tests/hub/") and n.endswith("film.py") for n in names):
            self.add("FAIL", "Source.zip", "replay/watch assertions are absent")

    def inspect_pass_summary(self, rel: str, report: dict, app_sha: str, catalog: dict) -> None:
        if report.get("failure"):
            self.add("FAIL", rel, "PASS report also carries a failure field")
        for key in ("requests", "errors", "console_errors", "page_errors", "network_requests"):
            if report.get(key):
                self.add("FAIL", rel, f"PASS report has nonempty {key}")
        # A current integrated journey ought to name the sealed handoff build.
        if report.get("name") == "journey" and report.get("app_sha256") != app_sha:
            self.add("FAIL", rel, "journey app_sha256 differs from packaged app")

    def inspect_journey(self, path: Path, report: dict, app_sha: str) -> None:
        rel = path.resolve().relative_to(self.root).as_posix()
        modes = report["modes"]
        ids, entries, runs, results = [], [], [], []
        rows = []
        for index, item in enumerate(modes):
            tag = f"{rel}/modes[{index}]"
            if not isinstance(item, dict) or not isinstance(item.get("terminal"), dict):
                self.add("FAIL", tag, "missing observed terminal object")
                continue
            terminal = item["terminal"]
            mode = item.get("mode")
            rows.append(terminal)
            ids.append(mode)
            entries.append(terminal.get("entryId"))
            runs.append(terminal.get("runId"))
            results.append(terminal.get("resultId"))
            if terminal.get("modeId") != mode or terminal.get("modeVersion") != "v1":
                self.add("FAIL", tag, "mode identity/version mismatch")
            if terminal.get("outcome") != "win" or terminal.get("assisted") is not False or terminal.get("route") != "standalone":
                self.add("FAIL", tag, "terminal is not an unassisted standalone win")
            if terminal.get("qualifying") is not True:
                self.add("FAIL", tag, "terminal is not marked qualifying")
            if terminal.get("resultId") != "result-" + str(terminal.get("runId")):
                self.add("FAIL", tag, "resultId is not derived from runId")
            if not item.get("film"):
                self.add("OPEN", tag, "row reports no saved replay clip")
            self.inspect_track(path.parent, mode, terminal, item, tag)

        for label, values in (("mode", ids), ("entryId", entries), ("runId", runs), ("resultId", results)):
            present = [x for x in values if isinstance(x, str)]
            if len(present) != len(values) or len(set(present)) != len(present):
                self.add("FAIL", rel, f"{label} values are missing or duplicated")
        if report.get("status") == "PASS" and len(ids) == 8 and set(ids) != ALL_MODES:
            self.add("FAIL", rel, "eight-mode PASS does not contain exactly the catalog modes")
        if report.get("status") == "PASS" and len(ids) != len(set(ids)):
            self.add("FAIL", rel, "PASS journey repeats a mode")

        after = report.get("after_reload")
        if isinstance(after, dict):
            if after.get("history") != rows:
                self.add("FAIL", rel, "after_reload.history differs from observed terminal rows/order")
            if sorted(after.get("badges", [])) != sorted(x for x in ids if isinstance(x, str)):
                self.add("FAIL", rel, "after_reload badges do not match distinct saved result modes")
            expected_clips = {x for x in results if isinstance(x, str)}
            if not expected_clips.issubset(set(after.get("clips", []))):
                self.add("FAIL", rel, "after_reload is missing one or more result clips")
        elif report.get("status") == "PASS":
            self.add("FAIL", rel, "PASS journey has no after_reload snapshot")

        playback = report.get("playback")
        if isinstance(playback, list):
            by_mode = {x.get("mode"): x.get("observed") for x in playback if isinstance(x, dict)}
            if set(by_mode) != set(ids):
                self.add("FAIL", rel, "playback modes differ from saved result modes")
            for mode, observed in by_mode.items():
                if not isinstance(observed, dict) or observed.get("status") != "matched" or not isinstance(observed.get("checks"), int) or observed["checks"] < 2:
                    self.add("FAIL", rel, f"{mode} replay lacks a matched multi-check observation")
            for item in playback:
                if not isinstance(item, dict) or not isinstance(item.get("observed"), dict):
                    continue
                before, watched = item.get("before_watch"), item.get("after_watch")
                if not isinstance(before, dict) or not isinstance(watched, dict):
                    level = "FAIL" if self.stage >= "B" and report.get("status") == "PASS" else "OPEN"
                    self.add(level, rel, f"{item.get('mode')} playback lacks before/after watch ledger snapshots")
                    continue
                required = {"history", "profileRevision", "badges", "cosmetics", "resultCount", "durableWrites"}
                missing = (required - before.keys()) | (required - watched.keys())
                if missing:
                    self.add("FAIL", rel, f"{item.get('mode')} watch snapshots omit ledger fields: {sorted(missing)}")
                else:
                    changed = sorted(key for key in required if before.get(key) != watched.get(key))
                    if changed:
                        self.add("FAIL", rel, f"{item.get('mode')} watch changed saved progression fields: {changed}")
        elif report.get("status") == "PASS":
            self.add("FAIL", rel, "PASS journey has no playback results")

        if report.get("status") == "PASS" and report.get("app_sha256") != app_sha:
            self.add("FAIL", rel, "PASS journey is not bound to packaged app digest")
        if report.get("status") != "PASS":
            self.add("OPEN", rel, f"journey status is {report.get('status')!r}; it cannot close a PASS gate")

    def inspect_track(self, folder: Path, mode, terminal: dict, item: dict, context: str) -> None:
        track = folder / f"{mode}-track.json"
        if not track.is_file():
            if item.get("film"):
                self.add("FAIL", context, "film=true but matching track sidecar is absent")
            return
        data = self.read_json(track)
        if not isinstance(data, dict):
            return
        attempt, pins = data.get("attempt"), data.get("pins")
        if not isinstance(attempt, dict) or not isinstance(pins, dict):
            self.add("FAIL", str(track.relative_to(self.root)), "trace lacks attempt/pins")
            return
        if (pins.get("modeId"), attempt.get("modeId"), attempt.get("modeVersion"), attempt.get("route")) != (mode, mode, terminal.get("modeVersion"), terminal.get("route")):
            self.add("FAIL", str(track.relative_to(self.root)), "trace mode/version/route differs from terminal")
        for field in ("entryId", "runId", "resultId"):
            if attempt.get(field) != terminal.get(field):
                self.add("FAIL", str(track.relative_to(self.root)), f"trace attempt {field} differs from terminal")
        terminals = data.get("setup", {}).get("terminals", [])
        if not any(isinstance(t, dict) and t.get("outcome") == terminal.get("outcome") and t.get("score") == terminal.get("score") and t.get("assisted") == terminal.get("assisted") for t in terminals):
            self.add("FAIL", str(track.relative_to(self.root)), "trace setup terminals do not contain the observed score/outcome")
        digest_value = data.get("digest")
        if not isinstance(digest_value, str) or not HEX.fullmatch(digest_value):
            self.add("FAIL", str(track.relative_to(self.root)), "trace digest is not a SHA-256 hex string")
        checkpoints = data.get("checkpoints")
        events = data.get("events")
        if not isinstance(checkpoints, list) or not checkpoints or not isinstance(checkpoints[0], dict) or checkpoints[0].get("tick") != 0:
            self.add("FAIL", str(track.relative_to(self.root)), "trace has no tick-zero checkpoint")
        elif any(not isinstance(c, dict) or not isinstance(c.get("tick"), int) or not HEX.fullmatch(str(c.get("stateChecksum", ""))) or not HEX.fullmatch(str(c.get("eventChecksum", ""))) for c in checkpoints):
            self.add("FAIL", str(track.relative_to(self.root)), "trace checkpoint fields/checksum formats are invalid")
        elif any(a["tick"] >= b["tick"] for a, b in zip(checkpoints, checkpoints[1:])):
            self.add("FAIL", str(track.relative_to(self.root)), "trace checkpoint ticks are not strictly increasing")
        elif isinstance(events, list):
            for cp in checkpoints:
                prefix = [event for event in events if isinstance(event, dict) and isinstance(event.get("tick"), int) and event["tick"] <= cp["tick"]]
                if checksum(prefix) != cp["eventChecksum"]:
                    self.add("FAIL", str(track.relative_to(self.root)), f"event prefix checksum mismatch at tick {cp['tick']}")
                    break
        else:
            self.add("FAIL", str(track.relative_to(self.root)), "trace events are missing")
        record_path = folder / f"{mode}-record.json"
        if record_path.is_file():
            record = self.read_json(record_path)
            if isinstance(record, dict):
                self.inspect_record(record_path, record, data, terminal)
        else:
            level = "FAIL" if self.stage >= "B" else "OPEN"
            self.add(level, str(track.relative_to(self.root)), "complete replay record is absent; redacted sidecar cannot prove state/full-record checksums")

    def inspect_record(self, path: Path, record: dict, track: dict, terminal: dict) -> None:
        rel = path.resolve().relative_to(self.root).as_posix()
        supplied = record.get("checksum")
        if not isinstance(supplied, str) or not HEX.fullmatch(supplied):
            self.add("FAIL", rel, "record checksum is missing or malformed")
        elif checksum({k: v for k, v in record.items() if k != "checksum"}) != supplied:
            self.add("FAIL", rel, "whole-record checksum mismatch")
        if supplied != track.get("digest"):
            self.add("FAIL", rel, "track digest differs from complete record checksum")
        for field in ("pins", "attempt", "setup", "events"):
            if record.get(field) != track.get(field):
                self.add("FAIL", rel, f"complete record {field} differs from redacted sidecar")
        if record.get("inputs") != track.get("actions"):
            self.add("FAIL", rel, "complete record inputs differ from sidecar actions")
        full_checkpoints = record.get("checkpoints")
        projected = [{k: cp.get(k) for k in ("tick", "stateChecksum", "eventChecksum")} for cp in full_checkpoints if isinstance(cp, dict)] if isinstance(full_checkpoints, list) else None
        if projected != track.get("checkpoints"):
            self.add("FAIL", rel, "complete record checkpoint summary differs from redacted sidecar")

        attempt = record.get("attempt")
        if not isinstance(attempt, dict):
            self.add("FAIL", rel, "complete record attempt is missing")
        else:
            expected = {"modeId": terminal.get("modeId"), "modeVersion": terminal.get("modeVersion"),
                        "entryId": terminal.get("entryId"), "runId": terminal.get("runId"),
                        "resultId": terminal.get("resultId"), "route": terminal.get("route")}
            for key, value in expected.items():
                if attempt.get(key) != value:
                    self.add("FAIL", rel, f"record attempt {key} differs from terminal")
        results = record.get("results")
        matches = [r for r in results if isinstance(r, dict) and r.get("resultId") == terminal.get("resultId")] if isinstance(results, list) else []
        if len(matches) != 1:
            self.add("FAIL", rel, "record must contain exactly one result matching the observed terminal")
        else:
            for key in ("modeId", "modeVersion", "entryId", "runId", "resultId", "outcome", "score", "assist", "qualifying", "tick"):
                if key not in matches[0] or matches[0].get(key) != terminal.get(key):
                    self.add("FAIL", rel, f"record result {key} differs from observed terminal")
            # Result v1 uses the assist enum. The ledger also projects assisted
            # as a boolean. A qualifying circuit win requires standard play.
            row = matches[0]
            if (row.get("assist") != "standard" or terminal.get("assisted") is not False
                    or row.get("qualifying") is not True or "assisted" in row):
                self.add("FAIL", rel, "record assist or qualification conflicts with the unassisted win")

        events = record.get("events")
        checkpoints = record.get("checkpoints")
        if not isinstance(events, list) or not isinstance(checkpoints, list) or not checkpoints or not isinstance(checkpoints[0], dict) or checkpoints[0].get("tick") != 0:
            self.add("FAIL", rel, "record events/checkpoints are missing or lack tick-zero checkpoint")
            return
        previous = -1
        for cp in checkpoints:
            if not isinstance(cp, dict) or not isinstance(cp.get("tick"), int) or cp["tick"] <= previous:
                self.add("FAIL", rel, "record checkpoint ticks are not strictly increasing")
                break
            previous = cp["tick"]
            offset = cp.get("eventOffset")
            if not isinstance(offset, int) or not 0 <= offset <= len(events):
                self.add("FAIL", rel, f"invalid eventOffset at checkpoint tick {cp['tick']}")
                continue
            if checksum(cp.get("state")) != cp.get("stateChecksum"):
                self.add("FAIL", rel, f"state checksum mismatch at checkpoint tick {cp['tick']}")
            if checksum(events[:offset]) != cp.get("eventChecksum"):
                self.add("FAIL", rel, f"event-prefix checksum mismatch at checkpoint tick {cp['tick']}")
            if any(isinstance(e, dict) and e.get("tick", cp["tick"] + 1) > cp["tick"] for e in events[:offset]):
                self.add("FAIL", rel, f"checkpoint prefix includes a future event at tick {cp['tick']}")
            if any(isinstance(e, dict) and e.get("tick", 0) <= cp["tick"] for e in events[offset:]):
                self.add("FAIL", rel, f"checkpoint suffix includes a past event at tick {cp['tick']}")

    @staticmethod
    def is_full_journey(report) -> bool:
        return isinstance(report, dict) and report.get("status") == "PASS" and isinstance(report.get("modes"), list) and len(report["modes"]) == 8 and {x.get("mode") for x in report["modes"] if isinstance(x, dict)} == ALL_MODES

    def result(self) -> dict:
        counts = {level: sum(f["severity"] == level for f in self.findings) for level in ("FAIL", "OPEN", "INFO")}
        return {"release": self.root.name, "status": "FAIL" if counts["FAIL"] else ("OPEN" if counts["OPEN"] else "PASS"), "counts": counts, "journey_reports": [str(p.relative_to(self.root)) for p in self.journeys], "findings": self.findings}


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else ""


def checksum(value) -> str:
    encoded = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", required=True, type=Path, help="candidate handoff directory")
    parser.add_argument("--require-full-journey", action="store_true", help="require one PASS report for all eight modes")
    args = parser.parse_args()
    result = Audit(args.release, args.require_full_journey).inspect()
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 1 if result["status"] == "FAIL" else 0


if __name__ == "__main__":
    sys.exit(main())
