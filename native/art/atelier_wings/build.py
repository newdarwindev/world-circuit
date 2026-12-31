#!/usr/bin/env python3
"""Build four original raised feather-sleeve assets for the Regalia S3 lane."""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]
PRIVATE = ROOT / "private/dec31/atelier/atelier_wings"
OUT = PRIVATE
SPECS = {
    "Owl": {"coat": (.18, .43, .30, 1), "shade": (.075, .22, .18, 1),
            "light": (.88, .72, .48, 1), "lining": (.20, .32, .27, 1),
            "trim": (.91, .48, .62, 1), "cord": (.07, .28, .25, 1),
            "toggle": (.06, .23, .21, 1), "brass": (.58, .35, .11, 1),
            "thread": (.98, .72, .65, 1), "feather_a": (.52, .32, .19, 1),
            "feather_b": (.82, .67, .45, 1), "feather_c": (.97, .89, .72, 1)},
    "Eagle": {"coat": (.77, .55, .18, 1), "shade": (.37, .22, .08, 1),
              "light": (.96, .78, .40, 1), "lining": (.29, .20, .11, 1),
              "trim": (.42, .67, .32, 1), "cord": (.67, .36, .10, 1),
              "toggle": (.68, .33, .09, 1), "brass": (.70, .43, .10, 1),
              "thread": (.98, .85, .52, 1), "feather_a": (.34, .20, .09, 1),
              "feather_b": (.68, .43, .18, 1), "feather_c": (.98, .82, .48, 1)},
}
MATS = {}
OBJECTS = []


def mat(name, color, roughness=.55, metallic=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    MATS[name] = m
    return m


def object_mesh(name, verts, faces, material_slots, indices=None, smooth=True):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    for material in material_slots:
        mesh.materials.append(material)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if indices:
        for poly, index in zip(mesh.polygons, indices):
            poly.material_index = index
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
    OBJECTS.append(obj)
    return obj


def sweep_tube(name, points, radii, material, sides=16):
    points = [Vector(p) for p in points]
    verts, faces = [], []
    for i, center in enumerate(points):
        prev = points[max(0, i - 1)]
        nxt = points[min(len(points) - 1, i + 1)]
        tangent = (nxt - prev).normalized()
        ref = Vector((0, 1, 0))
        if abs(tangent.dot(ref)) > .93:
            ref = Vector((1, 0, 0))
        u = tangent.cross(ref).normalized()
        v = tangent.cross(u).normalized()
        for j in range(sides):
            a = math.tau * j / sides
            verts.append(tuple(center + radii[i] * (math.cos(a) * u + math.sin(a) * v)))
    for i in range(len(points) - 1):
        for j in range(sides):
            a = i * sides + j
            b = i * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides - 1, -1, -1)))
    faces.append(tuple((len(points) - 1) * sides + j for j in range(sides)))
    return object_mesh(name, verts, faces, [material])


def tube_between(name, a, b, radius, material, sides=8):
    a, b = Vector(a), Vector(b)
    return sweep_tube(name, [a, a.lerp(b, .5), b], [radius * .55, radius, radius * .42], material, sides)


def catmull_path(points, samples_each=8):
    ps = [Vector(p) for p in points]
    out = []
    for i in range(len(ps) - 1):
        p0, p1 = ps[max(0, i - 1)], ps[i]
        p2, p3 = ps[i + 1], ps[min(len(ps) - 1, i + 2)]
        for k in range(samples_each):
            t = k / samples_each
            t2, t3 = t * t, t * t * t
            q = .5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append(q)
    out.append(ps[-1])
    return out


