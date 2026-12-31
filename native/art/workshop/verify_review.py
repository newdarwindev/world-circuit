"""Run inside Blender after opening one review file; print a JSON validation row."""
import hashlib
import struct
import json
import math
import sys
from pathlib import Path
import bpy

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if not args:
    raise SystemExit("pass review blend and source GLB")
blend = Path(args[0]).resolve()
source = Path(args[1]).resolve()
bpy.ops.wm.open_mainfile(filepath=str(blend), load_ui=False)
scene = bpy.context.scene
assert scene.get("review_actor")
assert hashlib.sha256(source.read_bytes()).hexdigest() == scene.get("source_sha256")
armatures = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
character_collection = bpy.data.collections.get("01 • EDITABLE CHARACTER")
assert character_collection
meshes = [obj for obj in character_collection.objects if obj.type == "MESH"]
assert len(armatures) == 1 and len(armatures[0].data.bones) > 0
take = [action for action in bpy.data.actions if "Take" in action.name]
assert len(take) == 1
lo, hi = (float(x) for x in take[0].frame_range)
duration = (hi - lo) / scene.render.fps
assert math.isclose(duration, 8.0, rel_tol=0.0, abs_tol=1e-5)
assert scene.camera and scene.camera.data.get("primary_review") is True
assert len([obj for obj in bpy.data.objects if obj.type == "CAMERA"]) == 2
assert not bpy.data.libraries
assert not bpy.data.texts
for image in bpy.data.images:
    assert image.source != "FILE" or image.packed_file is not None, "unpacked image " + image.name
assert scene.render.filepath == ""
assert any(c.name == "01 • EDITABLE CHARACTER" for c in bpy.data.collections)
assert any(c.name == "02 • REVIEW STUDIO" for c in bpy.data.collections)
# Verify imported geometry against the GLB, including non-skinned helpers.
data = source.read_bytes()
n = struct.unpack_from("<I", data, 12)[0]
gltf = json.loads(data[20:20+n])
source_count = sum(gltf["accessors"][p["indices"]]["count"]//3
                   for m in gltf["meshes"] for p in m["primitives"])
triangles = sum(len(obj.data.loop_triangles) for obj in meshes)
assert triangles == source_count, (source_count, triangles)
# A skinned mesh has an Armature modifier. Ganesha also has 46 rigid
# meshes parented directly to named bones on that same armature.
def rigged(obj):
    rig = armatures[0]
    if obj.find_armature() == rig:
        return True
    return (obj.parent == rig and obj.parent_type == "BONE" and
            obj.parent_bone in rig.data.bones)

for obj in meshes:
    assert obj.data.materials and rigged(obj), obj.name
scene.frame_set(0)
graph = bpy.context.evaluated_depsgraph_get()
projected = []
for obj in meshes:
    evaluated = obj.evaluated_get(graph)
    vertices = evaluated.to_mesh()
    try:
        # Project all vertices in a single homogeneous transform.
        projection = scene.camera.calc_matrix_camera(graph, x=scene.render.resolution_x, y=scene.render.resolution_y)
        xf = projection @ scene.camera.matrix_world.inverted() @ evaluated.matrix_world
        for v in vertices.vertices:
            point = xf @ v.co.to_4d()
            assert point.w > 0
            projected.append((point.x/point.w, point.y/point.w))
    finally:
        evaluated.to_mesh_clear()
extents = [min(a for a,b in projected), max(a for a,b in projected),
           min(b for a,b in projected), max(b for a,b in projected)]
assert max(abs(n) for n in extents) < .99, extents
assert extents[3]-extents[2] > .85, extents
if len(args)>2:
    scene.render.resolution_percentage = 40
    scene.cycles.samples = 8
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(Path(args[2]).resolve())
    bpy.ops.render.render(write_still=True)
print(json.dumps({"actor":scene["review_actor"],"blend":blend.name,
    "source_sha256":scene["source_sha256"],"blend_sha256":hashlib.sha256(blend.read_bytes()).hexdigest(),
    "rigs":len(armatures),"bones":len(armatures[0].data.bones),"meshes":len(meshes),"screen_ndc":extents,"triangles":triangles,
    "action":take[0].name,"duration_seconds":duration,"images_packed":sum(x.packed_file is not None for x in bpy.data.images),
    "active_camera":scene.camera.name,"external_libraries":len(bpy.data.libraries),"external_text_blocks":len(bpy.data.texts),"ok":True}))
