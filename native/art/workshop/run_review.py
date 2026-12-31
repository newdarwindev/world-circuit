#!/usr/bin/env python3
"""One-command bounded rebuild, offline reopen verification and portable manifest."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
NATIVE = ROOT / "native"
WORKSHOP = NATIVE / "art/workshop"
PRIVATE = ROOT / "private/dec31/atelier/workshop-rc8"
WRAPPER = NATIVE / "tools/blender_job.py"
BUILDER = WORKSHOP / "build_review.py"
VERIFIER = WORKSHOP / "verify_review.py"
ACTORS = "bat bear beetle cat eagle fox frog ganesha leopard lion otter owl panda tiger wolf owl-s3 frog-s3".split()


def blender_job(script, *args):
    cmd = [sys.executable, "-B", str(WRAPPER), str(script), *map(str, args)]
    result = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True, env=os.environ.copy())
    if result.returncode:
        sys.stderr.write(result.stdout)
        sys.stderr.write(result.stderr)
        raise SystemExit(result.returncode)
    return result.stdout + result.stderr


def json_line(output, prefix):
    lines = [line.strip() for line in output.splitlines() if line.lstrip().startswith(prefix)]
    if not lines:
        raise RuntimeError("Blender job did not return expected JSON")
    return json.loads(lines[-1])


def main():
    PRIVATE.mkdir(parents=True, exist_ok=True)
    build_output = blender_job(BUILDER, *ACTORS)
    built = json_line(build_output, "[{")
    if {row["actor"] for row in built} != set(ACTORS):
        raise RuntimeError("builder actor inventory mismatch")
    rows = []
    for actor in ACTORS:
        source = (NATIVE / "project/assets/variants/cast" / (actor[:-3]+".glb") if actor.endswith("-s3")
                  else NATIVE / "project/cast" / (actor + ".glb"))
        blend = PRIVATE / (actor + ".blend")
        proof = PRIVATE / "proofs" / (actor+".png")
        proof.parent.mkdir(exist_ok=True)
        verification = blender_job(VERIFIER, blend, source, proof)
        checked = json_line(verification, "{")
        authored = next(item for item in built if item["actor"] == actor)
        source_sha = hashlib.sha256(source.read_bytes()).hexdigest()
        blend_sha = hashlib.sha256(blend.read_bytes()).hexdigest()
        if (not checked.get("ok") or checked["source_sha256"] != source_sha or
                checked["blend_sha256"] != blend_sha or authored["source_sha256"] != source_sha or
                authored["blend_sha256"] != blend_sha):
            raise RuntimeError("reopen or fingerprint mismatch: " + actor)
        rows.append({
            "actor": actor,
            "source": source.relative_to(ROOT).as_posix(),
            "source_sha256": source_sha,
            "blend": blend.name,
            "proof": "proofs/"+proof.name,
            "proof_sha256": hashlib.sha256(proof.read_bytes()).hexdigest(),
            "screen_ndc": checked["screen_ndc"],
            "blend_sha256": blend_sha,
            "blend_bytes": blend.stat().st_size,
            "rig_count": checked["rigs"],
            "bones": checked["bones"],
            "meshes": checked["meshes"],
            "triangles": checked["triangles"],
            "animation": checked["action"],
            "action_frames": authored["action_frames"],
            "duration_seconds": checked["duration_seconds"],
            "bounds_project_m": authored["bounds_project_m"],
            "stage_seat_top_project_m": authored["stage_seat_top_project_m"],
            "images_packed": checked["images_packed"],
            "default_camera": checked["active_camera"],
            "alternate_camera": "Camera • alternate face review",
            "offline_reopen_verified": checked["ok"],
        })
    manifest = {
        "schema": "wc-workshop-review/1",
        "blender_version": "4.5.8 LTS",
        "source_set": "native/project/cast/*.glb plus native/project/assets/variants/cast/*.glb",
        "count": len(rows),
        "all_valid": all(row["offline_reopen_verified"] for row in rows),
        "proofs": [r["proof"] for r in rows],
        "reviews": rows,
    }
    path = PRIVATE / "manifest.json"
    path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"manifest": path.relative_to(ROOT).as_posix(), "count": len(rows),
                      "all_valid": manifest["all_valid"], "blend_bytes": sum(x["blend_bytes"] for x in rows)}))


if __name__ == "__main__":
    main()
