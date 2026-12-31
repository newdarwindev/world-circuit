#!/usr/bin/env python3
"""Exercise a trusted extracted macOS kit in a disposable, silent workspace."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile

import mac_archive
import mac_kit

ENGINE = "native/Engine/Godot.app/Contents/MacOS/Godot"
SILENT = ("--headless", "--audio-driver", "Dummy")
LAUNCHER_CHECKS = {
    "--verify-engine": "--version",
    "--check-source": '--path "$tree/project" --check-only -s res://app/stage.gd',
    "--check-arcade": '--path "$tree/project" -s res://qa/pipe.gd',
}
# Run the probe as an external main loop so it cannot supply missing res:// files.
ROOM_PROBE = """extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    if (DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy"
            or ProjectSettings.get_setting("audio/driver/enable_input", false)
            or not OS.get_user_data_dir().begins_with(OS.get_environment("HOME") + "/")):
        quit(2)
        return
    var room = load("res://floor/room.tscn").instantiate()
    root.add_child(room)
    for i in 5:
        await process_frame
    var take: Dictionary = room.take.snapshot()
    if (not room.verification or room.permissioned_voice or not room.speech.output_muted
            or not room.running or room.activity != "opening" or not room.in_booth
            or room.stage_age <= 0 or take.mode != "meeting" or take.total <= 0
            or take.private or room.feeds.size() < 2):
        quit(3)
        return
    for feed in room.feeds:
        if feed.sequence <= 0 or feed.mesh_count <= 0 or feed.triangle_count <= 0:
            quit(4)
            return
    print("WC_SMOKE opening")
    var received := false
    if room.open_seat():
        var deadline := Time.get_ticks_msec() + 25000
        while Time.get_ticks_msec() < deadline and not room.browser.problem:
            await process_frame
            var paper: Dictionary = room.browser.last.get("paper", {})
            if (room.browser.online and room.browser.received > 0
                    and paper.get("fixture") == "PB-01" and paper.get("source") == "synthetic / offline"):
                received = true
                print("WC_SMOKE PB-01 ", room.browser.received)
                break
    room.browser.stop()
    room.queue_free()
    await process_frame
    quit(0 if received else 5)
