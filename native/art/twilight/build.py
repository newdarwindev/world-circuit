#!/usr/bin/env python3
"""Build and render three original Twilight cast actors with Blender 4.5.8."""
from __future__ import annotations

import hashlib
import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "native/project/cast"
PROOF = ROOT / "private/dec31/atelier/twilight"
ART = ROOT / "private/dec31/art"
ARTIFACTS = ROOT / "native/art/twilight"
FPS = 24
LAST_FRAME = 193
EXPORTS_ONLY = "--exports-only" in sys.argv
FRAME_TICKS = (1, 48, 49, 72, 96, 120, 121, 144, 168, 192, 193)


CHARACTERS = {
    "Wolf": {
        "file": "wolf.glb", "fur": (0.32, 0.37, 0.44, 1), "light": (0.76, 0.79, 0.83, 1),
        "shadow": (0.12, 0.15, 0.21, 1), "inner": (0.39, 0.25, 0.27, 1), "eye": (0.75, 0.37, 0.06, 1),
        "jacket": (0.055, 0.068, 0.09, 1), "trim": (0.48, 0.53, 0.60, 1), "shirt": (0.91, 0.84, 0.70, 1),
        "pants": (0.11, 0.15, 0.23, 1), "beads": [(0.12, 0.48, 0.74, 1), (0.25, 0.72, 0.85, 1), (0.54, 0.36, 0.80, 1)],
        "ears": "wolf", "ear_height": 0.30, "tail": "wolf", "gesture": "wolf", "fur_rows": 4,
    },
    "Fox": {
        "file": "fox.glb", "fur": (0.78, 0.19, 0.042, 1), "light": (0.96, 0.80, 0.60, 1),
        "shadow": (0.24, 0.052, 0.025, 1), "inner": (0.81, 0.37, 0.34, 1), "eye": (0.08, 0.46, 0.105, 1),
        "jacket": (0.245, 0.018, 0.047, 1), "trim": (0.92, 0.59, 0.12, 1), "shirt": (0.95, 0.84, 0.68, 1),
        "pants": (0.20, 0.08, 0.10, 1), "beads": [(0.90, 0.15, 0.09, 1), (0.95, 0.59, 0.10, 1), (0.15, 0.70, 0.77, 1)],
        "ears": "fox", "ear_height": 0.32, "tail": "fox", "gesture": "fox", "fur_rows": 3,
    },
    "Bat": {
        "file": "bat.glb", "fur": (0.075, 0.036, 0.14, 1), "light": (0.14, 0.055, 0.19, 1),
        "shadow": (0.025, 0.012, 0.052, 1), "inner": (0.84, 0.25, 0.43, 1), "eye": (0.40, 0.17, 0.055, 1),
        "jacket": (0.18, 0.060, 0.35, 1), "trim": (0.38, 0.91, 0.76, 1), "shirt": (0.76, 0.57, 0.80, 1),
        "pants": (0.12, 0.075, 0.19, 1), "beads": [(0.69, 0.29, 0.81, 1), (0.26, 0.76, 0.64, 1), (0.91, 0.37, 0.63, 1)],
        "ears": "bat", "ear_height": 0.30, "tail": "bat", "gesture": "bat", "fur_rows": 3,
    },
}

MESH_OBJECTS = []
MATERIALS = {}


def sha(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def material(name, color, roughness=.62, metallic=0.0, coat=0.0):
    key = (name, tuple(color), roughness, metallic, coat)
    if key in MATERIALS:
        return MATERIALS[key]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = .22
    MATERIALS[key] = mat
    return mat


def finish_mesh(obj, mat, bone):
    obj.name = obj.name[:50]
    obj.data.materials.append(mat)
    group = obj.vertex_groups.new(name=bone)
    group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    MESH_OBJECTS.append(obj)
    return obj


def ball(name, point, scale, mat, bone, segments=24, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=point)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return finish_mesh(obj, mat, bone)


def segment(name, a, b, radius, mat, bone, width_scale=1.0):
    start, end = Vector(a), Vector(b)
    delta = end - start
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=1, location=(start + end) / 2)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (radius * width_scale, radius, max(radius, delta.length / 2 + radius * .42))
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = delta.to_track_quat("Z", "Y")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return finish_mesh(obj, mat, bone)


def poly_prism(name, coords, front_y, depth, mat, bone, bevel=.01):
    # coords are an X/Z outline; the face aims toward -Y.
    count = len(coords)
    verts = [(x, front_y, z) for x, z in coords] + [(x, front_y + depth, z) for x, z in coords]
    faces = [tuple(range(count)), tuple(range(count, count * 2))[::-1]]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, j, j + count, i + count))
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if bevel:
        mod = obj.modifiers.new("Soft carved edge", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.profile = .5
        obj.modifiers.new("Corner normals", "WEIGHTED_NORMAL")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for other in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=other.name)
    return finish_mesh(obj, mat, bone)


