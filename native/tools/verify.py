"""Independent local verification for the extracted World Circuit release."""
import argparse
import csv
import hashlib
import json
import os
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

KIT = Path(__file__).resolve().parent
GAME = "7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e"
BASE = "ab8c04150ee3138027b893215d0c68afb3a4c7ee"


def need(test, why):
    if not test:
        raise ValueError(why)


def digest(path):
    engine = hashlib.sha256()
    with path.open("rb") as stream:
        for value in iter(lambda: stream.read(1024 * 1024), b""):
            engine.update(value)
    return engine.hexdigest()


def check_name(name):
    p = PurePosixPath(name)
    need(not p.is_absolute() and ".." not in p.parts and "\\" not in name and str(p) == name, name)


def check(root, records):
    for name, item in records.items():
        check_name(name)
        path = root / name
        need(not path.is_symlink() and path.is_file() and path.stat().st_size == item[0] and digest(path) == item[1],
             "Missing, changed or unexpectedly linked file " + name)


def export_source(path, dest):
    with zipfile.ZipFile(path) as archive:
        seen = set()
        for item in archive.infolist():
            key = item.filename
            if item.is_dir():
                continue
            check_name(key)
            need(key not in seen and not stat.S_ISLNK(item.external_attr >> 16), key)
            seen.add(key)
            target = dest / key
            target.parent.mkdir(parents=True,exist_ok=True)
            with archive.open(item) as src, target.open("xb") as out:
                for piece in iter(lambda: src.read(256 * 1024), b""):
                    out.write(piece)
            target.chmod(0o700 if item.external_attr >> 16 & 0o111 else 0o600)
    return seen


def run():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime-only", action="store_true", help="Check the playable tree without extracting source.")
    parser.add_argument("--inventory-only", action="store_true", help="Reconcile the complete handoff without running code.")
    options = parser.parse_args()
    for p in KIT.rglob("*"):
        need(not p.is_symlink(), "unexpected symlink " + str(p.relative_to(KIT)))
    runtime = json.loads((KIT / "Runtime.json").read_text())
    need(runtime["previous"] == BASE and runtime["arcade_sha256"] == GAME and
         runtime["files"]["bridge/World-Circuit.html"][1] == GAME, "arcade source revision")
    check(KIT, runtime["files"])
    for rel in ("Play.command","Play.sh","Engine/Godot.app/Contents/MacOS/Godot","Engine/godot"):
        need((KIT/rel).stat().st_mode & stat.S_IXUSR, "missing execute permission " + rel)
    print("Runtime file checks", len(runtime["files"]), flush=True)
    if options.runtime_only:
        return
    root = json.loads((KIT / "Manifest.json").read_text())
    need(root["stage"] == "F" and root["parent"] == BASE and root["version"] == "RC8", "release identity")
    check(KIT, root["files"])
    sums = {}
    for row in (KIT/"SHA256SUMS").read_text().splitlines():
        sha, name = row.split("  ", 1)
        check_name(name)
        need(name not in sums, "duplicate checksum")
        sums[name] = sha
    expected = {k: v[1] for k,v in root["files"].items()}
    expected["Manifest.json"] = digest(KIT/"Manifest.json")
    need(sums == expected, "checksum inventory")
    actual = {p.relative_to(KIT).as_posix() for p in KIT.rglob("*") if p.is_file() and p.name != ".DS_Store"}
    need(actual == set(expected) | {"SHA256SUMS"}, "unexpected files in the kit")
    need(set(runtime["files"]).issubset(root["files"]), "runtime package incomplete")
    lanes = list(csv.DictReader((KIT/"WORK-REGISTER.csv").open()))
    need([r["id"] for r in lanes] == ["G%02d"%i for i in range(1,9)] + ["S%02d"%i for i in range(1,11)], "work package count")
    need(all(r["state"] in {"READY","UNKNOWN","BLOCKED"} for r in lanes), "work package status")
    print("Handoff checks",len(root["files"]), "files plus the manifest and checksums", flush=True)
    if options.inventory_only:
        return
    with tempfile.TemporaryDirectory(prefix="world-circuit-offline-") as folder:
        unpacked = Path(folder)/"source"
        paths = export_source(KIT/"Source.zip", unpacked)
        need(paths == set(root["source"]), "source inventory")
        check(unpacked,root["source"])
        for rel,sha in root["preserved"].items():
            need(digest(unpacked/rel) == sha, "rollback " + rel)
        need(digest(unpacked/"native/tools/verify.py")==digest(KIT/"verify.py"), "verifier")
        for name in ("project","bridge"):
            for key, record in runtime["files"].items():
                if key.startswith(name+"/") and not key.startswith("bridge/node_modules/"):
                    need(digest(unpacked/"native"/key) == record[1], "source/runtime mismatch " + key)
        print("Source and rollback checks",len(paths),"files", flush=True)
        def execute(*args):
            subprocess.run([sys.executable, "-B", *args], cwd=unpacked, check=True)
        execute("native/tools/check_evidence.py", str(KIT))
        execute("native/tools/check_assets.py")
        execute("native/tools/check_regalia.py","--out",str(Path(folder)/"regalia.json"))
        execute("native/tools/lenses/check.py")
        execute("native/tools/panorama/check.py")
        execute("-m","unittest","discover","-s","native/tests/output")
        # The prior verifier independently rebuilds the eight standalones,
        # integrated game, lab and build metadata and executes the JS gate.
        execute("Release/verify.py")
        rebuilt = Path(folder)/"new-build"
        execute("native/tools/assemble.py","--reuse",str(KIT),"--out",str(rebuilt))
        need(digest(rebuilt/"Runtime.json")==digest(KIT/"Runtime.json"),"new assembly is not identical")
        check(rebuilt,runtime["files"])
        print("Verified identical playable bytes and a complete rebuild from the archived sources.", flush=True)


if __name__ == "__main__":
    run()
