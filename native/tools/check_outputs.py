"""Domain completeness checks for the primary JSON emitted by native QA jobs.

Python 3.9 standard library only. This module intentionally validates recorded
evidence and declared pass state; it does not interpret performance thresholds.
"""

import math

CATALOG = ("owl", "cat", "beetle", "eagle", "ganesha", "lion", "bear",
          "frog", "panda", "otter", "tiger", "bat", "wolf", "fox", "leopard")
FACE_CAST = ("lion", "cat", "tiger", "leopard", "fox", "wolf", "bat", "bear", "panda", "otter")
PORTRAIT_CAST = ("bat", "bear", "cat", "eagle", "fox", "frog", "ganesha", "lion", "owl", "panda", "tiger", "wolf")
MIX_CHECKS = ("browser_camera_recording", "game_pixels_active", "camera_pixels_active",
              "physical_notebook_review_tab", "camera_from_notebook", "desk_lens_portrait",
              "guest_wave", "lens_panorama", "camera_restored", "projected_recording",
              "preview_restored", "keyboard_cycles_primary", "tracked_notebook_tab",
              "tracked_preview_selected", "live_after_recorded", "play_through_nested_viewport",
              "switch_releases_and_pauses", "same_game_during_portrait", "no_tape_over_game",
              "same_game_during_scout", "game_isolated_from_desk", "return_resumes",
              "manual_pause_preserved", "no_orphaned_source", "portrait_phone_review_tab",
              "movie_phone_lens", "map_return_restores", "map_retains_mix_lens", "lens_teardown",
              "nested_pointer_error")
CONFIDENCE_SPECIAL = ("write_lost", "fault_observed", "write_restored", "visible_again",
                      "no_steady_state_readback", "persistent_fault_bounded", "no_retry_loop",
                      "stale_probe_cancelled", "enlarged_output_excluded", "return_to_room", "mix_excluded",
                      "write_source_lost", "camera_failure_observed", "write_source_restored",
                      "camera_recovered", "camera_replaced_once")

ALIASES = {"scout-lite":"scouting","portrait-math": "portrait", "desk-render": "desk",
           "standard": "survey", "low": "survey", "compact": "switching",
           "timing": "frame_times"}


def _dict(value):
    return value if isinstance(value, dict) else {}


def _array(value):
    return value if isinstance(value, list) else []


def _empty(value):
    return isinstance(value, list) and not value


def _schema(body, expected, problems):
    if body.get("schema") != expected:
        problems.append("schema must be " + expected)


def _count(value, minimum, label, problems, exact=None):
    if not isinstance(value, list):
        problems.append(label + " must be an array")
    elif exact is not None and len(value) != exact:
        problems.append(label + " must contain exactly %d items" % exact)
    elif exact is None and len(value) < minimum:
        problems.append(label + " must contain at least %d items" % minimum)


def _clean_errors(body, key, problems):
    value = body.get(key)
    if not isinstance(value, list):
        problems.append(key + " must be an array")
    elif value:
        problems.append(key + " is not empty")


def _passed(body, problems, key="passed"):
    if body.get(key) is not True:
        problems.append(key + " must be true")


def _at_least(value, minimum):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and value >= minimum


def _number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _vector(value, size, integer=False):
    return (isinstance(value, list) and len(value) == size and
            all((isinstance(v, int) and not isinstance(v, bool)) if integer else _number(v) for v in value))


def _sub_failures(body, keys, problems):
    for key in keys:
        item = _dict(body.get(key))
        if not item:
            problems.append(key + " evidence is missing")
        elif not _empty(item.get("failures")):
            problems.append(key + " failures is not empty")


