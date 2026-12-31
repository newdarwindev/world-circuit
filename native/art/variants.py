"""Regenerate the two S3-only portrait LOD chains from reviewed Blender exports.

Run via native/tools/blender_job.py after staging the full-detail GLB(s)
under project/assets/variants/cast. Leaves every R1 room model alone.
"""
import importlib.util
import json
from pathlib import Path
import sys

BASE = Path(__file__).resolve().parents[1]
VARIANT = BASE / "project/assets/variants"
SOURCES = {"frog": "tree_frog", "owl": "naturalist"}


def main(names):
    spec = importlib.util.spec_from_file_location("reducer", BASE / "tools/lod/build.py")
    reducer = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(reducer)
    reducer.CAST = VARIANT / "cast"
    reducer.OUTS = {level: VARIANT / ("lod%d" % level) for level in (1, 2)}
    for name in names:
        if name not in SOURCES:
            raise ValueError("Use frog and/or owl")
        folder = BASE / "art" / SOURCES[name]
        source = reducer.CAST / (name + ".glb")
        doc, _ = reducer.read_glb(source)
        reference, _ = reducer.read_glb(BASE / "project/cast" / source.name)
        def joint_names(g):
            skin, = g["skins"]
            return [g["nodes"][j]["name"] for j in skin["joints"]]
        if joint_names(doc) != joint_names(reference):
            raise ValueError(name + " has a changed skeleton order")
        reducer.REPORT = folder / "levels.json"
        sys.argv = ["variants.py", "--", name]
        reducer.main()
        data = json.loads(reducer.REPORT.read_bytes())["entries"][name]
        full = data["source"]
        clip, = full["animations"]
        if (data["source_sha256"] != reducer.sha256(source) or clip["name"] != "Take"
                or abs(clip["duration_seconds"] - 8) > .00001):
            raise ValueError("Unexpected take or changed file")
        result = dict(sha256=data["source_sha256"], bytes=source.stat().st_size,
                      triangles=full["geometry"]["triangles"], joint_names=joint_names(doc),
                      joints=len(joint_names(doc)), animation="Take", seconds=8,
                      authoring_sha256=reducer.sha256(folder / "build.py"))
        (folder / "portrait-export.json").write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    main(args or list(SOURCES))
