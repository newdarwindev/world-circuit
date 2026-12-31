"""Build one portable, editable Blender character review scene from a frozen GLB."""
import hashlib
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
CAST = ROOT / "native/project/cast"
VARIANT = ROOT / "native/project/assets/variants/cast"
OUT = ROOT / "private/dec31/atelier/workshop-rc8"
SEAT_TOP = {"owl":0.0,"eagle":0.0,"lion":.1046,"tiger":.1046,"cat":.1046,"leopard":.1046,
            "bear":.1277,"otter":.1277,"panda":.1277,"beetle":.25,"frog":.25,
            "ganesha":.2806,"bat":.2803,"fox":.2803,"wolf":.2803}
PLINTH_OFFSET = {"owl":.01,"eagle":.01,"lion":.035,"tiger":.035,"cat":.035,"leopard":.035,
                 "bear":.01,"otter":.01,"panda":.01,"beetle":0.,"frog":0.,"ganesha":.04,
                 "bat":0.,"fox":0.,"wolf":0.}


def material(name, color, rough=.5, metal=0.):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    return m


def link_obj(obj, collection):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    collection.objects.link(obj)


def cyl(name, radius, depth, z, mat, collection, x=0., y=0., radius_bottom=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=radius, depth=depth, location=(x,y,z))
    obj = bpy.context.object
    obj.name = name
    if radius_bottom is not None:
        # Keep the review geometry editable as a native tapered cylinder.
        obj.data.clear_geometry()
        bpy.ops.object.delete(use_global=False)
        bpy.ops.mesh.primitive_cone_add(vertices=96, radius1=radius_bottom, radius2=radius, depth=depth, location=(x,y,z))
        obj = bpy.context.object
        obj.name = name
    obj.data.materials.append(mat)
    bevel = obj.modifiers.new("Soft machined edge", "BEVEL")
    bevel.width = min(.012, depth * .16)
    bevel.segments = 3
    obj.modifiers.new("Weighted studio normals", "WEIGHTED_NORMAL")
    link_obj(obj, collection)
    return obj


