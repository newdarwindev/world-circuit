"""Negative contract tests for qualification report completeness."""
import pathlib
import copy
import sys
import unittest

TOOLS = pathlib.Path(__file__).resolve().parents[2] / "tools"
sys.path.insert(0, str(TOOLS))

from check_outputs import CATALOG, CONFIDENCE_SPECIAL, MIX_CHECKS, validate_output


def overlay_report():
    sources = ["mock-card", "studio-browser", "camera-two", "recorded-r1"]
    aspects = ["landscape-16x9", "landscape-4x3", "portrait-9x16"]
    states = ["current", "recorded", "stale", "disconnected"]
    rows = []
    for source in sources:
        for aspect in aspects:
            for opacity in (0.0, 0.5, 1.0):
                for state in states:
                    visible = state in ("current", "recorded") and opacity > 0
                    expected = "off" if opacity == 0 and state in ("current", "recorded") else state
                    rows.append({"source_id": source, "aspect": aspect, "dimensions": [512, 320],
                                 "opacity": opacity, "state": state, "scope": "preview",
                                 "expected_state": expected, "actual_state": expected,
                                 "visible": visible, "texture_bound": visible,
                                 "alpha": opacity if visible else 0.0,
                                 "content_rect": [0.0, 0.0, 512.0, 320.0],
                                 "crop_rect": [0.0, 0.0, 1.0, 1.0], "pass": True})
    cases = [
        {"name": "source_aspect_opacity_state_matrix", "checks": 144, "expected_checks": 144,
         "scope": "preview", "source_ids": sources, "aspect_ratios": aspects,
         "opacities": [0.0, 0.5, 1.0], "states": states, "result": "pass"},
        {"name": "crop_precision", "checks": 24, "samples_per_case": 4,
         "aspect_ratios": aspects, "fit_modes": ["contain", "cover"], "result": "pass"},
        {"name": "independent_preview_output_and_revoke", "preview_revoke_clears": True,
         "output_revoke_clears": True, "result": "pass"},
        {"name": "age_expiry_recorded_disconnect_and_unknown", "threshold_seconds": 5.0,
         "result": "pass"},
    ]
    crops = []
    for aspect in aspects:
        for fit in ("contain", "cover"):
            for corner in range(4):
                crops.append({"aspect": aspect, "fit": fit, "corner_index": corner,
                              "sample_uv": [0.5, 0.5], "expected_uv": [0.5, 0.5],
                              "error_source_pixels": [0.0, 0.0], "tolerance_px": 1.0, "pass": True})
    names = ["opacity_0", "opacity_50", "opacity_75", "opacity_100",
             "premultiplied_alpha_50", "transparent_source_alpha_0"]
    patches = [{"name": name, "opacity": 0.5, "source_alpha": 1.0, "premultiplied": False,
                "effective_alpha": 0.5, "pixel": [10, 10], "expected_display_srgb": [0.5, 0.5, 0.5, 1.0],
                "raw_readback": [0.5, 0.5, 0.5, 1.0], "absolute_error": [0.0, 0.0, 0.0],
                "tolerance": 1.0 / 255.0, "pass": True} for name in names]
    checks = []
    for scope, source in (("preview", "studio-browser"), ("output", "camera-two")):
        checks.append({"scope": scope, "source_id": source,
                       "sequence": ["grant", "source-frame-readback", "revoke", "next-frame-readback"],
                       "pixel_tolerance": 1.0 / 255.0,
                       "center_before_srgb": [0.9, 0.1, 0.7, 1.0],
                       "center_background_srgb": [0.2, 0.3, 0.6, 1.0],
                       "center_after_srgb": [0.2, 0.3, 0.6, 1.0],
                       "source_visible_delta": 0.7, "changed_pixels_after_revoke": 0,
                       "total_pixels": 512 * 320, "texture_detached": True,
                       "hidden_after_revoke": True, "pass": True})
    return {"schema": "wc-overlay-qa/2", "fixture": "synthetic-linear-alpha-r2",
            "godot": "4.5.1-stable (official)", "renderer": "forward_plus", "adapter": "local",
            "window": [512, 320], "cases": cases, "matrix_rows": rows, "crop_samples": crops,
            "gpu_patches": patches,
            "revocation": {"checks": checks, "expected_scopes": ["preview", "output"],
                           "changed_pixels_max": 0, "pass": True},
            "failures": [], "success": True}


