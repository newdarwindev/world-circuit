#!/usr/bin/env python3
"""Opt-in local selector for reviewed Roleplay Desk turns.

This source-side helper reads only selection metadata until the owner chooses
one completed record. It then exports that record to an explicitly selected
private JSON path; transcript text never goes to stdout or a log.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from private_library import default_database, list_completed, write_selected


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, help="explicit local Roleplay Desk database")
    parser.add_argument("--kind", choices=("take", "question"), required=True)
    parser.add_argument("--out", type=Path, required=True, help="private take.json or question.json destination")
    parser.add_argument("--replace", action="store_true", help="explicitly replace an existing destination")
    args = parser.parse_args()
    db_path = args.db.expanduser() if args.db else default_database()
    if db_path is None:
        parser.error("no default Roleplay Desk database found; pass --db")
    choices = list_completed(db_path)
    if not choices:
        parser.error("no completed short/longer records are available")
    print("Completed local interviews (metadata only):")
    for item in choices:
        print(f"  rowid={item['rowid']} mode={item['mode']} ended={item['ended']}")
    try:
        selected = int(input("Select one rowid: ").strip())
    except (EOFError, ValueError):
        parser.error("a valid selected rowid is required")
    if selected not in {item["rowid"] for item in choices}:
        parser.error("selected rowid is not in the displayed list")
    summary = write_selected(db_path, selected, args.kind, args.out, args.replace)
    print(json.dumps(summary, ensure_ascii=False, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
