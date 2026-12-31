"""Copy only the verified paired Studio takes and plates from an existing kit."""
import argparse
import hashlib
import json
import re
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1] / "native" / "project"


def pairs():
    plates = json.loads((PROJECT / "plates" / "manifest.json").read_bytes())["plates"]
    films = json.loads((PROJECT / "reels" / "sources.json").read_bytes())
    by_actor = {row["actor"]: row for row in plates}
    if len(plates) != 15 or len(films) != 15 or set(by_actor) != {r["actor"] for r in films}:
        raise ValueError("Expected 15 unique matched performers")
    for film in films:
        actor = film["actor"]
        if not re.fullmatch("[a-z]+", actor) or by_actor[actor]["sha256"] != film["r1_sha256"]:
            raise ValueError("Unmatched plate")
        yield Path("plates", actor + ".jpg"), film["r1_sha256"]
        yield Path("reels", actor + ".ogv"), film["sha256"]


def verify(path, expected):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 32 * 1024 * 1024:
        raise ValueError(f"Invalid or missing media file {path.name}")
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Different bytes in {path.name}")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path, help="Existing authorized RC8 project folder")
    parser.add_argument("--copy", action="store_true", help="Copy absent files after verification")
    args = parser.parse_args()
    accepted = []
    for rel, digest in pairs():
        source, target = args.project / rel, PROJECT / rel
        if target.parent.is_symlink() or target.is_symlink():
            raise ValueError("Refusing redirected destination")
        accepted.append((target, verify(source, digest)))
        if target.exists():
            verify(target, digest)
    copied = 0
    if args.copy:
        for target, data in accepted:
            if not target.exists():
                with target.open("xb") as out:
                    out.write(data)
                copied += 1
    print(f"{len(accepted)} media files verified, {copied} copied")


if __name__ == "__main__":
    main()
