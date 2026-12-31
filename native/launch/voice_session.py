"""Prepare a session-local Godot project with push-to-talk available."""
from __future__ import annotations

import argparse
import os
import platform
import shutil
import subprocess
import tempfile
from pathlib import Path


def native_root() -> Path:
    here = Path(__file__).resolve().parent
    for candidate in (here, here.parent):
        if (candidate / "project/project.godot").is_file():
            return candidate
    raise SystemExit("Extract the full World Circuit folder before starting the game.")


def prepare(root: Path, scratch: Path) -> Path:
    source = root / "project"
    project = scratch / "native" / "project"
    project.mkdir(mode=0o700, parents=True)
    text = (source / "project.godot").read_text()
    off = "driver/enable_input=false"
    if text.splitlines().count(off) != 1:
        raise ValueError("Expected one explicit default-off setting.")
    (project / "project.godot").write_text(text.replace(off, "driver/enable_input=true"))
    for entry in source.iterdir():
        if entry.name in {"project.godot", ".godot", "override.cfg"}:
            continue
        (project / entry.name).symlink_to(entry, target_is_directory=entry.is_dir())
    # Run-only. Share imported assets and keep any new engine caches temporary.
    cache = source / ".godot"
    if cache.is_dir():
        local = project / ".godot"
        local.mkdir()
        for name in ("global_script_class_cache.cfg", "uid_cache.bin"):
            if (cache / name).is_file():
                shutil.copyfile(cache / name, local / name)
        if (cache / "imported").is_dir():
            (local / "imported").symlink_to(cache / "imported", target_is_directory=True)
    for name in ("partners", "bridge"):
        if (root / name).is_dir():
            (project.parent / name).symlink_to(root / name, target_is_directory=True)
    if (root.parent / "local-inputs").is_dir():
        (scratch / "local-inputs").symlink_to(root.parent / "local-inputs", target_is_directory=True)
    return project


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check-overlay", action="store_true")
    args = parser.parse_args()
    root = native_root()
    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="wc-voice-") as temp:
        project = prepare(root, Path(temp))
        if args.check_overlay:
            assert "driver/enable_input=true" in (project / "project.godot").read_text()
            assert "driver/enable_input=false" in (root / "project/project.godot").read_text()
            for rel in ("floor/room.tscn", "../bridge/workspace.cjs", "../partners/voice/voice_intent.py"):
                assert (project / rel).is_file(), rel
            print("Voice overlay verified. The engine and microphone were not started.")
        else:
            engine_name = "Godot.app/Contents/MacOS/Godot" if platform.system() == "Darwin" else "godot"
            engine = Path(os.environ.get("GODOT_BIN", root / "Engine" / engine_name))
            if not os.access(engine, os.X_OK):
                raise SystemExit("Set GODOT_BIN to the existing Godot executable.")
            if not (project.parent / "partners/voice/.venv/bin/python").is_file():
                raise SystemExit("Offline speech is unavailable. Use Play.command for keyboard controls.")
            os.environ.setdefault("WC_NODE", shutil.which("node") or "/opt/homebrew/bin/node")
            print("Voice is enabled for this session. Hold the voice control or start a timed turn.")
            return subprocess.call(
                [str(engine), "--path", str(project), "res://floor/room.tscn", "--", "--meeting"],
                cwd=root,
            )
    if Path(temp).exists():
        raise RuntimeError("Temporary voice overlay was retained unexpectedly.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
