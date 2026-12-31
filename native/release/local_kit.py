#!/usr/bin/env python3
"""Build an owner-local runnable overlay around the deterministic native stage."""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import xml.etree.ElementTree as ET

import offline

HERE = Path(__file__).resolve().parent
DEFAULT_REPO = HERE.parents[1]
SCHEMA = "wc-native-local-kit/1"
PLAYWRIGHT_VERSION = "1.66.1"
GNUS_VERSION = "0.7.0-preview.2"
GNUS_VENDOR_ROOT = "native/partners/gnus/vendor"
GNUS_VENDOR = f"{GNUS_VENDOR_ROOT}/{GNUS_VERSION}"
GNUS_MANIFEST = f"{GNUS_VENDOR}/native-manifest.json"
GIT_OVERLAY_PATHS = (
    "src/games/perspective-break/index.html",
    "native/models/boards/perspective-break.js",
    "native/bench/stream/server.cjs",
    "native/bench/stream/fixtures/game-loop.mjpg",
    "native/bench/stream/fixtures/motion.mp4",
)
GENERATED_DERIVATIVES = frozenset({
    "native/project/partners/paper-bay.json",
    "native/partners/stean/cue_graph.json",
    "native/partners/seat/seat.html",
    "native/partners/seat/fixture-selector.json",
})
ABSOLUTE_PATH = re.compile(rb"/(?:Users|home)/[^\s\"'<>`]+")
BANNED_NAMES = frozenset({".git", "__pycache__", ".pytest_cache", ".cache", "logs", "recordings", "local-inputs", "mail", "transcripts"})
BROWSER_NAMES = frozenset({"ms-playwright", "browsers"})
MAX_LOCAL_FILE = 64 * 1024 * 1024


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def safe_path(root: Path, relative: str) -> Path:
    rel = PurePosixPath(relative)
    if rel.is_absolute() or not rel.parts or any(part in {"", ".", ".."} for part in rel.parts):
        raise ValueError(f"unsafe relative path: {relative}")
    current = root
    for part in rel.parts:
        current = current / part
        if current.is_symlink():
            raise ValueError(f"symlink is not allowed: {relative}")
    return current


def read_regular(
    root: Path, relative: str, max_size: int = MAX_LOCAL_FILE, *, single_link: bool = False,
) -> tuple[bytes, int]:
    path = safe_path(root, relative)
    info = path.lstat()
    if not stat.S_ISREG(info.st_mode):
        raise ValueError(f"not a regular file: {relative}")
    if single_link and info.st_nlink != 1:
        raise ValueError(f"hard link is not allowed: {relative}")
    if info.st_size > max_size:
        raise ValueError(f"file exceeds size bound: {relative}")
    return path.read_bytes(), stat.S_IMODE(info.st_mode)


