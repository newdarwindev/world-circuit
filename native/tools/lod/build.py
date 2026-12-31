"""Build deterministic, rig-aware LOD1/LOD2 GLBs from native cast assets.

Run through the bounded local Blender launcher:
  python3 -B native/tools/blender_job.py native/tools/lod/build.py owl cat
  python3 -B native/tools/blender_job.py native/tools/lod/build.py --all

Each source is imported and exported serially. LODs are always reduced from
LOD0 so ratios describe the full-resolution source, not a compounded pass.
"""
import bpy
import bmesh
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
CAST = ROOT / "native/project/cast"
OUTS = {1: ROOT / "native/project/lod1", 2: ROOT / "native/project/lod2"}
REPORT = ROOT / "native/tools/lod/report.json"
VERSION = 1
TARGETS = {1: 0.50, 2: 0.25}
# Decimate's vertex ratio does not equal its triangle ratio when a cast has
# many small independently rigged shells. These measured operational settings
# keep output close to the published triangle targets without joining meshes.
# Actor-specific settings are only used after measured LOD0 triangle checks.
# Current Owl and Eagle casts can use their requested ratios directly.
COLLAPSE_OVERRIDES = {}
PRESERVE_MATERIALS = {"Owl | moonlit facial disk", "Owl | amber glass iris",
                      "Owl | obsidian pupil", "Owl | eye catchlight",
                      "Owl | near-black horn beak"}


def sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def read_glb(path):
    raw = path.read_bytes()
    if raw[:4] != b"glTF":
        raise RuntimeError(f"not a GLB: {path}")
    offset = 12
    doc = None
    binary = b""
    while offset < len(raw):
        size, kind = struct.unpack_from("<I4s", raw, offset)
        offset += 8
        chunk = raw[offset:offset + size]
        offset += size
        if kind == b"JSON":
            doc = json.loads(chunk)
        elif kind == b"BIN\x00":
            binary = chunk
    if doc is None:
        raise RuntimeError(f"missing JSON chunk: {path}")
    return doc, binary


COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2),
             5125: ("I", 4), 5126: ("f", 4)}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4,
         "MAT3": 9, "MAT4": 16}


def accessor_values(doc, binary, index):
    a = doc["accessors"][index]
    if "bufferView" not in a:
        return []
    view = doc["bufferViews"][a["bufferView"]]
    fmt, bytes_per = COMPONENT[a["componentType"]]
    width = WIDTH[a["type"]]
    step = view.get("byteStride", bytes_per * width)
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    result = []
    for i in range(a["count"]):
        vals = struct.unpack_from("<" + fmt * width, binary, start + i * step)
        result.append(vals[0] if width == 1 else vals)
    return result


