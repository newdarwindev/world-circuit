#!/usr/bin/env python3
"""Create or verify a deterministic archive of a verified local macOS kit."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import shutil
import stat
import subprocess
import sys
import zipfile

SCHEMA = "wc-native-macos-kit/1"
MANIFEST_NAME = "MAC-KIT-MANIFEST.json"
SUMS_NAME = "SHA256SUMS.txt"


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as source:
        while chunk := source.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def safe_relative(value: str) -> PurePosixPath:
    path = PurePosixPath(value)
    if path.is_absolute() or not path.parts or any(part in {"", ".", ".."} for part in path.parts):
        raise ValueError(f"unsafe kit path: {value}")
    return path


def regular_file(root: Path, rel: str) -> Path:
    relative = safe_relative(rel)
    path = root.joinpath(*relative.parts)
    current = root
    for part in relative.parts:
        current = current / part
        if current.is_symlink():
            raise ValueError(f"symlink in kit is not allowed: {rel}")
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode):
        raise ValueError(f"kit entry is not a regular file: {rel}")
    return path


def verify_godot_app(root: Path, expected_runtime: str) -> None:
    app = root / "native" / "Engine" / "Godot.app"
    if app.is_symlink() or not app.is_dir():
        raise ValueError("Godot.app is missing from the macOS kit")
    plist_path = app / "Contents" / "Info.plist"
    if plist_path.is_symlink() or not plist_path.is_file():
        raise ValueError("Godot.app has no regular Info.plist")
    with plist_path.open("rb") as stream:
        info = plistlib.load(stream)
    if info.get("CFBundleIdentifier") != "org.godotengine.godot" or info.get("CFBundleShortVersionString") != "4.5.1":
        raise ValueError("Godot.app bundle identity or version differs from the signed kit")
    executable_name = info.get("CFBundleExecutable")
    if not isinstance(executable_name, str) or Path(executable_name).name != executable_name:
        raise ValueError("Godot.app executable name is invalid")
    executable = app / "Contents" / "MacOS" / executable_name
    if executable.is_symlink() or not executable.is_file() or not (executable.stat().st_mode & 0o111):
        raise ValueError("Godot.app executable is missing or not executable")
    codesign = shutil.which("codesign")
    if not codesign:
        raise ValueError("codesign is required for local kit verification")
    result = subprocess.run([codesign, "--verify", "--deep", "--strict", str(app)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    details = subprocess.run([codesign, "-dv", "--verbose=4", str(app)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    text = (details.stdout + details.stderr).decode("utf-8", "replace")
    if result.returncode or details.returncode or "TeamIdentifier=6K46PWY5DM" not in text or "Identifier=org.godotengine.godot" not in text:
        raise ValueError("Godot.app signature is missing or invalid")
    if not expected_runtime.startswith("4.5.1.stable.official."):
        raise ValueError("kit manifest does not identify official Godot 4.5.1")


def load_inventory(root: Path, verify_signature: bool = True) -> tuple[dict[str, object], dict[str, Path]]:
    if root.is_symlink() or not root.is_dir():
        raise ValueError("kit root must be a real directory")
    manifest_path = regular_file(root, MANIFEST_NAME)
    sums_path = regular_file(root, SUMS_NAME)
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise ValueError("macOS kit manifest is unreadable") from exc
    if manifest.get("schema") != SCHEMA or not isinstance(manifest.get("files"), list):
        raise ValueError("unsupported macOS kit manifest")
    paths: dict[str, Path] = {}
    rows: dict[str, dict[str, object]] = {}
    for row in manifest["files"]:
        if not isinstance(row, dict):
            raise ValueError("malformed inventory row")
        rel = str(row.get("path", ""))
        if rel in rows:
            raise ValueError(f"duplicate inventory path: {rel}")
        path = regular_file(root, rel)
        info = path.stat()
        if info.st_size != row.get("size") or stat.S_IMODE(info.st_mode) != int(str(row.get("mode", "")), 8):
            raise ValueError(f"file size or mode differs from kit inventory: {rel}")
        if sha256_file(path) != row.get("sha256"):
            raise ValueError(f"file hash differs from kit inventory: {rel}")
        rows[rel] = row
        paths[rel] = path
    expected_names = set(rows) | {MANIFEST_NAME, SUMS_NAME}
    actual_names: set[str] = set()
    for current, dirs, files in os.walk(root, followlinks=False):
        current_path = Path(current)
        for name in dirs + files:
            item = current_path / name
            if item.is_symlink():
                raise ValueError(f"symlink in kit is not allowed: {item.relative_to(root)}")
        for name in files:
            item = current_path / name
            actual_names.add(item.relative_to(root).as_posix())
    if actual_names != expected_names:
        extras = sorted(actual_names - expected_names)
        missing = sorted(expected_names - actual_names)
        raise ValueError(f"kit has unexpected or missing files (extra={extras[:4]}, missing={missing[:4]})")

    sum_rows: dict[str, str] = {}
    for line in sums_path.read_text(encoding="utf-8").splitlines():
        digest, sep, rel = line.partition("  ")
        if not sep or len(digest) != 64 or rel in sum_rows:
            raise ValueError("malformed or duplicate SHA256SUMS line")
        safe_relative(rel)
        sum_rows[rel] = digest
    if sum_rows.get(MANIFEST_NAME) != sha256_file(manifest_path):
        raise ValueError("checksum inventory does not cover the macOS kit manifest")
    if set(sum_rows) != set(rows) | {MANIFEST_NAME}:
        raise ValueError("checksum inventory path set differs from the macOS kit inventory")
    for rel, expected in sum_rows.items():
        if sha256_file(regular_file(root, rel)) != expected:
            raise ValueError(f"SHA256SUMS verification failed: {rel}")

    godot = manifest.get("godot")
    if not isinstance(godot, dict) or godot.get("version") != "4.5.1":
        raise ValueError("kit manifest does not pin Godot 4.5.1")
    for launcher in ("Play.command", "native/launch/Play.command"):
        path = regular_file(root, launcher)
        if not (path.stat().st_mode & 0o111):
            raise ValueError(f"launcher lost its executable mode: {launcher}")
    if verify_signature:
        verify_godot_app(root, str(godot.get("runtime_version", "")))
    return manifest, paths


def write_deterministic_archive(stage: Path, archive_path: Path) -> int:
    if archive_path.exists() or archive_path.is_symlink():
        raise ValueError(f"refusing existing archive output: {archive_path}")
    if stage.resolve() == archive_path.resolve() or stage.resolve() in archive_path.resolve().parents:
        raise ValueError("archive destination must be outside the kit stage")
    manifest, paths = load_inventory(stage)
    all_files = {**paths, MANIFEST_NAME: regular_file(stage, MANIFEST_NAME), SUMS_NAME: regular_file(stage, SUMS_NAME)}
    archive_path.parent.mkdir(parents=True, exist_ok=True)
    temp_path = archive_path.with_name(archive_path.name + ".tmp")
    if temp_path.exists() or temp_path.is_symlink():
        raise ValueError(f"refusing existing temporary archive path: {temp_path}")
    try:
        with zipfile.ZipFile(temp_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9, strict_timestamps=True) as archive:
            for rel in sorted(all_files):
                path = all_files[rel]
                mode = stat.S_IMODE(path.stat().st_mode)
                info = zipfile.ZipInfo(rel, date_time=(1980, 1, 1, 0, 0, 0))
                info.create_system = 3
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = (stat.S_IFREG | mode) << 16
                info.flag_bits = 0
                info.extra = b""
                info.comment = b""
                with path.open("rb") as source, archive.open(info, "w", force_zip64=True) as target:
                    shutil.copyfileobj(source, target, length=1024 * 1024)
        with zipfile.ZipFile(temp_path, "r") as archive:
            bad = archive.testzip()
            if bad is not None:
                raise ValueError(f"new archive CRC check failed: {bad}")
            if archive.namelist() != sorted(all_files):
                raise ValueError("new archive entry order differs from the sorted inventory")
        temp_path.chmod(0o600)
        if archive_path.exists() or archive_path.is_symlink():
            raise ValueError(f"refusing archive output created during build: {archive_path}")
        os.replace(temp_path, archive_path)
        return archive_path.stat().st_size
    except Exception:
        if temp_path.exists() and not temp_path.is_symlink():
            temp_path.unlink()
        raise


def verify_archive(archive_path: Path, extract_to: Path) -> dict[str, object]:
    if not archive_path.is_file() or archive_path.is_symlink():
        raise ValueError("archive must be a regular local file")
    if extract_to.exists() or extract_to.is_symlink():
        raise ValueError(f"refusing existing extraction destination: {extract_to}")
    with zipfile.ZipFile(archive_path, "r") as archive:
        infos = archive.infolist()
        names = [info.filename for info in infos]
        if names != sorted(names) or len(names) != len(set(names)):
            raise ValueError("archive entries are unordered or duplicated")
        for info in infos:
            safe_relative(info.filename)
            kind = (info.external_attr >> 16) & 0o170000
            if kind != stat.S_IFREG:
                raise ValueError(f"archive contains non-regular entry: {info.filename}")
            if info.file_size > 2 * 1024 * 1024 * 1024:
                raise ValueError(f"archive entry exceeds size bound: {info.filename}")
        if MANIFEST_NAME not in names or SUMS_NAME not in names:
            raise ValueError("archive is missing the macOS inventory")
        raw_manifest = json.loads(archive.read(MANIFEST_NAME).decode("utf-8"))
        if raw_manifest.get("schema") != SCHEMA or not isinstance(raw_manifest.get("files"), list):
            raise ValueError("archive contains unsupported macOS inventory")
        expected = {str(row["path"]): row for row in raw_manifest["files"]}
        expected_names = set(expected) | {MANIFEST_NAME, SUMS_NAME}
        if set(names) != expected_names:
            raise ValueError("archive contents differ from its inventory")
        sums: dict[str, str] = {}
        for line in archive.read(SUMS_NAME).decode("utf-8").splitlines():
            digest, sep, rel = line.partition("  ")
            if not sep or rel in sums:
                raise ValueError("archive checksum list is malformed")
            sums[rel] = digest
        if set(sums) != set(expected) | {MANIFEST_NAME} or sums.get(MANIFEST_NAME) != sha256(archive.read(MANIFEST_NAME)):
            raise ValueError("archive checksum list does not match its inventory")
        for rel, row in expected.items():
            info = archive.getinfo(rel)
            if info.file_size != row.get("size") or ((info.external_attr >> 16) & 0o777) != int(str(row.get("mode", "")), 8):
                raise ValueError(f"archived size or mode differs: {rel}")
            h = hashlib.sha256()
            with archive.open(info, "r") as source:
                while chunk := source.read(1024 * 1024):
                    h.update(chunk)
            if h.hexdigest() != row.get("sha256") or sums.get(rel) != row.get("sha256"):
                raise ValueError(f"archived hash differs: {rel}")

        extract_to.mkdir(parents=True, mode=0o700)
        for info in infos:
            rel = safe_relative(info.filename)
            target = extract_to.joinpath(*rel.parts)
            target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            with archive.open(info, "r") as source, target.open("wb") as destination:
                shutil.copyfileobj(source, destination, length=1024 * 1024)
            target.chmod((info.external_attr >> 16) & 0o777)
    loaded, _ = load_inventory(extract_to)
    if loaded != raw_manifest:
        raise ValueError("extracted manifest differs from archived manifest")
    return {
        "revision": raw_manifest.get("revision"),
        "files": len(expected) + 2,
        "archive_bytes": archive_path.stat().st_size,
        "godot_version": raw_manifest.get("godot", {}).get("runtime_version"),
        "extracted_to": str(extract_to),
        "signature": "verified",
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    create = sub.add_parser("create", help="archive a verified signed macOS kit")
    create.add_argument("--stage", type=Path, required=True)
    create.add_argument("--archive", type=Path, required=True)
    verify = sub.add_parser("verify", help="verify and extract a local kit archive")
    verify.add_argument("--archive", type=Path, required=True)
    verify.add_argument("--extract-to", type=Path, required=True)
    check = sub.add_parser("check-stage", help="verify a staged kit without writing")
    check.add_argument("--stage", type=Path, required=True)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        if args.command == "create":
            size = write_deterministic_archive(args.stage, args.archive)
            print(json.dumps({"archive": str(args.archive), "archive_bytes": size}, sort_keys=True))
        elif args.command == "verify":
            print(json.dumps(verify_archive(args.archive, args.extract_to), indent=2, sort_keys=True))
        else:
            manifest, _ = load_inventory(args.stage)
            print(json.dumps({"revision": manifest.get("revision"), "inventory_files": len(manifest["files"]), "signature": "verified", "writes": False}, sort_keys=True))
        return 0
    except (OSError, ValueError, UnicodeError, json.JSONDecodeError, zipfile.BadZipFile, subprocess.SubprocessError) as exc:
        print(f"mac-archive: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
