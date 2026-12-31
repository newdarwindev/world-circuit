#!/usr/bin/env python3
"""Offline Lion/Eagle tablet handoff renderer for Blender background mode.

Render the runtime's baked pose track using the approved GLBs and Camera Tag reel.
It builds its room, tablet, materials, camera, and lights procedurally. When
Blender is unavailable, --check validates the inputs and output contract using
only Python's standard library.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys
from typing import Any

HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parents[2]
MODEL_DIR = Path("native/project/lod2")
ACTORS = {"lion": "lion.glb", "eagle": "eagle.glb"}
FPS = 24
FRAMES = 192
WIDTH = 1280
HEIGHT = 720
SCHEMA = "wc-cinematic-insert/1"


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def read_glb(path: Path) -> dict[str, Any]:
    """Read the JSON chunk of a glTF binary without importing Blender."""
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"not a binary glTF: {path.name}")
    version, total = struct.unpack_from("<II", data, 4)
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if version != 2 or total != len(data) or chunk_type != 0x4E4F534A:
        raise ValueError(f"invalid glTF v2 header: {path.name}")
    if chunk_len < 2 or 20 + chunk_len > len(data):
        raise ValueError(f"invalid glTF JSON chunk: {path.name}")
    try:
        doc = json.loads(data[20 : 20 + chunk_len].decode("utf-8").rstrip(" \t\r\n\0"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError(f"invalid glTF document: {path.name}") from exc
    if not isinstance(doc, dict) or not doc.get("meshes") or not doc.get("skins"):
        raise ValueError(f"expected a skinned character source: {path.name}")
    return doc


def inspect_sources(root: Path) -> list[dict[str, Any]]:
    root = root.resolve()
    rows: list[dict[str, Any]] = []
    for actor, filename in ACTORS.items():
        relative = MODEL_DIR / filename
        path = root / relative
        if not path.is_file():
            raise ValueError(f"approved source missing: {relative.as_posix()}")
        gltf = read_glb(path)
        rows.append(
            {
                "actor": actor,
                "file": relative.as_posix(),
                "sha256": sha256_file(path),
                "meshes": len(gltf.get("meshes", [])),
                "skins": len(gltf.get("skins", [])),
                "animations": len(gltf.get("animations", [])),
            }
        )
    return rows


def build_contract(root: Path, fps: int = FPS, frames: int = FRAMES) -> dict[str, Any]:
    if fps != FPS:
        raise ValueError("the insert contract is fixed at 24 fps")
    if frames != FRAMES:
        raise ValueError("take must be 192 frames and divisible by 24")
    return {
        "schema": SCHEMA,
        "title": "Lion and Eagle · shared tablet",
        "kind": "original low-poly character animation",
        "fps": fps,
        "frames": frames,
        "duration_seconds": frames / fps,
        "width": WIDTH,
        "height": HEIGHT,
        "audio": False,
        "container": "PNG sequence",
        "sources": inspect_sources(root),
        "shots": [
            {"name": "arrival two-shot", "start": 1, "end": 38},
            {"name": "shared tablet handoff", "start": 39, "end": 112},
            {"name": "screen presented to camera", "start": 113, "end": 152},
            {"name": "quiet shared finish", "start": 153, "end": frames},
        ],
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    if argv is None:
        argv = sys.argv[1:]
        if "--" in argv:
            argv = argv[argv.index("--") + 1 :]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT, help="repository root containing native/project/lod2")
    parser.add_argument("--outdir", type=Path, default=Path("/tmp/world-circuit-insert"), help="render destination outside the repository")
    parser.add_argument("--take", type=Path, help="Godot bake_relay pose track")
    parser.add_argument("--cuda", action="store_true", help="Cycles CUDA only, refuse CPU substitution")
    parser.add_argument("--still", type=int, action="append", default=[], help="only render these frame numbers")
    parser.add_argument("--samples", type=int, default=24)
    parser.add_argument("--fps", type=int, default=FPS)
    parser.add_argument("--frames", type=int, default=FRAMES)
    parser.add_argument("--check", action="store_true", help="validate repository inputs and contract without Blender or output writes")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    root = args.root.resolve()
    try:
        contract = build_contract(root, args.fps, args.frames)
    except (OSError, ValueError) as exc:
        print(f"insert-render: {exc}", file=sys.stderr)
        return 2
    if args.check:
        print(json.dumps(contract, indent=2, sort_keys=True))
        return 0
    outdir = args.outdir.resolve()
    if outdir == root or root in outdir.parents:
        print("insert-render: render outputs must be outside the repository", file=sys.stderr)
        return 2
    if not args.take or not args.take.is_file():
        print("insert-render: --take must point to an existing Godot capture", file=sys.stderr)
        return 2
    if root in (outdir / "frames").resolve().parents:
        print("insert-render: frame outputs must be outside the repository", file=sys.stderr)
        return 2
    try:
        import bpy  # type: ignore[import-not-found]
    except ImportError:
        print("insert-render: run with Blender's bundled Python, or use --check", file=sys.stderr)
        return 2
    try:
        render(bpy, root, outdir, contract, args)
    except Exception as exc:  # Blender operators surface a mix of exception types.
        print(f"insert-render: render failed: {exc}", file=sys.stderr)
        return 1
    return 0


def render(bpy: Any, root: Path, outdir: Path, contract: dict[str, Any], args: argparse.Namespace) -> None:
    outdir.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    if args.cuda:
        scene.render.engine = "CYCLES"
        drivers = bpy.context.preferences.addons["cycles"].preferences
        drivers.compute_device_type = "CUDA"
        drivers.get_devices()
        for dev in drivers.devices:
            dev.use = dev.type == "CUDA"
        names = [d.name for d in drivers.devices if d.use]
        if not names:
            raise RuntimeError("No CUDA renderer available")
        scene.cycles.device = "GPU"
        scene.cycles.samples = max(1, min(args.samples, 128))
        scene.cycles.max_bounces = 4
        scene.cycles.use_denoising = False
        # The clip is delivered as an image sequence without a CPU denoise
        # stall between every two frames. Use more samples for the master.
        if hasattr(scene.cycles, "denoising_use_gpu"):
            scene.cycles.denoising_use_gpu = True
        scene.render.use_persistent_data = True
        print("RELAY CUDA", names, "samples", scene.cycles.samples, flush=True)
        contract.update(renderer="Cycles", gpu=names, samples=scene.cycles.samples)
    else:
        scene.render.engine = "BLENDER_EEVEE_NEXT" if bpy.app.version >= (4, 2, 0) else "BLENDER_EEVEE"
        contract.update(renderer="EEVEE")
    scene.render.resolution_x = WIDTH
    scene.render.resolution_y = HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.fps = FPS
    scene.render.film_transparent = False
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "AgX"
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str((outdir / "frames").resolve() / "frame_")
    scene.frame_start = 1
    scene.frame_end = int(contract["frames"])
    scene.render.use_file_extension = True
    scene.render.use_overwrite = False
    scene.render.image_settings.color_mode = "RGB"
    scene.render.resolution_percentage = 100
    scene.render.use_motion_blur = False
    scene.render.use_compositing = False
    scene.render.use_sequencer = False
    scene.render.image_settings.color_mode = "RGB"

    sys.path.insert(0, str(HERE))
    actors = build_stage(bpy, scene, root, contract)
    from bind_take import bind
    contract["motion"] = bind(args.take, scene, actors, bpy.data.objects["Shared tablet root"])
    contract["motion"]["source_sha256"] = sha256_file(args.take)
    scene.render.filepath = str((outdir / "frames").resolve() / "frame_")
    if args.still:
        for frame in args.still:
            if not 1 <= frame <= scene.frame_end:
                raise ValueError("Still outside timeline")
            scene.frame_set(frame)
            scene.render.filepath = str(outdir / f"proof-{frame:03d}.png")
            bpy.ops.render.render(write_still=True)
        contract["preview_frames"] = args.still
    else:
        seq_dir = (outdir / "frames").resolve()
        seq_dir.mkdir(parents=True, exist_ok=True)
        bpy.ops.render.render(animation=True)
        contract["output"] = seq_dir.name
        contract["output_sha256"] = None
    contract_path = outdir / "intercut.json"
    contract_path.write_text(json.dumps(contract, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def build_stage(bpy: Any, scene: Any, root: Path, contract: dict[str, Any]) -> dict[str, Any]:
    if not scene.world:
        scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (0.035, 0.05, 0.09)
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.035, 0.05, 0.09, 1.0)
        bg.inputs["Strength"].default_value = 0.32
    scene.render.image_settings.file_format = "PNG"

    floor_mat = _material(bpy, "Blue hour slate", (0.045, 0.075, 0.105), 0.28, 0.48)
    wall_mat = _material(bpy, "Ink blue backdrop", (0.025, 0.045, 0.082), 0.15, 0.62)
    brass_mat = _material(bpy, "Brushed warm brass", (0.68, 0.31, 0.095), 0.72, 0.26)
    wood_mat = _material(bpy, "Walnut desk", (0.20, 0.085, 0.045), 0.12, 0.32)
    shell_mat = _material(bpy, "Tablet graphite", (0.012, 0.022, 0.032), 0.6, 0.22)
    screen_mat = _material(bpy, "Tablet luminous slate", (0.11, 0.29, 0.37), 0.28, 0.22, emission=(0.035, 0.14, 0.20), emission_strength=0.55)
    accent_mat = _material(bpy, "Tablet golden diagram", (0.95, 0.52, 0.19), 0.4, 0.28, emission=(0.72, 0.25, 0.06), emission_strength=0.7)
    _cube(bpy, "Cyclorama floor", (0.0, 0.15, -0.10), (9.0, 8.0, 0.20), floor_mat, 0.08)
    _cube(bpy, "Dusk wall", (0.0, 2.5, 2.2), (8.0, 0.22, 4.6), wall_mat, 0.08)
    _cube(bpy, "Shared walnut desk", (0.0, -1.45, 0.87), (5.8, 1.15, 0.16), wood_mat, 0.06)
    _cube(bpy, "Desk brass reveal", (0.0, -2.03, 0.87), (5.78, 0.035, 0.105), brass_mat, 0.012)
    for x in (-1.85, 1.85):
        _cube(bpy, "Desk pedestal", (x, -1.25, 0.38), (0.16, 0.92, 0.72), wood_mat, 0.04)
    for x in (-2.8, 2.8):
        _cylinder(bpy, "Gilt architectural pilaster", (x, 2.34, 1.9), 0.045, 3.8, brass_mat)
    _create_tablet(bpy, shell_mat, screen_mat, accent_mat)
    from desk_set import dressed
    contract["screen_sha256"] = dressed(root, _cube, brass_mat, wood_mat, wall_mat, shell_mat)

    lion = _import_actor(bpy, scene, root / MODEL_DIR / ACTORS["lion"], "lion", -1.32)
    eagle = _import_actor(bpy, scene, root / MODEL_DIR / ACTORS["eagle"], "eagle", 1.32)
    _make_camera(bpy, scene)
    _make_lights(bpy, scene)
    scene.frame_set(1)
    return {"lion": lion, "eagle": eagle}


def _material(bpy: Any, name: str, base: tuple[float, float, float], metal: float, rough: float, emission: tuple[float, float, float] | None = None, emission_strength: float = 0.0) -> Any:
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*base, 1.0)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*base, 1.0)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    if emission:
        emission_socket = shader.inputs.get("Emission Color") or shader.inputs.get("Emission")
        if emission_socket is not None:
            emission_socket.default_value = (*emission, 1.0)
        shader.inputs["Emission Strength"].default_value = emission_strength
    return mat


def _cube(bpy: Any, name: str, location: tuple[float, float, float], scale: tuple[float, float, float], material: Any, bevel: float = 0.0) -> Any:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if bevel > 0.0:
        mod = obj.modifiers.new("Soft machined edges", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        obj.modifiers.new("Weighted studio normals", "WEIGHTED_NORMAL")
    return obj


def _cylinder(bpy: Any, name: str, location: tuple[float, float, float], radius: float, depth: float, material: Any) -> Any:
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=radius, depth=depth, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material)
    return obj


def _create_tablet(bpy: Any, shell: Any, screen: Any, accent: Any) -> None:
    root = bpy.data.objects.new("Shared tablet root", None)
    bpy.context.scene.collection.objects.link(root)
    body = _cube(bpy, "Graphite tablet shell", (0.0, 0.0, 0.0), (1.04, 0.62, 0.08), shell, 0.05)
    body.parent = root
    body.location = (0.0, 0.0, 0.0)
    glass = _cube(bpy, "Tablet active screen", (0.0, -0.01, 0.041), (0.96, 0.54, 0.012), screen, 0.026)
    glass.parent = root
    glass.location = (0.0, -0.01, 0.041)
    bezel = _cylinder(bpy, "Camera lens bezel", (0.0, 0.27, 0.042), 0.022, 0.013, accent)
    bezel.parent = root
    bezel.location = (0.0, 0.27, 0.042)
    # A simple authored diagram gives the display readable contrast without
    # embedding screenshots, reference media, or external fonts.
    for i in range(3):
        line = _cube(bpy, "Screen diagram line", (0.0, 0.0, 0.0), (0.38 - i * 0.055, 0.012, 0.004), accent, 0.004)
        line.parent = root
        line.location = (-0.08 + i * 0.03, -0.10 - i * 0.10, 0.051)
    root.location = (-0.62, -0.34, 1.15)
    root.rotation_euler = (math.radians(80.0), 0.0, 0.0)


def _import_actor(bpy: Any, scene: Any, source: Path, actor: str, x: float) -> Any:
    from mathutils import Vector  # type: ignore[import-not-found]
    before = set(bpy.data.objects)
    importer = getattr(bpy.ops.import_scene, "gltf", None)
    if importer is None:
        raise RuntimeError("Blender's glTF 2.0 importer is unavailable")
    importer(filepath=str(source))
    imported = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in imported if obj.type == "MESH"]
    rigs = [obj for obj in imported if obj.type == "ARMATURE"]
    if not meshes or not rigs:
        raise RuntimeError(f"{actor} source did not import a skinned mesh and armature")
    root = bpy.data.objects.new(actor.capitalize() + " cinematic root", None)
    scene.collection.objects.link(root)
    corners = [obj.matrix_world @ Vector(corner) for obj in meshes for corner in obj.bound_box]
    min_z = min(point.z for point in corners)
    max_z = max(point.z for point in corners)
    height = max_z - min_z
    if height < 0.5:
        raise RuntimeError(f"{actor} source has implausible bounds")
    factor = 2.48 / height
    for obj in imported:
        if obj.parent in imported:
            continue
        world = obj.matrix_world.copy()
        obj.parent = root
        obj.matrix_parent_inverse = root.matrix_world.inverted()
        obj.matrix_world = world
    root.scale = (factor, factor, factor)
    root.location = (x, 0.18, -min_z * factor)
    root.rotation_euler.z = 0.0
    armature = rigs[0]
    if armature.animation_data:
        armature.animation_data_clear()
    armature["wc_insert_actor"] = actor
    return {"root": root, "armature": armature, "objects": imported, "bones": {bone.name.lower(): bone for bone in armature.pose.bones}}


def _make_camera(bpy: Any, scene: Any) -> None:
    data = bpy.data.cameras.new("Cinematic two-shot lens")
    camera = bpy.data.objects.new("Cinematic two-shot camera", data)
    scene.collection.objects.link(camera)
    data.lens = 42.0
    scene.view_settings.exposure = -1.05
    data.sensor_width = 36.0
    camera.location = (0.0, -6.9, 2.25)
    _look_at(camera, (0.0, -0.05, 1.30))
    for frame, location, aim in (
        (1, (0.0, -6.9, 2.25), (0.0, -0.05, 1.25)),
        (64, (-0.08, -5.51, 2.05), (0.0, -0.08, 1.45)),
        (100, (0.12, -5.55, 2.00), (0.0, -0.08, 1.44)),
        (138, (0.0, -6.35, 2.10), (0.0, -0.08, 1.40)),
        (192, (0.0, -6.9, 2.25), (0.0, -0.05, 1.25)),
    ):
        camera.location = location
        _look_at(camera, aim)
        camera.keyframe_insert(data_path="location", frame=frame, group="Slow camera drift")
        camera.keyframe_insert(data_path="rotation_euler", frame=frame, group="Slow camera drift")
    scene.camera = camera


def _look_at(obj: Any, point: tuple[float, float, float]) -> None:
    from mathutils import Vector  # type: ignore[import-not-found]
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()


def _make_lights(bpy: Any, scene: Any) -> None:
    specs = [
        ("Amber key", (-3.0, -4.0, 4.8), (1.0, 0.58, 0.30), 1250.0, 4.4),
        ("Cool fill", (3.2, -2.3, 3.2), (0.30, 0.55, 1.0), 820.0, 3.5),
        ("Copper rim", (0.0, 2.0, 4.0), (1.0, 0.34, 0.14), 1350.0, 3.2),
        ("Tablet bounce", (0.0, -2.0, 1.5), (0.35, 0.78, 0.88), 180.0, 2.0),
    ]
    for name, location, color, power, size in specs:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = power
        data.color = color
        data.shape = "DISK"
        data.size = size
        obj = bpy.data.objects.new(name, data)
        scene.collection.objects.link(obj)
        obj.location = location
        _look_at(obj, (0.0, 0.0, 1.15))


if __name__ == "__main__":
    raise SystemExit(main())