def make_sleeve(side, cfg):
    sign = -1 if side == "left" else 1
    shoulder = (sign * .32, 0.0, .923)
    elbow = (sign * .47, -.108, .620)
    wrist = (sign * .536, -.256, 1.054)
    path = catmull_path([shoulder, (sign * .392, -.055, .72), elbow,
                         (sign * .515, -.19, .82), wrist], 7)
    # Radius is full at the shoulder, then follows a fitted tapered sleeve to the cuff.
    anchors = [(0, .158), (.18, .151), (.39, .132), (.53, .132), (.72, .111), (.90, .096), (1, .086)]
    radii = []
    for i in range(len(path)):
        t = i / (len(path) - 1)
        for j in range(len(anchors) - 1):
            if anchors[j][0] <= t <= anchors[j + 1][0]:
                t0, r0 = anchors[j]; t1, r1 = anchors[j + 1]
                f = (t - t0) / (t1 - t0)
                radii.append(r0 + (r1 - r0) * f)
                break
    sleeve = sweep_tube("{} {} fitted toggle-coat sleeve".format(cfg["name"], side), path, radii,
                        MATS["Coat"], 24)
    # A thin rolled cuff and inset lining read as cloth layers around the exact wrist.
    cpath = catmull_path([Vector(wrist) - Vector((0, -.035, .025)), wrist], 5)
    sweep_tube(side + " padded turned cuff", cpath, [.090, .089, .087, .085, .082, .080], MATS["Trim"], 28)
    sweep_tube(side + " cuff lining", cpath, [.071, .070, .068, .066, .063, .061], MATS["Lining"], 24)
    light_path = [Vector(p) + Vector((0, -.070, 0)) for p in cpath]
    sweep_tube(side + " cuff highlight piping", light_path, [.0032] * len(light_path), MATS["Light"], 8)
    # A small stitched cord toggle echoes the portrait coats while staying clear
    # of the hand and without adding a medallion or gem stack.
    base = Vector(wrist) + Vector((0, -.074, -.022))
    loop = [base + Vector((signx * .024 * math.cos(a), 0, .024 * math.sin(a)))
            for signx, angles in ((1, [0, .8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]),) for a in angles]
    loop.append(loop[0])
    sweep_tube(side + " cuff frog cord", loop, [.0032] * len(loop), MATS["Cord"], 7)
    tube_between(side + " cuff toggle bar", base + Vector((-.015, -.008, 0)),
                 base + Vector((.015, -.008, 0)), .006, MATS["Toggle"], 8)
    # Curved piping and four shallow elbow folds, all anchored on the cloth surface.
    for k in range(3):
        z = .69 + .035 * k
        x = sign * (.458 + .011 * k)
        sweep_tube("{} elbow fold {}".format(side, k),
                   [(x - sign * .034, -.190, z), (x, -.204, z + .012), (x + sign * .033, -.19, z + .021)],
                   [.0014, .0033, .0012], MATS["Shade"], 7)
    # Sleeve seam runs from the shoulder crown, around the elbow, and into the cuff.
    seam_points = [Vector(p) + Vector((0, -r * .78, 0)) for p, r in zip(path[::2], radii[::2])]
    sweep_tube(side + " covered leading-edge piping", seam_points, [.0035] * len(seam_points), MATS["Trim"], 8)
    center_seam = [Vector(p) + Vector((0, -r * .62, r * .18)) for p, r in zip(path[::3], radii[::3])]
    sweep_tube(side + " raised sleeve seam", center_seam, [.0015] * len(center_seam), MATS["Thread"], 7)
    # Embroidered scallops and small bartacks at the cuff, no medallion stack.
    for i in range(5):
        angle = math.tau * i / 5
        p0 = (wrist[0] + .066 * math.cos(angle), wrist[1] - .018, wrist[2] + .066 * math.sin(angle))
        p1 = (wrist[0] + .066 * math.cos(angle + .17), wrist[1] - .023, wrist[2] + .066 * math.sin(angle + .17))
        tube_between(side + " cuff bartack", p0, p1, .0018, MATS["Brass"], 6)


