"""Read-only allowlisted GLB inspection entry point for Blender's Python runtime."""
import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
CAST = ROOT / "native/project/cast"
SELF_TEST = ROOT / "private/dec31/atelier/director/blender-self-test.glb"
ANIMALS = {"ganesha", "owl", "lion", "bear", "cat", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard", "beetle"}


def clear_factory_startup():
    """Remove Blender factory-startup objects and their orphaned data before import."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for scene in bpy.data.scenes:
        scene.world = None
    for blocks in (bpy.data.meshes, bpy.data.curves, bpy.data.cameras, bpy.data.lights,
                   bpy.data.armatures, bpy.data.actions, bpy.data.materials, bpy.data.worlds):
        for block in list(blocks):
            if block.users == 0:
                blocks.remove(block)


def glb_source_meshes(path):
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError("approved asset is not a binary glTF")
    version, total_length = struct.unpack_from("<II", data, 4)
    if version != 2 or total_length != len(data):
        raise ValueError("approved GLB header is invalid")
    offset = 12
    document = None
    while offset + 8 <= len(data):
        length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        if len(chunk) != length:
            raise ValueError("approved GLB chunk is truncated")
        if chunk_type == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
            break
        offset += length
    if not isinstance(document, dict):
        raise ValueError("approved GLB has no JSON scene")
    names = set()
    source_triangles = 0
    meshes = document.get("meshes", [])
    accessors = document.get("accessors", [])
    for node in document.get("nodes", []):
        if "mesh" not in node:
            continue
        mesh_index = node["mesh"]
        if not isinstance(mesh_index, int) or not 0 <= mesh_index < len(meshes):
            raise ValueError("approved GLB references an invalid mesh")
        mesh = meshes[mesh_index]
        names.add(node.get("name") or mesh.get("name") or ("Mesh." + str(mesh_index)))
        if mesh.get("name"):
            names.add(mesh["name"])
        for primitive in mesh.get("primitives", []):
            if primitive.get("mode", 4) != 4:
                raise ValueError("approved cast GLB contains a non-triangle primitive")
            if "indices" in primitive:
                count = accessors[primitive["indices"]]["count"]
            else:
                count = accessors[primitive["attributes"]["POSITION"]]["count"]
            if count % 3:
                raise ValueError("approved GLB primitive has a partial triangle")
            source_triangles += count // 3
    if not names or source_triangles <= 0:
        raise ValueError("approved GLB has no source mesh nodes")
    return names, source_triangles


def matches_source_mesh(name, names):
    return any(name == source or name.startswith(source + ".") for source in names)


def requested_id():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 1 or (args[0] not in ANIMALS and args[0] != "self-test"):
        raise SystemExit("usage: blender_job.py native/director/blender_inspect.py <catalog-animal-id|self-test>")
    return args[0]


def main():
    asset_id = requested_id()
    path = SELF_TEST if asset_id == "self-test" else CAST / (asset_id + ".glb")
    if not path.is_file():
        raise SystemExit("allowlisted GLB not present: " + asset_id)
    source_names, source_triangles = glb_source_meshes(path)
    clear_factory_startup()
    startup_objects_remaining = len(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path), import_pack_images=False)
    all_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    ignored_non_source_meshes = [o.name for o in all_meshes if not matches_source_mesh(o.name, source_names)]
    meshes = [o for o in all_meshes if matches_source_mesh(o.name, source_names)]
    lo = [math.inf, math.inf, math.inf]
    hi = [-math.inf, -math.inf, -math.inf]
    vertices = polygons = triangles = 0
    materials = {}
    mesh_parts = []
    for obj in meshes:
        mesh = obj.data
        mesh.calc_loop_triangles()
        vertices += len(mesh.vertices)
        polygons += len(mesh.polygons)
        triangles += len(mesh.loop_triangles)
        mesh_parts.append({"name":obj.name,"vertices":len(mesh.vertices),"polygons":len(mesh.polygons),
                           "triangles":len(mesh.loop_triangles)})
        for v in mesh.vertices:
            p = obj.matrix_world @ v.co
            for axis in range(3):
                lo[axis] = min(lo[axis], float(p[axis]))
                hi[axis] = max(hi[axis], float(p[axis]))
        for mat in mesh.materials:
            if mat:
                color = list(mat.diffuse_color[:])
                materials[mat.name] = {"base_color_rgba": color, "metallic": float(mat.metallic), "roughness": float(mat.roughness)}
    actions = []
    for action in bpy.data.actions:
        fr = action.frame_range
        actions.append({"name": action.name, "start_frame": float(fr[0]), "end_frame": float(fr[1]),
                        "duration_seconds": float((fr[1] - fr[0]) / bpy.context.scene.render.fps)})
    if not meshes:
        lo = hi = None
    out = {"asset_id": asset_id, "path_class": "private-self-test" if asset_id == "self-test" else "cast-catalog",
           "read_only": True, "startup_objects_before_import":startup_objects_remaining,
           "mesh_objects": len(meshes), "vertices": vertices, "polygons": polygons,
           "triangles": triangles, "source_glb_triangles":source_triangles,
           "matches_source_glb":triangles == source_triangles,
           "ignored_non_source_meshes":ignored_non_source_meshes,
           "mesh_parts":mesh_parts, "bounds_m": {"min": lo, "max": hi}, "animation_actions": actions,
           "materials": [dict(name=k, **v) for k,v in sorted(materials.items())]}
    print(json.dumps(out, sort_keys=True))


main()
