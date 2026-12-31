"""Check or refresh compressed replay evidence from the local studies."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUNS = (
    "companion-replays.json", "grounded/evaluation-replays.json",
    "shift_agent/evaluation-replays.json",
    "shift_agent/synthetic_rehearsal/evaluation-replays.json",
    "shift_generalization/heldout-replays.json",
)


def check_run(source, refresh=False):
    archive = source.with_suffix(".json.gz")
    if refresh:
        raw = source.read_bytes()
        if not json.loads(raw).get("episodes"):
            raise ValueError("Missing episode records")
        with archive.open("wb") as file:
            with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as out:
                out.write(raw)
    saved = gzip.decompress(archive.read_bytes())
    rows = json.loads(saved)["episodes"]
    if not rows:
        raise ValueError("Empty replay evidence")
    if source.is_file() and saved != source.read_bytes():
        raise ValueError(f"Local replay differs from archive for {source.name}")
    return len(rows), hashlib.sha256(saved).hexdigest()


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--refresh", action="store_true", help="pack newly generated traces")
    options = cli.parse_args()
    for path in RUNS:
        total, digest = check_run(HERE / path, options.refresh)
        print(f"{path}.gz  {total} episodes  SHA-256 of decoded JSON {digest}")
