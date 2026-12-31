#!/usr/bin/env python3
"""Offline adapter QA using local synthesized speech and generated silence only."""
import json
import subprocess
from pathlib import Path

base = Path(__file__).resolve().parent
project = base.parents[1] / "partners" / "voice"
python = project / ".venv" / "bin" / "python"
cli = project / "voice_intent.py"
inputs = sorted(base.glob("*.wav"))
run = subprocess.run([str(python), "-B", str(cli), *map(str, inputs)], capture_output=True, text=True)
if run.returncode != 0:
    raise SystemExit(f"CLI exit {run.returncode}: {run.stderr}")
rows = [json.loads(line) for line in run.stdout.splitlines()]
if len(rows) != len(inputs):
    raise SystemExit(f"expected {len(inputs)} CLI results, got {len(rows)}")

server_inputs = [base / "01-start-meeting.wav", base / "26-apply-18-padded.wav", base / "22-ambiguous.wav", base / "24-silence.wav"]
server_lines = "".join(json.dumps({"wav": str(path)}) + "\n" for path in server_inputs)
server = subprocess.run([str(python), "-B", str(cli), "--serve"], input=server_lines, capture_output=True, text=True)
if server.returncode != 0:
    raise SystemExit(f"JSONL server exit {server.returncode}: {server.stderr}")
stream_rows = [json.loads(line) for line in server.stdout.splitlines()]
if len(stream_rows) != len(server_inputs):
    raise SystemExit("JSONL server did not return exactly one object per request")
if [row["command"] for row in stream_rows] != ["start-meeting", "apply-18", None, None]:
    raise SystemExit(f"unexpected stream outcomes: {stream_rows}")

summary = {
    "method": "offline Vosk recognition of locally synthesized generic speech (macOS say), converted with afconvert; silence generated in Python",
    "model_archive_sha256": "30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498",
    "cli": [{"file": p.name, **row} for p, row in zip(inputs, rows)],
    "jsonl_server": [{"file": p.name, **row} for p, row in zip(server_inputs, stream_rows)],
    "transcript_policy": "exact normalized allowlist phrase plus confidence >= 0.76; unknown/extra words reject",
}
(base / "results.json").write_text(json.dumps(summary, indent=2, ensure_ascii=True) + "\n")
print(f"verified {len(rows)} CLI WAV inputs and {len(stream_rows)} warmed JSONL requests")
print(f"accepted={(sum(bool(row['match']) for row in rows))}, rejected={sum(not row['match'] for row in rows)}")
