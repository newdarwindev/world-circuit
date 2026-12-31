"""Opt-in, headless proof that the fixed workshop CLI reaches its real game."""
from __future__ import annotations

import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest
import uuid

from native.partners.workshop import launcher


class HeadlessLauncherIntegrationTests(unittest.TestCase):
    def test_execute_wrapper_reaches_original_game_fixture(self):
        godot = os.environ.get("WC_TEST_GODOT", "")
        if not godot:
            self.skipTest("set WC_TEST_GODOT to the explicitly approved official executable")
        godot_path = Path(godot)
        if not godot_path.is_absolute() or not godot_path.is_file() or not os.access(godot_path, os.X_OK):
            self.fail("WC_TEST_GODOT must name an explicit executable file")

        run_id = "launcher-" + uuid.uuid4().hex
        with tempfile.TemporaryDirectory(prefix="wc-launcher-qa-") as temporary:
            root = Path(temporary)
            home = root / "home"
            user_data = root / "user-data"
            config = root / "config"
            cache = root / "cache"
            tmp = root / "tmp"
            output = root / "receipt.json"
            for folder in (home, user_data, config, cache, tmp):
                folder.mkdir()
            wrapper = root / "approved-headless-wrapper"
            wrapper.write_text(
                "#!/bin/sh\n"
                "set -eu\n"
                "exec \"$WC_TEST_GODOT\" --headless --audio-driver Dummy "
                "--path \"$WC_TEST_PROJECT\" --script res://qa/launcher_child.gd -- "
                "--qa --launcher-run \"$WC_TEST_RUN_ID\" --out \"$WC_TEST_OUTPUT\" \"$@\"\n",
                encoding="utf-8",
            )
            wrapper.chmod(0o700)
            environment = dict(os.environ)
            environment.update({
                "WC_TEST_GODOT": str(godot_path),
                "WC_TEST_PROJECT": str(launcher.ROOT / "native/project"),
                "WC_TEST_RUN_ID": run_id,
                "WC_TEST_OUTPUT": str(output),
                "HOME": str(home),
                "XDG_DATA_HOME": str(user_data),
                "XDG_CONFIG_HOME": str(config),
                "XDG_CACHE_HOME": str(cache),
                "TMPDIR": str(tmp),
            })
            node = environment.get("WC_TEST_NODE") or environment.get("WC_NODE", "")
            if not node:
                self.skipTest("set WC_TEST_NODE to an explicit local executable for the offline workspace renderer")
            node_path = Path(node)
            if not node_path.is_absolute() or not node_path.is_file() or not os.access(node_path, os.X_OK):
                self.fail("WC_TEST_NODE must name an explicit executable file")
            environment["WC_NODE"] = str(node_path)
            chrome = environment.get("WC_TEST_CHROME") or environment.get("WC_CHROME", "")
            if not chrome:
                self.skipTest("set WC_TEST_CHROME to an explicit installed executable; workspace capture is headless")
            if not Path(chrome).is_absolute() or not Path(chrome).is_file() or not os.access(chrome, os.X_OK):
                self.fail("WC_TEST_CHROME must name an explicit executable file")
            environment["WC_CHROME"] = chrome

            # Run the original CLI parser with only its in-process fixed target replaced.
            # It still owns validation, argv construction, --execute, and subprocess launch.
            cli = (
                "import sys; from pathlib import Path; "
                "from native.partners.workshop import launcher; "
                "launcher.PLAY=Path(sys.argv[1]); "
                "raise SystemExit(launcher.main(['launch','--execute',"
                "'--stean-entry','task','--stean-fixture','shift']))"
            )
            process = subprocess.Popen(
                [sys.executable, "-c", cli, str(wrapper)],
                cwd=launcher.ROOT,
                env=environment,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                start_new_session=True,
            )
            try:
                stdout, _ = process.communicate(timeout=100)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGTERM)
                try:
                    stdout, _ = process.communicate(timeout=4)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    stdout, _ = process.communicate()
                self.fail("headless launcher integration timed out; process group was stopped")

            self.assertEqual(process.returncode, 0, stdout[-5000:])
            self.assertTrue(output.is_file(), stdout[-5000:])
            receipt = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(receipt.get("schema"), "wc-launcher-child/1")
            self.assertEqual(receipt.get("run_id"), run_id)
            self.assertEqual(receipt.get("status"), "PASS", stdout[-5000:])
            self.assertEqual(receipt["requested"], {
                "entry": "task",
                "fixture": "shift",
                "fixture_id": "world-circuit/play-shift",
            })
            observed = receipt["observed"]
            self.assertEqual(observed["active_fixture"], "world-circuit/play-shift")
            self.assertEqual(observed["entered_from"], "task")
            self.assertTrue(observed["linked"])
            self.assertEqual(observed["room_mode"], "zoo-shift")
            self.assertEqual(observed["paper_fixture"], "PB-01")
            self.assertEqual(observed["paper_source"], "synthetic / offline")
            self.assertTrue(observed["browser_online"])
            self.assertGreater(observed["browser_frames"], 0)
