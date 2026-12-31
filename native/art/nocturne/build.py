"""S3 Owl portrait variant, derived from the raptor factory geometry and rig.

Run with python3 -B native/tools/blender_job.py native/art/nocturne/build.py.
All outputs stay under private/dec31/atelier/nocturne.
"""
import importlib.util
import json
import hashlib
import struct
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "private/dec31/atelier/nocturne"
OUT.mkdir(parents=True, exist_ok=True)
SOURCE = ROOT / "native/art/raptors/build.py"
spec = importlib.util.spec_from_file_location("raptor_factory", SOURCE)
factory = importlib.util.module_from_spec(spec)
spec.loader.exec_module(factory)
V = factory.V
Q = factory.Q
pi = factory.pi
sin = factory.sin
cos = factory.cos
TAU = factory.TAU


def material(s, name, color):
    mat = s.palette[name]
    values = factory.rgb(color)
    rgba = (*values, 1.0)
    mat.diffuse_color = rgba
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = rgba


def palette(s):
    # Cool teal structure, pale warm feather planes and less severe outlines.
    for name, color in {
        "walnut": "315d5d", "bark": "24494a", "nutmeg": "4d8075",
        "hazel": "9eafa2", "wheat": "e8deca", "almond": "f4ead7",
        "cream": "eee0c7", "chalk": "faf1e3", "white": "f8efdf",
        "coffee": "594a3c", "black": "344447", "obsidian": "26383a",
        "cinnamon": "c29a69", "down": "ded1bb", "russet": "42766d",
        "golden": "e7a42b", "rind": "b6751d", "honey": "efa92b",
        "butter": "f8d874", "amber": "cf7415", "bronze": "b47c38",
        "gold": "edc26a", "stitch": "f5dfae"
    }.items():
        material(s, name, color)


def soft_eyes(s):
    for side, suffix in [(-1, "L"), (1, "R")]:
        x, z, r = side * .146, 1.491, .079
        eye = "Eye." + suffix
        lid = "Lid." + suffix
        brow = "Brow." + suffix
        # Ivory socket rim and a softly rounded sclera stay inside the face disc.
        s.ellipsoid((x, -.339, z), (r * 1.20, .043, r * 1.15), "almond", "Head", 30, 18)
        s.ellipsoid((x, -.365, z), (r * 1.055, .041, r * 1.03), "chalk", "Head", 30, 18)
        rows = []
        for radius, depth in [(.30, .409), (.48, .409), (.66, .404), (.82, .396), (.93, .387), (.97, .378)]:
            row = []
            for k in range(52):
                a = k * TAU / 52
                row.append(s.vert((x + cos(a) * r * radius, -depth, z + sin(a) * r * radius), eye, (k / 52, radius)))
            rows.append(row)
        def iris_tone(j, k):
            if j < 2: return "rind" if (k // 4) % 3 == 0 else "golden"
            return ["honey", "butter", "golden", "honey", "amber", "butter"][(k + 2 * j) % 6]
        s.lattice(rows, iris_tone, True)
        s.ellipsoid((x, -.418, z + .004), (r * .50, .012, r * .55), "pupil", eye, 32, 16)
        s.ellipsoid((x - r * .27, -.430, z + r * .36), (r * .14, .003, r * .14), "glint", eye, 14, 9)
        s.ellipsoid((x + r * .25, -.429, z - r * .25), (r * .055, .003, r * .055), "glint", eye, 12, 8)
        # A thin, warm lid mesh follows the original articulated Lid bones.
        s.ellipsoid((x, -.432, z), (r * 1.055, .010, r * 1.08), "wheat", lid, 28, 16)
        s.cord([(x + r * cos(j * pi / 20), -.439, z - .92 * r * sin(j * pi / 20)) for j in range(21)], .0028, "coffee", lid, 6)
        # Low feather brows sweep outward rather than converging into a scowl.
        for j in range(7):
            u = j / 6
            start = (side * (.062 + .017 * u), -.399, 1.553 + .007 * sin(u * pi))
            end = (side * (.237 + .032 * u), -.362 + .012 * u, 1.565 + .018 * sin(u * pi))
            s.plume(start, end, .018 - .004 * u, ["chalk", "wheat", "hazel"][j % 3], brow,
                    normal=(side * .28, -1, .16), curve=.010, fine=True, tip=.10)
        # Lower cream edge and small teal flecks connect the eyes to the cheek discs.
        for j in range(3):
            u = j / 2
            s.plume((side * (.072 + .018 * u), -.371, 1.420 + .006 * u),
                    (side * (.174 + .025 * u), -.344, 1.425 + .014 * u), .010,
                    "russet" if j == 1 else "almond", "Head", normal=(side * .3, -1, 0), fine=True)
        s.cord([(x + r * 1.08 * cos(j * pi / 20), -.382, z - r * 1.10 * sin(j * pi / 20) - .006) for j in range(21)], .005, "almond", "Head", 6)
    # Golden three-dimensional beak, attached to the existing Bill joint.
    s.loft([(0, -.354, 1.475, .040, .041), (0, -.382, 1.448, .060, .057),
            (0, -.405, 1.407, .045, .048), (0, -.424, 1.365, .023, .028),
            (0, -.426, 1.333, .002, .004)], "golden", "Bill", sides=24)
    s.loft([(0, -.397, 1.468, .029, .029), (0, -.431, 1.419, .032, .035),
            (0, -.444, 1.374, .012, .017), (0, -.441, 1.352, .001, .002)], "honey", "Bill", sides=18)
    for side in (-1, 1):
        s.ellipsoid((side * .030, -.403, 1.458), (.005, .003, .003), "coffee", "Head", 10, 7)


def inspect(path):
    data = path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    joints = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
    tris = sum(doc["accessors"][p["indices"]]["count"] // 3 for mesh in doc["meshes"] for p in mesh["primitives"])
    animation = doc["animations"][0]
    duration = max(doc["accessors"][sampler["input"]]["max"][0] for sampler in animation["samplers"])
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data), "triangles": tris,
            "joints": len(joints), "joint_names": joints, "animation": animation["name"], "seconds": duration}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = factory.Silversmith("owl")
    factory.stock(s)
    palette(s)
    factory.skeleton(s, True)
    factory.tailoring(s, True)
    factory.wings(s, True)
    factory.mantle(s, True)
    soft_eyes(s)
    model, rig = s.realize()
    factory.animate(rig, True)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    model.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "owl-s3.blend"))
    glb = OUT / "owl-s3.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True,
        export_animations=True, export_animation_mode="SCENE", export_frame_range=True,
        export_force_sampling=True, export_yup=True, export_apply=False, export_materials="EXPORT",
        export_image_format="AUTO", export_cameras=False, export_lights=False)
    report = inspect(glb)
    (OUT / "build-report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("OWL_S3", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