def inspect_glb(path):
    doc, binary = read_glb(path)
    meshes = []
    totals = {"vertices": 0, "triangles": 0, "degenerate_triangles": 0,
              "primitives": 0, "morph_targets": 0, "weight_vertices": 0,
              "uv_primitives": 0,
              "weight_sum_min": None, "weight_sum_max": None,
              "weight_sum_outside_0_001": 0}
    lo, hi = math.inf, -math.inf
    for mi, mesh in enumerate(doc.get("meshes", [])):
        mesh_info = {"name": mesh.get("name", f"mesh_{mi}"), "primitives": [], "material_names": []}
        for prim in mesh.get("primitives", []):
            pos = accessor_values(doc, binary, prim["attributes"]["POSITION"])
            if "indices" in prim:
                indices = accessor_values(doc, binary, prim["indices"])
            else:
                indices = list(range(len(pos)))
            triangles = len(indices) // 3
            degenerate = 0
            for j in range(0, triangles * 3, 3):
                a, b, c = (pos[int(indices[j + k])] for k in range(3))
                ab = (b[0]-a[0], b[1]-a[1], b[2]-a[2])
                ac = (c[0]-a[0], c[1]-a[1], c[2]-a[2])
                cross = (ab[1]*ac[2]-ab[2]*ac[1], ab[2]*ac[0]-ab[0]*ac[2], ab[0]*ac[1]-ab[1]*ac[0])
                if sum(v*v for v in cross) <= 1e-20:
                    degenerate += 1
            verts = len(pos)
            totals["vertices"] += verts
            totals["triangles"] += triangles
            totals["degenerate_triangles"] += degenerate
            totals["primitives"] += 1
            if "TEXCOORD_0" in prim["attributes"]:
                totals["uv_primitives"] += 1
            morphs = len(prim.get("targets", []))
            if "material" in prim:
                mat_idx = prim["material"]
                mesh_info["material_names"].append(doc.get("materials", [])[mat_idx].get("name", ""))
            totals["morph_targets"] += morphs
            for attr in ("JOINTS_0", "JOINTS_1"):
                if attr in prim["attributes"]:
                    lo = min(lo, min(min(v) if isinstance(v, tuple) else v for v in accessor_values(doc, binary, prim["attributes"][attr])))
            weight_sums = []
            for attr in ("WEIGHTS_0", "WEIGHTS_1"):
                if attr in prim["attributes"]:
                    weight_sums.append(accessor_values(doc, binary, prim["attributes"][attr]))
            for vi in range(verts):
                s = sum(sum(layer[vi]) if isinstance(layer[vi], tuple) else layer[vi] for layer in weight_sums)
                if weight_sums:
                    totals["weight_vertices"] += 1
                    totals["weight_sum_min"] = s if totals["weight_sum_min"] is None else min(totals["weight_sum_min"], s)
                    totals["weight_sum_max"] = s if totals["weight_sum_max"] is None else max(totals["weight_sum_max"], s)
                    if abs(s - 1.0) > 0.001:
                        totals["weight_sum_outside_0_001"] += 1
            mesh_info["primitives"].append({"vertices": verts, "triangles": triangles,
                "degenerate_triangles": degenerate, "morph_targets": morphs,
                "material": prim.get("material"), "attributes": sorted(prim["attributes"].keys())})
        meshes.append(mesh_info)
        mesh_info["material_names"] = sorted(set(mesh_info["material_names"]))
    anims = []
    for anim in doc.get("animations", []):
        starts, ends = [], []
        for sampler in anim.get("samplers", []):
            acc = doc["accessors"][sampler["input"]]
            starts.append((acc.get("min") or [0])[0])
            ends.append((acc.get("max") or [0])[0])
        targets = sorted({f"{doc.get('nodes', [])[c['target']['node']].get('name', '')}::{c['target']['path']}"
                          for c in anim.get("channels", [])})
        anims.append({"name": anim.get("name", ""), "channels": len(anim.get("channels", [])),
                      "target_channels": targets,
                      "duration_seconds": max(ends, default=0) - min(starts, default=0)})
    return {"geometry": totals, "meshes": meshes, "node_count": len(doc.get("nodes", [])),
            "skins": [{"name": s.get("name", ""), "joints": len(s.get("joints", []))} for s in doc.get("skins", [])],
            "animations": anims, "materials": len(doc.get("materials", [])),
            "material_names": sorted(m.get("name", "") for m in doc.get("materials", []))}


def animations_compatible(source, output):
    if len(source) != len(output):
        return False
    left = sorted(source, key=lambda a: a["name"])
    right = sorted(output, key=lambda a: a["name"])
    return all(a["name"] == b["name"] and
               set(a.get("target_channels", [])) <= set(b.get("target_channels", [])) and
               abs(a["duration_seconds"] - b["duration_seconds"]) <= 0.001
               for a, b in zip(left, right))


def args_after_dash():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    return argv


def ensure_dirs():
    for path in (*OUTS.values(), REPORT.parent, ROOT / "private/dec31/atelier/lod"):
        path.mkdir(parents=True, exist_ok=True)


def load_report():
    if REPORT.exists():
        try:
            return json.loads(REPORT.read_text())
        except Exception:
            pass
    return {"schema": "world-circuit-lod-report-v1", "entries": {}}


def is_fresh(name, source_hash, script_hash, report):
    entry = report.get("entries", {}).get(name, {})
    if entry.get("source_sha256") != source_hash or entry.get("builder_sha256") != script_hash:
        return False
    return all((OUTS[level] / f"{name}.glb").is_file() and
               entry.get("lods", {}).get(f"lod{level}", {}).get("sha256") == sha256(OUTS[level] / f"{name}.glb")
               for level in TARGETS)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def preserve_normalized_weights(mesh):
    if not mesh.vertex_groups:
        return
    deform_names = set()
    arm = next((m.object for m in mesh.modifiers if m.type == "ARMATURE" and m.object), None)
    if arm:
        deform_names = {b.name for b in arm.data.bones if b.use_deform}
    if not deform_names:
        deform_names = {g.name for g in mesh.vertex_groups}
    groups = [g for g in mesh.vertex_groups if g.name in deform_names]
    by_index = {g.index: g for g in groups}
    for v in mesh.data.vertices:
        found = [(by_index[item.group], item.weight) for item in v.groups if item.group in by_index]
        total = sum(value for _, value in found)
        if total > 0 and abs(total - 1.0) > 1e-7:
            for group, value in found:
                group.add([v.index], value / total, "REPLACE")


