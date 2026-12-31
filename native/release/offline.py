#!/usr/bin/env python3
"""Build a deterministic, offline core Studio source stage from a local Git revision.

Only tracked blobs in the explicit public-native allowlist are copied. Blender,
Godot, Node, browser binaries, private partner sources, and generated captures are
never bundled. `--check` and `--dry-run` do not write output.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import zipfile
from dataclasses import dataclass
from typing import Iterable, Mapping

HERE = Path(__file__).resolve().parent
DEFAULT_REPO = HERE.parents[1]
SCHEMA = "wc-native-offline-stage/1"

# The public playable package includes both the main app and Meeting Studio.
PROJECT_DIRS = frozenset({
    "app", "arena", "assets", "casement", "cast", "cinema", "circuit",
    "floor", "fonts", "highlights", "lod1", "lod2", "partners", "plinth",
    "portrait", "reels", "sets", "skies", "studio", "takes",
})
PROJECT_EXCLUDED = frozenset({".godot", "out", "plates", "qa", "screenings", "tests"})
PROJECT_SUFFIXES = frozenset({
    ".coat", ".gd", ".gdshader", ".glb", ".import", ".jpg", ".jpeg", ".json",
    ".godot", ".ogv", ".otf", ".png", ".res", ".svg", ".tres", ".tscn", ".ttf", ".uid", ".txt",
})
# Only the launcher checks and map.gd's base script belong in the runtime.
# Keep the qa directory excluded even if new source or output files appear.
LAUNCHER_CHECKS = frozenset({
    "native/project/qa/pipe.gd",
    "native/project/qa/map.gd",
    "native/project/qa/playback.gd",
})
NATIVE_EXACT = frozenset({
    "native/bridge/PLAYWRIGHT-CORE-LICENSE",
    "native/bridge/PLAYWRIGHT-CORE-NOTICE",
    "native/bridge/Studio.html",
    "native/bridge/World-Circuit.html",
    "native/bridge/bridge.cjs",
    "native/bridge/observer.cjs",
    "native/bridge/owned-browser.cjs",
    "native/bridge/package-lock.json",
    "native/bridge/package.json",
    "native/bridge/workspace-protocol.cjs",
    "native/bridge/workspace.cjs",
    "native/bridge/workspace.test.cjs",
    "native/docs/GODOT-NOTICES.txt",
    "native/launch/Play.command",
    "native/launch/Voice.command",
    "native/launch/voice_session.py",
}) | LAUNCHER_CHECKS
NATIVE_PARTNER_DIRS = frozenset({"compositor", "conduit", "gnus", "inserts", "isolated", "meetings", "proposals", "roleplay", "seat", "stean", "voice", "workshop"})
# These inputs must go through local_kit's validation and redaction, even
# if someone accidentally tracks a generated file in a later revision.
LOCAL_OVERLAY_PATHS = frozenset({
    "native/project/partners/paper-bay.json",
    "native/partners/stean/working-copy.html",
    "native/partners/stean/harbor-amber.svg",
    "native/partners/stean/harbor-blue.svg",
    "native/partners/stean/cue_graph.json",
    "native/partners/seat/seat.html",
    "native/partners/seat/fixture-selector.json",
    "native/partners/conduit/lkl-nx.wasm",
})
NATIVE_EXCLUDED = frozenset({
    "native/partners/roleplay/private_library.py",
    "native/partners/roleplay/test_private_library.py",
    "native/partners/seat/seat.template.html",
    "native/project/partners/dispatch-pack.json",
}) | LOCAL_OVERLAY_PATHS
GENERATED_SUPPORT = frozenset({"README.md"})
STATIC_RES = re.compile(r"res://([^\"'\s)]+)")
OPTIONAL_RESOURCES = frozenset({"partners/paper-bay.json"})
NATIVE_RUNTIME_MIRRORS = frozenset({
    "partners/meetings/stage-source.json",
    "partners/voice/voice_intent.py",
    "partners/conduit/meeting-inspector.mjs",
    "partners/conduit/perspective-break.scene.json",
    "partners/conduit/source-pins.json",
    "partners/proposals/catalog.json",
})
REVISION_RE = re.compile(r"(?:[A-Za-z0-9._/-]+)(?:~[0-9]+)?\Z")


@dataclass(frozen=True)
class GitBlob:
    path: str
    mode: int
    object_id: str
    data: bytes


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def included_path(path: str) -> bool:
    """Return the single explicit inclusion decision for a repo-relative path."""
    if path in NATIVE_EXACT:
        return True
    if path in NATIVE_EXCLUDED or path.startswith("native/partners/gnus/vendor/"):
        return False
    if path.startswith("native/partners/"):
        rel_partner = PurePosixPath(path[len("native/partners/") :])
        if not rel_partner.parts or rel_partner.parts[0] not in NATIVE_PARTNER_DIRS:
            return False
        if any(part in {"node_modules", ".venv", "__pycache__", ".git"} for part in rel_partner.parts):
            return False
        return True
    prefix = "native/project/"
    if not path.startswith(prefix):
        return False
    rel = PurePosixPath(path[len(prefix) :])
    if rel.as_posix() == "project.godot":
        return True
    if not rel.parts or rel.parts[0] not in PROJECT_DIRS:
        return False
    if any(part.startswith(".") or part in PROJECT_EXCLUDED for part in rel.parts):
        return False
    if rel.suffix.lower() not in PROJECT_SUFFIXES:
        return False
    # Keep the font attribution that is required when distributing Lato.
    if rel.as_posix() == "fonts/OFL.txt":
        return True
    if rel.suffix.lower() == ".txt":
        return False
    return True


def _git(repo: Path, *args: str) -> bytes:
    result = subprocess.run(
        ["git", "-C", str(repo), *args],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        message = result.stderr.decode("utf-8", "replace").strip()
        raise ValueError(message or "git command failed")
    return result.stdout


def resolve_revision(repo: Path, revision: str) -> str:
    if not REVISION_RE.fullmatch(revision):
        raise ValueError("revision must be a local commit, ref, or simple ancestry expression")
    value = _git(repo, "rev-parse", "--verify", f"{revision}^{{commit}}").decode("ascii", "strict").strip()
    if not re.fullmatch(r"[0-9a-f]{40,64}", value):
        raise ValueError("Git did not resolve revision to a commit id")
    return value


def read_tracked_tree(repo: Path, revision: str) -> dict[str, GitBlob]:
    commit = resolve_revision(repo, revision)
    rows = _git(repo, "ls-tree", "-r", "-z", "--full-tree", commit, "--", "native")
    result: dict[str, GitBlob] = {}
    for raw in rows.split(b"\0"):
        if not raw:
            continue
        header, separator, raw_path = raw.partition(b"\t")
        if not separator:
            raise ValueError("malformed git ls-tree record")
        mode_text, object_type, object_id = header.decode("ascii").split(" ", 2)
        path = raw_path.decode("utf-8", "strict")
        mode = int(mode_text, 8)
        if not included_path(path):
            continue
        if object_type != "blob" or mode not in (0o100644, 0o100755):
            raise ValueError(f"allowed path is not a regular tracked file: {path}")
        data = _git(repo, "cat-file", "blob", object_id)
        result[path] = GitBlob(path=path, mode=mode, object_id=object_id, data=data)
    return result


def _stage_path(repo_path: str) -> str:
    if repo_path.startswith("native/"):
        return repo_path[len("native/") :]
    raise ValueError(f"path is outside native/: {repo_path}")


def _readme(revision: str) -> bytes:
    text = f"""# World Circuit Studio · offline core stage