def validate_output(job, body):
    """Return domain-specific completeness errors for one QA job report.

    ``job`` is the group job name from qualify.py. ``desk`` and its
    ``desk-render`` alias have no JSON contract and deliberately return no
    errors. No exception is raised for malformed JSON values.
    """
    kind = ALIASES.get(job, job)
    if kind == "desk":
        return []
    problems = []
    if not isinstance(body, dict) or not body:
        return ["report must be a nonempty object"]

    if kind == "poses":
        _schema(body, "wc-pose-qualification/1", problems)
        _clean_errors(body, "failures", problems)
        checks = _array(body.get("checks"))
        _count(checks, 5, "checks", problems)
        if isinstance(body.get("checks"), list) and any(not isinstance(row, dict) or row.get("passed") is not True for row in checks):
            problems.append("every check must pass")
        if body.get("total_checks") != len(checks) or not checks:
            problems.append("total_checks must match nonempty checks")
        matrix = _dict(body.get("pose_matrix"))
        if matrix.get("count") != 180 or len(_array(matrix.get("cases"))) != 180:
            problems.append("pose matrix must contain 180 cases")
        if matrix.get("actors") != list(CATALOG) or len(_array(matrix.get("expressions"))) != 4 or len(_array(matrix.get("poses"))) != 3:
            problems.append("pose matrix actor/expression/pose axes are incomplete")
        playback = _dict(body.get("playback"))
        loops = _array(playback.get("loops"))
        if len(loops) != 3 or playback.get("all_192_frame_digests_equal") is not True:
            problems.append("playback must record three matching full loops")
    elif kind == "features":
        _schema(body, "wc-face-test/1", problems); _clean_errors(body, "errors", problems)
        cast = _dict(body.get("cast"))
        if set(cast) != set(FACE_CAST): problems.append("cast must contain the ten tested face actors")
        for actor in FACE_CAST:
            row = _dict(cast.get(actor)); markers = _dict(row.get("markers"))
            if len(markers) != 8 or any(not isinstance(v, int) or v < 6 for v in markers.values()):
                problems.append(actor + " must report eight marker sets with six or more samples")
    elif kind == "coats":
        _schema(body, "wc-coat-check/1", problems); _clean_errors(body, "errors", problems)
        coats = _dict(body.get("coats"))
        if len(coats) != 10: problems.append("coats must contain ten validated assets")
        for name, row in coats.items():
            row = _dict(row)
            if not all(k in row for k in ("vertices", "sha256", "bind_count", "worst_weight_error", "degenerate", "invalid", "unbound")):
                problems.append("coat " + str(name) + " lacks geometry evidence")
    elif kind == "grip":
        _schema(body, "wc-casing-contact/1", problems)
        _clean_errors(body, "errors", problems)
        hands = _dict(body.get("hands"))
        if set(hands) != {"bear","wolf","otter","fox"} or body.get("samples") != 768:
            problems.append("grip needs four hands, each sampled 192 times")
        for hand, data in hands.items():
            values = _array(_dict(data).get("gap_mm"))
            if len(values) != 192 or any(type(n) not in (int,float) or not -3. <= n <= 3. for n in values):
                problems.append(hand + " missing samples or outside 3 mm")
    elif kind in ("contacts", "clearance"):
        expected_schema = "wc-contact/1" if kind == "contacts" else "wc-screen-clearance/1"
        _schema(body, expected_schema, problems); _clean_errors(body, "errors", problems)
        hands = _dict(body.get("hands"))
        expected_hands = 11 if kind == "contacts" else 10
        if len(hands) != expected_hands: problems.append("hands must contain %d tested contacts" % expected_hands)
        if not isinstance(body.get("samples"), int) or body["samples"] < expected_hands * 192:
            problems.append("sample count must cover every tested hand across 192 frames")
        if kind == "contacts" and body.get("limit_mm") != 3.0: problems.append("contact limit must be 3 mm")
        if kind == "clearance" and body.get("cameras") != ["A", "B", "C", "D"]: problems.append("four camera ids are required")
    elif kind == "optics":
        _schema(body, "wc-optics-qa/1", problems); _clean_errors(body, "failures", problems)
        checks = _dict(body.get("checks"))
        for key, minimum in (("director_frames", 192), ("room_views", 30), ("focus", 1), ("focal_length", 1), ("near_clip", 1), ("panel_margin", 1)):
            if not isinstance(checks.get(key), int) or checks[key] < minimum: problems.append("checks." + key + " is incomplete")
        if body.get("director_frames") != 192 or body.get("actors") != list(CATALOG):
            problems.append("optics must cover the 192-frame take and all 15 actors")
    elif kind == "registration":
        for key in ("device", "cinema", "switchboard", "projection"):
            part = _dict(body.get(key))
            if not part: problems.append(key + " evidence is missing")
            elif not _empty(part.get("failures")): problems.append(key + " failures is not empty")
        device = _dict(body.get("device")); cinema = _dict(body.get("cinema"))
        if device.get("artists") != 15 or not _at_least(device.get("presets"), 1) or not _at_least(device.get("cases"), 1):
            problems.append("device registration coverage is incomplete")
        if cinema.get("artists") != 15 or cinema.get("frame_count_per_artist") != 192 or not _at_least(cinema.get("frames"), 2880):
            problems.append("cinema registration must cover 15 actors by 192 frames")
        if body.get("success") is not True: problems.append("success must be true")
        for key in ("switchboard", "projection"):
            if not _at_least(_dict(body.get(key)).get("cases"), 1): problems.append(key + " cases are missing")
    elif kind == "navigation":
        _schema(body, "wc-native-navigation-smoke/1", problems); _clean_errors(body, "failures", problems)
        evidence = _array(body.get("evidence")); _count(evidence, 20, "evidence", problems)
        if any(not isinstance(row, dict) or row.get("ok") is not True for row in evidence): problems.append("every navigation check must pass")
    elif kind == "confidence":
        _schema(body, "wc-projector/2", problems)
        _clean_errors(body, "failures", problems)
        _passed(body, problems)
        if not isinstance(body.get("engine"), str) or not body["engine"]: problems.append("engine identity is missing")
        if not isinstance(body.get("adapter"), str) or not body["adapter"]: problems.append("adapter identity is missing")
        size = body.get("size")
        if not _vector(size, 2, integer=True) or min(size) < 1: problems.append("confidence viewport size is invalid")
        checks = _array(body.get("checks"))
        _count(checks, 46, "checks", problems, exact=46)
        labels = [row.get("label") for row in checks if isinstance(row, dict)]
        expected_labels = [label for actor in CATALOG for label in ("loaded_" + actor, "show_" + actor)] + list(CONFIDENCE_SPECIAL)
        if (len(labels) != 46 or not all(isinstance(label, str) for label in labels) or
                len(set(labels)) != 46 or set(labels) != set(expected_labels)):
            problems.append("confidence checks must contain the 46 unique contract labels")
        if len(labels) == 46 and any(not isinstance(row, dict) or row.get("pass") is not True or not isinstance(row.get("data"), dict) for row in checks):
            problems.append("confidence check failed")

        readouts = _array(body.get("readouts"))
        _count(readouts, 21, "readouts", problems, exact=21)
        expected_readouts = list(CATALOG) + ["lost", "restored", "forced", "back", "source_lost", "source_restored"]
        readout_by_label = {}
        for row in readouts:
            if not isinstance(row, dict):
                problems.append("confidence readout must be an object"); continue
            if not {"label", "artist", "status", "attempts", "panel", "source"}.issubset(row):
                problems.append("confidence readout fields are incomplete")
            label = row.get("label")
            if not isinstance(label, str) or label in readout_by_label:
                problems.append("confidence readout label is invalid or duplicated"); continue
            readout_by_label[label] = row
            panel, source = _dict(row.get("panel")), _dict(row.get("source"))
            for name, scan in (("panel", panel), ("source", source)):
                if not all(key in scan for key in ("signal", "blackout", "seen", "dark", "mean", "range")):
                    problems.append(label + " " + name + " scan is incomplete")
                    continue
                if (not isinstance(scan.get("signal"), bool) or not isinstance(scan.get("blackout"), bool) or
                        not isinstance(scan.get("seen"), int) or isinstance(scan.get("seen"), bool) or scan["seen"] < 1 or
                        not isinstance(scan.get("dark"), int) or isinstance(scan.get("dark"), bool) or
                        not 0 <= scan["dark"] <= scan["seen"] or
                        not _number(scan.get("mean")) or not 0 <= scan["mean"] <= 1 or
                        not _number(scan.get("range")) or not 0 <= scan["range"] <= 1):
                    problems.append(label + " " + name + " scan values are invalid")
            if label in CATALOG:
                if row.get("artist") != label or row.get("status") not in ("ready", "recovered") or row.get("attempts") != 0:
                    problems.append(label + " cast confidence readout is incomplete")
                if panel.get("signal") is not True or panel.get("blackout") is not False or source.get("signal") is not True:
                    problems.append(label + " cast signal was not visible on source and panel")
        if set(readout_by_label) != set(expected_readouts):
            problems.append("confidence readouts must cover all actors and six recovery states")
        expectations = {
            "lost": ("tiger", "warming", 0, True, False),
            "restored": ("tiger", "recovered", 1, False, True),
            "source_lost": ("tiger", "warming", 0, True, False),
            "source_restored": ("tiger", "recovered", 1, False, True),
            "forced": ("tiger", "no-signal", 2, True, False),
        }
        for label, (artist, status, attempts, blackout, signal) in expectations.items():
            row = _dict(readout_by_label.get(label))
            panel, source = _dict(row.get("panel")), _dict(row.get("source"))
            if (row.get("artist") != artist or row.get("status") != status or row.get("attempts") != attempts or
                    panel.get("blackout") is not blackout or panel.get("signal") is not signal or
                    source.get("signal") is not (label != "source_lost") or source.get("blackout") is not (label == "source_lost")):
                problems.append(label + " screen recovery evidence is inconsistent")
            if blackout and (panel.get("dark") != panel.get("seen") or panel.get("mean") != 0.0 or panel.get("range") != 0.0):
                problems.append(label + " did not read a full-panel blackout")
            if label == "source_lost" and (source.get("dark") != source.get("seen") or
                    source.get("mean") != 0.0 or source.get("range") != 0.0):
                problems.append("source_lost did not read a full-source blackout")
        back = _dict(readout_by_label.get("back"))
        if (back.get("artist") != "tiger" or back.get("status") not in ("ready", "recovered") or
                back.get("attempts") != 0 or _dict(back.get("panel")).get("signal") is not True or
                _dict(back.get("panel")).get("blackout") is not False or
                _dict(back.get("source")).get("signal") is not True or
                _dict(back.get("source")).get("blackout") is not False):
            problems.append("back readout does not prove recovered room output")
    elif kind == "map":
        _schema(body, "wc-studio-playback-qa/1", problems)
        _clean_errors(body, "failures", problems)
        _count(body.get("checks"), 1, "checks", problems)
        _count(body.get("places"), 8, "places", problems)
        _passed(body, problems, "success")
    elif kind in ("visits", "guests", "switching"):
        expected = {"visits": ("wc-portrait-ui/1", 14), "guests": ("wc-guest-ui/1", 18), "switching": ("wc-studio-mix/1", 18)}[kind]
        _schema(body, expected[0], problems); _clean_errors(body, "failures", problems); _passed(body, problems)
        if kind == "switching":
            checks = _array(body.get("checks"))
            _count(checks, len(MIX_CHECKS), "checks", problems, exact=len(MIX_CHECKS))
            names = [row.get("name") for row in checks if isinstance(row, dict)]
            if (len(names) != len(MIX_CHECKS) or not all(isinstance(name, str) for name in names) or
                    len(set(names)) != len(MIX_CHECKS) or set(names) != set(MIX_CHECKS)):
                problems.append("switching checks must contain the 30 unique contract labels")
            if len(names) == len(MIX_CHECKS) and any(not isinstance(row, dict) or row.get("passed") is not True for row in checks):
                problems.append("switching check failed")
            by_name = {row.get("name"): row for row in checks if isinstance(row, dict) and isinstance(row.get("name"), str)}
            for name in ("game_pixels_active", "camera_pixels_active"):
                evidence = _dict(_dict(by_name.get(name)).get("evidence"))
                if (not _at_least(evidence.get("changed"), 11) or not _number(evidence.get("mean_abs")) or
                        evidence["mean_abs"] <= 0.001 or not _at_least(evidence.get("samples"), 1)):
                    problems.append(name + " lacks active-pixel evidence")
            pointer = _dict(_dict(by_name.get("nested_pointer_error")).get("evidence"))
            if (not _at_least(pointer.get("samples"), 6) or not _number(pointer.get("normalized_maximum")) or
                    pointer["normalized_maximum"] >= 0.0001):
                problems.append("nested pointer error exceeds contract")
            movement = _dict(_dict(by_name.get("play_through_nested_viewport")).get("evidence"))
            state = _dict(movement.get("state")); round_state = _dict(state.get("round"))
            start, points = movement.get("start"), _array(movement.get("points"))
            moved = (_vector(start, 2) and any(_vector(point, 2) and point[1] < start[1] - 0.01 for point in points))
            if (round_state.get("phaseSource") != "game-ui" or round_state.get("status") != "playing" or not moved):
                problems.append("nested viewport play-through lacks progressing game-ui evidence")
            paused = _dict(_dict(by_name.get("switch_releases_and_pauses")).get("evidence"))
            if _dict(paused.get("round")).get("status") != "paused" or paused.get("paused") is not True:
                problems.append("switching did not prove release-to-pause state")
            live = _dict(_dict(by_name.get("live_after_recorded")).get("evidence"))
            if live.get("ready") is not True or live.get("offline") is not True or _dict(live.get("round")).get("status") != "ready":
                problems.append("live source after recorded source is incomplete")
            transport = _dict(body.get("transport"))
            if (transport.get("write_error") is not False or transport.get("unsent") != 0 or
                    not _at_least(transport.get("writes"), 1) or not _at_least(transport.get("received_bytes"), 1) or
                    not _at_least(transport.get("highwater"), 1)):
                problems.append("transport did not drain without write errors")
            expected_images = {"room.png", "wide-camera.png", "desk-portrait.png", "tracked.png", "live-setup.png",
                               "live-input.png", "camera-main.png", "camera-call.png", "cast.png", "portrait.png"}
            images = _array(body.get("images"))
            image_paths = [_dict(row).get("path") for row in images]
            if (len(images) != 10 or not all(isinstance(path, str) for path in image_paths) or
                    set(image_paths) != expected_images):
                problems.append("switching image evidence is incomplete")
            if any(not isinstance(row, dict) or not all(isinstance(row.get(k), str) and row[k] for k in ("primary", "source", "view", "artist")) for row in images):
                problems.append("switching image metadata is incomplete")
        else:
            _count(body.get("checks"), expected[1], "checks", problems, exact=expected[1])
        if not isinstance(body.get("images"), list) or not body["images"]: problems.append("image evidence is missing")
        if kind == "switching":
            if not isinstance(body.get("modes"), list) or not isinstance(body.get("interaction"), list):
                problems.append("switching playback summary arrays are missing")
    elif kind == "direction":
        _schema(body, "wc-director-exchange/1", problems); _clean_errors(body, "failures", problems); _passed(body, problems)
        checks = _array(body.get("checks")); _count(checks, 8, "checks", problems)
        if any(not isinstance(row, dict) or row.get("passed") is not True for row in checks): problems.append("every exchange check must pass")
    elif kind == "relay":
        _schema(body, "wc-camera-relay/1", problems)
        _clean_errors(body,"failures",problems)
        _passed(body,problems)
        checks = _array(body.get("checks"))
        _count(checks,14,"relay checks",problems,exact=14)
        _count(body.get("images"),3,"camera views",problems,exact=3)
        if any(_dict(row).get("passed") is not True for row in checks):
            problems.append("camera view failed")
        for name in ("room","screen","primary","monitor","return"):
            rows=[_dict(row) for row in checks if _dict(row).get("name")==name+"_moving"]
            data = _dict(rows[0].get("evidence")) if len(rows)==1 else {}
            size = _array(data.get("size"))
            if (len(size)!=2 or not all(_at_least(n,1) for n in size)
                    or size[0]*9!=size[1]*16 or not _at_least(data.get("changed"),17)):
                problems.append(name+" has no relay motion")
    elif kind == "support":
        _schema(body, "wc-plinth-samples/1", problems)
        _clean_errors(body, "errors", problems)
        ensemble = _dict(body.get("actors"))
        if set(ensemble) != set(CATALOG) or body.get("samples") != 2880 or body.get("tolerance_mm") != 1:
            problems.append("plinth test requires 15 full loops and the 1 mm tolerance")
        for name in CATALOG:
            row = _dict(ensemble.get(name))
            if not _at_least(row.get("vertices"), 1) or row.get("frames") != 192:
                problems.append(name + " missing samples")
            for field in ("floor", "seat"):
                if field == "seat" and name in ("owl","eagle"):
                    if row.get("seat_mm") != 0: problems.append("raptors have no seats")
                    continue
                limits = _array(row.get(field))
                ref = row.get(field+"_mm")
                worst = row.get(field+"_error")
                if (len(limits) != 2 or not _at_least(ref, 0) or not _at_least(worst, 0)
                    or not all(_at_least(x, -1) for x in limits) or limits[0] > limits[1]
                    or worst > 1 or not abs(worst-max(abs(value-ref) for value in limits)) < .0001):
                    problems.append("invalid contact " + name + " " + field)
    elif kind in ("scouting", "gallery"):
        scouting = kind == "scouting"
        _schema(body, "wc-interactive-panorama/1" if scouting else "wc-cast-gallery/1", problems)
        _clean_errors(body, "failures", problems)
        _passed(body, problems)
        checks = _array(body.get("checks"))
        names = [_dict(c).get("name") for c in checks]
        expected = 43 if scouting else 26
        if (len(checks) != expected or any(_dict(c).get("passed") is not True for c in checks)
                or not all(isinstance(name,str) and name for name in names) or len(set(names)) != expected):
            problems.append("interactive checks incomplete")
        _count(body.get("images"), 5 if scouting else 31, "images", problems)
        cast = _dict(body.get("rooms" if scouting else "cast"))
        if set(cast) != set(CATALOG): problems.append("incomplete cast")
        if scouting:
            if body.get("lite") is not (job=="scout-lite"): problems.append("wrong sky detail")
            if (not all(isinstance(h,str) and len(h)==64 and all(c in "0123456789abcdef" for c in h)
                        for h in cast.values()) or len(set(cast.values())) != 15):
                problems.append("15 unique rendered readbacks required")
            if any(who+key not in names for who in CATALOG for key in ("_image","_back")):
                problems.append("missing room view")
        else:
            for who in CATALOG:
                row = _dict(cast.get(who))
                if not all(_at_least(row.get(k),lo) for k,lo in (("joints",1),("zoom",801),("profile",501),("rear",501))):
                    problems.append(who + " rotation evidence")
    elif kind == "phones":
        _schema(body, "wc-projected-phone/1", problems)
        _clean_errors(body, "failures", problems)
        _passed(body, problems)
        _count(body.get("checks"),22,"checks",problems,exact=22)
        _count(body.get("images"),5,"images",problems,exact=5)
        if any(_dict(r).get("passed") is not True for r in _array(body.get("checks"))):
            problems.append("phone check failed")
    elif kind == "overlays":
        expected_top = {"schema", "fixture", "godot", "renderer", "adapter", "window", "cases",
                        "matrix_rows", "crop_samples", "gpu_patches", "revocation", "failures", "success"}
        if set(body) != expected_top:
            problems.append("top-level overlay fields do not match wc-overlay-qa/2 schema")
        _schema(body, "wc-overlay-qa/2", problems)
        if body.get("fixture") != "synthetic-linear-alpha-r2": problems.append("unexpected overlay fixture")
        for key in ("godot", "renderer", "adapter"):
            if not isinstance(body.get(key), str) or not body[key]: problems.append(key + " identity is missing")
        if body.get("window") != [512, 320]: problems.append("overlay window must be 512 by 320")
        _passed(body, problems, "success")
        _clean_errors(body, "failures", problems)

        case_names = ("source_aspect_opacity_state_matrix", "crop_precision",
                      "independent_preview_output_and_revoke", "age_expiry_recorded_disconnect_and_unknown")
        cases = _array(body.get("cases"))
        _count(cases, 4, "cases", problems, exact=4)
        if [_dict(row).get("name") for row in cases] != list(case_names):
            problems.append("overlay case summaries are incomplete or out of order")
        if any(_dict(row).get("result") != "pass" for row in cases):
            problems.append("an overlay case summary failed")
        if len(cases) == 4:
            first, crop_case, revoke_case, age_case = [_dict(row) for row in cases]
            if (first.get("checks") != 144 or first.get("expected_checks") != 144 or
                    first.get("scope") != "preview" or
                    first.get("source_ids") != ["mock-card", "studio-browser", "camera-two", "recorded-r1"] or
                    first.get("aspect_ratios") != ["landscape-16x9", "landscape-4x3", "portrait-9x16"] or
                    first.get("opacities") != [0.0, 0.5, 1.0] or
                    first.get("states") != ["current", "recorded", "stale", "disconnected"]):
                problems.append("matrix summary does not declare its full 144-case contract")
            if (crop_case.get("checks") != 24 or crop_case.get("samples_per_case") != 4 or
                    crop_case.get("aspect_ratios") != ["landscape-16x9", "landscape-4x3", "portrait-9x16"] or
                    crop_case.get("fit_modes") != ["contain", "cover"]):
                problems.append("crop summary does not declare its 24-sample contract")
            if revoke_case.get("preview_revoke_clears") is not True or revoke_case.get("output_revoke_clears") is not True:
                problems.append("revocation summary is incomplete")
            if age_case.get("threshold_seconds") != 5.0:
                problems.append("age/expiry summary is incomplete")

        source_ids = {"mock-card", "studio-browser", "camera-two", "recorded-r1"}
        aspects = {"landscape-16x9", "landscape-4x3", "portrait-9x16"}
        states = {"current", "recorded", "stale", "disconnected"}
        matrix = _array(body.get("matrix_rows"))
        _count(matrix, 144, "matrix_rows", problems, exact=144)
        tuples = set()
        required_matrix = {"source_id", "aspect", "dimensions", "opacity", "state", "scope", "expected_state",
                           "actual_state", "visible", "texture_bound", "alpha", "content_rect", "crop_rect", "pass"}
        for row in matrix:
            if not isinstance(row, dict) or set(row) != required_matrix:
                problems.append("matrix row does not match its strict schema")
                continue
            source, aspect, opacity, state = row["source_id"], row["aspect"], row["opacity"], row["state"]
            key = (source, aspect, opacity, state)
            valid_tuple = (isinstance(source, str) and source in source_ids and
                           isinstance(aspect, str) and aspect in aspects and
                           _number(opacity) and opacity in (0.0, 0.5, 1.0) and
                           isinstance(state, str) and state in states)
            if not valid_tuple:
                problems.append("matrix row uses an unsupported tuple")
                continue
            if key in tuples: problems.append("matrix tuple is duplicated")
            tuples.add(key)
            if row["scope"] != "preview": problems.append("matrix scope must be preview")
            visible = state in ("current", "recorded") and opacity > 0
            expected_state = ("off" if opacity == 0 and state in ("current", "recorded") else state)
            if row["expected_state"] != expected_state or row["actual_state"] != expected_state:
                problems.append("matrix state does not match its requested source state")
            if row["visible"] is not visible or row["texture_bound"] is not visible:
                problems.append("matrix visibility or texture binding is inconsistent")
            expected_alpha = opacity if visible else 0.0
            if not _number(row["alpha"]) or abs(row["alpha"] - expected_alpha) > 1e-6:
                problems.append("matrix alpha is inconsistent")
            if row["pass"] is not True: problems.append("matrix row failed")
            if not _vector(row["dimensions"], 2, integer=True) or min(row["dimensions"]) < 1:
                problems.append("matrix dimensions are invalid")
            for rect_key in ("content_rect", "crop_rect"):
                rect = row[rect_key]
                max_x, max_y = (512.0, 320.0) if rect_key == "content_rect" else (1.0, 1.0)
                if not _vector(rect, 4) or rect[2] < 0 or rect[3] < 0 or rect[0] < 0 or rect[1] < 0 or rect[0] + rect[2] > max_x + 1e-5 or rect[1] + rect[3] > max_y + 1e-5:
                    problems.append("matrix " + rect_key + " is outside its bounds")
        expected_tuples = {(s, a, o, state) for s in source_ids for a in aspects
                           for o in (0.0, 0.5, 1.0) for state in states}
        if tuples != expected_tuples: problems.append("matrix tuple coverage is incomplete")

        crop = _array(body.get("crop_samples"))
        _count(crop, 24, "crop_samples", problems, exact=24)
        crop_tuples = set()
        for row in crop:
            if not isinstance(row, dict):
                problems.append("crop row must be an object"); continue
            required = {"aspect", "fit", "corner_index", "sample_uv", "expected_uv", "error_source_pixels", "tolerance_px", "pass"}
            if not required.issubset(row): problems.append("crop row is incomplete")
            aspect, fit, corner = row.get("aspect"), row.get("fit"), row.get("corner_index")
            valid_crop_tuple = (isinstance(aspect, str) and aspect in aspects and fit in ("contain", "cover") and
                                isinstance(corner, int) and not isinstance(corner, bool) and corner in range(4))
            if not valid_crop_tuple:
                problems.append("crop row has unsupported coordinates")
            else:
                crop_key = (aspect, fit, corner)
                if crop_key in crop_tuples: problems.append("crop sample is duplicated")
                crop_tuples.add(crop_key)
            for vector_key in ("sample_uv", "expected_uv"):
                vec = row.get(vector_key)
                if not _vector(vec, 2) or any(v < 0 or v > 1 for v in vec): problems.append(vector_key + " is invalid")
            err = row.get("error_source_pixels")
            if not _vector(err, 2) or any(v < 0 or v > 1 for v in err): problems.append("crop error must be within one source pixel")
            if row.get("tolerance_px") != 1.0 or row.get("pass") is not True: problems.append("crop sample failed or has wrong tolerance")
        if len(crop_tuples) != 24: problems.append("crop samples do not cover every aspect, fit, and corner")

        patch_names = {"opacity_0", "opacity_50", "opacity_75", "opacity_100", "premultiplied_alpha_50", "transparent_source_alpha_0"}
        patches = _array(body.get("gpu_patches"))
        _count(patches, 6, "gpu_patches", problems, exact=6)
        seen_patches = set()
        for row in patches:
            if not isinstance(row, dict):
                problems.append("GPU patch row must be an object"); continue
            required = {"name", "opacity", "source_alpha", "premultiplied", "effective_alpha", "pixel", "expected_display_srgb", "raw_readback", "absolute_error", "tolerance", "pass"}
            if not required.issubset(row): problems.append("GPU patch row is incomplete")
            name = row.get("name")
            if not isinstance(name, str) or name not in patch_names or name in seen_patches:
                problems.append("GPU patch name is unknown or duplicated")
            else:
                seen_patches.add(name)
            for key in ("opacity", "source_alpha", "effective_alpha"):
                if not _number(row.get(key)) or not 0 <= row[key] <= 1: problems.append("GPU patch " + key + " is invalid")
            if not isinstance(row.get("premultiplied"), bool): problems.append("GPU patch premultiplied flag is invalid")
            if not _vector(row.get("pixel"), 2, integer=True): problems.append("GPU patch pixel is invalid")
            for key in ("expected_display_srgb", "raw_readback"):
                if not _vector(row.get(key), 4): problems.append("GPU patch " + key + " is invalid")
            err, tolerance = row.get("absolute_error"), row.get("tolerance")
            if not _vector(err, 3) or any(v < 0 for v in err) or tolerance != 1.0 / 255.0 or any(v > tolerance for v in err):
                problems.append("GPU patch exceeds its 1/255 channel tolerance")
            if row.get("pass") is not True: problems.append("GPU patch failed")
        if seen_patches != patch_names: problems.append("GPU patch coverage is incomplete")

        revocation = _dict(body.get("revocation"))
        if set(revocation) != {"checks", "expected_scopes", "changed_pixels_max", "pass"}:
            problems.append("revocation object does not match schema")
        changed_max = revocation.get("changed_pixels_max")
        if (revocation.get("expected_scopes") != ["preview", "output"] or
                not isinstance(changed_max, int) or isinstance(changed_max, bool) or changed_max != 0 or
                revocation.get("pass") is not True):
            problems.append("revocation summary failed")
        checks = _array(revocation.get("checks"))
        _count(checks, 2, "revocation checks", problems, exact=2)
        scopes = [_dict(row).get("scope") for row in checks]
        if len(scopes) != 2 or not all(isinstance(scope, str) for scope in scopes) or set(scopes) != {"preview", "output"}:
            problems.append("revocation must check preview and output exactly once")
        for row in checks:
            if not isinstance(row, dict):
                problems.append("revocation check must be an object"); continue
            required = {"scope", "source_id", "sequence", "pixel_tolerance", "center_before_srgb", "center_background_srgb", "center_after_srgb", "source_visible_delta", "changed_pixels_after_revoke", "total_pixels", "texture_detached", "hidden_after_revoke", "pass"}
            if not required.issubset(row): problems.append("revocation check is incomplete")
            if row.get("scope") not in ("preview", "output") or row.get("source_id") not in ("studio-browser", "camera-two"):
                problems.append("revocation source or scope is unsupported")
            if row.get("sequence") != ["grant", "source-frame-readback", "revoke", "next-frame-readback"]:
                problems.append("revocation sequence is incomplete")
            changed = row.get("changed_pixels_after_revoke")
            if (row.get("pixel_tolerance") != 1.0 / 255.0 or
                    not isinstance(changed, int) or isinstance(changed, bool) or changed != 0):
                problems.append("revocation pixel tolerance or changed-pixel count failed")
            total_pixels = row.get("total_pixels")
            if (not isinstance(total_pixels, int) or isinstance(total_pixels, bool) or total_pixels != 512 * 320 or
                    row.get("texture_detached") is not True or row.get("hidden_after_revoke") is not True or row.get("pass") is not True):
                problems.append("revocation did not detach and hide the revoked scope")
            if not _number(row.get("source_visible_delta")) or row["source_visible_delta"] <= 0:
                problems.append("revocation has no visible source-frame evidence")
            for key in ("center_before_srgb", "center_background_srgb", "center_after_srgb"):
                if not _vector(row.get(key), 4) or any(v < 0 or v > 1 for v in row[key]):
                    problems.append("revocation " + key + " is invalid")
            if _vector(row.get("center_background_srgb"), 4) and _vector(row.get("center_after_srgb"), 4):
                if any(abs(a - b) > 1.0 / 255.0 for a, b in zip(row["center_background_srgb"], row["center_after_srgb"])):
                    problems.append("revoked readback differs from background")
    elif kind == "portrait":
        _schema(body, "wc-studio-portrait/1", problems); _clean_errors(body, "errors", problems)
        actors = _dict(body.get("actors"))
        if set(actors) != set(PORTRAIT_CAST): problems.append("portrait report must cover all 12 supported actors")
        for actor, row in actors.items():
            if job != "portrait-math" and len(_array(_dict(row).get("stills"))) != 4:
                problems.append(str(actor) + " must have four stills")
            if job == "portrait-math" and not _dict(row).get("motion"):
                problems.append(str(actor) + " must include motion evidence")
    elif kind == "turntable":
        _schema(body, "wc-silhouette-angles/1", problems); _clean_errors(body, "errors", problems)
        entries = _array(body.get("entries")); _count(entries, 15, "entries", problems, exact=15)
        if any(not isinstance(row, dict) or row.get("rendered") != 16 or row.get("distinct") != 16 for row in entries):
            problems.append("each actor needs sixteen distinct rendered views")
    elif kind == "survey":
        _schema(body, "wc-studio-survey/1", problems); _clean_errors(body, "errors", problems)
        sets = _array(body.get("sets")); _count(sets, 15, "sets", problems, exact=15)
        views = 2 if job in ("standard", "low") else 12
        if any(not isinstance(row, dict) or len(_array(row.get("shots"))) != views for row in sets):
            problems.append("each actor needs %d requested view samples" % views)
    elif kind == "passport":
        _schema(body, "wc-studio-playback-qa/1", problems); _clean_errors(body, "failures", problems); _passed(body, problems)
        _count(body.get("checks"), 7, "checks", problems, exact=7)
        _count(body.get("interaction"), 3, "interaction", problems)
    elif kind == "tracking":
        _schema(body, "wc-studio-tracking/1", problems); _clean_errors(body, "failures", problems); _passed(body, problems)
        _count(body.get("points"), 16, "points", problems)
        if not isinstance(body.get("measurements"), list) or len(body["measurements"]) != 8: problems.append("tracking measurement columns are incomplete")
    elif kind == "playback":
        _schema(body, "wc-studio-playback-qa/1", problems); _clean_errors(body, "failures", problems); _passed(body, problems)
        checks = _array(body.get("checks")); _count(checks, 1, "checks", problems)
        if body.get("total_checks") != len(checks) or any(not isinstance(row, dict) or row.get("passed") is not True for row in checks):
            problems.append("total_checks and passing check rows are required")
        modes = _array(body.get("modes")); _count(modes, 8, "modes", problems, exact=8)
        if len(_array(body.get("interaction"))) < 1: problems.append("interaction evidence is missing")
    elif kind == "observer":
        _clean_errors(body, "failures", problems)
        modes = _array(body.get("modes")); _count(modes, 8, "modes", problems, exact=8)
        if any(not isinstance(row, dict) or not _at_least(row.get("packets"), 1) or
               not _at_least(row.get("video"), 1) or len(_array(row.get("samples"))) < 2 for row in modes):
            problems.append("each observer mode needs packet, video, and sample evidence")
    elif kind == "frame_times":
        if body.get("schema") != "wc-frame-times/1": _schema(body, "wc-frame-times/1", problems)
        _clean_errors(body, "errors", problems)
        cases = _array(body.get("cases")); _count(cases, 5, "cases", problems, exact=5)
        if not _at_least(body.get("duration_seconds_per_case"), 120):
            problems.append("duration_seconds_per_case must be at least 120")
        for row in cases:
            if not isinstance(row, dict) or not _at_least(row.get("sample_count"), 1) or not row.get("csv"):
                problems.append("each timing case needs samples and a CSV reference")
    else:
        problems.append("unknown QA job: " + str(job))
    return problems
