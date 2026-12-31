#!/usr/bin/env python3
"""Build an owner-only macOS kit with a verified official Godot app bundle."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import shutil
import stat
import subprocess
import sys

import local_kit
import offline

HERE = Path(__file__).resolve().parent
DEFAULT_REPO = HERE.parents[1]
SCHEMA = "wc-native-macos-kit/1"


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def regular_bytes(path: Path) -> bytes:
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode):
        raise ValueError(f"expected regular file: {path.name}")
    return path.read_bytes()


def app_metadata(app: Path) -> tuple[dict[str, object], Path, str]:
    input_app = app.expanduser()
    if input_app.is_symlink():
        raise ValueError("Godot input must not be a symlink")
    app = input_app.resolve(strict=True)
    if not app.is_dir() or app.suffix != ".app":
        raise ValueError("Godot input must be a real .app directory, not a symlink")
    plist_path = app / "Contents" / "Info.plist"
    if plist_path.is_symlink() or not plist_path.is_file():
        raise ValueError("Godot app bundle has no regular Contents/Info.plist")
    try:
        info = plistlib.loads(regular_bytes(plist_path))
    except Exception as exc:
        raise ValueError("Godot Info.plist is invalid") from exc
    version = str(info.get("CFBundleShortVersionString", ""))
    executable_name = str(info.get("CFBundleExecutable", ""))
    if version != "4.5.1" or info.get("CFBundleIdentifier") != "org.godotengine.godot" or not executable_name or Path(executable_name).name != executable_name:
        raise ValueError("Godot app must be the official 4.5.1 bundle")
    executable = app / "Contents" / "MacOS" / executable_name
    if executable.is_symlink() or not executable.is_file() or not (executable.stat().st_mode & 0o111):
        raise ValueError("Godot app executable is missing or not executable")
    for current, dirs, names in os.walk(app, followlinks=False):
        for name in dirs + names:
            item = Path(current) / name
            if item.is_symlink():
                raise ValueError(f"symlink inside Godot app is not allowed: {item.relative_to(app)}")
            if not item.is_dir() and not item.is_file():
                raise ValueError(f"unsupported special file inside Godot app: {item.relative_to(app)}")
    return info, executable, version


def verify_official_app(app: Path) -> tuple[dict[str, object], Path, str, str]:
    info, executable, version = app_metadata(app)
    codesign = shutil.which("codesign")
    if not codesign:
        raise ValueError("codesign is required to verify the official app signature")
    signed = subprocess.run(
        [codesign, "--verify", "--deep", "--strict", str(app.resolve())],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if signed.returncode:
        raise ValueError("Godot app signature verification failed")
    details = subprocess.run(
        [codesign, "-dv", "--verbose=4", str(app.resolve())],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    signature_text = (details.stdout + details.stderr).decode("utf-8", "replace")
    if details.returncode or "TeamIdentifier=6K46PWY5DM" not in signature_text or "Identifier=org.godotengine.godot" not in signature_text:
        raise ValueError("Godot app is not signed by the verified official team")
    version_run = subprocess.run(
        [str(executable), "--headless", "--audio-driver", "Dummy", "--version"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
        text=True,
    )
    if version_run.returncode:
        raise ValueError("Godot --version failed")
    runtime_version = version_run.stdout.strip()
    if not runtime_version.startswith("4.5.1.stable.official."):
        raise ValueError("Godot runtime does not report official version 4.5.1")
    return info, executable, version, runtime_version


def app_inventory(app: Path, stage_prefix: str = "native/Engine/Godot.app") -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    for current, dirs, names in os.walk(app, followlinks=False):
        dirs.sort()
        names.sort()
        current_path = Path(current)
        for name in names:
            path = current_path / name
            if path.is_symlink():
                raise ValueError(f"symlink inside Godot app is not allowed: {path.relative_to(app)}")
            info = path.lstat()
            if not stat.S_ISREG(info.st_mode):
                raise ValueError(f"unsupported app bundle entry: {path.relative_to(app)}")
            rows.append({
                "path": stage_prefix + "/" + path.relative_to(app).as_posix(),
                "sha256": sha256_file(path),
                "size": path.stat().st_size,
                "mode": f"{stat.S_IMODE(info.st_mode):04o}",
                "runtime": "Godot.app",
            })
    return sorted(rows, key=lambda row: str(row["path"]))


def verify_inventory_copy(source_app: Path, staged_app: Path) -> None:
    source = app_inventory(source_app, "bundle")
    copied = app_inventory(staged_app, "bundle")
    if source != copied:
        raise ValueError("copied Godot app differs from the supplied signed bundle")


def top_launcher() -> bytes:
    return b'''#!/bin/sh
# Owner-local double-click entry for the staged official Godot app.
set -eu
root=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
export GODOT_BIN="$root/native/Engine/Godot.app/Contents/MacOS/Godot"
exec "$root/native/launch/Play.command" "$@"
'''


def build_payload(repo: Path, revision: str, godot_app: Path) -> tuple[dict[str, bytes], dict[str, int], dict[str, object]]:
    resolved = offline.resolve_revision(repo, revision)
    base, modes, _local_manifest = local_kit.build_local_payload(repo, resolved)
    app_info, _, godot_version, runtime_version = verify_official_app(godot_app)
    if "native/Engine/Godot.app" in base or "native/Engine/Godot.app/Contents/Info.plist" in base:
        raise ValueError("local native stage unexpectedly already contains an engine")
    payload = dict(base)
    modes = dict(modes)
    payload["Play.command"] = top_launcher()
    modes["Play.command"] = 0o755
    # A generated inventory and checksum list are added after the app is copied.
    return payload, modes, {
        "revision": resolved,
        "godot_bundle_version": godot_version,
        "godot_runtime_version": runtime_version,
        "godot_bundle_id": str(app_info.get("CFBundleIdentifier", "")),
        "source_app_inventory": app_inventory(godot_app),
        "source_app": godot_app,
    }


def stage_mac_kit(repo: Path, revision: str, godot_app: Path, out: Path) -> dict[str, object]:
    if out.exists() or out.is_symlink():
        raise ValueError(f"refusing existing macOS kit destination: {out}")
    if ".." in out.parts:
        raise ValueError("macOS kit destination must not contain parent traversal")
    payload, modes, identity = build_payload(repo, revision, godot_app)
    local_kit.write_stage(out, payload, modes)
    target = out / "native" / "Engine" / "Godot.app"
    target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    ditto = shutil.which("ditto")
    if not ditto:
        raise ValueError("ditto is required to preserve the signed Godot app bundle")
    copied = subprocess.run(
        [ditto, "--rsrc", "--extattr", "--acl", str(godot_app.resolve()), str(target)],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if copied.returncode:
        raise ValueError("ditto failed to copy the Godot app bundle")
    _, staged_executable, _, staged_version = verify_official_app(target)
    if staged_version != identity["godot_runtime_version"]:
        raise ValueError("staged Godot version differs from the source app")
    runtime_rows = app_inventory(target)
    if not runtime_rows:
        raise ValueError("staged Godot app inventory is empty")
    if runtime_rows != identity["source_app_inventory"]:
        raise ValueError("copied Godot app differs from the supplied signed bundle")

    rows: list[dict[str, object]] = []
    for path in sorted(out.rglob("*")):
        rel = path.relative_to(out).as_posix()
        if rel in {"MAC-KIT-MANIFEST.json", "SHA256SUMS.txt"} or path.is_dir() or rel.startswith("native/Engine/Godot.app/"):
            continue
        if path.is_symlink():
            raise ValueError(f"symlink in staged kit is not allowed: {rel}")
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            raise ValueError(f"non-regular staged kit file: {rel}")
        rows.append({"path": rel, "sha256": sha256_file(path), "size": info.st_size, "mode": f"{stat.S_IMODE(info.st_mode):04o}", "runtime": rel.startswith("native/Engine/Godot.app/")})
    rows.extend(runtime_rows)
    rows.sort(key=lambda row: str(row["path"]))
    mac_manifest = {
        "schema": SCHEMA,
        "revision": identity["revision"],
        "godot": {"bundle_id": identity["godot_bundle_id"], "version": identity["godot_bundle_version"], "runtime_version": identity["godot_runtime_version"], "executable": "native/Engine/Godot.app/Contents/MacOS/Godot"},
        "public_stage_manifest": {"path": "native/MANIFEST.json", "sha256": sha256((out / "native" / "MANIFEST.json").read_bytes())},
        "local_stage_manifest": {"path": "LOCAL-MANIFEST.json", "sha256": sha256((out / "LOCAL-MANIFEST.json").read_bytes())},
        "files": rows,
    }
    manifest_bytes = (json.dumps(mac_manifest, indent=2, sort_keys=True) + "\n").encode("utf-8")
    manifest_path = out / "MAC-KIT-MANIFEST.json"
    manifest_path.write_bytes(manifest_bytes)
    manifest_path.chmod(0o600)

    checksum_rows = [(str(row["path"]), str(row["sha256"])) for row in rows]
    checksum_rows.append(("MAC-KIT-MANIFEST.json", sha256(manifest_bytes)))
    checksummed = [f"{checksum}  {path}\n" for path, checksum in sorted(checksum_rows)]
    sums_path = out / "SHA256SUMS.txt"
    sums_path.write_text("".join(checksummed), encoding="utf-8")
    sums_path.chmod(0o600)
    return {
        "revision": identity["revision"],
        "files": len(rows) + 2,
        "godot_version": identity["godot_runtime_version"],
        "runtime_files": len(runtime_rows),
        "manifest_sha256": sha256(manifest_bytes),
        "checksums_sha256": sha256(sums_path.read_bytes()),
        "staged_executable": str(staged_executable.relative_to(out)),
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=DEFAULT_REPO)
    parser.add_argument("--revision", default="HEAD")
    parser.add_argument("--godot-app", type=Path, required=True, help="user-supplied official Godot 4.5.1.app")
    parser.add_argument("--out", type=Path, help="new local-only macOS kit directory")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--check", action="store_true", help="validate stage plan and signed app without writing")
    modes.add_argument("--dry-run", action="store_true", help="list payload hashes without writing")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        repo = args.repo.resolve(strict=True)
        revision = offline.resolve_revision(repo, args.revision)
        payload, modes, identity = build_payload(repo, revision, args.godot_app)
        out = args.out.expanduser().absolute() if args.out else None
        if not args.check and not args.dry_run and out is None:
            raise ValueError("provide --out, --check, or --dry-run")
        if out and (out.exists() or out.is_symlink()):
            raise ValueError(f"refusing existing macOS kit destination: {out}")
        if args.check:
            print(json.dumps({"revision": revision, "source_engine": identity["godot_runtime_version"], "source_app_files": len(identity["source_app_inventory"]), "stage_files_before_engine": len(payload), "signature": "verified", "writes": False}, indent=2, sort_keys=True))
            return 0
        if args.dry_run:
            rows = [{"path": name, "size": len(data), "sha256": sha256(data), "mode": f"{modes.get(name, 0o644):04o}"} for name, data in sorted(payload.items())]
            print(json.dumps({"revision": revision, "godot_version": identity["godot_runtime_version"], "source_app_files": len(identity["source_app_inventory"]), "out": str(out) if out else None, "files": rows}, indent=2, sort_keys=True))
            return 0
        assert out is not None
        result = stage_mac_kit(repo, revision, args.godot_app, out)
        print(json.dumps(result, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, UnicodeError, subprocess.SubprocessError, json.JSONDecodeError) as exc:
        print(f"mac-kit: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
