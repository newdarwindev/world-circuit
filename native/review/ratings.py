#!/usr/bin/env python3
"""Validate two blind Studio score sheets and produce an owner report.

Python 3.9+, standard library only. This tool reads JSON metadata only; it does
not decode, fetch, or render clips. Reviewer identities and owner sign-off are
always reported as unknown.
"""
import argparse
import csv
import html
import io
import json
import re
import sys
from pathlib import Path


DIMENSIONS = ("likeness", "emotion", "gesture", "room", "composition")
REVIEW_SESSIONS = ("A", "B")
KEY_SCHEMA = "studio-blind-key/1"
SCORES_SCHEMA = "studio-scores/1"
REPORT_SCHEMA = "studio-blind-qualification/1"
EXPECTED_ACTORS = 15
THRESHOLD = 4
SHA_RE = re.compile(r"^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$")
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")


class ValidationError(ValueError):
    """Input data is malformed or does not form the required blind pair."""


def _object_no_duplicates(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValidationError("duplicate JSON object key: " + str(key))
        result[key] = value
    return result


def _reject_constant(value):
    raise ValidationError("invalid JSON numeric constant: " + value)


def read_json(path):
    path = Path(path)
    try:
        if path.stat().st_size > 1024 * 1024:
            raise ValidationError("input exceeds 1 MiB: " + str(path))
        raw = path.read_text(encoding="utf-8")
        return json.loads(raw, object_pairs_hook=_object_no_duplicates,
                          parse_constant=_reject_constant)
    except ValidationError:
        raise
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ValidationError("cannot read JSON input " + str(path) + ": " + str(exc))


def _require_object(value, where):
    if not isinstance(value, dict):
        raise ValidationError(where + " must be a JSON object")
    return value


def _require_exact_keys(value, required, optional, where):
    missing = set(required) - set(value)
    extra = set(value) - set(required) - set(optional)
    if missing:
        raise ValidationError(where + " missing fields: " + ", ".join(sorted(missing)))
    if extra:
        raise ValidationError(where + " has unknown fields: " + ", ".join(sorted(extra)))


def _text(value, where, maximum=256):
    if not isinstance(value, str) or not value.strip():
        raise ValidationError(where + " must be non-empty text")
    if len(value) > maximum:
        raise ValidationError(where + " is too long")
    return value


def _revision(value, where):
    if not isinstance(value, str) or not SHA_RE.fullmatch(value):
        raise ValidationError(where + " must be a 40- or 64-digit hexadecimal revision")
    return value.lower()


def validate_key(key):
    _require_object(key, "key")
    _require_exact_keys(key, ("schema", "revision", "assignments"), (), "key")
    if key["schema"] != KEY_SCHEMA:
        raise ValidationError("key schema must be " + KEY_SCHEMA)
    revision = _revision(key["revision"], "key revision")
    assignments = _require_object(key["assignments"], "key assignments")
    if set(assignments) != set(REVIEW_SESSIONS):
        raise ValidationError("key assignments must contain exactly sessions A and B")

    normalized = {}
    all_codes = set()
    for session in REVIEW_SESSIONS:
        rows = assignments[session]
        if not isinstance(rows, list) or len(rows) != EXPECTED_ACTORS:
            raise ValidationError("session " + session + " must assign exactly 15 clips")
        by_code = {}
        by_artist = {}
        ordered_artists = []
        for index, raw_row in enumerate(rows):
            where = "assignment " + session + "[" + str(index) + "]"
            row = _require_object(raw_row, where)
            _require_exact_keys(row, ("code", "artist", "sha256"), (), where)
            code = _text(row["code"], where + " code", 128)
            artist = _text(row["artist"], where + " artist", 128)
            digest = row["sha256"]
            if not isinstance(digest, str) or not SHA256_RE.fullmatch(digest):
                raise ValidationError(where + " sha256 must be 64 hexadecimal digits")
            digest = digest.lower()
            if code in by_code:
                raise ValidationError("duplicate clip code in session " + session)
            if artist in by_artist:
                raise ValidationError("duplicate artist in session " + session)
            if code in all_codes:
                raise ValidationError("clip codes must differ between sessions")
            all_codes.add(code)
            row_out = {"code": code, "artist": artist, "sha256": digest}
            by_code[code] = row_out
            by_artist[artist] = row_out
            ordered_artists.append(artist)
        normalized[session] = {"by_code": by_code, "by_artist": by_artist,
                               "ordered_artists": ordered_artists}

    a = normalized["A"]
    b = normalized["B"]
    if set(a["by_artist"]) != set(b["by_artist"]):
        raise ValidationError("sessions A and B must contain the same 15 artists")
    if a["ordered_artists"] == b["ordered_artists"]:
        raise ValidationError("session B must use a different clip order from session A")
    for artist in a["by_artist"]:
        if a["by_artist"][artist]["sha256"] != b["by_artist"][artist]["sha256"]:
            raise ValidationError("sessions must use the same video hash for " + artist)
    return {"revision": revision, "sessions": normalized}


def validate_review(review, key_info, source_label):
    _require_object(review, source_label)
    _require_exact_keys(review, ("schema", "revision", "session", "scores"), (), source_label)
    if review["schema"] != SCORES_SCHEMA:
        raise ValidationError(source_label + " schema must be " + SCORES_SCHEMA)
    session = review["session"]
    if session not in REVIEW_SESSIONS:
        raise ValidationError(source_label + " session must be A or B")
    revision = _revision(review["revision"], source_label + " revision")
    if revision != key_info["revision"]:
        raise ValidationError(source_label + " revision does not match blind key")
    rows = review["scores"]
    if not isinstance(rows, list) or len(rows) != EXPECTED_ACTORS:
        raise ValidationError(source_label + " must contain exactly 15 score rows")
    expected = key_info["sessions"][session]["by_code"]
    scores = {}
    for index, raw_row in enumerate(rows):
        where = source_label + " scores[" + str(index) + "]"
        row = _require_object(raw_row, where)
        required = ("code",) + DIMENSIONS
        _require_exact_keys(row, required, ("note",), where)
        code = _text(row["code"], where + " code", 128)
        if code in scores:
            raise ValidationError(where + " duplicates clip code")
        if code not in expected:
            raise ValidationError(where + " contains a code not assigned to session " + session)
        values = {}
        for dimension in DIMENSIONS:
            value = row[dimension]
            if isinstance(value, bool) or not isinstance(value, int) or value < 1 or value > 5:
                raise ValidationError(where + " " + dimension + " must be an integer from 1 to 5")
            values[dimension] = value
        note = row.get("note", "")
        if not isinstance(note, str) or len(note) > 2000:
            raise ValidationError(where + " note must be text of at most 2000 characters")
        scores[code] = {"artist": expected[code]["artist"], "sha256": expected[code]["sha256"],
                        "scores": values, "note": note}
    if set(scores) != set(expected):
        raise ValidationError(source_label + " is missing one or more assigned clip codes")
    return {"session": session, "scores": scores}


def build_report(key_info, review_a, review_b):
    if review_a["session"] == review_b["session"]:
        raise ValidationError("reviews must come from different sessions A and B")
    reviews = {review_a["session"]: review_a, review_b["session"]: review_b}
    if set(reviews) != set(REVIEW_SESSIONS):
        raise ValidationError("reviews must contain one session A and one session B")
    artists = key_info["sessions"]["A"]["by_artist"]
    rows = []
    disagreements = []
    failures = []
    for artist in sorted(artists, key=lambda item: (item.casefold(), item)):
        digest = artists[artist]["sha256"]
        a_row = next(row for row in reviews["A"]["scores"].values() if row["artist"] == artist)
        b_row = next(row for row in reviews["B"]["scores"].values() if row["artist"] == artist)
        per_dimension = {}
        for dimension in DIMENSIONS:
            a_score = a_row["scores"][dimension]
            b_score = b_row["scores"][dimension]
            minimum = min(a_score, b_score)
            per_dimension[dimension] = {"A": a_score, "B": b_score, "minimum": minimum,
                                        "threshold_met": minimum >= THRESHOLD}
            if a_score != b_score:
                disagreements.append({"artist": artist, "dimension": dimension,
                                      "A": a_score, "B": b_score,
                                      "owner_resolution_required": True})
            if minimum < THRESHOLD:
                failures.append({"artist": artist, "dimension": dimension,
                                 "A": a_score, "B": b_score, "required": THRESHOLD})
        rows.append({"artist": artist, "sha256": digest, "dimensions": per_dimension,
                     "notes": {"A": a_row["note"], "B": b_row["note"]}})
    return {
        "schema": REPORT_SCHEMA,
        "revision": key_info["revision"],
        "threshold": THRESHOLD,
        "dimensions": list(DIMENSIONS),
        "outcome": "threshold_met" if not failures else "threshold_not_met",
        "owner_resolution_required": bool(disagreements),
        "owner_signoff": "unknown",
        "other_approvals": "unknown",
        "human_identity": "unknown",
        "scores": rows,
        "disagreements": disagreements,
        "threshold_failures": failures,
    }


def safe_csv_cell(value):
    """Return spreadsheet-safe text for untrusted string cells."""
    if not isinstance(value, str):
        return value
    probe = value.lstrip(" \t\r\n\v\f\u00a0\ufeff\u200b")
    if probe.startswith(("=", "+", "-", "@")):
        return "'" + value
    return value


def render_csv(report):
    stream = io.StringIO(newline="")
    writer = csv.writer(stream, quoting=csv.QUOTE_ALL, lineterminator="\n")
    writer.writerow(["artist", "sha256"] +
                    [name for dimension in DIMENSIONS for name in ("A_" + dimension, "B_" + dimension)] +
                    ["minimum_score", "threshold_met", "A_note", "B_note"])
    for row in report["scores"]:
        cells = [row["artist"], row["sha256"]]
        for dimension in DIMENSIONS:
            cells.extend([row["dimensions"][dimension]["A"], row["dimensions"][dimension]["B"]])
        minimum = min(min(row["dimensions"][d]["A"], row["dimensions"][d]["B"]) for d in DIMENSIONS)
        cells.extend([minimum, "yes" if minimum >= THRESHOLD else "no",
                      row["notes"]["A"], row["notes"]["B"]])
        writer.writerow([safe_csv_cell(value) for value in cells])
    return stream.getvalue()


def _md_cell(value):
    text = html.escape(str(value), quote=False).replace("\\", "\\\\").replace("|", "\\|")
    return text.replace("\r", " ").replace("\n", " ")


def render_markdown(report):
    lines = ["# Blind clip quality review", "",
             "Revision: `" + report["revision"] + "`", "",
             "Threshold outcome: **" + report["outcome"] + "** (both reviewers must score every dimension at least 4/5).",
             "Owner sign-off: **unknown**. Human identity: **unknown**.",
             "Owner resolution required: **" + ("yes" if report["owner_resolution_required"] else "no") + "**.", "",
             "| Artist | Likeness A/B | Emotion A/B | Gesture A/B | Room A/B | Composition A/B |",
             "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for row in report["scores"]:
        values = [row["dimensions"][dimension] for dimension in DIMENSIONS]
        pairs = [str(value["A"]) + "/" + str(value["B"]) for value in values]
        lines.append("| " + _md_cell(row["artist"]) + " | " + " | ".join(pairs) + " |")
    lines.extend(["", "## Disagreements", ""])
    if report["disagreements"]:
        lines.extend(["Resolve these score differences with the owner:", "",
                      "| Artist | Dimension | A | B |", "| --- | --- | ---: | ---: |"])
        for item in report["disagreements"]:
            lines.append("| " + _md_cell(item["artist"]) + " | " + item["dimension"] + " | " +
                         str(item["A"]) + " | " + str(item["B"]) + " |")
    else:
        lines.append("No score differences were recorded.")
    if report["threshold_failures"]:
        lines.extend(["", "## Below threshold", "", "| Artist | Dimension | A | B | Required |",
                      "| --- | --- | ---: | ---: | ---: |"])
        for item in report["threshold_failures"]:
            lines.append("| " + _md_cell(item["artist"]) + " | " + item["dimension"] + " | " +
                         str(item["A"]) + " | " + str(item["B"]) + " | " + str(item["required"]) + " |")
    lines.append("")
    return "\n".join(lines)


def write_report(out_dir, report):
    out_dir = Path(out_dir)
    if out_dir.exists():
        raise ValidationError("output directory already exists: " + str(out_dir))
    out_dir.parent.mkdir(parents=True, exist_ok=True)
    out_dir.mkdir()
    payloads = {
        "report.json": json.dumps(report, indent=2, ensure_ascii=False) + "\n",
        "scores.csv": render_csv(report),
        "report.md": render_markdown(report),
    }
    for name, content in payloads.items():
        with (out_dir / name).open("w", encoding="utf-8", newline="") as stream:
            stream.write(content)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("key", help="studio-blind-key/1 JSON")
    parser.add_argument("review1", help="first studio-scores/1 JSON")
    parser.add_argument("review2", help="second studio-scores/1 JSON")
    parser.add_argument("--out", required=True, help="new output directory (must not exist)")
    args = parser.parse_args(argv)
    try:
        key_info = validate_key(read_json(args.key))
        first = validate_review(read_json(args.review1), key_info, "review1")
        second = validate_review(read_json(args.review2), key_info, "review2")
        report = build_report(key_info, first, second)
        write_report(args.out, report)
    except ValidationError as exc:
        print("ratings: " + str(exc), file=sys.stderr)
        return 2
    print("ratings: wrote " + str(Path(args.out)) + " (" + report["outcome"] + ")")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