def aim(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()


def world_bounds(objects):
    points = []
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        if obj.type != "MESH":
            continue
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            points.extend(evaluated.matrix_world @ vertex.co for vertex in mesh.vertices)
        finally:
            evaluated.to_mesh_clear()
    if not points:
        raise RuntimeError("source has no mesh bounds")
    return (tuple(min(v[i] for v in points) for i in range(3)),
            tuple(max(v[i] for v in points) for i in range(3)))


def build(actor, proof=False):
    if actor in ("owl-s3", "frog-s3"):
        seat_actor = actor[:-3]
        source = VARIANT / (seat_actor + ".glb")
    else:
        source, seat_actor = CAST / (actor + ".glb"), actor
    if not source.is_file():
        raise RuntimeError("missing source " + source.name)
    source_bytes = source.read_bytes()
    source_sha = hashlib.sha256(source_bytes).hexdigest()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 960, 1200
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = ""
    scene.render.film_transparent = False
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.frame_start, scene.frame_end, scene.render.fps = 0, 191, 24

    char_collection = bpy.data.collections.new("01 • EDITABLE CHARACTER")
    set_collection = bpy.data.collections.new("02 • REVIEW STUDIO")
    scene.collection.children.link(char_collection)
    scene.collection.children.link(set_collection)
    before = set(bpy.data.objects)
    bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[char_collection.name]
    # An importer bone widget is an 80-triangle icosphere. Relinking it
    # to the review collection would make it render and inflate the bounds.
    bpy.ops.import_scene.gltf(filepath=str(source), disable_bone_shape=True)
    imported = [o for o in bpy.data.objects if o not in before]
    if not imported:
        raise RuntimeError("glTF import produced no objects")
    for obj in imported:
        link_obj(obj, char_collection)
        obj.select_set(False)
    armatures = [o for o in imported if o.type == "ARMATURE"]
    meshes = [o for o in imported if o.type == "MESH"]
    if len(armatures) != 1 or not meshes:
        raise RuntimeError(f"source rig/mesh mismatch: {len(armatures)} rigs, {len(meshes)} meshes")
    actions = list(bpy.data.actions)
    take_actions = [a for a in actions if "Take" in a.name]
    if len(take_actions) != 1:
        raise RuntimeError(f"expected one Take action, found {[a.name for a in actions]}")
    take = take_actions[0]
    arm = armatures[0]
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = take
    frame_range = tuple(float(v) for v in take.frame_range)
    duration = (frame_range[1] - frame_range[0]) / scene.render.fps
    if abs(duration - 8.0) > 1.0 / scene.render.fps + 1e-5:
        raise RuntimeError(f"Take duration {duration:.5f}s, expected 8s")
    scene.frame_set(max(scene.frame_start, round(frame_range[0])))
    bpy.context.view_layer.update()
    low, high = world_bounds(imported)
    # The exported Z coordinate is measured from the plinth, not the seat.
    # Retain every imported transform so the authored feet stay on the base.
    if abs(low[2]-PLINTH_OFFSET[seat_actor]) > .001:
        raise RuntimeError(f"{actor} floor mismatch {low[2]} vs {PLINTH_OFFSET[seat_actor]}")
    width, depth, height = (high[i] - low[i] for i in range(3))
    center = ((low[0]+high[0])*.5, (low[1]+high[1])*.5, (low[2]+high[2])*.5)

    # A non-rendering metadata marker beside the unmodified rig.
    group = bpy.data.objects.new(f"{actor} • source-space group", None)
    char_collection.objects.link(group)
    group.empty_display_type = "PLAIN_AXES"
    group.empty_display_size = .12
    group["source_file"] = source.name
    group["source_sha256"] = source_sha
    group["Take_seconds"] = 8.0
    # Imported root objects remain siblings so their GLTF armature links and actions stay direct.

    velvet = material("Studio • plum velvet", (.075,.050,.090), .82)
    brass = material("Studio • warm brass", (.48,.29,.12), .27, .72)
    cushion = material("Studio • desaturated teal cushion", (.12,.22,.23), .76)
    backdrop_mat = material("Studio • soft charcoal backdrop", (.048,.060,.078), .91)
    floor_mat = material("Studio • slate floor", (.075,.085,.105), .64)
    offset = PLINTH_OFFSET[seat_actor]
    cyl("Plinth • velvet base", .886, .121, offset-.073, velvet, set_collection)
    cyl("Plinth • brass lower reveal", .89, .014, offset-.048, brass, set_collection)
    cyl("Plinth • brass crown", .863, .012, offset-.012, brass, set_collection)
    cyl("Plinth • dark inset", .839, .012, offset-.006, velvet, set_collection)
    if SEAT_TOP[seat_actor] > 0:
        top = SEAT_TOP[seat_actor]
        high_seat = top - offset
        for name, radius, thickness, z, mat in [
            ("foot ring", .235, .013, offset+.0065, brass),
            ("turned column", .125, high_seat-.040, top-high_seat*.5, velvet),
            ("foot", .19, .012, offset+.018, brass),
            ("upper reveal", .197, .012, top-.044, brass),
            ("upholstered cushion", .343, .047, top-.0235, cushion),
            ("cushion piping", .344, .004, top-.013, brass),
            ("lower piping", .34, .005, top-.048, brass)]:
            obj = cyl("Seat • "+name, radius, thickness, z, mat, set_collection, y=.13)
            obj.scale.y = .194/.343
    # Seamless review backdrop and floor, separate and fully editable.
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,offset-.139))
    floor = bpy.context.object; floor.name = "Studio • floor"; floor.data.materials.append(floor_mat); link_obj(floor,set_collection)
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0,2.2,3.8), rotation=(math.pi/2,0,0))
    backdrop = bpy.context.object; backdrop.name = "Studio • curved-tone backdrop panel"; backdrop.data.materials.append(backdrop_mat); link_obj(backdrop,set_collection)

    target = (0., 0., (high[2]+offset-.12)*.5)
    aspect = scene.render.resolution_x / scene.render.resolution_y
    full = bpy.data.cameras.new("Camera • full figure")
    full_obj = bpy.data.objects.new("Camera • full figure", full)
    set_collection.objects.link(full_obj)
    full.lens = 52
    full.sensor_fit = "VERTICAL"
    sensor_vertical = full.sensor_height
    fov = 2*math.atan(sensor_vertical/(2*full.lens))
    # Fit the plinth and chest with allowance for depth and arm movement.
    width_limit = max(1.8, 2*max(abs(low[0]), abs(high[0])))
    distance = max(height+.14, width_limit/aspect) / (2*math.tan(fov/2)) * 1.10 + .48
    full_obj.location = (target[0], target[1]-distance, target[2]+height*.045)
    aim(full_obj, target)
    full.dof.use_dof = False
    full["primary_review"] = True
    face = bpy.data.cameras.new("Camera • alternate face review")
    face_obj = bpy.data.objects.new("Camera • alternate face review", face)
    set_collection.objects.link(face_obj)
    face.lens = 78; face.sensor_fit = "VERTICAL"
    face_target = (center[0], center[1], low[2] + height*.82)
    face_dist = height*1.53 + depth*.38
    face_obj.location = (face_target[0], face_target[1]-face_dist, face_target[2]+height*.025)
    aim(face_obj, face_target)
    face.dof.use_dof = False
    scene.camera = full_obj

    world = bpy.data.worlds.new("Studio • gentle neutral fill")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (.18,.20,.25,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = .32
    scene.world = world
    def area(name, loc, point, power, color, size):
        data = bpy.data.lights.new(name, "AREA"); data.energy = power; data.color = color; data.shape = "DISK"; data.size = size
        obj = bpy.data.objects.new(name, data); set_collection.objects.link(obj); obj.location=loc; aim(obj,point)
    area("Light • warm key", (center[0]-2.8,center[1]-3.2,low[2]+height*1.25), target, 520, (1.,.79,.62), 2.8)
    area("Light • cool fill", (center[0]+2.8,center[1]-2.0,low[2]+height*.85), target, 310, (.66,.78,1.), 3.4)
    area("Light • soft rim", (center[0]+.4,center[1]+1.35,low[2]+height*1.3), target, 440, (1.,.66,.42), 2.2)
    scene.view_settings.view_transform = "AgX"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = ""
    scene["review_actor"] = actor
    scene["source_sha256"] = source_sha
    scene["animation_note"] = "Imported glTF Take; source rig and keyframes retained."
    scene["stage_project_seat_top"] = SEAT_TOP[seat_actor]
    # Pack every image; imported GLB images are embedded and must remain portable.
    bpy.ops.file.pack_all()
    for image in bpy.data.images:
        if image.source == "FILE" and image.packed_file is None:
            raise RuntimeError("unpacked image: " + image.name)
    if bpy.data.libraries:
        raise RuntimeError("unexpected external Blender library")
    # Set a helpful opening view and select only the full figure camera.
    bpy.ops.object.select_all(action="DESELECT")
    full_obj.select_set(True)
    bpy.context.view_layer.objects.active = full_obj
    for screen in bpy.data.screens:
        for area_ui in screen.areas:
            if area_ui.type == "VIEW_3D":
                space = area_ui.spaces.active
                space.region_3d.view_perspective = "CAMERA"
                space.region_3d.view_camera_zoom = 0
                space.overlay.show_overlays = False
                space.shading.color_type = "MATERIAL"
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT / (actor + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)
    record = {"actor":actor,"source":source.relative_to(ROOT).as_posix(),"source_sha256":source_sha,
              "blend":"private/dec31/atelier/workshop-rc8/"+dest.name,"blend_sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),
              "rigs":len(armatures),"bones":len(arm.data.bones),"meshes":len(meshes),"triangles":sum(len(o.data.polygons) for o in meshes),
              "action":take.name,"action_frames":[frame_range[0],frame_range[1]],"duration_seconds":duration,
              "bounds_project_m":{"width":width,"height":height,"depth":depth},"stage_seat_top_project_m":SEAT_TOP[seat_actor],
              "images_packed":sum(1 for image in bpy.data.images if image.packed_file),"cameras":[full_obj.name,face_obj.name],
              "default_camera":full_obj.name,"portable":True}
    if proof:
        scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = 360, 450, 60
        scene.cycles.samples = 8
        scene.render.filepath = str(OUT / "proofs" / (actor + ".png"))
        bpy.ops.render.render(write_still=True)
        record["proof"] = "private/dec31/atelier/workshop-rc8/proofs/" + actor + ".png"
    return record


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        raise SystemExit("pass actor names, optionally proof=<actor>")
    proof_actor = next((item.split("=",1)[1] for item in args if item.startswith("proof=")), None)
    actors = [item for item in args if not item.startswith("proof=")]
    rows = [build(actor, actor == proof_actor) for actor in actors]
    print(json.dumps(rows, ensure_ascii=False))


if __name__ == "__main__":
    main()
