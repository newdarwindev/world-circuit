#!/usr/bin/env python3
"""Verify the local relay source/observer evidence pair without external I/O."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
from typing import Any

SCHEMA = "wc-relay-verification/1"
SOURCE_SCHEMA = "wc-public-rehearsal-source/1"
OBSERVER_SCHEMA = "wc-relay-audit/1"
RESULTS_SCHEMA = "wc-studio-checks/1"
PACKET_SCHEMA = "wc-public-relay/1"
PACKET_COUNT = 5
SOURCE_CHECKS = 23
RESULT_CHECKS = 72
MODES = {"zoo-shift", "director-cut"}
EXPECTED_MODE = "zoo-shift"
EXPECTED_SEED = 314159
EXPECTED_SCENES = ["reveal", "conceal", "answer", "answer", "reveal"]
EXPECTED_EVENTS = [1, 2, 3, 6, 6]
EXPECTED_END_TICKS = [133, 242, 328, 456, 639]
EXPECTED_OWNERS = [0, 0, 1, 1, 0]
EXPECTED_POINTS = [0, 0, 0, 125, 125]
EXPECTED_TRANSFERS = [0, 0, 1, 1, 1]
SUMMARY_FIELDS = ("serial", "events", "end_tick", "scene", "owner", "points", "transfers", "sha256")
EVENT_FIELDS = {"seq", "tick", "scene", "cue", "after"}
PACKET_FIELDS = {"schema", "version", "serial", "mode", "seed", "end_tick", "count", "events"}
SOURCE_ANCHORS = {
    "start two seats", "select Signal Jam", "one result in the rehearsal, no durable score", "sent five updates",
}
GLOBAL_RESULT_CHECKS = {
    "room rendered", "read-only room", "live inputs refused", "no parent tick",
    "duplicate held", "gap held", "mid-pass", "recipient view", "read-only round",
    "transport restart and pause", "independent lens", "controlled return to original room",
}
PER_PACKET_SUFFIXES = (
    "arrived", "bounded event file", "staged", "accepted in order", "exact end tick",
    "reconstructed scene", "reconstructed prop", "reconstructed act", "reconstructed owner",
    "reconstructed handover_count", "reconstructed score", "source cannot write to observer",
)


def _integer(value: Any) -> bool:
	if isinstance(value, bool):
		return False
	if isinstance(value, int):
		return True
	return isinstance(value, float) and math.isfinite(value) and value.is_integer()


def _read_json(path: Path, errors: list[str]) -> Any:
    if path.is_symlink():
        errors.append(f"unsafe symlink refused: {path.name}")
        return None
    if not path.is_file():
        errors.append(f"missing file: {path.name}")
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        errors.append(f"invalid JSON {path.name}: {exc}")
        return None


def _check_rows(body: Any, expected_count: int, context: str, errors: list[str]) -> set[str]:
    if not isinstance(body, list) or len(body) != expected_count:
        errors.append(f"{context}: expected {expected_count} check rows")
        return set()
    names: set[str] = set()
    for index, row in enumerate(body):
        if not isinstance(row, dict) or not isinstance(row.get("case"), str) or row.get("passed") is not True:
            errors.append(f"{context}: check {index + 1} is malformed or failed")
            continue
        names.add(row["case"])
    return names


def _empty_errors(body: Any, context: str, errors: list[str]) -> None:
    if not isinstance(body, list):
        errors.append(f"{context}: errors must be an array")
    elif body:
        errors.append(f"{context}: reported errors are not empty")


def _validate_packet(packet: Any, expected_serial: int, errors: list[str], filename: str) -> None:
    if not isinstance(packet, dict) or set(packet) != PACKET_FIELDS:
        errors.append(f"{filename}: packet fields do not match the public relay schema")
        return
    if packet.get("schema") != PACKET_SCHEMA or packet.get("version") != 1:
        errors.append(f"{filename}: packet schema/version mismatch")
    if not _integer(packet.get("serial")) or packet["serial"] != expected_serial:
        errors.append(f"{filename}: packet serial mismatch")
    if packet.get("mode") not in MODES or packet.get("mode") != EXPECTED_MODE:
        errors.append(f"{filename}: unsupported packet scene")
    if not _integer(packet.get("seed")) or not 0 <= packet["seed"] <= 0xFFFFFFFF:
        errors.append(f"{filename}: invalid packet seed")
    elif packet["seed"] != EXPECTED_SEED:
        errors.append(f"{filename}: packet seed mismatch")
    if not _integer(packet.get("end_tick")) or not 0 <= packet["end_tick"] <= 216000:
        errors.append(f"{filename}: invalid packet end tick")
    events = packet.get("events")
    count = packet.get("count")
    if not _integer(count) or not isinstance(events, list) or count != len(events) or not 1 <= count <= 256:
        errors.append(f"{filename}: packet event count mismatch")
        return
    prev_tick = -1
    for idx, event in enumerate(events, 1):
        if not isinstance(event, dict) or set(event) != EVENT_FIELDS:
            errors.append(f"{filename}: event {idx} fields are invalid")
            continue
        if not _integer(event.get("seq")) or event["seq"] != idx:
            errors.append(f"{filename}: event serial order is invalid at {idx}")
        tick = event.get("tick")
        if not _integer(tick) or tick < prev_tick or tick > packet.get("end_tick", -1):
            errors.append(f"{filename}: event tick order is invalid at {idx}")
        elif _integer(tick):
            prev_tick = tick
        for field in ("scene", "cue", "after"):
            value = event.get(field)
            if not isinstance(value, str) or not value or len(value) > 40 or not all(ch.islower() or ch.isdigit() or ch == "-" for ch in value):
                errors.append(f"{filename}: event {idx} has invalid {field}")
def _host_state(observer: dict[str, Any], errors: list[str]) -> dict[str, Any]:
    before_present = "host_before" in observer
    after_present = "host_after" in observer
    if not before_present and not after_present:
        return {"status": "not supplied"}
    if before_present and not isinstance(observer["host_before"], dict):
        errors.append("observer: host_before must be an object when supplied")
        return {"status": "invalid"}
    if not after_present:
        return {"status": "before only; comparison unavailable"}
    before = observer.get("host_before")
    after = observer.get("host_after")
    if _integer(after):
        if not isinstance(before, dict):
            return {"status": "after only; comparison unavailable", "after_score": after}
        if not _integer(before.get("score")):
            errors.append("observer: score-only host_after requires host_before.score")
            return {"status": "invalid"}
        if after != before["score"]:
            errors.append("observer: host score changed")
        return {"status": "score unchanged" if after == before["score"] else "mismatch",
                "before_score": before["score"], "after_score": after}
    if not isinstance(after, dict):
        errors.append("observer: host_after must be a score or state object")
        return {"status": "invalid"}
    if not isinstance(before, dict):
        return {"status": "after only; comparison unavailable"}
    stable = ("actor", "passes", "scene", "score")
    if any(key not in before or key not in after for key in stable):
        errors.append("observer: host state objects lack required stable fields")
        return {"status": "invalid"}
    mismatches = [key for key in stable if before[key] != after[key]]
    if mismatches:
        errors.append("observer: host state changed: " + ", ".join(mismatches))
    return {"status": "unchanged" if not mismatches else "mismatch", "compared": list(stable)}


def verify(source_dir: Path, observer_dir: Path) -> dict[str, Any]:
    errors: list[str] = []
    source = _read_json(source_dir / "source.json", errors)
    observer = _read_json(observer_dir / "observer.json", errors)
    results = _read_json(observer_dir / "results.json", errors)
    checks: dict[str, Any] = {}
    if isinstance(source, dict):
        if source.get("schema") != SOURCE_SCHEMA:
            errors.append("source.json: schema mismatch")
        _empty_errors(source.get("errors"), "source.json", errors)
        names = _check_rows(source.get("checks"), SOURCE_CHECKS, "source.json", errors)
        missing = sorted(SOURCE_ANCHORS - names)
        if missing:
            errors.append("source.json: required checks missing: " + ", ".join(missing))
        checks["source_check_count"] = len(source.get("checks", [])) if isinstance(source.get("checks"), list) else 0
    if isinstance(results, dict):
        if results.get("schema") != RESULTS_SCHEMA:
            errors.append("results.json: schema mismatch")
        _empty_errors(results.get("errors"), "results.json", errors)
        names = _check_rows(results.get("checks"), RESULT_CHECKS, "results.json", errors)
        required_names = set(GLOBAL_RESULT_CHECKS)
        for serial in range(1, PACKET_COUNT + 1):
            required_names.update(f"{suffix} {serial}" for suffix in PER_PACKET_SUFFIXES)
        missing = sorted(required_names - names)
        if missing:
            errors.append("results.json: required checks missing: " + ", ".join(missing))
        checks["observer_check_count"] = len(results.get("checks", [])) if isinstance(results.get("checks"), list) else 0
    if not isinstance(source, dict) or not isinstance(observer, dict) or not isinstance(results, dict):
        return {"schema": SCHEMA, "status": "FAIL", "errors": errors, "checks": checks}
    if observer.get("schema") != OBSERVER_SCHEMA:
        errors.append("observer.json: schema mismatch")
    source_rows = source.get("packets")
    observer_rows = observer.get("packets")
    if not isinstance(source_rows, list) or len(source_rows) != PACKET_COUNT:
        errors.append(f"source.json: expected {PACKET_COUNT} packet summaries")
        source_rows = []
    if not isinstance(observer_rows, list) or len(observer_rows) != PACKET_COUNT:
        errors.append(f"observer.json: expected {PACKET_COUNT} packet summaries")
        observer_rows = []
    source_names = {f"take-{i:02d}.json" for i in range(1, PACKET_COUNT + 1)}
    obs_names = {f"take-{i:02d}.json" for i in range(1, PACKET_COUNT + 1)}
    if {p.name for p in source_dir.glob("take-*.json")} != source_names:
        errors.append("source directory: missing or unexpected take files")
    if {p.name for p in observer_dir.glob("take-*.json")} != obs_names:
        errors.append("observer directory: missing or unexpected take files")

    packet_report: list[dict[str, Any]] = []
    for serial in range(1, PACKET_COUNT + 1):
        name = f"take-{serial:02d}.json"
        source_path = source_dir / name
        observer_path = observer_dir / name
        try:
            if source_path.is_symlink():
                errors.append(f"unsafe symlink refused: source {name}")
                source_raw = b""
            else:
                source_raw = source_path.read_bytes() if source_path.is_file() else b""
        except OSError as exc:
            errors.append(f"cannot read source {name}: {exc}")
            source_raw = b""
        try:
            if observer_path.is_symlink():
                errors.append(f"unsafe symlink refused: observer {name}")
                observer_raw = b""
            else:
                observer_raw = observer_path.read_bytes() if observer_path.is_file() else b""
        except OSError as exc:
            errors.append(f"cannot read observer {name}: {exc}")
            observer_raw = b""
        if not source_raw:
            errors.append(f"missing file: source {name}")
        if not observer_raw:
            errors.append(f"missing file: observer {name}")
        source_hash = hashlib.sha256(source_raw).hexdigest() if source_raw else ""
        observer_hash = hashlib.sha256(observer_raw).hexdigest() if observer_raw else ""
        if source_raw and observer_raw and source_raw != observer_raw:
            errors.append(f"{name}: source and observer packet bytes differ")
        sp = _read_json(source_path, errors)
        op = _read_json(observer_path, errors)
        _validate_packet(sp, serial, errors, "source " + name)
        _validate_packet(op, serial, errors, "observer " + name)
        if isinstance(sp, dict) and isinstance(op, dict) and sp != op:
            errors.append(f"{name}: parsed source and observer packets differ")
        srow = source_rows[serial - 1] if len(source_rows) >= serial else None
        orow = observer_rows[serial - 1] if len(observer_rows) >= serial else None
        if not isinstance(srow, dict):
            errors.append(f"source.json: malformed packet summary {serial}")
            srow = {}
        if not isinstance(orow, dict):
            errors.append(f"observer.json: malformed packet summary {serial}")
            orow = {}
        for row_name, row in (("source", srow), ("observer", orow)):
            if not _integer(row.get("serial")) or row["serial"] != serial:
                errors.append(f"{row_name} summary: serial order mismatch at {serial}")
            if row.get("sha256") != source_hash:
                errors.append(f"{row_name} summary: exact packet hash mismatch at {serial}")
        if "bytes" in srow and (not _integer(srow["bytes"]) or srow["bytes"] != len(source_raw)):
            errors.append(f"source summary: packet size mismatch at {serial}")
        elif "bytes" not in srow:
            errors.append(f"source summary: packet size missing at {serial}")
        for field in SUMMARY_FIELDS:
            if field not in srow or field not in orow:
                errors.append(f"packet summary {serial}: missing {field}")
            elif srow[field] != orow[field]:
                errors.append(f"packet summary {serial}: {field} mismatch")
        if isinstance(sp, dict):
            actual_values = {
                "serial": sp.get("serial"), "events": sp.get("count"), "end_tick": sp.get("end_tick"),
            }
            for field, actual in actual_values.items():
                if srow.get(field) != actual or orow.get(field) != actual:
                    errors.append(f"packet {serial}: {field} summary disagrees with packet")
        expected_values = {
            "events": EXPECTED_EVENTS[serial - 1], "end_tick": EXPECTED_END_TICKS[serial - 1],
            "scene": EXPECTED_SCENES[serial - 1], "owner": EXPECTED_OWNERS[serial - 1],
            "points": EXPECTED_POINTS[serial - 1], "transfers": EXPECTED_TRANSFERS[serial - 1],
        }
        for field, expected in expected_values.items():
            if srow.get(field) != expected or orow.get(field) != expected:
                errors.append(f"packet {serial}: {field} differs from recorded run contract")
        for row_name, row in (("source", srow), ("observer", orow)):
            for field in ("events", "end_tick", "owner", "points", "transfers"):
                if not _integer(row.get(field)) or row[field] < 0:
                    errors.append(f"{row_name} summary: invalid {field} at {serial}")
        if isinstance(srow.get("scene"), str) and (not srow["scene"] or len(srow["scene"]) > 40):
            errors.append(f"source summary: invalid scene at {serial}")
        if "at_ms" in srow and (not _integer(srow["at_ms"]) or srow["at_ms"] < 0):
            errors.append(f"source summary: invalid timestamp at {serial}")
        for field in ("arrived_ms", "shown_ms"):
            if not _integer(orow.get(field)) or orow[field] < 0:
                errors.append(f"observer summary: invalid {field} at {serial}")
        if _integer(orow.get("arrived_ms")) and _integer(orow.get("shown_ms")) and orow["shown_ms"] < orow["arrived_ms"]:
            errors.append(f"observer summary: shown before arrival at {serial}")
        packet_report.append({"serial": serial, "sha256": source_hash, "bytes": len(source_raw),
                              "scene": srow.get("scene"), "transfers": srow.get("transfers"),
                              "owner": srow.get("owner"), "events": srow.get("events"),
                              "points": srow.get("points")})

    for field in ("at_ms",):
        values = [row.get(field) for row in source_rows if isinstance(row, dict)]
        if len(values) == PACKET_COUNT and values != sorted(values):
            errors.append("source summary: packet timestamps are out of order")
    for field in ("arrived_ms", "shown_ms"):
        values = [row.get(field) for row in observer_rows if isinstance(row, dict)]
        if len(values) == PACKET_COUNT and values != sorted(values):
            errors.append(f"observer summary: {field} values are out of order")
    for field in ("transfers", "points"):
        values = [row.get(field) for row in source_rows if isinstance(row, dict)]
        if len(values) == PACKET_COUNT and all(_integer(value) for value in values) and any(b < a for a, b in zip(values, values[1:])):
            errors.append(f"source summary: {field} regressed")

    host_state = _host_state(observer, errors)
    checks["packet_count"] = min(len(source_rows), len(observer_rows))
    checks["packet_bytes_equal"] = all(
        (source_dir / f"take-{i:02d}.json").is_file() and (observer_dir / f"take-{i:02d}.json").is_file()
        and (source_dir / f"take-{i:02d}.json").read_bytes() == (observer_dir / f"take-{i:02d}.json").read_bytes()
        for i in range(1, PACKET_COUNT + 1)
    )
    checks["host_state"] = host_state
    return {
        "schema": SCHEMA,
        "status": "PASS" if not errors else "FAIL",
        "source": str(source_dir),
        "observer": str(observer_dir),
        "checks": checks,
        "packets": packet_report,
        "errors": errors,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    evidence = Path(__file__).resolve().parent / "evidence"
    parser.add_argument("--source", type=Path, default=evidence / "source")
    parser.add_argument("--observer", type=Path, default=evidence / "observer")
    args = parser.parse_args()
    result = verify(args.source, args.observer)
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["status"] == "PASS" else 2


if __name__ == "__main__":
    raise SystemExit(main())