def feather_mesh(name, start, end, cfg, color_index, plane="front", bend=(0, 0, 0), width=.05, barbules=True):
    start, end, bend = Vector(start), Vector(end), Vector(bend)
    nrows, around = 17, 12
    verts, faces, mids = [], [], []
    for i in range(nrows):
        t = i / (nrows - 1)
        center = start.lerp(end, t) + bend * math.sin(math.pi * t)
        if plane == "front":
            wide = Vector((1, 0, 0))
            normal = Vector((0, -1, 0))
        else:
            wide = Vector((0, 1, 0))
            normal = Vector((1, 0, 0))
        # Smooth lance shape with rounded shoulder and naturally tapered tip.
        # A broad, rounded feather profile stays full close to the tip instead
        # of collapsing into the long sharp prongs in the earlier version.
        shape = max(0.025, math.sin(math.pi * (.015 + .97 * t)) ** .42)
        halfw = width * shape
        thick = .010 * shape
        for j in range(around):
            a = math.tau * j / around
            verts.append(tuple(center + wide * (halfw * math.cos(a)) + normal * (thick * math.sin(a))))
    for i in range(nrows - 1):
        for j in range(around):
            a = i * around + j
            b = i * around + (j + 1) % around
            faces.append((a, b, b + around, a + around))
            bar = 0 if color_index == 1 else 1
            mids.append(bar if i in (4, 9) else color_index)
    last_ring = (nrows - 1) * around
    # Close the small rounded ends with face centers. Keeping an end ring
    # avoids the long needle point that made the earlier feathers read as prongs.
    start_cap = len(verts)
    verts.append(tuple(start))
    end_cap = len(verts)
    verts.append(tuple(end))
    for j in range(around):
        faces.append((start_cap, (j + 1) % around, j))
        mids.append(color_index)
        faces.append((end_cap, last_ring + j, last_ring + (j + 1) % around))
        mids.append(2 if color_index != 2 else color_index)
    obj = object_mesh(name, verts, faces, [MATS["feather shade"], MATS["feather light"], MATS["feather edge"]], mids)
    # Central rachis and fine paired barbules are raised geometry, not texture.
    if barbules:
        rachis = []
        for t in (.10, .28, .48, .68, .86):
            p = start.lerp(end, t) + bend * math.sin(math.pi * t)
            p.y -= .010 if plane == "front" else .002
            rachis.append(tuple(p))
        sweep_tube(name + " rachis thread", rachis, [.0010, .0018, .0020, .0016, .0005], MATS["Thread"], 6)
        for t in (.28, .43, .58, .73):
            center = start.lerp(end, t) + bend * math.sin(math.pi * t)
            for side in (-1, 1):
                edge = center + (Vector((1, 0, 0)) if plane == "front" else Vector((0, 1, 0))) * (side * width * .68 * math.sin(math.pi * t) ** .67)
                mid = center.lerp(edge, .52)
                mid.z += .012 * side
                mid.y -= .011 if plane == "front" else 0
                edge.y -= .009 if plane == "front" else 0
                sweep_tube(name + " barbule", [center + Vector((0, -.008 if plane == "front" else 0, 0)), mid, edge],
                           [.0004, .0010, .0003], MATS["feather light"], 6)
    return obj


