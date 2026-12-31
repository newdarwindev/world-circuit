"""Unit tests for the explicit Studio headless QA runner."""

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from io import StringIO

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_studio


class GodotResolutionTests(unittest.TestCase):
    def test_environment_binary_has_priority(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "godot-custom"
            binary.write_text("placeholder", encoding="utf-8")
            binary.chmod(0o755)
            resolved = run_studio.resolve_godot(
                {"WC_GODOT": str(binary)}, which=lambda _name: None
            )
            self.assertEqual(resolved, binary.resolve())

    def test_path_binary_precedes_pinned_binary(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            binary = Path(directory) / "godot"
            binary.write_text("placeholder", encoding="utf-8")
            binary.chmod(0o755)
            resolved = run_studio.resolve_godot(
                {}, which=lambda _name: str(binary)
            )
            self.assertEqual(resolved, binary.resolve())

    def test_invalid_explicit_binary_fails_without_fallback(self) -> None:
        with self.assertRaisesRegex(run_studio.RunStudioError, "No executable Godot"):
            run_studio.resolve_godot(
                {"WC_GODOT": "/definitely/missing/godot"},
                which=lambda _name: None,
            )


class SuiteAndCommandTests(unittest.TestCase):
    def test_suite_is_explicit_and_excludes_optional_or_interactive_checks(self) -> None:
        names = {case.name for case in run_studio.CORE_CASES}
        self.assertEqual(
            names,
            {
                "interview-playback",
                "take-reader",
                "shift-board",
                "shift-case",
                "proposal-desk",
            },
        )
        self.assertFalse(any("conduit" in name or "render" in name for name in names))

    def test_logic_and_full_tiers_only_contain_explicit_deterministic_checks(self) -> None:
        logic = {case.name for case in run_studio.LOGIC_CASES}
        self.assertEqual(
            logic,
            {
                "cards-check",
                "line-cards",
                "interview-duet",
                "line-acting",
                "ensemble-smoke",
                "insert-player",
                "voice-router",
                "voice-targets",
                "speech-level",
                "gnus-challenge",
                "shift-replay",
                "public-relay",
                "relay-tape",
                "duel-slip",
                "partner-set",
                "duel-comparison",
                "script-director",
                "solo-partner",
                "game-pads",
                "director-lens",
                "panda-grip",
            },
        )
        self.assertEqual(
            {case.name for case in run_studio.SUITES["full"]},
            {case.name for case in run_studio.CORE_CASES} | logic,
        )
        self.assertNotIn("speech-check", logic)  # invokes host TTS executables
        self.assertNotIn("private-room", logic)

    def test_logic_case_command_is_allowlisted_and_headless(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            command = run_studio.build_command(
                Path("/godot"), run_studio.CASES_BY_NAME["voice-router"], root / "project", root / "test.log"
            )
        self.assertEqual(command[1:4], ["--headless", "--audio-driver", "Dummy"])
        self.assertEqual(command[-1], "res://qa/voice_router.gd")

    def test_new_headless_cases_have_pass_markers_and_safe_commands(self) -> None:
        expected = {
            "game-pads": ("game_pads.gd", '"schema":"world-circuit-game-pads/1"'),
            "director-lens": ("director_lens.gd", "DIRECTOR_LENS_QA"),
            "panda-grip": ("panda_grip.gd", "PANDA FLOOR SUMMARY"),
        }
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name, (script, marker) in expected.items():
                case = run_studio.validate_case_name(name)
                self.assertEqual(case.script, script)
                self.assertIn(marker, case.pass_marker)
                command = run_studio.build_command(
                    Path("/godot"), case, root / "project", root / f"{name}.log"
                )
                self.assertEqual(command[1:4], ["--headless", "--audio-driver", "Dummy"])
                self.assertEqual(command[-1], f"res://qa/{script}")

    def test_new_case_pass_markers_match_clean_reports(self) -> None:
        outputs = {
            "game-pads": '{"audio_driver":"Dummy","checks":[],"failures":[],"schema":"world-circuit-game-pads/1"}',
            "director-lens": 'DIRECTOR_LENS_QA {"checks":[],"failures":[]}',
            "panda-grip": 'PANDA FLOOR SUMMARY {"samples":16} errors []',
        }
        for name, output in outputs.items():
            with self.subTest(name=name):
                case = run_studio.validate_case_name(name)
                self.assertEqual(run_studio.classify_output(0, output, case.pass_marker), [])

    def test_every_command_requires_headless_and_dummy_audio(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            command = run_studio.build_command(
                Path("/godot"), run_studio.CORE_CASES[0], root / "project", root / "test.log"
            )
        self.assertEqual(command[1:4], ["--headless", "--audio-driver", "Dummy"])
        self.assertIn("--script", command)
        self.assertTrue(command[-1].startswith("res://qa/"))

    def test_unknown_case_is_rejected(self) -> None:
        with self.assertRaises(run_studio.RunStudioError):
            run_studio.validate_case_name("../private/test.gd")

    def test_cli_timeout_is_bounded(self) -> None:
        with redirect_stderr(StringIO()), self.assertRaises(SystemExit) as caught:
            run_studio._parse_args(["--timeout", "181"])
        self.assertEqual(caught.exception.code, 2)


class ClassificationTests(unittest.TestCase):
    marker = "CHECK_OK"

    def test_clean_output_passes(self) -> None:
        self.assertEqual(run_studio.classify_output(0, "CHECK_OK", self.marker), [])

    def test_missing_marker_and_nonzero_exit_fail(self) -> None:
        self.assertEqual(
            run_studio.classify_output(1, "started", self.marker),
            ["nonzero-exit", "pass-marker-missing"],
        )

    def test_script_error_is_classified_and_marker_required(self) -> None:
        failures = run_studio.classify_output(
            0, "SCRIPT ERROR: invalid expression\nCHECK_OK", self.marker
        )
        self.assertIn("script-error", failures)
        self.assertIn("godot-error", failures)

    def test_rid_and_resource_leaks_are_classified(self) -> None:
        for line in (
            "WARNING: 2 RID allocations of type Canvas still in use at exit.",
            "WARNING: ObjectDB instances leaked at exit.",
            "WARNING: 3 resources still in use at exit.",
        ):
            with self.subTest(line=line):
                failures = run_studio.classify_output(0, line + "\nCHECK_OK", self.marker)
                self.assertIn("rid-or-resource-leak", failures)

    def test_timeout_is_always_failure(self) -> None:
        self.assertIn(
            "timeout",
            run_studio.classify_output(0, "CHECK_OK", self.marker, timed_out=True),
        )


if __name__ == "__main__":
    unittest.main()