def confidence_report():
    def scan(signal=True, blackout=False):
        return {"signal": signal, "blackout": blackout, "seen": 273,
                "dark": 10 if signal else 273, "mean": 0.2 if signal else 0.0,
                "range": 0.8 if signal else 0.0}

    checks = [{"label": label, "pass": True, "data": {}}
              for actor in CATALOG for label in ("loaded_" + actor, "show_" + actor)]
    checks.extend({"label": label, "pass": True, "data": {}} for label in CONFIDENCE_SPECIAL)
    readouts = [{"label": actor, "artist": actor, "status": "ready", "attempts": 0,
                 "panel": scan(), "source": scan()} for actor in CATALOG]
    for label, status, attempts, blackout, signal in (
            ("source_lost", "warming", 0, True, False), ("source_restored","recovered",1,False,True),
            ("lost", "warming", 0, True, False), ("restored", "recovered", 1, False, True),
            ("forced", "no-signal", 2, True, False), ("back", "ready", 0, False, True)):
        readouts.append({"label": label, "artist": "tiger", "status": status, "attempts": attempts,
                         "panel": scan(signal, blackout), "source": scan(label != "source_lost", label == "source_lost")})
    return {"schema": "wc-projector/2", "checks": checks, "failures": [], "readouts": readouts,
            "passed": True, "adapter": "test adapter", "engine": "4.5.1", "size": [1552, 900]}


def switching_report():
    checks = [{"name": name, "passed": True, "evidence": {}} for name in MIX_CHECKS]
    by_name = {row["name"]: row for row in checks}
    for name in ("game_pixels_active", "camera_pixels_active"):
        by_name[name]["evidence"] = {"changed": 20, "mean_abs": 0.01, "samples": 100}
    by_name["nested_pointer_error"]["evidence"] = {"normalized_maximum": 0.00001, "samples": 7}
    by_name["play_through_nested_viewport"]["evidence"] = {
        "start": [0.3, 0.6], "points": [[0.3, 0.5], [0.3, 0.4]],
        "state": {"round": {"phaseSource": "game-ui", "status": "playing"}}}
    by_name["switch_releases_and_pauses"]["evidence"] = {"paused": True, "round": {"status": "paused"}}
    by_name["live_after_recorded"]["evidence"] = {"ready": True, "offline": True, "round": {"status": "ready"}}
    image_paths = ["room.png", "wide-camera.png", "desk-portrait.png", "tracked.png", "live-setup.png",
                   "live-input.png", "camera-main.png", "camera-call.png", "cast.png", "portrait.png"]
    images = [{"path": path, "primary": "camera", "source": "preview", "view": "room", "artist": "owl"}
              for path in image_paths]
    return {"schema": "wc-studio-mix/1", "checks": checks, "failures": [], "passed": True,
            "images": images, "modes": [], "interaction": [],
            "transport": {"write_error": False, "unsent": 0, "writes": 2,
                          "received_bytes": 1000, "highwater": 10}}


