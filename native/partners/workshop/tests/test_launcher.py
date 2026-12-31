import unittest
from pathlib import Path

from native.partners.workshop import launcher


class WorkshopLauncherTests(unittest.TestCase):
    def test_catalog_uses_pinned_workshop_schema_and_fixed_entries(self):
        catalog = launcher.build_catalog()
        self.assertEqual(catalog["schema"], "wc-workshop/1")
        self.assertEqual(catalog["source"]["catalog_entries"], 561)
        self.assertEqual(catalog["source"]["catalog_sha256"], launcher.EXPECTED_CATALOG_SHA256)
        self.assertEqual([row["id"] for row in catalog["fixtures"]], [
            "world-circuit/play-shift", "world-circuit/free-studio"
        ])
        self.assertEqual([row["id"] for row in catalog["workshop_examples"]], [
            "game/2048", "game/gltron"
        ])
        self.assertTrue(all(row["launchable"] is False for row in catalog["workshop_examples"]))

    def test_dry_run_does_not_call_process(self):
        def forbidden(*args, **kwargs):
            raise AssertionError("dry-run attempted process creation")

        result = launcher.launch("task", "shift", dry_run=True, spawn=forbidden)
        self.assertEqual(result["result"], "DRY_RUN")
        self.assertEqual(result["argv"][1:], [
            "--stean", "--stean-entry", "task", "--stean-fixture", "shift"
        ])

    def test_execute_uses_mock_only_child_and_fixed_launcher(self):
        calls = []

        def mock_child(argv, *, cwd, env):
            calls.append((list(argv), cwd, env))
            return 0

        result = launcher.launch("workspace", "studio", dry_run=False, spawn=mock_child)
        self.assertEqual(result["result"], "PROCESS_EXITED")
        self.assertEqual(len(calls), 1)
        argv, cwd, env = calls[0]
        self.assertEqual(Path(argv[0]), launcher.PLAY)
        self.assertEqual(argv[1:], [
            "--stean", "--stean-entry", "workspace", "--stean-fixture", "studio"
        ])
        self.assertEqual(cwd, launcher.ROOT)
        self.assertIsInstance(env, dict)

    def test_invalid_values_and_path_like_input_are_rejected(self):
        for entry, fixture in (("../../task", "shift"), ("task", "../../foo"),
                               ("workstation", "studio"), ("catalog", "2048")):
            with self.subTest(entry=entry, fixture=fixture):
                with self.assertRaises(ValueError):
                    launcher.launch_argv(entry, fixture)


if __name__ == "__main__":
    unittest.main()
