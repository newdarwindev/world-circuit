#!/usr/bin/env python3
"""Create a compact, path-free release summary from the full Take audit."""

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any, Dict, List


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def actor_names(actor: Dict[str, Any], indices: List[int]) -> List[str]:
    bones = actor.get("bones", [])
    return [bones[index]["name"] for index in indices if 0 <= index < len(bones)]


def compact_actor(actor: Dict[str, Any], glb_dir: Path) -> Dict[str, Any]:
    actor_id = actor["actor"]
    evidence = actor.get("eye_evidence", {})
    desk = actor.get("desk_contact", {})
    eye_bone_candidates = evidence.get("candidate_bones", {})
    desk_bone_candidates = desk.get("candidate_bones", {})
    closure = actor.get("closure_0_vs_192", {})
    repeatability = actor.get("repeatability", {})
    seam = closure.get("cyclic_jump_191_to_0", {})
    source_path = glb_dir / (actor_id + ".glb")
    if not source_path.is_file():
        raise FileNotFoundError("missing source GLB for actor " + actor_id)
    tolerance = {
        "position_m": repeatability.get("position_tolerance_m"),
        "angle_degrees": repeatability.get("angle_tolerance_degrees"),
        "scale": repeatability.get("scale_tolerance"),
    }
    cyclic = seam.get("delta", {})
    interior = closure.get("max_interior_step", {})
    return {
        "actor": actor_id,
        "source_glb_sha256": sha256_file(source_path),
        "status": actor.get("status"),
        "take": actor.get("take"),
        "duration_seconds": actor.get("duration_seconds"),
        "rig": {"bone_count": actor.get("bone_count"), "track_count": len(actor.get("tracks", []))},
        "sampling": actor.get("samples"),
        "closure_0_vs_unwrapped_192": {
            "local_delta": closure.get("local"),
            "global_delta": closure.get("global"),
            "within_studio_tolerances": closure.get("pass_at_studio_tolerances"),
            "endpoint_digest_equal": closure.get("frame_0_equals_frame_192_digest"),
            "source_frame_191_to_192": closure.get("source_frame_191_vs_192"),
        },
        "loop_seam": {
            "cyclic_frame_191_to_0": cyclic,
            "top_bone_rotation_deltas": seam.get("top_bone_rotation_deltas", []),
            "neighbor_frame_0_to_1": closure.get("neighbor_step_0_to_1"),
            "neighbor_frame_190_to_191": closure.get("neighbor_step_190_to_191"),
            "max_interior_adjacent_step": interior,
            "cyclic_rotation_exceeds_max_interior": float(cyclic.get("angle_degrees", 0.0)) > float(interior.get("angle_degrees", 0.0)),
        },
        "repeatability": {
            "pass": repeatability.get("pass"),
            "tolerances": tolerance,
            "passes": repeatability.get("passes"),
            "all_sequence_digests_equal": repeatability.get("all_sequence_digests_equal"),
        },
        "eye_evidence": {
            "blink": evidence.get("blink", "UNKNOWN"),
            "gaze": evidence.get("gaze", "UNKNOWN"),
            "candidate_lid_bones": actor_names(actor, eye_bone_candidates.get("eyelid", [])),
            "candidate_eye_bones": [row.get("name") for row in evidence.get("eye_joint_motion", [])],
            "lid_joint_motion": evidence.get("eyelid_joint_motion", []),
            "eye_joint_motion": evidence.get("eye_joint_motion", []),
            "track_counts": {key: len(value) for key, value in evidence.get("take_tracks", {}).items()},
        },
        "desk_contact": {
            "status": desk.get("status", "UNKNOWN"),
            "candidate_bones": {
                key: actor_names(actor, desk_bone_candidates.get(key, []))
                for key in ("hand", "wrist", "finger")
            },
            "candidate_track_counts": {key: len(value) for key, value in desk.get("candidate_tracks", {}).items()},
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", required=True, type=Path, help="full motion-audit.json")
    parser.add_argument("--glb-dir", required=True, type=Path, help="directory containing actor GLBs")
    parser.add_argument("--out", required=True, type=Path, help="compact JSON output file")
    args = parser.parse_args()
    raw = args.report.read_bytes()
    report = json.loads(raw.decode("utf-8"))
    actors = [compact_actor(row, args.glb_dir) for row in report.get("actors", [])]
    result = {
        "schema": "wc-take-motion-evidence/1",
        "raw_report_sha256": hashlib.sha256(raw).hexdigest(),
        "engine": report.get("engine"),
        "renderer": report.get("renderer"),
        "actors_expected": report.get("actors_expected"),
        "actors_sampled": report.get("actors_sampled"),
        "audit_passed": report.get("passed"),
        "failures": report.get("failures", []),
        "actors": actors,
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, sort_keys=True, separators=(",", ":")) + "\n", encoding="utf-8")
    print(json.dumps({"schema": result["schema"], "actors": len(actors), "audit_passed": result["audit_passed"],
                      "raw_report_sha256": result["raw_report_sha256"], "summary_bytes": args.out.stat().st_size}, sort_keys=True))
    return 0 if result["audit_passed"] and len(actors) == result["actors_expected"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
