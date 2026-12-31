"""Original meeting set and silent filmed-screen insert. Blender 4.5."""
import hashlib
import math
import json

import bpy


def text(name, content, at, height, material, parent=None, centered=True):
    font = bpy.data.curves.new(name, type="FONT")
    font.body = content
    font.align_x = "CENTER" if centered else "LEFT"
    font.align_y = "CENTER"
    font.size = height
    font.space_character = 1.15
    font.extrude = .001
    obj = bpy.data.objects.new(name, font)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = at
    obj.data.materials.append(material)
    if parent is None:
        obj.rotation_euler.x = math.pi/2
    return obj


def emission(label, color, strength):
    mat = bpy.data.materials.new(label)
    mat.use_nodes = True
    graph = mat.node_tree
    emitter = graph.nodes.new("ShaderNodeEmission")
    emitter.inputs[0].default_value = (*color, 1)
    emitter.inputs[1].default_value = strength
    graph.links.new(emitter.outputs[0], graph.nodes.get("Material Output").inputs["Surface"])
    return mat


def movie(root, tablet):
    folder = root / "native/project/highlights"
    entries = json.loads((folder / "index.json").read_bytes())
    path = folder / "camera-tag.ogv"
    observed = hashlib.sha256(path.read_bytes()).hexdigest()
    if observed not in {e["sha256"] for row in entries.values() if isinstance(row, list)
                        for e in row if isinstance(e, dict) and e.get("file") == path.name}:
        raise ValueError("Unverified Camera Tag film")
    mat = emission("Original Camera Tag recording", (0.12, .62, .48), 2.1)
    graph = mat.node_tree
    tex = graph.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(path))
    tex.image.source = "MOVIE"
    tex.image_user.use_auto_refresh = True
    tex.image_user.frame_start = 1
    tex.image_user.frame_duration = 192
    if tex.image.size[0] != 1280 or tex.image.size[1] != 720:
        raise ValueError("Blender did not load the silent native clip")
    graph.links.new(tex.outputs["Color"], graph.nodes.get("Emission").inputs[0])
    bpy.ops.mesh.primitive_plane_add(size=1)
    view = bpy.context.object
    view.name = "Tablet | original offline game"
    view.parent = tablet
    view.scale = (.96, .54, 1.)
    view.location = (0, -.01, .052)
    view.data.materials.append(mat)
    return observed

def dressed(root, block, brass, wood, wall, dark):
    tablet = bpy.data.objects["Shared tablet root"]
    for child in list(tablet.children):
        if child.name.startswith("Screen diagram"):
            bpy.data.objects.remove(child, do_unlink=True)
    gold = emission("Honey acrylic", (1., .57, .19), 2.4)
    mint = emission("Opal acrylic", (.28, 1., .86), 2.2)
    white = emission("Porcelain", (1., .96, .88), 2.3)
    ruby = emission("Red tally", (1., .16, .09), 2.2)
    block(bpy, "Front of desk", (0, -1.80, .42), (5.68, .12, .84), dark, .025)
    for i in range(-30,31):
        block(bpy, "Reed", (.092*i, -1.88, .40), (.074, .04, .81), wood, .014)
    block(bpy, "Brass bar", (0, -1.98, .77), (5.79, .07, .024), gold, .009)
    block(bpy, "Backdrop insert", (0, 2.21, 1.97), (3.36, .23, 2.34), brass, .1)
    block(bpy, "Studio slate", (0, 2.08, 1.97), (3.29, .10, 2.28), dark, .065)
    for i in range(3):
        bpy.ops.mesh.primitive_torus_add(major_radius=.168, minor_radius=.035,
            major_segments=56, minor_segments=10, location=(.18*(i-1), 1.95 - i*.03, 2.54),
            rotation=(math.pi/2, 0, 0))
        bpy.context.object.data.materials.append((gold, white, mint)[i])
    text("Masthead", "WORLD CIRCUIT", (0, 1.99, 2.12), .202, white)
    text("Department", "M E E T I N G S     L A B", (0, 1.99, 1.84), .104, gold)
    for side in [-1, 1]:
        for i in range(13):
            block(bpy, "Diffuser", (side*(1.78+.18*i), 2.13, 1.98),
                  (.095, .19, 4.1), wall if i%3 else wood, .025)
        for i in range(5):
            block(bpy, "Floor marker", (side*(1.82+.37*i), 1.98, 1.62+.26*i),
                  (.035, .018, 2.14), mint if i%3 else gold, .009)
    block(bpy, "Record rail", (0, 2.0, 1.5), (1.62, .04, .19), wall, .04)
    text("Broadcast indicator", "O N   A I R", (0, 1.95, 1.50), .10, ruby)
    return movie(root, tablet)