def wing_membrane(name, centers, widths, material):
    path = catmull_path(centers, 7)
    verts, faces, indices = [], [], []
    across = 11
    for i, center in enumerate(path):
        t = i / (len(path) - 1)
        scaled = t * (len(widths) - 1)
        k = min(len(widths) - 2, int(scaled))
        f = scaled - k
        half = widths[k] + (widths[k + 1] - widths[k]) * f
        for j in range(across):
            u = -1 + 2 * j / (across - 1)
            # A shallow crown makes the panel sit over the sleeve with a seam edge.
            y = center.y - .012 * (1 - u * u)
            verts.append((center.x + u * half, y, center.z + .008 * (1 - u * u)))
    for i in range(len(path) - 1):
        for j in range(across - 1):
            a = i * across + j
            faces.append((a, a + 1, a + 1 + across, a + across))
            indices.append(1 if (i // 7 + j // 3) % 4 == 0 else 0)
    return object_mesh(name, verts, faces, [material, MATS["feather shade"]], indices)


def make_folded_wing(side, bird, cfg):
    sign = -1 if side == "left" else 1
    # Keep the Owl mantle within the same warm layered feather palette; the
    # coat material remains reserved for its padded sleeve body.
    membrane = MATS["feather shade"] if bird == "Owl" else MATS["Shade"]
    shoulder = (sign * .32, 0.0, .923)
    elbow = (sign * .47, -.108, .620)
    wrist = (sign * .536, -.256, 1.054)
    left_contact = (-.438, -.408, 1.345)
    # Both wings keep a small front-facing feather width; the raised right
    # silhouette stays narrow overall while its shoulder and cuff stay solid.
    front = "front"
    if side == "left":
        wing_membrane(bird + " left folded wing mantle",
                      [(-.47, -.208, .625), (-.505, -.286, .79), (-.536, -.326, 1.045),
                       (-.485, -.371, 1.20), left_contact],
                      [.060, .105, .130, .090, .028], membrane)
        # Quiet turned edge and a fine stitched curve define the folded mantle.
        sweep_tube(bird + " left mantle piping",
                   [(-.43, -.22, .67), (-.42, -.31, .88), (-.44, -.36, 1.10), (-.438, -.403, 1.31)],
                   [.0012, .0022, .0019, .0004], MATS["Trim"], 7)
    else:
        wing_membrane(bird + " right edge-on mantle",
                      [(sign * .47, -.205, .635), (sign * .515, -.285, .91),
                       (sign * .55, -.325, 1.14), (sign * .565, -.35, 1.39)],
                      [.065, .108, .082, .018], membrane)
    # Feather epaulettes bridge the shoulder sleeve into the raised wing.
    for i in range(7):
        t = i / 6
        root = (sign * (.33 + .115 * t), -.17 - .015 * t, .91 - .26 * t)
        tip = (sign * (.53 + .055 * t), -.335 - .012 * t, .84 + .12 * t)
        feather_mesh("{} {} shoulder covert {:02d}".format(bird, side, i), root, tip,
                     cfg, (i + 2) % 3, front, (sign * .012, -.015, .035), .054 + .006 * (i % 2),
                     barbules=(i % 2 == 0))
    # Wing coverts overlap the outer forearm and sweep upward in one folded arc.
    root_xs = [sign * (.485 + i * .010) for i in range(7)]
    for i, x in enumerate(root_xs):
        t = i / 6
        root = (x, -.286 + .020 * t, .72 + .28 * t)
        if side == "left":
            tip = (sign * (.69 - .25 * t), -.365 - .022 * t, 1.06 + .23 * t)
            bend = (sign * -.035, -.018, .045)
            width = .052 + .008 * (i % 3)
        else:
            # Open greeting fan spreads outward while keeping the feather
            # vanes rounded and overlapping as one padded silhouette.
            tip = (sign * (.565 + .125 * t), -.445 + .055 * t, 1.17 + .25 * t)
            bend = (sign * .014, -.018, .030)
            width = .070 + .006 * (i % 3)
        feather_mesh("{} {} covert {:02d}".format(bird, side, i), root, tip, cfg, i % 3,
                     front, bend, width, barbules=(i % 2 == 0))
    # Long primaries form a carved, feather-layered arc from elbow to raised tip.
    primary_count = 11
    for i in range(primary_count):
        t = i / (primary_count - 1)
        root = (sign * (.462 + .065 * t), -.292 + .012 * t, .67 + .35 * t)
        if side == "left":
            x = -.70 + .262 * t
            z = 1.13 + .215 * t
            if i == primary_count - 1:
                tip = left_contact
            else:
                tip = (x, -.386 - .018 * t, z)
            bend = (sign * -.045 * (1 - t), -.028, .040)
            width = .038 + .010 * math.sin(math.pi * t)
        else:
            tip = (sign * (.575 + .105 * t), -.43 + .07 * t, 1.16 + .24 * t)
            bend = (sign * .016, -.020, .045)
            width = .060
        feather_mesh("{} {} primary {:02d}".format(bird, side, i), root, tip, cfg,
                     (i + 1) % 3, front, bend, width, barbules=True)
    # A second, shorter row adds layered vanes over the sleeve shoulder.
    for i in range(6):
        t = i / 5
        root = (sign * (.405 + .058 * t), -.235, .91 - .27 * t)
        tip = ((-.64 + .18 * t) if side == "left" else sign * .555,
               -.34 if side == "left" else -.40 + .07 * t,
               1.13 - .10 * t if side == "left" else 1.18 + .15 * t)
        feather_mesh("{} {} underwing {:02d}".format(bird, side, i), root, tip,
                     cfg, i % 3, front, (sign * -.02, -.02, .025), .036, barbules=(i % 2 == 0))
    if side == "left":
        # Two curved pincher vanes lightly meet at the bead centre. No bead is
        # exported; the owner's bead and chain stay exposed in front of the tip.
        feather_mesh(bird + " left pincher outer", (-.525, -.324, 1.245), left_contact,
                     cfg, 2, "front", (.052, -.028, .036), .028, True)
        feather_mesh(bird + " left pincher lower", (-.495, -.345, 1.225),
                     (-.438, -.406, 1.323), cfg, 1, "front", (.040, -.030, .020), .023, True)
    if side == "right":
        # Rounded palm pad anchors the greeting fan to the cuff. This is a
        # cloth volume, not a separate hand, so the imported attachment stays
        # in the owner's established sleeve transform.
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=1,
                                             location=(sign * .574, -.363, 1.170))
        palm = bpy.context.object
        palm.name = bird + " right padded greeting palm"
        palm.scale = (.075, .032, .128)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        palm.data.materials.append(MATS["feather shade"])
        for poly in palm.data.polygons: poly.use_smooth = True
        OBJECTS.append(palm)
    make_sleeve(side, cfg)


def make_scene(bird, side):
    global MATS, OBJECTS
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS, OBJECTS = {}, []
    colors = SPECS[bird]
    cfg = {"name": bird}
    MATS["Coat"] = mat("Coat", colors["coat"], .58)
    MATS["Shade"] = mat("Shade", colors["shade"], .68)
    MATS["Light"] = mat("Light", colors["light"], .62)
    MATS["Lining"] = mat("Lining", colors["lining"], .72)
    MATS["Trim"] = mat("Trim", colors["trim"], .44, .03)
    MATS["Cord"] = mat("Cord", colors["cord"], .48)
    MATS["Toggle"] = mat("Toggle", colors["toggle"], .32, .08)
    MATS["Brass"] = mat("Brass", colors["brass"], .25, .56)
    MATS["Thread"] = mat("Thread", colors["thread"], .42)
    MATS["feather shade"] = mat(bird + " feather deep", colors["feather_a"], .72)
    MATS["feather light"] = mat(bird + " feather barbule", colors["feather_b"], .61)
    MATS["feather edge"] = mat(bird + " feather edge", colors["feather_c"], .64)
    # Additional exact-use material slots travel in the export for later shader controls.
    for name in ("Lining", "Cord", "Toggle", "Brass", "Thread"):
        if MATS[name] not in [m for obj in OBJECTS for m in obj.data.materials]:
            pass
    make_folded_wing(side, bird, cfg)
    # Join into one unrigged mesh while preserving its descriptive material slots.
    bpy.ops.object.select_all(action="DESELECT")
    for obj in OBJECTS:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = OBJECTS[0]
    bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = bird + " " + side + " raised sleeve wing"
    joined.data.name = joined.name + " surfaces"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return joined


def mesh_stats(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    degenerate = 0
    min_area2 = float("inf")
    for tri in mesh.loop_triangles:
        a, b, c = (Vector(mesh.vertices[i].co) for i in tri.vertices)
        area2 = (b - a).cross(c - a).length_squared
        min_area2 = min(min_area2, area2)
        if area2 <= 1e-20:
            degenerate += 1
    coords = [v.co for v in mesh.vertices]
    bounds = {axis: [min(p[i] for p in coords), max(p[i] for p in coords)] for i, axis in enumerate("xyz")}
    return {"vertices": len(mesh.vertices), "triangles": len(mesh.loop_triangles),
            "degenerate_triangles": degenerate, "min_cross2": min_area2,
            "bounds": bounds, "materials": [m.name for m in mesh.materials]}


def proof_render(obj, bird, side):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 20
    scene.render.resolution_x = 900
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("Regalia proof world")
    scene.world.color = (.055, .070, .095)
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    scene.view_settings.exposure = -.35
    scene.render.filepath = str(PRIVATE / (bird.lower() + "-" + side + "-proof.png"))
    # Neutral studio proof stage lives only in this private Blender scene.
    bpy.ops.mesh.primitive_plane_add(size=4, location=(0, .4, .48))
    floor = bpy.context.object
    floor.name = "proof floor"
    floor.data.materials.append(mat("proof blue", (.11, .16, .22, 1), .78))
    side_center = (-.44 if side == "left" else .44)
    bpy.ops.object.camera_add(location=(side_center, -2.55, .96))
    camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 1.38
    camera.rotation_euler = (Vector((side_center, -.18, .96)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    def area(name, loc, energy, size, color):
        bpy.ops.object.light_add(type="AREA", location=loc)
        lamp = bpy.context.object
        lamp.name = name
        lamp.data.energy = energy
        lamp.data.shape = "DISK"
        lamp.data.size = size
        lamp.data.color = color
        lamp.rotation_euler = (Vector((side_center, -.1, .9)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    area("softbox key", (side_center - .7, -1.7, 2.0), 35, 1.25, (1.0, .81, .62))
    area("softbox fill", (side_center + .85, -1.0, 1.05), 18, 1.1, (.56, .75, 1.0))
    bpy.ops.render.render(write_still=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    PRIVATE.mkdir(parents=True, exist_ok=True)
    report = {"schema": "regalia-wing-assets-v1", "status": "INCOMPLETE", "assets": []}
    for bird in SPECS:
        for side in ("left", "right"):
            obj = make_scene(bird, side)
            # Both wings include swept quills built from scratch. Allocate real
            # tri-planar coordinates even on the wing that has no UV primitives.
            mesh = obj.data
            uv = mesh.uv_layers.active or mesh.uv_layers.new(name="Tailoring")
            for face in mesh.polygons:
                axis = max(range(3), key=lambda i: abs(face.normal[i]))
                for lid in face.loop_indices:
                    v = mesh.vertices[mesh.loops[lid].vertex_index].co
                    uv.data[lid].uv = (v[(axis + 1) % 3], v[(axis + 2) % 3])
            measured = mesh_stats(obj)
            if side == "left":
                contact = Vector((-.438, -.408, 1.345))
                measured["pinch_contact"] = {"target": list(contact), "nearest_vertex_error_m": min((v.co - contact).length for v in obj.data.vertices)}
            sign = -1 if side == "left" else 1
            report["assets"].append({"bird": bird, "side": side, "file": bird.lower() + "-" + side + ".glb",
                                     "mesh": measured,
                                     "sleeve_landmarks": {
                                         "shoulder_center_m": [sign * .32, 0.0, .923],
                                         "shoulder_radius_m": .151,
                                         "elbow_center_m": [sign * .47, -.108, .620],
                                         "wrist_center_m": [sign * .536, -.256, 1.054],
                                         "parent_transform": "identity; unrigged standalone mesh"}})
            out = OUT / (bird.lower() + "-" + side + ".glb")
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_selection=True,
                                      export_animations=False, export_yup=True, export_normals=True,
                                      export_texcoords=True, export_materials="EXPORT")
            proof_render(obj, bird, side)
            bpy.ops.wm.read_factory_settings(use_empty=True)
    report["status"] = "PASS" if all(a["mesh"]["triangles"] <= 28000 and a["mesh"]["degenerate_triangles"] == 0 for a in report["assets"]) else "FAIL"
    (PRIVATE / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