class OutputContractTests(unittest.TestCase):
    def test_arbitrary_nonempty_json_is_never_a_domain_report(self):
        jobs = ("poses", "features", "coats", "contacts", "clearance", "grip", "optics",
                "registration", "navigation", "map", "visits", "guests", "switching",
                "direction", "overlays", "portrait", "turntable", "survey", "standard",
                "low", "passport", "phones", "gallery", "relay", "support", "scouting", "scout-lite", "tracking", "playback", "observer", "timing")
        for job in jobs:
            with self.subTest(job=job):
                self.assertTrue(validate_output(job, {"anything": True}))

    def test_pose_matrix_requires_all_180_cases_and_three_loop_evidence(self):
        body = {"schema": "wc-pose-qualification/1", "checks": [{"passed": True}] * 5,
                "failures": [], "total_checks": 5,
                "pose_matrix": {"count": 180, "cases": [{}] * 179,
                                "actors": [], "expressions": [], "poses": []},
                "playback": {"loops": [], "all_192_frame_digests_equal": False}}
        problems = validate_output("poses", body)
        self.assertTrue(any("180 cases" in p for p in problems))
        self.assertTrue(any("three matching full loops" in p for p in problems))

    def test_aliases_keep_their_job_specific_cardinality(self):
        self.assertIn("must contain exactly 15 items", " ".join(validate_output("standard", {
            "schema": "wc-studio-survey/1", "errors": [], "sets": []})))
        self.assertIn("cases must contain exactly 4 items", " ".join(validate_output("overlays", {
            "schema": "wc-overlay-qa/1", "failures": [], "cases": [], "gpu_patches": [],
            "renderer": "forward_plus"})))

    def test_registration_requires_each_independent_suite(self):
        body = {"success": True, "device": {"cases": 1, "artists": 15, "presets": 4},
                "cinema": {"frames": 2880, "artists": 15, "frame_count_per_artist": 192,
                           "failures": []},
                "switchboard": {"cases": 1, "failures": []},
                "projection": {"cases": 1, "failures": []}}
        self.assertTrue(any("failures" in p for p in validate_output("registration", body)))

    def test_malformed_nested_values_return_errors_instead_of_raising(self):
        for job, body in (("timing", {"cases": [None], "duration_seconds_per_case": "120"}),
                          ("observer", {"modes": [{"packets": "many", "video": None}]}),
                          ("registration", {"device": {"cases": "one"}})):
            with self.subTest(job=job):
                self.assertTrue(validate_output(job, body))

    def test_passport_uses_the_playback_report_schema(self):
        body = {"schema": "wc-studio-playback-qa/1", "checks": [{"passed": True}] * 7,
                "total_checks": 7, "failures": [], "passed": True,
                "interaction": [{"sample": "first"}, {"sample": "voted"}, {"sample": "admitted"}]}
        self.assertEqual(validate_output("passport", body), [])

    def test_desk_jobs_intentionally_have_no_json_contract(self):
        self.assertEqual(validate_output("desk", None), [])
        self.assertEqual(validate_output("desk-render", {"bad": "shape"}), [])

    def test_overlay_v2_complete_report_passes_and_run05_matches(self):
        self.assertEqual(validate_output("overlays", overlay_report()), [])
        path = pathlib.Path(__file__).resolve().parents[3] / "private/dec31/atelier/overlay-final/run05/overlay-qa.json"
        if path.is_file():
            import json
            self.assertEqual(validate_output("overlays", json.loads(path.read_text())), [])

    def test_overlay_duplicate_matrix_tuple_is_rejected(self):
        body = overlay_report()
        body["matrix_rows"][1] = copy.deepcopy(body["matrix_rows"][0])
        self.assertTrue(any("duplicated" in issue or "coverage is incomplete" in issue
                            for issue in validate_output("overlays", body)))

    def test_overlay_crop_gpu_and_revocation_failures_are_rejected(self):
        body = overlay_report()
        body["crop_samples"][0]["error_source_pixels"] = [1.01, 0.0]
        body["gpu_patches"][0]["absolute_error"] = [1.0 / 255.0 + 0.001, 0.0, 0.0]
        body["revocation"]["checks"][0]["changed_pixels_after_revoke"] = 1
        issues = validate_output("overlays", body)
        self.assertTrue(any("crop error" in issue for issue in issues))
        self.assertTrue(any("GPU patch exceeds" in issue for issue in issues))
        self.assertTrue(any("revocation pixel tolerance" in issue for issue in issues))

    def test_confidence_distinguishes_camera_and_material(self):
        body = confidence_report()
        source = next(row for row in body["readouts"] if row["label"] == "source_lost")["source"]
        source.update(signal=True, blackout=False, mean=0.5)
        self.assertTrue(any("source_lost" in issue for issue in validate_output("confidence", body)))

    def test_confidence_requires_all_unique_checks_and_recovery_readouts(self):
        body = confidence_report()
        self.assertEqual(validate_output("confidence", body), [])
        body["checks"][1]["label"] = body["checks"][0]["label"]
        self.assertTrue(any("46 unique contract labels" in issue for issue in validate_output("confidence", body)))
        body = confidence_report()
        next(row for row in body["readouts"] if row["label"] == "restored")["panel"]["signal"] = False
        self.assertTrue(any("restored screen recovery" in issue for issue in validate_output("confidence", body)))

    def test_switching_checks_require_new_semantics_and_nested_viewport_evidence(self):
        body = switching_report()
        self.assertEqual(validate_output("switching", body), [])
        body["checks"] = body["checks"][:-1]
        self.assertTrue(any("30 unique contract labels" in issue for issue in validate_output("switching", body)))
        body = switching_report()
        next(row for row in body["checks"] if row["name"] == "play_through_nested_viewport")["evidence"]["points"] = [[0.3, 0.61]]
        self.assertTrue(any("nested viewport play-through" in issue for issue in validate_output("switching", body)))


if __name__ == "__main__":
    unittest.main()