def git_blob(repo: Path, revision: str, relative: str) -> offline.GitBlob:
    result = subprocess.run(
        ["git", "-C", str(repo), "ls-tree", "-z", revision, "--", relative],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        raise ValueError(result.stderr.decode("utf-8", "replace").strip() or "git ls-tree failed")
    rows = [row for row in result.stdout.split(b"\0") if row]
    if len(rows) != 1:
        raise ValueError(f"revision is missing or ambiguous for allowlisted file: {relative}")
    header, sep, raw_path = rows[0].partition(b"\t")
    if not sep or raw_path.decode("utf-8", "strict") != relative:
        raise ValueError(f"malformed tracked-file record: {relative}")
    mode_text, object_type, oid = header.decode("ascii").split(" ", 2)
    mode = int(mode_text, 8)
    if object_type != "blob" or mode not in (0o100644, 0o100755):
        raise ValueError(f"allowlisted Git input is not a regular file: {relative}")
    content = subprocess.run(
        ["git", "-C", str(repo), "cat-file", "blob", oid],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if content.returncode:
        raise ValueError(content.stderr.decode("utf-8", "replace").strip() or "git cat-file failed")
    return offline.GitBlob(relative, mode, oid, content.stdout)


def generated_clean(data: bytes, stage_path: str) -> tuple[bytes, int]:
    if stage_path not in GENERATED_DERIVATIVES:
        return data, 0
    redacted, count = ABSOLUTE_PATH.subn(b"[local source path withheld]", data)
    return redacted, count


def validate_svg(data: bytes, label: str) -> None:
    root = ET.fromstring(data)
    if not root.tag.endswith("svg") or root.attrib.get("width") != "960" or root.attrib.get("height") != "480":
        raise ValueError(f"unexpected Harbor SVG geometry: {label}")
    text = data.decode("utf-8", "strict")
    if '<use href="#harbor"' not in text or text.count("<use ") != 1:
        raise ValueError(f"unexpected Harbor SVG structure: {label}")


def validate_generated(files: dict[str, bytes]) -> None:
    page = files["native/partners/stean/working-copy.html"].decode("utf-8", "strict")
    if not page.lower().startswith("<!doctype html>") or page.count('<script src="./stean-bridge.js"></script>') != 1:
        raise ValueError("Stean working copy does not have its expected local bridge entry")
    if re.search(r"\b(?:fetch|XMLHttpRequest|WebSocket)\s*\(", page):
        raise ValueError("Stean working copy contains an unapproved network request")
    graph = json.loads(files["native/partners/stean/cue_graph.json"].decode("utf-8", "strict"))
    nodes = graph.get("nodes") if isinstance(graph, dict) else None
    if not isinstance(graph, dict) or graph.get("schema") != "stean.paper-bay-cue-viewer/1" or graph.get("fixture_id") != "PB-01" or graph.get("source_kind") != "synthetic / offline" or not isinstance(nodes, list) or len(nodes) != 96:
        raise ValueError("Stean cue graph is not the expected generated PB-01 fixture")
    if any(node.get("time") != index * 5 for index, node in enumerate(nodes)):
        raise ValueError("Stean cue graph timing is not the pinned five-second sequence")
    paper_data = json.loads(files["native/project/partners/paper-bay.json"].decode("utf-8", "strict"))
    if paper_data.get("schema") != "stean.paper-bay-cue-viewer/1" or paper_data.get("fixture_id") != "PB-01" or paper_data.get("source_kind") != "synthetic / offline" or len(paper_data.get("nodes", [])) != 96:
        raise ValueError("Paper Bay partner data is not the expected generated PB-01 fixture")
    if paper_data != graph:
        raise ValueError("Paper Bay project data and Stean cue graph do not match")
    selector = json.loads(files["native/partners/seat/fixture-selector.json"].decode("utf-8", "strict"))
    fixtures = selector.get("fixtures") if isinstance(selector, dict) else None
    ids = {item.get("id") for item in fixtures or [] if isinstance(item, dict)}
    if selector.get("schema") != "wc-seat.fixture-selector/1" or not {"paper-bay/PB-01", "world-circuit/play-shift", "world-circuit/free-studio"}.issubset(ids):
        raise ValueError("generated WCSeat selector is missing an approved fixture")
    seat = files["native/partners/seat/seat.html"].decode("utf-8", "strict")
    if "window.WCSeat" not in seat or "paper-bay/PB-01" not in seat or re.search(r"\b(?:fetch|XMLHttpRequest|WebSocket)\s*\(", seat):
        raise ValueError("generated WCSeat page failed its local-only structural check")
    validate_svg(files["native/partners/stean/harbor-blue.svg"], "harbor-blue.svg")
    validate_svg(files["native/partners/stean/harbor-amber.svg"], "harbor-amber.svg")
    blue = files["native/partners/stean/harbor-blue.svg"].decode("utf-8")
    amber = files["native/partners/stean/harbor-amber.svg"].decode("utf-8")
    if blue.replace("#347daf", "COLOR") != amber.replace("#d99535", "COLOR"):
        raise ValueError("Harbor SVGs differ beyond the approved color variant")
    for path in GENERATED_DERIVATIVES:
        if ABSOLUTE_PATH.search(files[path]):
            raise ValueError(f"machine-specific path remains in generated derivative: {path}")


def scan_directory(root: Path, relative: str, allowed_names: set[str], excluded_names: set[str] | None = None) -> None:
    directory = safe_path(root, relative)
    if not directory.is_dir():
        raise ValueError(f"required input directory is missing: {relative}")
    actual = set()
    for child in directory.iterdir():
        if child.name in BANNED_NAMES or child.name.startswith("."):
            raise ValueError(f"unexpected private/cache entry in allowlisted input directory: {relative}/{child.name}")
        if child.is_symlink():
            raise ValueError(f"symlink is not allowed: {relative}/{child.name}")
        actual.add(child.name)
    unexpected = sorted(actual - allowed_names - (excluded_names or set()))
    if unexpected:
        raise ValueError(f"unexpected content in allowlisted input directory {relative}: {', '.join(unexpected)}")


def gnus_pins(launcher: bytes) -> tuple[str, str]:
    """Read the selected revision's literal pins without importing or running its launcher."""
    try:
        statements = ast.parse(launcher).body
    except SyntaxError as exc:
        raise ValueError("invalid tracked Gnus launcher") from exc
    pins = {}
    for node in statements:
        if not isinstance(node, ast.Assign) or len(node.targets) != 1:
            continue
        target = node.targets[0]
        if not isinstance(target, ast.Name) or target.id not in {"VERSION", "REVISION", "MANIFEST_SHA256"}:
            continue
        if target.id in pins or not isinstance(node.value, ast.Constant) or not isinstance(node.value.value, str):
            raise ValueError("ambiguous or nonliteral Gnus pin")
        pins[target.id] = node.value.value
    if (pins.get("VERSION") != GNUS_VERSION
            or not re.fullmatch(r"[0-9a-f]{40}", pins.get("REVISION", ""))
            or not re.fullmatch(r"[0-9a-f]{64}", pins.get("MANIFEST_SHA256", ""))):
        raise ValueError("missing or unsupported tracked Gnus pins")
    return pins["REVISION"], pins["MANIFEST_SHA256"]


def gnus_files(root: Path, launcher: bytes) -> dict[str, tuple[bytes, int]]:
    """Return just the verified private pilot package, never a service or profile directory."""
    if not safe_path(root, GNUS_VENDOR).exists():
        return {}
    revision, manifest_hash = gnus_pins(launcher)
    data, mode = read_regular(root, GNUS_MANIFEST, 1024 * 1024, single_link=True)
    if digest(data) != manifest_hash:
        raise ValueError("Gnus manifest differs from the tracked pin")
    manifest = json.loads(data)
    if (not isinstance(manifest, dict) or manifest.get("version") != GNUS_VERSION
            or manifest.get("commit") != revision):
        raise ValueError("Gnus version or source revision differs from the tracked pin")
    entries = manifest.get("files")
    if not isinstance(entries, dict) or len(entries) != 52:
        raise ValueError("unexpected Gnus file inventory")

    # Check each expected directory before reading a single listed file.
    directories = {GNUS_VENDOR: {"native-manifest.json"}}
    for name in entries:
        relative = PurePosixPath(name)
        if (len(relative.parts) < 2 or relative.parts[0] not in {"native", "offline", "workbench"}
                or relative.as_posix() != name or "\\" in name
                or any(part.startswith(".") or part in BANNED_NAMES for part in relative.parts)):
            raise ValueError("unsafe Gnus manifest path")
        parent = GNUS_VENDOR
        for part in relative.parts:
            directories.setdefault(parent, set()).add(part)
            parent += "/" + part
    for directory, names in sorted(directories.items()):
        scan_directory(root, directory, names)

    rows = {GNUS_MANIFEST: (data, mode)}
    for name, expected in sorted(entries.items()):
        path = GNUS_VENDOR + "/" + name
        data, mode = read_regular(root, path, single_link=True)
        if digest(data) != expected:
            raise ValueError(f"Gnus file differs from the pinned manifest: {name}")
        rows[path] = (data, mode)
    return rows


def package_files(root: Path) -> dict[str, tuple[bytes, int]]:
    package_root = "native/bridge/node_modules/playwright-core"
    package_dir = safe_path(root, package_root)
    version_data, _ = read_regular(root, package_root + "/package.json", 1024 * 1024)
    package = json.loads(version_data.decode("utf-8", "strict"))
    if package.get("name") != "playwright-core" or package.get("version") != PLAYWRIGHT_VERSION:
        raise ValueError("local Playwright package does not match the locked version")
    rows: dict[str, tuple[bytes, int]] = {}
    for current, dirs, names in os.walk(package_dir, followlinks=False):
        current_path = Path(current)
        for name in dirs + names:
            item = current_path / name
            relative = item.relative_to(root).as_posix()
            if item.is_symlink():
                raise ValueError(f"symlink inside Playwright package is not allowed: {relative}")
            if name in BANNED_NAMES or name in BROWSER_NAMES or (item.is_file() and name.lower() in {"chrome", "chromium", "firefox", "webkit"}) or name.endswith((".exe", ".dll", ".dylib", ".so")):
                raise ValueError(f"browser, cache, or dependency input inside Playwright package: {relative}")
        for name in names:
            item = current_path / name
            relative = item.relative_to(root).as_posix()
            info = item.lstat()
            if not stat.S_ISREG(info.st_mode):
                raise ValueError(f"non-regular Playwright package entry: {relative}")
            if info.st_size > MAX_LOCAL_FILE:
                raise ValueError(f"oversized Playwright package entry: {relative}")
            rows[relative] = (item.read_bytes(), stat.S_IMODE(info.st_mode))
    if not rows or package_root + "/index.js" not in rows:
        raise ValueError("Playwright package is incomplete")
    return rows


def build_local_payload(repo: Path, revision: str) -> tuple[dict[str, bytes], dict[str, int], dict[str, object]]:
    base_blobs = offline.read_tracked_tree(repo, revision)
    base_payload, base_modes, _base_manifest = offline.build_payload(base_blobs, revision)
    payload = {"native/" + name: data for name, data in base_payload.items()}
    modes = {"native/" + name: mode for name, mode in base_modes.items()}
    base_manifest_hash = digest(base_payload["MANIFEST.json"])

    required_base = {
        "native/project/floor/room.tscn",
        "native/project/floor/http_film.gd", "native/launch/Play.command",
        "native/bridge/workspace.cjs", "native/bridge/workspace-protocol.cjs",
        "native/partners/stean/stean-bridge.js", "native/partners/conduit/source-pins.json",
        "native/MANIFEST.json",
    } | offline.LAUNCHER_CHECKS
    absent = sorted(required_base - payload.keys())
    if absent:
        raise ValueError("public native stage lacks Meeting Studio components: " + ", ".join(absent))
    if any(path.startswith(GNUS_VENDOR_ROOT + "/") for path in payload):
        raise ValueError("Gnus vendor files must be local-only")
    gnus = gnus_files(repo, payload.get("native/partners/gnus/run.py", b""))

    # Validate allowlisted local generated artifacts and reject unexpected siblings.
    scan_directory(repo, "native/partners/stean", {
        "README.md", "export_adapter.py", "stean-bridge.js", "working-copy.html",
        "harbor-amber.svg", "harbor-blue.svg", "cue_graph.json",
    })
    scan_directory(repo, "native/partners/seat", {
        "build_fixture_selector.py", "seat.template.html", "fixture-selector.json", "seat.html",
    })
    scan_directory(repo, "native/partners/conduit", {
        "Chromium-NX-LICENSE", "GPL-2.0", "LKL-COPYING", "README.md",
        "meeting-inspector.mjs", "perspective-break.scene.json", "run.mjs", "source-pins.json", "lkl-nx.wasm",
    })
    scan_directory(repo, "native/bench/stream", {"README.md", "server.cjs", "test_server.cjs", "fixtures"})
    scan_directory(repo, "native/bench/stream/fixtures", {"game-loop.mjpg", "motion.mp4"})
    scan_directory(repo, "native/project/partners", {
        "conduit_desk.gd", "dispatch.gd", "dispatch.gd.uid", "inbound.gd", "mail_io.gd",
        "proposal_desk.gd", "take_reader.gd", "paper-bay.json", "gnus-rehearsal.json",
    }, {"dispatch-pack.json"})

    overlay_rows: list[dict[str, object]] = []
    for stage_path in sorted(offline.LOCAL_OVERLAY_PATHS):
        data, mode = read_regular(repo, stage_path)
        clean, redaction_count = generated_clean(data, stage_path)
        if stage_path in payload and payload[stage_path] != clean:
            raise ValueError(f"local overlay collides with an existing public-stage file: {stage_path}")
        payload[stage_path] = clean
        modes[stage_path] = mode
        overlay_rows.append({
            "path": stage_path,
            "source_path": stage_path,
            "source_sha256": digest(data),
            "sha256": digest(clean),
            "size": len(clean),
            "mode": f"{mode:04o}",
            "local_overlay": True,
            "redacted_machine_paths": redaction_count,
        })

    pins = json.loads(payload["native/partners/conduit/source-pins.json"].decode("utf-8"))
    wasm_path = "native/partners/conduit/lkl-nx.wasm"
    if digest(payload[wasm_path]) != pins.get("reviewPackage", {}).get("componentSHA256"):
        raise ValueError("local Conduit wasm does not match the tracked approved component pin")
    local_selector = json.loads(payload["native/partners/seat/fixture-selector.json"].decode("utf-8"))
    if local_selector.get("schema") != "wc-seat.fixture-selector/1":
        raise ValueError("local seat selector schema does not match")
    validate_generated(payload)

    for source_path in GIT_OVERLAY_PATHS:
        blob = git_blob(repo, revision, source_path)
        stage_path = source_path
        payload[stage_path] = blob.data
        modes[stage_path] = blob.mode & 0o777
        overlay_rows.append({
            "path": stage_path,
            "source_path": source_path,
            "source_blob": blob.object_id,
            "source_sha256": digest(blob.data),
            "sha256": digest(blob.data),
            "size": len(blob.data),
            "mode": f"{blob.mode:06o}",
            "revision_pinned": True,
        })

    pin_hashes = {row.get("path"): row.get("sha256") for row in pins.get("worldCircuitInputs", []) if isinstance(row, dict)}
    for source_path in GIT_OVERLAY_PATHS[:2]:
        if digest(payload[source_path]) != pin_hashes.get(source_path):
            raise ValueError(f"tracked Conduit input does not match its source pin: {source_path}")

    # Exact package required by bridge/workspace.cjs; no other node_modules content is copied.
    lock = json.loads(payload["native/bridge/package-lock.json"].decode("utf-8"))
    lock_version = lock.get("packages", {}).get("node_modules/playwright-core", {}).get("version")
    declared = json.loads(payload["native/bridge/package.json"].decode("utf-8")).get("dependencies", {}).get("playwright-core")
    if lock_version != PLAYWRIGHT_VERSION or declared != PLAYWRIGHT_VERSION:
        raise ValueError("public bridge does not pin the required Playwright version")
    package_dir = safe_path(repo, "native/bridge/node_modules/playwright-core")
    dependency = package_files(repo) if package_dir.exists() else {}
    for package, version, files in (
        ("playwright-core", PLAYWRIGHT_VERSION, dependency),
        ("gnus-workbench", GNUS_VERSION, gnus),
    ):
        for path, (data, mode) in sorted(files.items()):
            if path in payload:
                raise ValueError(f"dependency path collides with public stage: {path}")
            payload[path] = data
            modes[path] = mode
            overlay_rows.append({
                "path": path, "source_path": path, "source_sha256": digest(data),
                "sha256": digest(data), "size": len(data), "mode": f"{mode:04o}",
                "dependency": package, "version": version,
            })

    public_rows = []
    for path, data in sorted(payload.items()):
        if path in {row["path"] for row in overlay_rows}:
            continue
        public_rows.append({"path": path, "sha256": digest(data), "size": len(data), "mode": f"{modes.get(path, 0o644):04o}", "public_stage": True})
    local_manifest = {
        "schema": SCHEMA,
        "revision": revision,
        "public_manifest": {"path": "native/MANIFEST.json", "sha256": base_manifest_hash},
        "layout": "Original native/ root retained so launch/Play.command and bridge/workspace.cjs resolve their source-relative paths.",
        "files": sorted(public_rows + overlay_rows, key=lambda row: str(row["path"])),
        "playwright_core": {"version": PLAYWRIGHT_VERSION, "present": bool(dependency)},
        "gnus_workbench": {
            "version": GNUS_VERSION, "present": bool(gnus), "local_only": True,
            "status": "verified" if gnus else "unavailable", "files": len(gnus),
            "manifest_sha256": digest(payload[GNUS_MANIFEST]) if gnus else None,
        },
        "excluded": [
            "Godot and browser binaries", "all other node_modules packages", "symlinks",
            "recordings, logs, credentials, mail, transcripts, local-inputs, user data, caches, and .git",
            "native/project/partners/dispatch-pack.json (unapproved generated dispatch output)",
        ],
    }
    payload["LOCAL-MANIFEST.json"] = (json.dumps(local_manifest, indent=2, sort_keys=True) + "\n").encode("utf-8")
    modes["LOCAL-MANIFEST.json"] = 0o600
    return payload, modes, local_manifest


def validate_output(out: Path) -> Path:
    destination = out.expanduser().absolute()
    if destination.exists() or destination.is_symlink():
        raise ValueError(f"refusing existing local-kit destination: {destination}")
    if any(part in BANNED_NAMES for part in destination.parts):
        raise ValueError("destination path contains a banned private-data directory name")
    return destination


def write_stage(out: Path, payload: dict[str, bytes], modes: dict[str, int]) -> None:
    if out.exists() or out.is_symlink():
        raise ValueError(f"refusing existing local-kit destination: {out}")
    out.mkdir(parents=True, mode=0o700)
    for name, data in sorted(payload.items()):
        target = safe_path(out, name)
        target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        target.write_bytes(data)
        target.chmod(modes.get(name, 0o644))


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=DEFAULT_REPO)
    parser.add_argument("--revision", default="HEAD")
    parser.add_argument("--out", type=Path, help="new local-only stage path")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--check", action="store_true", help="validate inputs without writing")
    modes.add_argument("--dry-run", action="store_true", help="list output paths and hashes without writing")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        repo = args.repo.resolve(strict=True)
        revision = offline.resolve_revision(repo, args.revision)
        payload, modes, manifest = build_local_payload(repo, revision)
        out = validate_output(args.out) if args.out else None
        if not args.check and not args.dry_run and out is None:
            raise ValueError("provide --out, --check, or --dry-run")
        summary = {
            "revision": revision, "files": len(payload),
            "public_manifest_sha256": manifest["public_manifest"]["sha256"],
            "playwright_core": PLAYWRIGHT_VERSION if manifest["playwright_core"]["present"] else None,
            "gnus_workbench": manifest["gnus_workbench"],
        }
        if args.check:
            summary.update(bytes=sum(map(len, payload.values())), static_resources="ok")
            print(json.dumps(summary, indent=2, sort_keys=True))
            return 0
        if args.dry_run:
            rows = [{"path": name, "size": len(data), "sha256": digest(data), "mode": f"{modes.get(name, 0o644):04o}"} for name, data in sorted(payload.items())]
            print(json.dumps({**summary, "out": str(out) if out else None, "files": rows}, indent=2, sort_keys=True))
            return 0
        assert out is not None
        write_stage(out, payload, modes)
        print(json.dumps({**summary, "out": str(out)}, sort_keys=True))
        return 0
    except (OSError, UnicodeError, ValueError, json.JSONDecodeError, subprocess.SubprocessError, ET.ParseError) as exc:
        print(f"local-kit: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
