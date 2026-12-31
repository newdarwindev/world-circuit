import json
from pathlib import Path
import subprocess
import sys
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))

import render_intercut


class InsertRendererContractTests(unittest.TestCase):
    def test_sources_are_existing_skinned_low_detail_characters(self):
        rows = render_intercut.inspect_sources(ROOT)
        self.assertEqual({row["actor"] for row in rows}, {"lion", "eagle"})
        for row in rows:
            self.assertTrue((ROOT / row["file"]).is_file())
            self.assertGreater(row["meshes"], 0)
            self.assertEqual(row["skins"], 1)
            self.assertGreaterEqual(row["animations"], 1)
            self.assertEqual(len(row["sha256"]), 64)

    def test_contract_is_silent_and_fixed_to_24_fps(self):
        contract = render_intercut.build_contract(ROOT)
        self.assertEqual(contract["schema"], "wc-cinematic-insert/1")
        self.assertEqual((contract["fps"], contract["frames"]), (24, 192))
        self.assertEqual(contract["duration_seconds"], 8.0)
        self.assertFalse(contract["audio"])
        self.assertEqual(contract["width"] / contract["height"], 16 / 9)

    def test_contract_rejects_noncanonical_timing(self):
        with self.assertRaisesRegex(ValueError, "fixed at 24 fps"):
            render_intercut.build_contract(ROOT, fps=30)
        with self.assertRaisesRegex(ValueError, "divisible by 24"):
            render_intercut.build_contract(ROOT, frames=95)

    def test_cli_check_is_blender_free_and_read_only(self):
        result = subprocess.run(
            [sys.executable, str(HERE / "render_intercut.py"), "--check", "--root", str(ROOT)],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        contract = json.loads(result.stdout)
        self.assertEqual(contract["title"], "Lion and Eagle · shared tablet")
        self.assertFalse(contract["audio"])

    def test_cli_refuses_repository_output_path_before_importing_blender(self):
        result = subprocess.run(
            [
                sys.executable,
                str(HERE / "render_intercut.py"),
                "--root",
                str(ROOT),
                "--outdir",
                str(ROOT / "tmp-render"),
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("outside the repository", result.stderr)


if __name__ == "__main__":
    unittest.main()
