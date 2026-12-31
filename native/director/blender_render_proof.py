"""Fixed single-frame Blender proof render for the director's allowlisted cast."""
import hashlib
import json
import math
import os
import re
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
CAST = ROOT / "native/project/cast"
ACTORS = {"ganesha", "owl", "lion", "bear", "cat", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard", "beetle"}


def clear_factory_startup():
    """Remove factory cube, camera, light and their orphaned data before importing a cast GLB."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for scene in bpy.data.scenes:
        scene.world = None
    for blocks in (bpy.data.meshes, bpy.data.curves, bpy.data.cameras, bpy.data.lights,
                   bpy.data.armatures, bpy.data.actions, bpy.data.materials, bpy.data.worlds):
        for block in list(blocks):
            if block.users == 0:
                blocks.remove(block)


def args_after_separator():
    if "--" not in sys.argv:
        raise ValueError("missing fixed proof arguments")
    args = sys.argv[sys.argv.index("--") + 1:]
    if len(args) != 4:
        raise ValueError("expected proof ID, actor ID, frame and azimuth")
    proof_id, actor_id, frame_raw, azimuth_raw = args
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,47}", proof_id):
        raise ValueError("proof ID must be lowercase letters, digits and hyphens")
    if actor_id not in ACTORS:
        raise ValueError("actor ID is not in the fixed catalog")
    if not re.fullmatch(r"\d{1,3}", frame_raw):
        raise ValueError("frame must be an integer")
    frame = int(frame_raw)
    if not 0 <= frame <= 191:
        raise ValueError("frame must be in [0,191]")
    azimuth = float(azimuth_raw)
    if not math.isfinite(azimuth) or not -180 <= azimuth <= 180:
        raise ValueError("azimuth must be finite and in [-180,180] degrees")
    return proof_id, actor_id, frame, azimuth


def output_directory():
    raw = os.environ.get("DIRECTOR_OUTPUT_DIR")
    if not raw:
        raise ValueError("DIRECTOR_OUTPUT_DIR is required for proof output")
    root = Path(raw).expanduser().resolve(strict=True)
    if not root.is_dir():
        raise ValueError("DIRECTOR_OUTPUT_DIR must name an existing directory")
    folder = root / "proofs"
    if folder.is_symlink():
        raise ValueError("proofs output directory may not be a symlink")
    folder.mkdir(mode=0o700, exist_ok=True)
    if folder.resolve(strict=True).parent != root:
        raise ValueError("proof output directory escaped configured root")
    return root, folder


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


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


def bounds_and_triangles():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    depsgraph.update()
    low = [math.inf, math.inf, math.inf]
    high = [-math.inf, -math.inf, -math.inf]
    triangles = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            triangles += len(mesh.loop_triangles)
            for vertex in mesh.vertices:
                point = evaluated.matrix_world @ vertex.co
                for axis in range(3):
                    low[axis] = min(low[axis], float(point[axis]))
                    high[axis] = max(high[axis], float(point[axis]))
        finally:
            evaluated.to_mesh_clear()
    if triangles == 0:
        raise ValueError("approved GLB has no renderable mesh")
    return low, high, triangles


def main():
    proof_id, actor_id, frame_index, azimuth_deg = args_after_separator()
    output_root, proof_dir = output_directory()
    glb_path = CAST / (actor_id + ".glb")
    if not glb_path.is_file():
        raise ValueError("approved cast asset is not installed")
    source_names, source_triangles = glb_source_meshes(glb_path)
    png_path = proof_dir / (proof_id + ".png")
    json_path = proof_dir / (proof_id + ".json")
    if png_path.exists() or json_path.exists():
        raise FileExistsError("proof ID already exists; immutable proof was not replaced")

    clear_factory_startup()
    startup_objects_remaining = len(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(glb_path), import_pack_images=False)
    ignored_non_source_meshes = []
    for obj in list(bpy.context.scene.objects):
        if obj.type == "MESH" and not matches_source_mesh(obj.name, source_names):
            ignored_non_source_meshes.append(obj.name)
            bpy.data.objects.remove(obj, do_unlink=True)
    actions = sorted((a for a in bpy.data.actions if a.name == "Take" or a.name.startswith("Take.")), key=lambda a:a.name)
    if not actions:
        raise ValueError("cast GLB has no Take animation")
    action = actions[0]
    action_start, action_end = map(float, action.frame_range)
    if action_end - action_start < 191:
        raise ValueError("Take animation is shorter than the 192-frame proof range")
    bpy.context.scene.render.fps = 24
    bpy.context.scene.render.fps_base = 1.0
    sample_frame = int(round(action_start + frame_index))
    bpy.context.scene.frame_set(sample_frame)
    low, high, triangle_count = bounds_and_triangles()
    if triangle_count != source_triangles:
        raise ValueError(f"evaluated GLB triangles ({triangle_count}) differ from source GLB ({source_triangles})")
    center = Vector(tuple((low[i] + high[i]) * 0.5 for i in range(3)))
    extent = [high[i] - low[i] for i in range(3)]
    span = max(extent)
    if span <= 0:
        raise ValueError("evaluated actor bounds are empty")

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.render.filepath = str(png_path)
    scene.render.use_file_extension = True
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Proof studio world")
    scene.world.use_nodes = True
    world_background = scene.world.node_tree.nodes.get("Background")
    world_background.inputs["Color"].default_value = (0.035, 0.045, 0.065, 1.0)
    world_background.inputs["Strength"].default_value = 0.2
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    azimuth = math.radians(azimuth_deg)
    camera_distance = max(span * 3.0, 3.0)
    camera = bpy.data.cameras.new("Proof camera")
    camera.type = "ORTHO"
    camera.ortho_scale = span * 1.28
    camera.lens = 50
    camera.clip_start = 0.01
    camera.clip_end = camera_distance * 8
    camera_obj = bpy.data.objects.new("Proof camera", camera)
    scene.collection.objects.link(camera_obj)
    camera_obj.location = center + Vector((math.sin(azimuth) * camera_distance,
                                           -math.cos(azimuth) * camera_distance,
                                           span * 0.16))
    camera_obj.rotation_euler = (center - camera_obj.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera_obj

    def area_light(name, offset_degrees, z_factor, energy, size):
        light_data = bpy.data.lights.new(name, "AREA")
        light_data.energy = energy
        light_data.shape = "DISK"
        light_data.size = size
        light_obj = bpy.data.objects.new(name, light_data)
        scene.collection.objects.link(light_obj)
        angle = azimuth + math.radians(offset_degrees)
        light_obj.location = center + Vector((math.sin(angle) * span * 2.4,
                                              -math.cos(angle) * span * 2.4,
                                              span * z_factor))
        light_obj.rotation_euler = (center - light_obj.location).to_track_quat("-Z", "Y").to_euler()

    area_light("Proof key", -35, 2.1, 950, span * 1.3)
    area_light("Proof fill", 55, 1.25, 420, span * 1.5)
    area_light("Proof rim", 160, 1.8, 700, span * 1.0)

    # Exclusive creation protects existing proof files from replacement.
    reserved = []
    try:
        for path in (png_path, json_path):
            fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
            os.close(fd)
            reserved.append(path)
        bpy.ops.render.render(write_still=True)
        if not png_path.is_file() or png_path.stat().st_size <= 8:
            raise ValueError("Blender did not produce a PNG still")
        provenance = {
            "schema":"blender-proof/1", "proof_id":proof_id, "actor_id":actor_id,
            "asset_sha256":sha256(glb_path), "take_clip":"Take", "take_frame_index":frame_index,
            "take_frame":sample_frame, "fps":[24,1], "clip_time_seconds":round(frame_index / 24,6),
            "camera_azimuth_deg":azimuth_deg, "resolution":[512,512], "format":"PNG/RGBA",
            "background":"transparent", "lighting":"fixed three-area-light studio",
            "renderer":"Blender " + bpy.app.version_string, "triangles":triangle_count,
            "startup_objects_before_import":startup_objects_remaining,
            "source_glb_triangles":source_triangles, "matches_source_glb":True,
            "ignored_non_source_meshes":ignored_non_source_meshes,
            "evaluated_bounds_m":{"min":[round(v,6) for v in low], "max":[round(v,6) for v in high]},
            "image":"proofs/" + png_path.name
        }
        with json_path.open("w", encoding="utf-8") as stream:
            json.dump(provenance, stream, indent=2)
            stream.write("\n")
        print(json.dumps({"ok":True, "proof_id":proof_id, "image":"proofs/" + png_path.name,
                          "provenance":"proofs/" + json_path.name, "png_bytes":png_path.stat().st_size,
                          "renderer":"Blender " + bpy.app.version_string}, sort_keys=True))
    except BaseException:
        for path in reserved:
            try:
                path.unlink()
            except FileNotFoundError:
                pass
        raise


try:
    main()
except Exception as exc:
    print(json.dumps({"ok":False,"error":"proof_failed","message":str(exc)}, sort_keys=True))
    raise