Source files were staged from Git revision `{revision}`. The stage preserves
their paths below `native/` and records per-file SHA-256 values in
`MANIFEST.json`. This build contains the Meeting Studio, tracked public
adapters, and local bridge source. It does not bundle the Godot engine, Node.js, Chrome, or
`playwright-core`; set `GODOT_BIN` to an existing Godot 4.5.1 executable before
launching.

Run the original `./launch/Play.command`, preserved byte-for-byte from the
source revision. The main project entry and Meeting Studio scene are included.
For live browser rounds, Node.js 20+, a local Chrome/Chromium, and the
pinned `playwright-core` package listed by `bridge/package-lock.json` must
already be available. The launcher does not install or fetch them. Without that
optional bridge, the Studio, room, and recorded silent highlights remain
available; live child-browser rounds are not.

The launcher includes the headless `--check-arcade` probe and the visible
`--check-map` tour. Both require the live browser bridge. Only the scripts
for those checks are included from `project/qa/`.

The stage includes the tracked Meeting Studio floor and project partner
adapters, plus tracked Gnus, Stean, Roleplay, and insert adapter sources. It
excludes private Roleplay library code, generated seat-page HTML, private R1
plates, generated screening frame buffers, QA output, ASR models, caches, and
dependency trees. Omitted plates and screening buffers use guarded fallbacks.
No engine or third-party runtime dependency is bundled; Node, Chromium, and
Playwright remain optional local prerequisites.

