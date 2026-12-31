"""Read reviewed Roleplay Desk interview turns from a local SQLite database.

The database is opened read-only. Callers choose one completed interview by
rowid; only its INTERVIEWER and YOU turns are returned. Nothing is written.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import sqlite3
from pathlib import Path
from typing import Any


DEFAULT_PATHS = (
    Path.home() / ".local/share/roleplay-desk/history.sqlite3",
    Path.home() / "roleplay-desk/history.sqlite3",
)
SCHEMA = "wc-private-take/1"


def default_database() -> Path | None:
    return next((path for path in DEFAULT_PATHS if path.is_file()), None)


def _connect(path: str | Path) -> sqlite3.Connection:
    resolved = Path(path).expanduser().resolve(strict=True)
    # URI mode=ro prevents accidental database creation or mutation.
    return sqlite3.connect(f"file:{resolved.as_posix()}?mode=ro", uri=True)


def list_completed(path: str | Path) -> list[dict[str, Any]]:
    """Return selection metadata without reading any interview turn payloads."""
    with _connect(path) as db:
        rows = db.execute(
            """SELECT rowid, ended, context_json
               FROM interviews
               WHERE ended IS NOT NULL
                 AND json_extract(context_json, '$.mode') IN ('short', 'longer')
               ORDER BY ended DESC, rowid DESC"""
        ).fetchall()
    result = []
    for rowid, ended, context_json in rows:
        context = json.loads(context_json or "{}")
        result.append({"rowid": int(rowid), "ended": ended, "mode": context.get("mode")})
    return result


def turn_checksum(turns: list[dict[str, Any]]) -> str:
    """Hash role, source time and UTF-8 text in exact turn order."""
    digest = hashlib.sha256()
    for turn in turns:
        digest.update(str(turn["role"]).encode("utf-8"))
        digest.update(b"\0")
        digest.update(str(int(turn["ms"])).encode("ascii"))
        digest.update(b"\0")
        digest.update(str(turn["text"]).encode("utf-8"))
        digest.update(b"\n")
    return digest.hexdigest()


def read_take(path: str | Path, rowid: int, kind: str = "take") -> dict[str, Any]:
    """Return one user-selected completed record in source order."""
    if kind not in ("take", "question"):
        raise ValueError("Selection kind must be take or question.")
    with _connect(path) as db:
        row = db.execute(
            """SELECT context_json, interview_json FROM interviews
               WHERE rowid = ? AND ended IS NOT NULL
                 AND json_extract(context_json, '$.mode') IN ('short', 'longer')""",
            (rowid,),
        ).fetchone()
    if row is None:
        raise ValueError("No completed short/longer interview matches that selection.")
    context = json.loads(row[0] or "{}")
    interview = json.loads(row[1] or "{}")
    selected = []
    prior_ms = 0
    included_roles = ("INTERVIEWER", "YOU", "OMITTED") if kind == "take" else ("INTERVIEWER", "OMITTED")
    for turn in interview.get("turns", []):
        if not isinstance(turn, dict) or turn.get("role") not in included_roles:
            continue
        text = turn.get("text")
        at = turn.get("at")
        role = turn["role"]
        if not isinstance(text, str) or (role != "OMITTED" and not text) or (role == "OMITTED" and text) or not isinstance(at, (int, float)):
            raise ValueError("Selected interview has an invalid dialogue turn; no take was returned.")
        ms = max(prior_ms, int(float(at) * 1000))
        prior_ms = ms
        selected.append({"role": role, "text": text, "ms": ms})
    if not selected:
        raise ValueError("Selected interview has no exact dialogue for that selection.")
    mode = str(context.get("mode", "interview"))
    payload = {"schema": SCHEMA, "kind": kind, "id": f"{mode}-{rowid}", "turns": selected}
    payload["turns_sha256"] = turn_checksum(selected)
    return payload


def write_selected(path: str | Path, rowid: int, kind: str, output: str | Path, replace: bool = False) -> dict[str, Any]:
    """Write one selected payload with owner-only permissions; never prints its text."""
    payload = read_take(path, rowid, kind)
    target = Path(output).expanduser().resolve()
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    data = (json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    flags = os.O_WRONLY | os.O_CREAT | (os.O_TRUNC if replace else os.O_EXCL)
    fd = os.open(target, flags, 0o600)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
    except BaseException:
        try:
            target.unlink()
        except OSError:
            pass
        raise
    os.chmod(target, 0o600)
    return {"path": str(target), "kind": kind, "turn_count": len(payload["turns"]), "turns_sha256": payload["turns_sha256"]}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, help="explicit local Roleplay Desk SQLite path")
    parser.add_argument("--rowid", type=int, help="user-selected completed interview rowid")
    parser.add_argument("--kind", choices=("take", "question"), default="take")
    parser.add_argument("--out", type=Path, help="explicit private output path; required with --rowid")
    parser.add_argument("--replace", action="store_true", help="explicitly replace an existing output file")
    args = parser.parse_args()
    path = args.db.expanduser() if args.db else default_database()
    if path is None:
        parser.error("no default database found; pass --db with a local path")
    if args.rowid is None:
        print(json.dumps(list_completed(path), ensure_ascii=False, indent=2))
    else:
        if args.out is None:
            parser.error("--out is required with --rowid; transcript text is never sent to stdout")
        summary = write_selected(path, args.rowid, args.kind, args.out, args.replace)
        print(json.dumps(summary, ensure_ascii=False, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