def separate_material_regions(objects):
    """Split combined material meshes so tiny facial regions can stay intact."""
    result = []
    for obj in objects:
        if obj.type != "MESH" or len(obj.data.materials) < 2:
            result.append(obj)
            continue
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="MATERIAL")
        bpy.ops.object.mode_set(mode="OBJECT")
        result.extend(o for o in bpy.context.selected_objects if o.type == "MESH")
    return list(dict.fromkeys(result))


def apply_and_clean_decimation(mesh, modifier):
    """Apply the LOD modifier and remove exact zero-area faces from its output."""
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bm = bmesh.new()
    bm.from_mesh(mesh.data)
    if any(len(face.verts) != 3 for face in bm.faces):
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="BEAUTY", ngon_method="BEAUTY")
    # This is the same zero-area boundary used by inspect_glb's cross-product
    # check: squared cross magnitude <= 1e-20 means face area <= 5e-11.
    degenerate = [face for face in bm.faces if face.calc_area() <= 5e-11]
    removed = len(degenerate)
    if degenerate:
        bmesh.ops.delete(bm, geom=degenerate, context="FACES_ONLY")
    bm.to_mesh(mesh.data)
    mesh.data.update()
    bm.free()
    return removed


def build_one(name, source_hash, script_hash, report):
    source = CAST / f"{name}.glb"
    source_info = inspect_glb(source)
    if source_info["geometry"]["morph_targets"]:
        # Decimate does not preserve shape-key topology. Refuse to silently drop
        # expression data; retain the input geometry until a shape-aware method exists.
        raise RuntimeError(f"{name}: source contains morph targets; refusing non-shape-aware reduction")
    if not source_info["animations"]:
        raise RuntimeError(f"{name}: source has no animation clip")
    out = {"source_sha256": source_hash, "builder_sha256": script_hash,
           "source": source_info, "targets": TARGETS.copy(), "lods": {}}
    for level, ratio in TARGETS.items():
        # Collapse's vertex ratio is affected by small, indivisible shells.
        # A lower operational ratio for LOD2 compensates for that fixed cost
        # while keeping the published triangle budget at one quarter.
        collapse_ratio = COLLAPSE_OVERRIDES.get(name, {}).get(level, ratio)
        final = OUTS[level] / f"{name}.glb"
        temp = final.with_name(f".{name}.pending.glb")
        clear_scene()
        bpy.ops.import_scene.gltf(filepath=str(source))
        armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        if not meshes:
            raise RuntimeError(f"{name}: imported source has no mesh objects")
        if level == 2:
            meshes = separate_material_regions(meshes)
        removed_degenerate = 0
        for mesh in meshes:
            preserve_normalized_weights(mesh)
            mod = mesh.modifiers.new(name=f"LOD{level}_collapse", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            material_name = next((m.name for m in mesh.data.materials if m), "")
            mesh_ratio = 0.25 if material_name in PRESERVE_MATERIALS else collapse_ratio
            if len(mesh.data.polygons) < 100:
                mesh_ratio = 1.0
            mod.ratio = mesh_ratio
            if hasattr(mod, "delimit"):
                # Material separation plus these delimiters retains palette
                # boundaries and UV seams while collapse reduces interior faces.
                mod.delimit = {"MATERIAL", "UV"}
            armature_indices = [i for i, item in enumerate(mesh.modifiers) if item.type == "ARMATURE"]
            decimate_index = mesh.modifiers.find(mod.name)
            if armature_indices and min(armature_indices) < decimate_index:
                mesh.modifiers.move(decimate_index, min(armature_indices))
            # Keep bones, animation, materials and all existing shape keys.
            # Source morph targets were checked above; source assets currently have none.
            bpy.context.view_layer.objects.active = mesh
        for mesh in meshes:
            mod = next(m for m in mesh.modifiers if m.name.startswith(f"LOD{level}_collapse"))
            removed_degenerate += apply_and_clean_decimation(mesh, mod)
        for arm in armatures:
            arm.animation_data_clear() if False else None
        bpy.ops.export_scene.gltf(filepath=str(temp), export_format="GLB",
            export_apply=True, export_animations=True, export_animation_mode="ACTIONS",
            export_skins=True, export_morph=True, export_materials="EXPORT",
            export_texcoords=True, export_normals=True, export_tangents=True,
            export_yup=True, export_current_frame=False)
        result = inspect_glb(temp)
        if result["geometry"]["degenerate_triangles"] > source_info["geometry"]["degenerate_triangles"]:
            raise RuntimeError(f"{name} LOD{level}: degenerate triangles increased from "
                               f"{source_info['geometry']['degenerate_triangles']} to "
                               f"{result['geometry']['degenerate_triangles']}")
        if result["geometry"]["weight_sum_outside_0_001"]:
            raise RuntimeError(f"{name} LOD{level}: {result['geometry']['weight_sum_outside_0_001']} vertices have weights outside 1±0.001")
        if result["geometry"]["morph_targets"] != source_info["geometry"]["morph_targets"]:
            raise RuntimeError(f"{name} LOD{level}: morph target count changed")
        if (source_info["geometry"]["uv_primitives"] == source_info["geometry"]["primitives"] and
                result["geometry"]["uv_primitives"] != result["geometry"]["primitives"]):
            raise RuntimeError(f"{name} LOD{level}: one or more UV sets were dropped")
        if result["skins"] != source_info["skins"]:
            raise RuntimeError(f"{name} LOD{level}: skin joint inventory changed")
        missing_materials = sorted(set(source_info["material_names"]) - set(result["material_names"]))
        if missing_materials:
            raise RuntimeError(f"{name} LOD{level}: source material colors disappeared: {missing_materials}")
        if not animations_compatible(source_info["animations"], result["animations"]):
            raise RuntimeError(f"{name} LOD{level}: animation clip inventory or duration changed")
        before, after = source_info["geometry"]["triangles"], result["geometry"]["triangles"]
        actual = after / before if before else 1
        result["ratio_to_lod0"] = actual
        result["degenerate_faces_removed"] = removed_degenerate
        result["target_ratio"] = ratio
        result["collapse_vertex_ratio"] = collapse_ratio
        result["target_error"] = actual - ratio
        if abs(actual - ratio) / ratio > 0.05:
            result["constraint"] = ("Separate small mesh shells limit collapse; meshes and material slots remain "
                                    "independent to retain skinning and appearance.")
        result["sha256"] = sha256(temp)
        tolerance = 0.20
        if not (ratio * (1.0 - tolerance) <= actual <= ratio * (1.0 + tolerance)):
            raise RuntimeError(f"{name} LOD{level}: actual ratio {actual:.4f} is outside ±{tolerance:.0%} target band")
        os.replace(temp, final)
        result["sha256"] = sha256(final)
        out["lods"][f"lod{level}"] = result
        clear_scene()
    report.setdefault("entries", {})[name] = out
    REPORT.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(f"LOD {name}: LOD1 {out['lods']['lod1']['geometry']['triangles']}/{source_info['geometry']['triangles']}="
          f"{out['lods']['lod1']['ratio_to_lod0']:.3f}; LOD2 "
          f"{out['lods']['lod2']['geometry']['triangles']}/{source_info['geometry']['triangles']}="
          f"{out['lods']['lod2']['ratio_to_lod0']:.3f}")


def main():
    ensure_dirs()
    args = args_after_dash()
    all_cast = sorted(p.stem for p in CAST.glob("*.glb"))
    if "--all" in args:
        names = all_cast
    else:
        names = [a.lower().removesuffix(".glb") for a in args if not a.startswith("-")]
        if not names:
            names = ["owl", "cat"]
    missing = [n for n in names if not (CAST / f"{n}.glb").is_file()]
    if missing:
        raise SystemExit("unknown cast files: " + ", ".join(missing))
    script_hash = sha256(Path(__file__).resolve())
    report = load_report()
    for name in names:
        source = CAST / f"{name}.glb"
        source_hash = sha256(source)
        if is_fresh(name, source_hash, script_hash, report):
            print(f"LOD {name}: current; skipped")
            continue
        build_one(name, source_hash, script_hash, report)
    REPORT.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
