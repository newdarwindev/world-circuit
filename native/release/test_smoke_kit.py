"""Synthetic smoke checks. No engine or browser required."""
from __future__ import annotations

import io
import json
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import mac_archive
import mac_kit
import smoke_kit

RUNTIME = "4.5.1.stable.official.fixture"
EXECUTABLE = Path(sys.executable)
PLAYWRIGHT = "native/bridge/node_modules/playwright-core/index.js"
GOOD = {
    "Node": "v20.1.0",
    "engine version": RUNTIME,
    "source": f"Godot Engine v{RUNTIME} - engine",
    "meeting and PB-01": "WC_SMOKE opening\nWC_SMOKE PB-01 1",
    "arcade": "STATUS camera-tag 3.0\nRESULT true frames 15 ms 89 buffer 0 written 1 failed 0",
    "workspace": json.dumps({
        "status": "PASS",
        "sourceAdvance": {
            "visibleFrameChanged": True, "readyNextRejected": True,
            "playPauseObserved": True, "staleEditRejected": True,
        },
    }),
}


class SmokeTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.stage = Path(folder.name) / "test kit"
        self.manifest = {"revision": "fixture", "godot": {"runtime_version": RUNTIME}}
        self.launch = self.stage / "native/launch/Play.command"
        files = {
            "Play.command": mac_kit.top_launcher(),
            "native/launch/Play.command": (Path(__file__).parent.parent / "launch/Play.command").read_bytes(),
            smoke_kit.ENGINE: b"fixture",
            "native/project/qa/pipe.gd": b"",
            PLAYWRIGHT: b"",
            "native/bridge/workspace.test.cjs": b"",
            mac_archive.MANIFEST_NAME: b"{}",
        }
        for name, data in files.items():
            path = self.stage / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)

    def test_only_uses_checked_copy_and_fresh_directories(self):
        visited = []

        def fake_run(label, command, cwd, env):
            visited.append(cwd)
            self.assertNotEqual(cwd, self.stage)
            self.assertEqual(env["WC_CHROME"], env["CHROMIUM"])
            self.assertEqual(env["WC_NODE"], str(EXECUTABLE))
            self.assertNotIn("NODE_PATH", env)
            self.assertNotIn("GODOT_BIN", env)
            self.assertEqual(env["CFFIXED_USER_HOME"], env["HOME"])
            for key in ("HOME", "WC_SAVE_DIR", "TMPDIR", "XDG_DATA_HOME"):
                self.assertEqual(Path(env[key]).parent, cwd.parent)
                self.assertTrue(Path(env[key]).is_dir())
            if label == "meeting and PB-01":
                self.assertEqual(command[:4], [str(cwd / smoke_kit.ENGINE), *smoke_kit.SILENT])
                self.assertEqual(command[-3:], ["--", "--qa", "--meeting"])
                script = Path(command[command.index("--script") + 1])
                self.assertEqual(script.parent, cwd.parent)
                self.assertEqual(script.read_text(), smoke_kit.ROOM_PROBE)
            elif label in ("Node", "workspace"):
                self.assertEqual(command[0], str(EXECUTABLE))
            else:
                self.assertEqual(command[0], str(cwd / "Play.command"))
                self.assertIn(command[1], smoke_kit.LAUNCHER_CHECKS)
            (cwd / "generated").touch()
            return GOOD[label]

        with patch.object(mac_archive, "load_inventory", return_value=(self.manifest, {})) as verify:
            with patch.object(smoke_kit, "run", side_effect=fake_run):
                result = smoke_kit.smoke(self.stage, EXECUTABLE, EXECUTABLE)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["camera_tag_frames"], 15)
        self.assertEqual(result["PB-01_frames"], 1)
        self.assertEqual(len(visited), len(GOOD))
        verify.assert_called_once_with(visited[0])
        self.assertFalse(visited[0].parent.exists())
        self.assertFalse((self.stage / "generated").exists())

    def test_inventory_failure_precedes_any_runtime(self):
        with patch.object(smoke_kit, "run") as run, self.assertRaises(OSError):
            smoke_kit.smoke(self.stage, EXECUTABLE, EXECUTABLE)
        run.assert_not_called()

    def test_rejects_legacy_or_missing_launcher_branches(self):
        source = self.launch.read_text()
        for option in smoke_kit.LAUNCHER_CHECKS:
            with self.subTest(option=option), self.assertRaisesRegex(ValueError, option):
                self.launch.write_text(source.replace(f"{option})", "--unsupported)"))
                smoke_kit.preflight(self.stage)
        self.launch.write_text(source.replace("--audio-driver Dummy", ""))
        with self.assertRaisesRegex(ValueError, "silent"):
            smoke_kit.preflight(self.stage)
        (self.stage / "Play.command").write_bytes(b"unrecognized")
        with self.assertRaisesRegex(ValueError, "macOS launcher"):
            smoke_kit.preflight(self.stage)

    def test_missing_dependency_is_not_skipped(self):
        for name in ("native/project/qa/pipe.gd", PLAYWRIGHT):
            path = self.stage / name
            path.unlink()
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "missing kit dependency"):
                smoke_kit.preflight(self.stage)
            path.touch()

    def test_requires_absolute_executables(self):
        for invalid in (Path("node"), self.stage, self.stage / "missing"):
            with self.subTest(path=invalid), self.assertRaisesRegex(ValueError, "absolute path"):
                smoke_kit.environment(self.stage, EXECUTABLE, invalid)

    def test_rejects_false_passes(self):
        cases = [
            ("Node", "v19.9.0"),
            ("engine version", RUNTIME + "-other"),
            ("source", ""),
            ("meeting and PB-01", "WC_SMOKE opening"),
            ("meeting and PB-01", "WC_SMOKE opening\nWC_SMOKE PB-01 0"),
            ("arcade", GOOD["arcade"].replace("15", "14")),
            ("arcade", GOOD["arcade"].replace("failed 0", "failed 1")),
            ("workspace", '{"status":"PASS"}'),
            ("workspace", GOOD["workspace"].replace("true", "false")),
        ]
        for label, output in cases:
            replies = {**GOOD, label: output}
            with self.subTest(label=label, output=output), self.assertRaises(ValueError):
                with patch.object(smoke_kit, "run", side_effect=lambda name, *_: replies[name]):
                    smoke_kit.exercise(self.stage, self.manifest, {"WC_NODE": str(EXECUTABLE)})

    def test_error_output_overrides_successful_exit(self):
        for command in ("print('SCRIPT ERROR: missing scene')", "raise SystemExit(9)"):
            with self.subTest(command=command), self.assertRaisesRegex(ValueError, "test"):
                smoke_kit.run("test", [sys.executable, "-B", "-c", command], self.stage, {})

    def test_timeout_terminates_only_the_test_process_group(self):
        with patch("subprocess.Popen") as popen, patch("os.killpg") as stop:
            process = popen.return_value.__enter__.return_value
            process.pid = 121
            process.communicate.side_effect = subprocess.TimeoutExpired("fixture", 60)
            with self.assertRaisesRegex(ValueError, "timed out"):
                smoke_kit.run("test", ["fixture"], self.stage, {})
            self.assertTrue(popen.call_args.kwargs["start_new_session"])
            stop.assert_called_once_with(process.pid, signal.SIGKILL)

    def test_cli_reports_failure_without_echoing_host_paths(self):
        with patch("sys.stderr", new_callable=io.StringIO) as errors:
            code = smoke_kit.main(["--stage", str(self.stage), "--node", "node", "--chrome", "chrome"])
        self.assertEqual(code, 2)
        self.assertIn("absolute path", errors.getvalue())
        self.assertNotIn(str(self.stage), errors.getvalue())


if __name__ == "__main__":
    unittest.main()