Godot component notices and the included font license are preserved in the
stage. The manifest covers every staged payload file except itself.
"""
    return text.encode("utf-8")


def validate_static_resources(project_files: Mapping[str, bytes]) -> list[str]:
    """Reject missing direct res:// references in the launcher and project."""
    available = set(project_files)
    missing: list[str] = []
    text_suffixes = {".command", ".gd", ".gdshader", ".tscn", ".tres", ".godot", ".json"}
    for stage_path, payload in sorted(project_files.items()):
        if PurePosixPath(stage_path).suffix.lower() not in text_suffixes:
            continue
        try:
            text = payload.decode("utf-8")
        except UnicodeDecodeError:
            continue
        for match in STATIC_RES.finditer(text):
            resource = match.group(1).strip("\"'`.,;]").lstrip("/")
            if not resource or any(token in resource for token in ("%", "{", "}", "*")):
                continue  # guarded dynamic paths have runtime fallbacks
            suffix = PurePosixPath(resource).suffix.lower()
            if not suffix:
                continue
            if resource in OPTIONAL_RESOURCES:
                continue
            target = "project/" + resource
            if target not in available:
                missing.append(f"{stage_path}: res://{resource}")
    return sorted(set(missing))


def build_payload(files: Mapping[str, GitBlob], revision: str) -> tuple[dict[str, bytes], dict[str, int], dict[str, object]]:
    payload: dict[str, bytes] = {}
    modes: dict[str, int] = {}
    source_rows: list[dict[str, object]] = []
    for repo_path, blob in sorted(files.items()):
        if not included_path(repo_path):
            continue
        path = _stage_path(repo_path)
        if path in payload:
            raise ValueError(f"two source files map to the same stage path: {path}")
        payload[path] = blob.data
        modes[path] = blob.mode & 0o777
        source_rows.append({"path": path, "sha256": sha256(blob.data), "size": len(blob.data), "mode": f"{blob.mode:06o}", "source_blob": blob.object_id})
    for relative in sorted(NATIVE_RUNTIME_MIRRORS):
        source_path = "native/" + relative
        if source_path not in files or not included_path(source_path):
            continue
        stage_path = "project/" + relative
        source = files[source_path]
        if stage_path in payload:
            raise ValueError(f"runtime adapter mirror collides with project file: {stage_path}")
        payload[stage_path] = source.data
        modes[stage_path] = source.mode & 0o777
        source_rows.append({"path": stage_path, "sha256": sha256(source.data), "size": len(source.data), "mode": f"{source.mode:06o}", "source_blob": source.object_id, "source_path": source_path, "runtime_mirror": True})
    required = {
        "project/project.godot", "project/app/entry.tscn", "project/floor/room.tscn",
        "bridge/World-Circuit.html", "bridge/Studio.html", "bridge/bridge.cjs",
        "bridge/observer.cjs", "bridge/owned-browser.cjs", "launch/Play.command", "docs/GODOT-NOTICES.txt",
    }
    missing = sorted(required - payload.keys())
    if missing:
        raise ValueError("revision is missing required core files: " + ", ".join(missing))
    project_files = {
        path: data for path, data in payload.items()
        if path.startswith("project/") or path == "launch/Play.command"
    }
    broken = validate_static_resources(project_files)
    if broken:
        raise ValueError("staged project has missing direct resources: " + "; ".join(broken[:12]))
    payload["README.md"] = _readme(revision)
    modes["README.md"] = 0o644
    source_rows.extend([
        {"path": "README.md", "sha256": sha256(payload["README.md"]), "size": len(payload["README.md"]), "mode": "100644", "generated": True},
    ])
    manifest = {
        "schema": SCHEMA,
        "revision": revision,
        "source_root": "native/",
        "generated": sorted(GENERATED_SUPPORT),
        "excluded": [
            "native/project/plates", "native/project/out",
            "native/project/qa except " + ", ".join(sorted(PurePosixPath(path).name for path in LAUNCHER_CHECKS)),
            "native/project/screenings", "private Roleplay library code",
            "local overlay inputs and generated dispatch packs", "native/evidence", "native/research",
            "engines, dependency trees, and untracked files",
        ],
        "files": sorted(source_rows, key=lambda item: str(item["path"])),
    }
    payload["MANIFEST.json"] = (json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=True) + "\n").encode("utf-8")
    modes["MANIFEST.json"] = 0o644
    return payload, modes, manifest