def stroke(name, points, radius, mat, bone, resolution=2):
    curve = bpy.data.curves.new(name + "Curve", "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 1
    curve.bevel_depth = radius
    curve.bevel_resolution = resolution
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, coord in zip(spline.bezier_points, points):
        point.co = coord
        point.handle_left_type = "AUTO"
        point.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return finish_mesh(obj, mat, bone)


def tuft(name, base, tip, width, front_y, mat, bone):
    bx, bz = base
    tx, tz = tip
    verts = [(bx - width / 2, front_y, bz), (bx + width / 2, front_y, bz),
             (tx, front_y - .012, tz), (bx - width / 2, front_y + .035, bz),
             (bx + width / 2, front_y + .035, bz), (tx, front_y + .02, tz)]
    faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bevel = obj.modifiers.new("Rounded fur tip", "BEVEL")
    bevel.width = min(.012, width * .14)
    bevel.segments = 2
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    return finish_mesh(obj, mat, bone)


def ring_mesh(name, verts, faces, mat, bone):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return finish_mesh(obj, mat, bone)


def bone_spec(name, head, tail, parent=None, deform=True):
    return {"name": name, "head": head, "tail": tail, "parent": parent, "deform": deform}


def arms(char):
    left=((-0.30,-.016,.97),(-.399,-.196,.879),(-.31,-.396,.841),(-.259,-.561,.819))
    right={
        "Wolf":((.29,-.020,.958),(.235,-.219,.883),(.328,-.432,.854),(.483,-.531,.873)),
        "Fox":((.29,-.025,.952),(.416,-.193,.926),(.634,-.394,1.131),(.765,-.537,1.187)),
        "Bat":((.296,-.015,.955),(.444,-.193,.886),(.314,-.241,1.165),(.265,-.314,1.296))
    }[char]
    return [left,right]


def make_rig(char, is_bat=False, is_fox=False):
    data = bpy.data.armatures.new(char + " articulated armature")
    rig = bpy.data.objects.new(char + " · Take rig", data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    specs = [
        bone_spec("root", (0, 0, 0), (0, 0, .27)),
        bone_spec("pelvis", (0, 0, .34), (0, 0, .58), "root"),
        bone_spec("spine", (0, 0, .54), (0, 0, .98), "pelvis"),
        bone_spec("neck", (0, 0, .95), (0, 0, 1.20), "spine"),
        bone_spec("head", (0, 0, 1.16), (0, 0, 1.46), "neck"),
        bone_spec("ear.L", (-.23, 0, 1.60), (-.29, 0, 1.88), "head"),
        bone_spec("ear.R", (.23, 0, 1.60), (.29, 0, 1.88), "head"),
        bone_spec("lid.upper.L", (-.145, -.325, 1.455), (-.145, -.325, 1.525), "head"),
        bone_spec("lid.upper.R", (.145, -.325, 1.455), (.145, -.325, 1.525), "head"),
        bone_spec("thigh.L", (-.18, .03, .48), (-.18, -.32, .39), "pelvis"),
        bone_spec("shin.L", (-.18, -.32, .39), (-.18, -.34, .08), "thigh.L"),
        bone_spec("foot.L", (-.18, -.34, .08), (-.18, -.55, .06), "shin.L"),
        bone_spec("thigh.R", (.18, .03, .48), (.18, -.32, .39), "pelvis"),
        bone_spec("shin.R", (.18, -.32, .39), (.18, -.34, .08), "thigh.R"),
        bone_spec("foot.R", (.18, -.34, .08), (.18, -.55, .06), "shin.R"),
    ]
    for side,(a,b,c,d) in zip(["L","R"],arms(char)):
        specs.extend((bone_spec("shoulder."+side,a,b,"spine"),
                      bone_spec("forearm."+side,b,c,"shoulder."+side),
                      bone_spec("hand."+side,c,d,"forearm."+side)))
    if is_fox:
        specs += [bone_spec("tail.base", (.25, .13, .48), (.43, .25, .58), "pelvis"),
                  bone_spec("tail.mid", (.43, .25, .58), (.62, .34, .78), "tail.base"),
                  bone_spec("tail.tip", (.62, .34, .78), (.78, .36, .92), "tail.mid")]
    if is_bat:
        specs += [bone_spec("wing.L", (-.18, .11, 1.18), (-.67, .12, 1.62), "spine"),
                  bone_spec("wing.R", (.18, .11, 1.18), (.67, .12, 1.62), "spine"),
                  bone_spec("wing.finger.L", (-.22, .11, 1.20), (-.71, .12, 1.32), "wing.L"),
                  bone_spec("wing.finger.R", (.22, .11, 1.20), (.71, .12, 1.32), "wing.R")]
    for spec in specs:
        bone = data.edit_bones.new(spec["name"])
        bone.head, bone.tail = spec["head"], spec["tail"]
        bone.use_deform = spec["deform"]
        if spec["parent"]:
            bone.parent = data.edit_bones[spec["parent"]]
            bone.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.select_set(False)
    return rig, specs


def add_body(character, cfg):
    fur = material(character + " body fur", cfg["fur"], .77)
    light = material(character + " pale throat fur", cfg["light"], .78)
    pants = material(character + " tailored trousers", cfg["pants"], .74)
    jacket = material(character + " jacket wool", cfg["jacket"], .56)
    trim = material(character + " jacket piping", cfg["trim"], .38, .1)
    shirt = material(character + " shirt cloth", cfg["shirt"], .64)
    buttons = material(character + " antique buttons", cfg["trim"], .28, .58, .22)
    cuff = material(character + " cuff fabric", cfg["jacket"], .42)
    # Seated pelvis, relaxed bent legs, and torso. Feet sit just above the floor origin.
    ball("seat of trousers", (0, .02, .47), (.31, .255, .18), pants, "pelvis", 28, 18)
    for side in ("L", "R"):
        sign = -1 if side == "L" else 1
        ball("bent thigh " + side, (sign * .18, -.13, .405), (.19, .31, .135), pants, "thigh." + side, 24, 16)
        segment("lower trouser " + side, (sign * .18, -.32, .39), (sign * .18, -.34, .105), .084, pants, "shin." + side, .95)
        ball("soft shoe " + side, (sign * .18, -.48, .075), (.12, .25, .075), material(character + " boot leather", cfg["shadow"], .44), "foot." + side)
    ball("jacket torso", (0, .015, .745), (.405, .265, .38), jacket, "spine", 32, 22)
    for side in ("L","R"):
        sign=-1 if side=="L" else 1
        # Pocket flaps and welt seam.
        x = sign * .245
        coords = [(x - .075, .686), (x + .075, .686), (x + .064, .625), (x - .064, .625)]
        # Keep the edge treatment well below the 18 mm panel depth. The old
        # 12 mm bevel collapsed several corner faces into near-zero triangles
        # in the glTF export; the shallower bevel preserves the same silhouette.
        poly_prism("front pocket flap " + side, coords, -.275, .018, jacket, "spine", .003)
        stroke("pocket welt " + side, [(x - .075, -.298, .700), (x + .075, -.298, .700)], .0032, trim, "spine", 1)
    # shirt placket, carved toggles/buttons, stitching and tailoring darts
    for z in (.69, .60):
        ball("small horn jacket button", (0, -.300, z), (.012, .010, .015), buttons, "spine", 12, 8)
    for sign in (-1, 1):
        stroke("tailored shoulder seam", [(sign * .30, -.06, .91), (sign * .37, -.12, .84), (sign * .35, -.19, .66)], .004, trim, "spine", 1)
    # A curved jacket hem and fine stitch dashes across cuffs.
    stroke("jacket lower welt", [(-.34, -.22, .48), (-.18, -.27, .445), (0, -.282, .44), (.18, -.27, .445), (.34, -.22, .48)], .006, trim, "spine", 1)
    return fur, light, pants, jacket, trim


def add_tail_or_wings(character, cfg):
    if character == "Fox":
        tail = material("Fox tail russet", (.65, .16, .045, 1), .78)
        cream = material("Fox tail cream tip", (.97, .78, .55, 1), .82)
        segment("tail root volume", (.23, .10, .48), (.45, .24, .58), .12, tail, "tail.base", 1.3)
        segment("tail plume volume", (.43, .24, .58), (.66, .34, .78), .15, tail, "tail.mid", 1.12)
        segment("tail cream brush", (.62, .34, .78), (.78, .35, .91), .102, cream, "tail.tip", .9)
        for i in range(7):
            x = .46 + i * .042
            tuft("tail plume feather", (x, .77 + i * .018), (x + .075, .82 + i * .018), .055, .19 + i * .012,
                 cream if i >= 4 else tail, "tail.mid" if i < 5 else "tail.tip")
    if character == "Wolf":
        # A restrained silver brush silhouette peeks behind the left hip.
        fur = material("Wolf tail silver", cfg["light"], .81)
        segment("wolf tail root", (-.22, .20, .46), (-.42, .32, .40), .10, fur, "pelvis", 1.0)
        segment("wolf tail tip", (-.42, .32, .40), (-.58, .34, .52), .075, fur, "pelvis", .9)


def add_fabric_detail(character, cfg):
    trim = material(character + " fine seam", cfg["trim"], .38, .06)
    fiber = material(character + " raised stitch", tuple(min(1, c * .85 + .08) for c in cfg["trim"][:3]) + (1,), .54)
    # Fine, restrained tailoring follows cloth panels instead of outlining a badge.
    for side in (-1, 1):
        for i in range(5):
            z = .51 + i * .034
            stroke("jacket hem stitch", [(side * .275, -.296, z), (side * .283, -.297, z + .010)], .0018, fiber, "spine", 1)
        for i in range(3):
            x = side * (.20 + i * .034)
            stroke("pocket edge stitch", [(x, -.300, .644), (x + side * .012, -.300, .650)], .0016, fiber, "spine", 1)
    if character == "Fox":
        gold = material("Fox satin thread", (.84, .47, .12, 1), .48, .12)
        # Long split coat tails flare behind the hips and stay on the torso skin.
        for sign in (-1, 1):
            coords = [(sign * .18, .77), (sign * .34, .72), (sign * .42, .48),
                      (sign * .33, .39), (sign * .25, .51), (sign * .15, .55)]
            coat_tail = material("Fox coat tail satin", cfg["jacket"], .43)
            poly_prism("Fox flowing coat tail", coords, .18, .055, coat_tail, "spine", .018)
            stroke("Fox coat tail welt", [(sign * .18, .122, .76), (sign * .33, .122, .68),
                                           (sign * .39, .122, .50), (sign * .32, .122, .42)], .003, gold, "spine", 1)
    if character == "Wolf":
        silver = material("Wolf silver embroidery", (.61, .67, .75, 1), .32, .28)
        for sign in (-1, 1):
            stroke("Wolf pocket seam", [(sign * .18, -.300, .68), (sign * .30, -.300, .68)], .0022, silver, "spine", 1)


def join_meshes(character, rig):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in MESH_OBJECTS:
        if len(obj.data.uv_layers)==1:
            obj.data.uv_layers[0].name="UVMap"
        obj.select_set(True)
    active = MESH_OBJECTS[0]
    bpy.context.view_layer.objects.active = active
    bpy.ops.object.join()
    mesh = bpy.context.object
    mesh.name = character + " · sculpted cast mesh"
    mesh.data.name = character + " watertight detail groups"
    # Joining into the first primitive leaves that primitive's object origin
    # on the combined mesh. Bake it into vertices before the identity-root export.
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.parent = rig
    mesh.matrix_parent_inverse = rig.matrix_world.inverted()
    mod = mesh.modifiers.new("Articulated skin", "ARMATURE")
    mod.object = rig
    mod.use_vertex_groups = True
    mod.use_bone_envelopes = False
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = rig
    MESH_OBJECTS.clear()
    return mesh


def key_bone(rig, name, frame, rotation=None, location=None, scale=None):
    bone = rig.pose.bones.get(name)
    if not bone:
        return
    bone.rotation_mode = "XYZ"
    if rotation is not None:
        bone.rotation_euler = rotation
        bone.keyframe_insert(data_path="rotation_euler", frame=frame, group=name)
    if location is not None:
        bone.location = location
        bone.keyframe_insert(data_path="location", frame=frame, group=name)
    if scale is not None:
        bone.scale = scale
        bone.keyframe_insert(data_path="scale", frame=frame, group=name)


def animate(rig, character):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 1, LAST_FRAME
    rig.animation_data_create()
    action = bpy.data.actions.new("Take")
    action.use_fake_user = True
    rig.animation_data.action = action
    action_frame_data = {}
    gesture_bone = {"Wolf": "hand.R", "Fox": "hand.R", "Bat": "wing.R"}[character]
    for frame in FRAME_TICKS:
        phase = (frame - 1) / 192 * math.tau
        breath = 1 + .009 * math.sin(phase)
        key_bone(rig, "spine", frame, scale=(1, 1, breath))
        key_bone(rig, "head", frame, rotation=(.018 * math.sin(phase), .020 * math.sin(phase * .5), .012 * math.cos(phase)))
        if character == "Wolf":
            key_bone(rig, "hand.R", frame, rotation=(.01 * math.sin(phase), .012 * math.cos(phase), .014 * math.sin(phase)))
            key_bone(rig, "ear.L", frame, rotation=(.006 * math.sin(phase), 0, .01 * math.sin(phase)))
            key_bone(rig, "ear.R", frame, rotation=(-.006 * math.sin(phase), 0, -.01 * math.sin(phase)))
        elif character == "Fox":
            key_bone(rig, "hand.R", frame, rotation=(.012 * math.sin(phase), .008 * math.cos(phase), .015 * math.sin(phase)))
            key_bone(rig, "tail.mid", frame, rotation=(.015 * math.sin(phase), .10 * math.sin(phase), .035 * math.cos(phase)))
            key_bone(rig, "tail.tip", frame, rotation=(0, .12 * math.sin(phase + .4), .045 * math.cos(phase + .4)))
        else:
            key_bone(rig, "wing.L", frame, rotation=(.02 * math.sin(phase), .045 * math.sin(phase), .025 * math.cos(phase)))
            key_bone(rig, "wing.R", frame, rotation=(-.02 * math.sin(phase), -.045 * math.sin(phase), -.025 * math.cos(phase)))
            key_bone(rig, "hand.R", frame, rotation=(.01 * math.sin(phase), .012 * math.cos(phase), 0))
        # Pointing/wave beat (49–120), with eased in/out shoulders and gaze.
        if 49 <= frame <= 120:
            blend = math.sin(math.pi * (frame - 49) / 71)
            if character == "Wolf":
                key_bone(rig, "head", frame, rotation=(.035, -.09 * blend, .03 * blend))
                key_bone(rig, "hand.R", frame, rotation=(.08 * blend, .02, .13 * blend))
            elif character == "Fox":
                key_bone(rig, "head", frame, rotation=(.02, .075 * blend, -.035 * blend))
                key_bone(rig, "hand.R", frame, rotation=(.035 * blend, -.04 * blend, -.08 * blend))
                key_bone(rig, "tail.tip", frame, rotation=(0, .17 * blend, .10 * blend))
            else:
                key_bone(rig, "head", frame, rotation=(.015, -.06 * blend, .025 * blend))
                key_bone(rig, "wing.R", frame, rotation=(.02 * blend, -.11 * blend, -.045 * blend))
                key_bone(rig, "wing.L", frame, rotation=(-.02 * blend, .08 * blend, .04 * blend))
        # Timed blinks: thin upper lid travels down and back in under six frames.
        for start in (25, 66, 108, 154, 185):
            if frame == start:
                key_bone(rig, "lid.upper.L", frame, location=(0, 0, 0))
                key_bone(rig, "lid.upper.R", frame, location=(0, 0, 0))
            if frame == start + 1:
                key_bone(rig, "lid.upper.L", frame, location=(0, 0, -.075))
                key_bone(rig, "lid.upper.R", frame, location=(0, 0, -.075))
            if frame == start + 3:
                key_bone(rig, "lid.upper.L", frame, location=(0, 0, -.075))
                key_bone(rig, "lid.upper.R", frame, location=(0, 0, -.075))
            if frame == start + 5:
                key_bone(rig, "lid.upper.L", frame, location=(0, 0, 0))
                key_bone(rig, "lid.upper.R", frame, location=(0, 0, 0))
        action_frame_data[frame] = True
    # Exact matching repeat endpoints and curve-friendly interpolation.
    for bone_name in ("spine", "head", "hand.R", "wing.L", "wing.R", "tail.mid", "tail.tip", "lid.upper.L", "lid.upper.R"):
        bone = rig.pose.bones.get(bone_name)
        if not bone:
            continue
        if bone_name in ("spine",):
            key_bone(rig, bone_name, 1, scale=(1, 1, 1))
            key_bone(rig, bone_name, LAST_FRAME, scale=(1, 1, 1))
        else:
            key_bone(rig, bone_name, 1, rotation=(0, 0, 0), location=(0, 0, 0))
            key_bone(rig, bone_name, LAST_FRAME, rotation=(0, 0, 0), location=(0, 0, 0))
    for fc in action.fcurves:
        for key in fc.keyframe_points:
            key.interpolation = "BEZIER"
            key.handle_left_type = "AUTO_CLAMPED"
            key.handle_right_type = "AUTO_CLAMPED"
    scene.frame_set(1)
    return action


def add_proof_stage(character, cfg):
    proof = bpy.data.collections.new("PROOF ONLY · excluded from GLB")
    bpy.context.scene.collection.children.link(proof)
    created = []
    def place(obj):
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        proof.objects.link(obj)
        created.append(obj)
        return obj
    def box(name, location, scale, mat, bevel):
        bpy.ops.mesh.primitive_cube_add(size=1, location=location)
        obj = bpy.context.object; obj.name = name; obj.scale = scale
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if bevel:
            mod = obj.modifiers.new("Soft furniture corners", "BEVEL"); mod.width = bevel; mod.segments = 3
            obj.modifiers.new("Proof normals", "WEIGHTED_NORMAL")
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.ops.object.modifier_apply(modifier=obj.modifiers[-1].name)
        obj.data.materials.append(mat)
        return place(obj)
    # A dark indigo presentation cyclorama, and a separate wooden table positioned to the shared convention.
    floor = material("Proof midnight floor", (.026, .041, .09, 1), .38, .08)
    wall = material("Proof cobalt backdrop", (.06, .09, .18, 1), .55)
    wood = material("Proof stained walnut", (.12, .055, .045, 1), .34, .05, .08)
    edge = material("Proof brass desk edge", (.55, .31, .09, 1), .28, .61)
    box("proof ground", (0, 0, -.10), (8, 8, .20), floor, .06)
    box("proof background", (0, 1.5, 2.1), (7, .12, 4.2), wall, .08)
    box("proof desk top", (0, -.53, .78), (1.72, .54, .075), wood, .025)
    box("proof desk brass lip", (0, -.805, .755), (1.72, .025, .025), edge, .008)
    box("proof desk left leg", (-.68, -.25, .39), (.065, .065, .72), wood, .015)
    box("proof desk right leg", (.68, -.25, .39), (.065, .065, .72), wood, .015)
    # A closed, unbranded slate laptop sits to the actor's +X with the screen held low and unobtrusive.
    slate = material("Proof slate enamel", (.055, .09, .16, 1), .25, .28, .15)
    box("proof laptop base", (.78, -.55, .825), (.36, .26, .035), slate, .012)
    box("proof laptop display", (.78, -.34, .965), (.36, .025, .27), slate, .012)
    display = material("Proof idle display", (.12, .23, .38, 1), .3, .1)
    box("proof display inset", (.78, -.359, .965), (.31, .009, .21), display, .006)
    # Camera and area lights are only in the saved studio master, never selected for actor GLB export.
    camera_data = bpy.data.cameras.new("Twilight proof 36mm")
    camera = bpy.data.objects.new("Twilight proof camera", camera_data); proof.objects.link(camera)
    camera.location = (.42, -3.30, 1.72)
    target = Vector((.04, -.02, 1.29))
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera_data.lens = 49
    bpy.context.scene.camera = camera
    def area(name, pos, target_pt, power, color, size, shape="DISK", size_y=None):
        data = bpy.data.lights.new(name, "AREA"); data.energy = power; data.color = color
        data.shape = shape; data.size = size
        if size_y is not None and shape == "RECTANGLE": data.size_y = size_y
        obj = bpy.data.objects.new(name, data); proof.objects.link(obj); obj.location = pos
        obj.rotation_euler = (Vector(target_pt) - obj.location).to_track_quat("-Z", "Y").to_euler()
        created.append(obj)
        return obj
    area("Proof warm key", (-2.4, -2.3, 3.0), (0, 0, 1.05), 250, (1.0, .72, .52), 2.4)
    area("Proof cool fill", (2.3, -2.0, 2.0), (0, 0, 1.0), 130, (.48, .66, 1.0), 2.1)
    area("Proof rim", (0.4, .9, 2.8), (0, 0, 1.15), 260, (.45, .68, 1.0), 1.8)
    area("Proof soft eye card", (-.1, -3.1, 1.8), (0, -.1, 1.4), 65, (1.0, .93, .82), 1.0, "RECTANGLE", .5)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 42
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.render.filepath = str(PROOF / (character.lower() + "-hero.png"))
    scene.world = bpy.data.worlds.new(character + " twilight proof world")
    scene.world.color = (.025, .035, .07)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.frame_set(72)
    return proof, created


def cleanup_proof(proof, created):
    bpy.context.scene.camera = None
    for obj in list(created):
        if obj.name in bpy.data.objects:
            bpy.data.objects.remove(obj, do_unlink=True)
    if proof.name in bpy.data.collections:
        bpy.data.collections.remove(proof)


def mesh_stats(mesh):
    evaluated = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
    data = evaluated.to_mesh()
    triangles = sum(len(poly.vertices) - 2 for poly in data.polygons)
    vertices = len(data.vertices)
    evaluated.to_mesh_clear()
    return {"vertices": vertices, "triangles": triangles, "materials": len(mesh.data.materials),
            "deform_groups": len(mesh.vertex_groups)}


def normalize_take_name(path):
    payload = path.read_bytes()
    magic, version, total = struct.unpack_from("<III", payload, 0)
    if magic != 0x46546C67 or version != 2 or total != len(payload):
        raise RuntimeError("invalid glTF binary header for " + path.name)
    chunks = []
    pos = 12
    while pos < len(payload):
        size, kind = struct.unpack_from("<II", payload, pos)
        start = pos + 8
        chunks.append([kind, payload[start:start + size]])
        pos = start + size
    json_chunks = [chunk for chunk in chunks if chunk[0] == 0x4E4F534A]
    if len(json_chunks) != 1:
        raise RuntimeError("expected one glTF JSON chunk")
    doc = json.loads(json_chunks[0][1].decode("utf-8"))
    animations = doc.get("animations", [])
    if len(animations) != 1:
        raise RuntimeError("expected exactly one exported Take animation")
    animations[0]["name"] = "Take"
    buffers = doc.get("buffers", [])
    views = doc.get("bufferViews", [])
    accessors = doc.get("accessors", [])
    binary_chunks = [chunk for chunk in chunks if chunk[0] == 0x004E4942]
    if len(binary_chunks) != 1 or not buffers:
        raise RuntimeError("expected one glTF binary buffer")
    binary = bytearray(binary_chunks[0][1])
    shifted = set()
    input_indices = [sampler.get("input") for sampler in animations[0].get("samplers", [])]
    time_origin = min(accessors[index]["min"][0] for index in input_indices
                      if index is not None and index < len(accessors))
    for sampler in animations[0].get("samplers", []):
        accessor_index = sampler.get("input")
        if accessor_index in shifted:
            continue
        if accessor_index is None or accessor_index >= len(accessors):
            raise RuntimeError("animation input accessor is missing")
        accessor = accessors[accessor_index]
        if accessor.get("componentType") != 5126 or accessor.get("type") != "SCALAR":
            raise RuntimeError("animation time input is not float32 scalar data")
        view = views[accessor["bufferView"]]
        if view.get("byteStride", 4) != 4:
            raise RuntimeError("unexpected animation time accessor stride")
        count = accessor["count"]
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        values = list(struct.unpack_from("<%df" % count, binary, offset))
        values = [value - time_origin for value in values]
        struct.pack_into("<%df" % count, binary, offset, *values)
        accessor["min"], accessor["max"] = [min(values)], [max(values)]
        shifted.add(accessor_index)
    binary_chunks[0][1] = bytes(binary)
    json_bytes = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_bytes += b" " * ((-len(json_bytes)) % 4)
    json_chunks[0][1] = json_bytes
    body = b"".join(struct.pack("<II", len(data), kind) + data for kind, data in chunks)
    path.write_bytes(struct.pack("<III", magic, version, 12 + len(body)) + body)


def glb_stats(path):
    payload = path.read_bytes()
    magic, version, total = struct.unpack_from("<III", payload, 0)
    if magic != 0x46546C67 or version != 2 or total != len(payload):
        raise RuntimeError("invalid glTF binary header for " + path.name)
    size, kind = struct.unpack_from("<II", payload, 12)
    if kind != 0x4E4F534A:
        raise RuntimeError("glTF JSON chunk missing")
    doc = json.loads(payload[20:20 + size].decode("utf-8"))
    binary = b""
    chunk_offset = 12
    while chunk_offset < len(payload):
        chunk_size, chunk_kind = struct.unpack_from("<II", payload, chunk_offset)
        chunk_offset += 8
        chunk_data = payload[chunk_offset:chunk_offset + chunk_size]
        chunk_offset += chunk_size
        if chunk_kind == 0x004E4942:
            binary = chunk_data
    nodes = doc.get("nodes", [])
    meshes = doc.get("meshes", [])
    anims = doc.get("animations", [])
    accessors = doc.get("accessors", [])
    clip_ranges = []
    for animation in anims:
        times = []
        for sampler in animation.get("samplers", []):
            accessor_index = sampler.get("input")
            if accessor_index is not None and accessor_index < len(accessors):
                accessor = accessors[accessor_index]
                if accessor.get("min") and accessor.get("max"):
                    times.extend((accessor["min"][0], accessor["max"][0]))
        clip_ranges.append([min(times), max(times)] if times else None)
    eye_bounds = {}
    degenerate_triangles = 0
    degenerate_by_material = {}
    materials = doc.get("materials", [])

    def accessor_values(index):
        accessor = accessors[index]
        view = doc["bufferViews"][accessor["bufferView"]]
        component = {5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}[accessor["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[accessor["type"]]
        fmt, component_bytes = component
        stride = view.get("byteStride", component_bytes * width)
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return [struct.unpack_from("<" + fmt * width, binary, start + row * stride)
                for row in range(accessor["count"])]

    for mesh in meshes:
        for primitive in mesh.get("primitives", []):
            material_index = primitive.get("material")
            position_index = primitive.get("attributes", {}).get("POSITION")
            if material_index is None or position_index is None or material_index >= len(materials):
                continue
            name = materials[material_index].get("name", "")
            positions = accessor_values(position_index)
            indices = (accessor_values(primitive["indices"]) if "indices" in primitive
                       else [(index,) for index in range(len(positions))])
            count = 0
            for offset in range(0, len(indices) // 3 * 3, 3):
                a, b, c = (positions[int(indices[offset + item][0])] for item in range(3))
                ab = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
                ac = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
                cross = (ab[1] * ac[2] - ab[2] * ac[1],
                         ab[2] * ac[0] - ab[0] * ac[2],
                         ab[0] * ac[1] - ab[1] * ac[0])
                if sum(value * value for value in cross) <= 1e-20:
                    count += 1
            degenerate_triangles += count
            if count:
                degenerate_by_material[name] = degenerate_by_material.get(name, 0) + count
            if "painted cornea" not in name.lower():
                continue
            accessor = accessors[position_index]
            if accessor.get("min") and accessor.get("max"):
                eye_bounds[name] = {"min_y": accessor["min"][1], "max_y": accessor["max"][1],
                                    "center_y": (accessor["min"][1] + accessor["max"][1]) * .5}
    return {"bytes": len(payload), "nodes": len(nodes), "meshes": len(meshes),
            "animations": [{"name": animation.get("name"), "channels": len(animation.get("channels", [])),
                            "samplers": len(animation.get("samplers", [])), "seconds": clip_ranges[index]}
                           for index, animation in enumerate(anims)],
            "degenerate_triangles": degenerate_triangles,
            "degenerate_by_material": degenerate_by_material,
            "cornea_position_bounds": eye_bounds,
            "extensions": doc.get("extensionsUsed", [])}


def build_one(character, cfg):
    global MESH_OBJECTS, MATERIALS
    MESH_OBJECTS = []
    MATERIALS = {}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 1, LAST_FRAME
    scene.unit_settings.system = "METRIC"
    rig, specs = make_rig(character, character == "Bat", character == "Fox")
    add_body(character, cfg)
    import runpy
    offset = len(MESH_OBJECTS)
    portrait = runpy.run_path(str(ARTIFACTS/"faces.py"),init_globals=dict(
        material=material,ball=ball,ring_mesh=ring_mesh,stroke=stroke))
    portrait["build"](character,cfg)
    for obj in MESH_OBJECTS[offset:]:
        obj.location.z -= .040
    portrait["tailored"](character,cfg)
    portrait["hands"](character,cfg,arms(character))
    if character=="Bat":
        portrait["fly"](character)
    else:
        add_tail_or_wings(character, cfg)
    add_fabric_detail(character, cfg)
    mesh = join_meshes(character, rig)
    runpy.run_path(str(ARTIFACTS.parent/"expression.py"))["attach"](rig,mesh,character)
    action = animate(rig, character)
    # Root identity is a hard interface requirement.
    rig.location = (0, 0, 0); rig.rotation_euler = (0, 0, 0); rig.scale = (1, 1, 1)
    mesh.location = (0, 0, 0); mesh.rotation_euler = (0, 0, 0); mesh.scale = (1, 1, 1)
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in (rig, mesh))
    bpy.context.view_layer.objects.active = rig
    glb_path = OUT / cfg["file"]
    bpy.ops.export_scene.gltf(filepath=str(glb_path), export_format="GLB", use_selection=True,
                              export_animations=True, export_animation_mode="SCENE",
                              export_nla_strips=False, export_force_sampling=True, export_apply=True,
                              export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT")
    normalize_take_name(glb_path)
    stats = mesh_stats(mesh)
    bin_info = glb_stats(glb_path)
    master_path = PROOF / (character.lower() + "-master.blend")
    render_path = PROOF / (character.lower() + "-hero.png")
    if not EXPORTS_ONLY:
        proof_collection, proof_objects = add_proof_stage(character, cfg)
        bpy.ops.wm.save_as_mainfile(filepath=str(master_path), compress=True)
        bpy.context.scene.render.filepath = str(render_path)
        bpy.ops.render.render(write_still=True)
        render_path = Path(bpy.context.scene.render.filepath)
        cleanup_proof(proof_collection, proof_objects)
    return {
        "character": character, "glb": str(glb_path.relative_to(ROOT)), "sha256": sha(glb_path),
        "master": str(master_path.relative_to(ROOT)), "hero_render": str(render_path.relative_to(ROOT)),
        "mesh": stats, "glb": {"path": str(glb_path.relative_to(ROOT)), **bin_info},
        "root_transform": {"location": list(rig.location), "rotation": list(rig.rotation_euler), "scale": list(rig.scale)},
        "armature_bones": [bone.name for bone in rig.data.bones], "action": action.name,
        "action_frame_range": [round(action.frame_range[0], 3), round(action.frame_range[1], 3)],
        "scene_fps": scene.render.fps,
    }


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    PROOF.mkdir(parents=True, exist_ok=True)
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    report = {"schema": "wc-twilight-cast-v1", "status": "INCOMPLETE", "source_images": {}, "characters": []}
    for character in CHARACTERS:
        for extension in ("jpg", "png"):
            image = ART / (character + "." + extension)
            if image.is_file(): report["source_images"][str(image.relative_to(ROOT))] = sha(image)
    for character, cfg in CHARACTERS.items():
        report["characters"].append(build_one(character, cfg))
    report["status"] = "PASS" if all(len(item["glb"].get("animations", [])) == 1
                                       and item["glb"]["animations"][0].get("name") == "Take"
                                       and item["glb"]["animations"][0].get("seconds") is not None
                                       and abs(item["glb"]["animations"][0]["seconds"][0]) < 1e-6
                                       and abs(item["glb"]["animations"][0]["seconds"][1] - 8.0) < 1e-6
                                       and item["glb"]["bytes"] < 8 * 1024 * 1024
                                       and item["glb"]["degenerate_triangles"] == 0
                                       and item["mesh"]["triangles"] < 125000
                                       and item["mesh"]["materials"] <= 60
                                       and any(abs(bound["center_y"] - 1.455) <= .005
                                               for bound in item["glb"].get("cornea_position_bounds", {}).values())
                                       and item["root_transform"] == {"location": [0.0, 0.0, 0.0],
                                                                      "rotation": [0.0, 0.0, 0.0],
                                                                      "scale": [1.0, 1.0, 1.0]}
                                       for item in report["characters"]) else "FAIL"
    report["proof_scope"] = "Only the rig and skinned mesh are shipped. Optional Cycles inspection requires a separate render pass."
    report_path = ARTIFACTS / "report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"status": report["status"], "characters": [
        {"character": entry["character"], "triangles": entry["mesh"]["triangles"],
         "glb_bytes": entry["glb"]["bytes"], "animations": entry["glb"]["animations"]}
        for entry in report["characters"]]}, indent=2))


if __name__ == "__main__":
    main()