"""


def preflight(kit: Path) -> None:
    # An unrecognized option on Play.command falls through to a desktop launch.
    if (kit / "Play.command").read_bytes() != mac_kit.top_launcher():
        raise ValueError("unrecognized macOS launcher")
    lines = (kit / "native/launch/Play.command").read_text(encoding="utf-8").splitlines()
    for option, args in LAUNCHER_CHECKS.items():
        expected = f'{option}) exec "$engine" {" ".join(SILENT)} {args} ;;'
        if [line.strip() for line in lines if line.strip().startswith(option)] != [expected]:
            raise ValueError(f"missing or unsupported silent launcher branch {option}")
    for path in (ENGINE, "native/project/qa/pipe.gd", "native/bridge/workspace.test.cjs",
                 "native/bridge/node_modules/playwright-core/index.js"):
        if not (kit / path).is_file():
            raise ValueError(f"missing kit dependency {path}")


def environment(scratch: Path, node: Path, chrome: Path) -> dict[str, str]:
    for label, path in (("Node", node), ("Chrome", chrome)):
        if not path.is_absolute() or not path.is_file() or not os.access(path, os.X_OK):
            raise ValueError(f"{label} must be an absolute path to an existing executable")
    env = {
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "en_US.UTF-8",
        "WC_NODE": str(node),
        "WC_CHROME": str(chrome),
        "CHROMIUM": str(chrome),
    }
    for key in ("HOME", "TMPDIR", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "WC_SAVE_DIR"):
        folder = scratch / key.lower()
        folder.mkdir(mode=0o700)
        env[key] = str(folder)
    env["CFFIXED_USER_HOME"] = env["HOME"]
    return env


def run(label: str, command: list[str], kit: Path, env: dict[str, str]) -> str:
    with subprocess.Popen(
        command, cwd=kit, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace",
        start_new_session=True,
    ) as process:
        try:
            output, _ = process.communicate(timeout=60)
        except (subprocess.TimeoutExpired, KeyboardInterrupt) as error:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            if isinstance(error, KeyboardInterrupt):
                raise
            raise ValueError(f"{label} timed out") from error
        if process.returncode:
            raise ValueError(f"{label} failed (exit {process.returncode})")
        if re.search(r"(?m)^\s*(?:SCRIPT ERROR:|ERROR:|FAIL\b)", output):
            raise ValueError(f"{label} reported a runtime error")
        return output.strip()


def exercise(kit: Path, manifest: dict, env: dict[str, str]) -> dict:
    preflight(kit)
    launch = str(kit / "Play.command")
    node = env["WC_NODE"]
    version = run("Node", [node, "--version"], kit, env)
    if not re.fullmatch(r"v\d+\.\d+\.\d+", version) or int(version[1:].split(".")[0]) < 20:
        raise ValueError("Node 20 or newer is required")
    engine = run("engine version", [launch, "--verify-engine"], kit, env)
    if engine != manifest["godot"]["runtime_version"]:
        raise ValueError("runtime version differs from the kit manifest")
    source = run("source", [launch, "--check-source"], kit, env)
    if f"Godot Engine v{engine} " not in source:
        raise ValueError("no Godot source check observed")

    probe = kit.parent / "room.gd"
    probe.write_text(ROOM_PROBE, encoding="utf-8")
    room = run("meeting and PB-01", [
        str(kit / ENGINE), *SILENT, "--path", str(kit / "native/project"), "--quit-after", "2400",
        "--script", str(probe), "--", "--qa", "--meeting",
    ], kit, env)
    seat = re.search(r"(?m)^WC_SMOKE PB-01 ([1-9]\d*)$", room)
    if not seat or "WC_SMOKE opening" not in room.splitlines():
        raise ValueError("missing opening or synthetic PB-01 frame")

    arcade = run("arcade", [launch, "--check-arcade"], kit, env)
    frames = re.search(r"(?m)^RESULT true frames (\d+) .* failed 0$", arcade)
    if not frames or int(frames[1]) < 15 or "STATUS camera-tag " not in arcade:
        raise ValueError("missing 15 Camera Tag frames or clean bridge delivery")
    output = run("workspace", [node, "native/bridge/workspace.test.cjs"], kit, env)
    report = json.loads(output)
    checks = ("visibleFrameChanged", "readyNextRejected", "playPauseObserved", "staleEditRejected")
    if report.get("status") != "PASS" or not all(
        report.get("sourceAdvance", {}).get(key) is True for key in checks
    ):
        raise ValueError("incomplete PB-01 workspace evidence")
    return {
        "status": "PASS", "revision": manifest["revision"], "godot": engine, "node": version,
        "source": "PASS", "meeting": "opening", "PB-01_frames": int(seat[1]),
        "camera_tag_frames": int(frames[1]), "workspace": "PASS",
    }


def smoke(stage: Path, node: Path, chrome: Path) -> dict:
    if stage.is_symlink() or not stage.is_dir():
        raise ValueError("provide the extracted macOS kit directory")
    mac_archive.regular_file(stage, mac_archive.MANIFEST_NAME)
    # A short root keeps Chromium's local IPC paths under the macOS length limit.
    with tempfile.TemporaryDirectory(prefix="wc-smoke-", dir="/tmp") as temporary:
        scratch = Path(temporary).resolve()
        env = environment(scratch, node, chrome)
        kit = shutil.copytree(stage, scratch / "kit", symlinks=True)
        manifest, _ = mac_archive.load_inventory(kit)
        return exercise(kit, manifest, env)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    for flag in ("--stage", "--node", "--chrome"):
        parser.add_argument(flag, type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        print(json.dumps(smoke(args.stage, args.node, args.chrome), sort_keys=True))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        # Avoid echoing child output, local paths, or browser diagnostics into reports.
        message = str(error) if isinstance(error, ValueError) else type(error).__name__
        print(f"smoke-kit: {message}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