def _validate_output_path(repo: Path, path: Path) -> Path:
    resolved = path.expanduser().resolve()
    repo_resolved = repo.resolve()
    if resolved == repo_resolved or repo_resolved in resolved.parents:
        raise ValueError("stage and archive outputs must be outside the repository")
    return resolved


def write_stage(out: Path, payload: Mapping[str, bytes], modes: Mapping[str, int]) -> None:
    if out.exists() and (not out.is_dir() or any(out.iterdir())):
        raise ValueError(f"refusing to overwrite non-empty output directory: {out}")
    out.mkdir(parents=True, exist_ok=True)
    for name in sorted(payload):
        target = out.joinpath(*PurePosixPath(name).parts)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(payload[name])
        target.chmod(modes.get(name, 0o644))


def deterministic_zip(payload: Mapping[str, bytes], modes: Mapping[str, int]) -> bytes:
    result = io.BytesIO()
    with zipfile.ZipFile(result, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9, strict_timestamps=True) as archive:
        for name in sorted(payload):
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.compress_type = zipfile.ZIP_DEFLATED
            mode = modes.get(name, 0o644)
            info.external_attr = (stat.S_IFREG | mode) << 16
            info.flag_bits = 0
            archive.writestr(info, payload[name], compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    return result.getvalue()


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=DEFAULT_REPO, help="local Git repository root")
    parser.add_argument("--revision", default="HEAD", help="local commit/ref to stage")
    parser.add_argument("--out", type=Path, help="stage directory outside the repository")
    parser.add_argument("--archive", type=Path, help="optional deterministic ZIP outside the repository")
    parser.add_argument("--check", action="store_true", help="validate source and package plan without writing")
    parser.add_argument("--dry-run", action="store_true", help="print selected files and hashes without writing")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    repo = args.repo.resolve()
    try:
        revision = resolve_revision(repo, args.revision)
        files = read_tracked_tree(repo, revision)
        payload, modes, manifest = build_payload(files, revision)
        out = _validate_output_path(repo, args.out) if args.out else None
        archive = _validate_output_path(repo, args.archive) if args.archive else None
        if not args.check and not args.dry_run and out is None and archive is None:
            raise ValueError("provide --out, --archive, --dry-run, or --check")
        if args.check:
            summary = {"revision": revision, "files": len(payload), "payload_bytes": sum(map(len, payload.values())), "schema": SCHEMA, "static_resources": "ok", "archive_sha256": sha256(deterministic_zip(payload, modes))}
            print(json.dumps(summary, indent=2, sort_keys=True))
            return 0
        if args.dry_run:
            listing = [{"path": name, "size": len(data), "sha256": sha256(data), "mode": f"{modes.get(name, 0o644):04o}"} for name, data in sorted(payload.items())]
            print(json.dumps({"revision": revision, "out": str(out) if out else None, "archive": str(archive) if archive else None, "files": listing}, indent=2, sort_keys=True))
            return 0
        if out:
            write_stage(out, payload, modes)
        if archive:
            if archive.exists():
                raise ValueError(f"refusing to overwrite archive: {archive}")
            archive.parent.mkdir(parents=True, exist_ok=True)
            archive.write_bytes(deterministic_zip(payload, modes))
        print(json.dumps({"revision": revision, "stage": str(out) if out else None, "archive": str(archive) if archive else None, "files": len(payload)}, sort_keys=True))
        return 0
    except (OSError, UnicodeError, ValueError, subprocess.SubprocessError) as exc:
        print(f"offline-stage: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
