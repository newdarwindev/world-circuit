"""Deterministic Blender authoring for the four native feline actors.

Run from workspace root with:
  python3 -B native/tools/blender_job.py native/art/felines/build.py
"""
from __future__ import annotations

import bpy
import json
import math
import random
import struct
import hashlib
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "native" / "project" / "cast"
ATELIER = ROOT / "private" / "dec31" / "atelier" / "felines"
ART = ROOT / "native" / "art" / "felines"
random.seed(4301)


CAST = {
    "cat": {
        "head": (0.16, 0.19, 0.22), "light": (0.36, 0.40, 0.43), "dark": (0.10, 0.12, 0.14),
        "mid": (0.25, 0.29, 0.32), "stripe": (0.09, 0.12, 0.14), "white": (0.74, 0.71, 0.65),
        "eye": (0.48, 0.68, 0.24), "nose": (0.75, 0.40, 0.42), "jacket": (0.035, 0.10, 0.085),
        "shirt": (0.82, 0.77, 0.65), "trim": (0.70, 0.46, 0.18), "support": "left", "tail": "gray",
        "coat_name": "forest review jacket", "fur_kind": "tabby", "style": "gentle alert reviewer", "render": True,
    },
    "tiger": {
        "head": (0.88, 0.30, 0.055), "light": (0.96, 0.41, 0.08), "dark": (0.12, 0.09, 0.07),
        "mid": (0.82, 0.32, 0.07), "stripe": (0.035, 0.022, 0.015), "white": (0.85, 0.77, 0.62),
        "eye": (0.73, 0.38, 0.06), "nose": (0.40, 0.18, 0.12), "jacket": (0.42, 0.25, 0.11),
        "shirt": (0.12, 0.085, 0.065), "trim": (0.78, 0.62, 0.32), "support": "right", "tail": "tiger",
        "coat_name": "warm tailored workshop blazer", "fur_kind": "tiger", "style": "thoughtful workshop lead", "support": "none", "gesture": "R", "render": False,
    },
    "leopard": {
        "head": (0.80, 0.56, 0.23), "light": (0.92, 0.72, 0.38), "dark": (0.20, 0.13, 0.10),
        "mid": (0.75, 0.49, 0.18), "stripe": (0.23, 0.14, 0.09), "white": (0.85, 0.78, 0.65),
        "eye": (0.64, 0.51, 0.12), "nose": (0.31, 0.16, 0.12), "jacket": (0.075, 0.075, 0.085),
        "shirt": (0.16, 0.16, 0.17), "trim": (0.18, 0.76, 0.28), "support": "left", "tail": "leopard",
        "coat_name": "charcoal interface jacket with green piping", "fur_kind": "leopard", "style": "precise interface reviewer", "render": False,
    },
    "lion": {
        "head": (0.79, 0.42, 0.13), "light": (0.92, 0.57, 0.20), "dark": (0.27, 0.12, 0.055),
        "mid": (0.74, 0.36, 0.105), "stripe": (0.20, 0.11, 0.055), "white": (0.93, 0.78, 0.52),
        "eye": (0.63, 0.41, 0.075), "nose": (0.30, 0.14, 0.09), "jacket": (0.13, 0.115, 0.16),
        "shirt": (0.43, 0.40, 0.61), "trim": (0.75, 0.51, 0.24), "support": "right", "tail": "lion",
        "coat_name": "midnight jacket with lavender shirt", "fur_kind": "lion", "style": "calm mane-framed director", "support": "none", "render": False,
    },
}


def mat(name, color, rough=0.48, metallic=0.0, fur=False, coat=False):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if fur or coat:
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 150 if fur else 260
        noise.inputs["Detail"].default_value = 2.4
        noise.inputs["Roughness"].default_value = .7
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = .25 if fur else .14
        bump.inputs["Distance"].default_value = .018 if fur else .008
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        if fur:
            ramp=nt.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].position=.18
            ramp.color_ramp.elements[0].color=(*(tuple(max(0,c*.78) for c in color)),1)
            ramp.color_ramp.elements[1].position=.82
            ramp.color_ramp.elements[1].color=(*(tuple(min(1,c*1.16+.015) for c in color)),1)
            nt.links.new(noise.outputs["Fac"],ramp.inputs["Fac"])
            # Keep Base Color unlinked: glTF cannot serialize this procedural ramp
            # and otherwise drops the species color to its white fallback.
    return m


def smooth(obj):
    if obj.type == "MESH":
        for p in obj.data.polygons:
            p.use_smooth = True


def attach(obj, rig, bone):
    if obj.type=="MESH" and len(obj.data.uv_layers)==0 and obj.data.vertices:
        uv_layer=obj.data.uv_layers.new(name="FurUV")
        xs=[v.co.x for v in obj.data.vertices]; zs=[v.co.z for v in obj.data.vertices]
        x0,x1=min(xs),max(xs); z0,z1=min(zs),max(zs)
        dx=max(1e-5,x1-x0); dz=max(1e-5,z1-z0)
        for poly in obj.data.polygons:
            for li in poly.loop_indices:
                co=obj.data.vertices[obj.data.loops[li].vertex_index].co
                uv_layer.data[li].uv=((co.x-x0)/dx,(co.z-z0)/dz)
    vg = obj.vertex_groups.new(name=bone)
    if obj.type == "MESH" and obj.data.vertices:
        vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    mod = obj.modifiers.new("Articulated skin", "ARMATURE")
    mod.object = rig
    mod.use_vertex_groups = True
    # glTF's skin exporter expects the armature as parent; the actor root is identity.
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    return obj


def uv(name, pos, scale, material, rig, bone, seg=28, rings=18, rotation=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, location=pos)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    if rotation:
        o.rotation_euler = rotation
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(material)
    smooth(o)
    return attach(o, rig, bone)


def mesh_obj(name, verts, faces, material, rig, bone):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    uv_layer = mesh.uv_layers.new(name="FurUV")
    if verts:
        xs=[v[0] for v in verts]; zs=[v[2] for v in verts]
        x0,x1=min(xs),max(xs); z0,z1=min(zs),max(zs)
        dx=max(1e-5,x1-x0); dz=max(1e-5,z1-z0)
        for poly in mesh.polygons:
            for li in poly.loop_indices:
                co=mesh.vertices[mesh.loops[li].vertex_index].co
                uv_layer.data[li].uv=((co.x-x0)/dx,(co.z-z0)/dz)
    mesh.materials.append(material)
    mesh.update()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(o)
    smooth(o)
    return attach(o, rig, bone)


def polygon_prism(name, front_points, depth, material, rig, bone):
    verts = [(x, y, z) for x, y, z in front_points] + [(x, y + depth, z) for x, y, z in front_points]
    n = len(front_points)
    faces = [tuple(range(n)), tuple(range(n, 2*n))]
    faces += [(i, (i+1) % n, (i+1) % n+n, i+n) for i in range(n)]
    return mesh_obj(name, verts, faces, material, rig, bone)


def curve_mesh(name, lines, radius, material, rig, bone, resolution=2):
    c = bpy.data.curves.new(name + "Path", "CURVE")
    c.dimensions = "3D"
    c.resolution_u = resolution
    c.bevel_depth = radius
    c.bevel_resolution = 3
    for pts in lines:
        if len(pts) < 2:
            continue
        s = c.splines.new("POLY")
        s.points.add(len(pts) - 1)
        for p, co in zip(s.points, pts):
            p.co = (*co, 1)
    o = bpy.data.objects.new(name, c)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.object
    o.name = name
    o.data.materials.append(material)
    smooth(o)
    return attach(o, rig, bone)


def tuft_mesh(name, specs, material, rig, bone, sides=5):
    verts, faces = [], []
    for base, direction, length, radius in specs:
        b = Vector(base)
        d = Vector(direction).normalized()
        ref = Vector((0, 1, 0)) if abs(d.dot(Vector((0, 0, 1)))) > .85 else Vector((0, 0, 1))
        a = d.cross(ref).normalized()
        c = d.cross(a).normalized()
        start = len(verts)
        sections=((0,radius),(length*.40,radius*.78),(length*.82,radius*.34))
        for offset, rr in sections:
            center = b + d * offset
            for j in range(sides):
                ang = 2 * math.pi * j / sides
                pt = center + (a * math.cos(ang) + c * math.sin(ang)) * rr
                verts.append(tuple(pt))
        tip = len(verts)
        verts.append(tuple(b + d * length))
        for ring_i in range(len(sections)-1):
            a0=start+ring_i*sides; b0=a0+sides
            for j in range(sides):
                faces.append((a0+j,a0+(j+1)%sides,b0+(j+1)%sides,b0+j))
        a0=start+(len(sections)-1)*sides
        for j in range(sides): faces.append((a0+j,a0+(j+1)%sides,tip))
        faces.append(tuple(start+j for j in range(sides-1, -1, -1)))
    return mesh_obj(name, verts, faces, material, rig, bone)


def surface_point(center, radii, u, v, offset=.008):
    rx, ry, rz = radii
    q = max(.03, 1.0 - u*u - v*v)
    x = center[0] + u * rx
    z = center[2] + v * rz
    y = center[1] - ry * math.sqrt(q) - offset
    return (x, y, z)


def rosette(name, center, radii, u, v, rx, rz, materials, rig, bone, idx):
    # Broken C-shaped rings sit just proud of the fur, with a smaller dark center mark.
    line=[]
    for k in range(11):
        a=math.radians(28+k*29)
        uu=u+rx*math.cos(a); vv=v+rz*math.sin(a)
        line.append(surface_point(center,radii,uu,vv,.003))
    curve_mesh(name+" rosette ring "+str(idx),[line],.0028,materials["stripe"],rig,bone)
    p=surface_point(center,radii,u,v,.004)
    uv(name+" rosette heart "+str(idx),p,(.007,.004,.007),materials["spot"],rig,bone,12,8)


def make_rig(name, poses, blink_bones=True):
    data = bpy.data.armatures.new(name + "Skeleton")
    rig = bpy.data.objects.new(name + "_Rig", data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bones = {
        "root": ((0, 0, 0), (0, 0, .42), None),
        "pelvis": ((0, 0, .39), (0, 0, .79), "root"),
        "spine": ((0, 0, .73), (0, 0, 1.11), "pelvis"),
        "head": ((0, 0, 1.10), (0, 0, 1.54), "spine"),
        "arm.upper.L": ((-.31, -.005, 1.02), poses["elbowL"], "spine"),
        "arm.fore.L": (poses["elbowL"], poses["wristL"], "arm.upper.L"),
        "hand.L": (poses["wristL"], (poses["wristL"][0], poses["wristL"][1]-.10, poses["wristL"][2]), "arm.fore.L"),
        "arm.upper.R": ((.31, -.005, 1.02), poses["elbowR"], "spine"),
        "arm.fore.R": (poses["elbowR"], poses["wristR"], "arm.upper.R"),
        "hand.R": (poses["wristR"], (poses["wristR"][0], poses["wristR"][1]-.10, poses["wristR"][2]), "arm.fore.R"),
        "tail.01": ((.27, .13, .56), (.51, .29, .78), "pelvis"),
        "tail.02": ((.51, .29, .78), (.72, .37, .98), "tail.01"),
        "lid.L": ((-.16, -.20, 1.48), (-.16, -.20, 1.60), "head"),
        "lid.R": ((.16, -.20, 1.48), (.16, -.20, 1.60), "head"),
    }
    for bn, (head, tail, parent) in bones.items():
        b = data.edit_bones.new(bn)
        b.head, b.tail = head, tail
        if parent:
            b.parent = data.edit_bones[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.select_set(False)
    return rig


def tube_between(name, a, b, radius, material, rig, bone, r2=None):
    av, bv = Vector(a), Vector(b)
    d = bv - av
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=radius, radius2=r2 or radius*.83,
                                    depth=d.length, location=(av+bv)*.5)
    o = bpy.context.object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(material)
    smooth(o)
    return attach(o, rig, bone)


def outfit(name, cfg, rig, pose, materials):
    jacket, shirt, trim, coat_detail = materials["jacket"], materials["shirt"], materials["trim"], materials["coat_detail"]
    uv(name+" tailored torso", (0,.035,.72), (.345,.235,.43), jacket, rig, "spine", 36, 24)
    uv(name+" shoulder left", (-.30,.015,1.00), (.16,.20,.145), jacket, rig, "spine")
    uv(name+" shoulder right", (.30,.015,1.00), (.16,.20,.145), jacket, rig, "spine")
    # Shirt bib beneath an overlapping pair of sharply cut lapels.
    polygon_prism(name+" shirt front", [(-.115,-.214,1.04),(.115,-.214,1.04),(.085,-.256,.62),(0,-.261,.53),(-.085,-.256,.62)], .025, shirt, rig, "spine")
    polygon_prism(name+" left lapel", [(-.25,-.248,1.10),(-.05,-.268,.96),(-.12,-.281,.75),(-.31,-.238,.91)], .035, coat_detail, rig, "spine")
    polygon_prism(name+" right lapel", [(.25,-.248,1.10),(.05,-.268,.96),(.12,-.281,.75),(.31,-.238,.91)], .035, coat_detail, rig, "spine")
    # Jacket seam, piping and hardware stay separate from the shirt.
    curve_mesh(name+" center seam", [[(0,-.275,.55),(0,-.285,.76),(0,-.268,.97)]], .004, trim, rig, "spine")
    for z in (.65,.76,.87):
        uv(name+" brass button", (.055,-.293,z), (.023,.012,.023), trim, rig, "spine", 16, 10)
    # Pockets with visible welt edges.
    for side in (-1,1):
        x=side*.235
        polygon_prism(name+" pocket", [(x-.075,-.235,.65),(x+.075,-.235,.65),(x+.065,-.244,.75),(x-.065,-.244,.75)], .018, coat_detail, rig, "spine")
        curve_mesh(name+" pocket welt", [[(x-.07,-.264,.748),(x,-.27,.742),(x+.07,-.264,.748)]], .005, trim, rig, "spine")
    # Sleeves follow the authored shoulder, elbow and wrist shapes.
    for label, elbow, wrist in (("L",pose["elbowL"],pose["wristL"]),("R",pose["elbowR"],pose["wristR"])):
        shoulder=(-.31 if label=="L" else .31, -.015, 1.01)
        ub="arm.upper."+label; fb="arm.fore."+label
        tube_between(name+" upper sleeve "+label, shoulder, elbow, .12, jacket, rig, ub, .095)
        uv(name+" elbow seam "+label, elbow, (.105,.105,.105), jacket, rig, fb, 20, 12)
        direction = (Vector(wrist)-Vector(elbow)).normalized()
        tube_between(name+" fore sleeve "+label, elbow, Vector(wrist)-direction*.046, .098, jacket, rig, fb, .106)
        portrait["paw"](name,materials,rig,wrist,elbow,label)


def coat_fur(name, cfg, rig, materials):
    # A visible chest bib over the jacket opening plus directional chest tufts.
    uv(name+" neck bridge", (0,.005,1.155), (.208,.185,.19), materials["light"], rig, "spine", 32, 20)
    uv(name+" neck and bib core", (0,.015,1.15), (.203,.177,.18), materials["light"], rig, "spine", 32, 20)
    uv(name+" throat ruff", (0,-.145,1.115), (.148,.056,.115), materials["white"], rig, "spine", 28, 18)
    specs=[]
    for i in range(7):
        x=(i-3)*.045
        specs.append(((x,-.163,1.065+abs(i-3)*.006),(x*.18,-.1,-1),.010,.010))
    tuft_mesh(name+" chest fur points", specs, materials["white"], rig, "spine")


def tail(name, cfg, rig, materials):
    points=[(.29,.17,.56),(.45,.27,.67),(.62,.34,.84),(.69,.36,1.00),(.66,.35,1.10)]
    curve_mesh(name+" seated tail", [points], .042, materials["head"], rig, "tail.01")
    uv(name+" tail tip", points[-1], (.045,.045,.055), materials["stripe"] if cfg["tail"] in ("tiger","leopard") else materials["white"], rig, "tail.02", 16, 10)
    if cfg["tail"] == "tiger":
        lines=[]
        for i,z in enumerate((.73,.82,.91,1.0)):
            lines.append([(.55+(i%2)*.03,.31,z),(.62,.34,z+.01),(.68,.35,z+.02)])
        curve_mesh(name+" tail rings", lines, .012, materials["stripe"], rig, "tail.01")
    elif cfg["tail"] == "leopard":
        specs=[]
        for z in (.74,.82,.90,.98): specs.append(((.62,.31,z),(.4,-.1,.2),.02,.017))
        tuft_mesh(name+" tail rosette bumps", specs, materials["stripe"], rig, "tail.01")


def make_materials(name, cfg):
    return {
        "head": mat(name+" short plush coat",cfg["head"],.82,fur=True),
        "light": mat(name+" warm fur highlights",cfg["light"],.82,fur=True),
        "dark": mat(name+" shadow fur",cfg["dark"],.86,fur=True),
        "white": mat(name+" cream cheek and bib",cfg["white"],.83,fur=True),
        "stripe": mat(name+" markings",cfg["stripe"],.82,fur=True),
        "spot": mat(name+" rosette heart",cfg["dark"],.78,fur=True),
        "eye": mat(name+" iris",cfg["eye"],.2),
        "iris_edge": mat(name+" amber iris ring",(.62,.30,.055) if name=="cat" else tuple(min(1,c*1.15+.04) for c in cfg["eye"]),.25),
        "eye_white": mat(name+" eye sclera",(.96,.88,.73),.2),
        "pupil": mat(name+" glossy pupils",(.016,.012,.009),.08),
        "glint": mat(name+" catchlights",(1,.95,.78),.08),
        "nose": mat(name+" nose leather",cfg["nose"],.34),
        "inner": mat(name+" ear velvet",(.48,.17,.16) if name=="cat" else (.52,.25,.18),.83,fur=True),
        "whisker": mat(name+" ivory whiskers",(.91,.85,.72),.45),
        "jacket": mat(name+" tailored cloth",cfg["jacket"],.67,coat=True),
        "shirt": mat(name+" shirt",cfg["shirt"],.58,coat=True),
        "trim": mat(name+" fine hardware",cfg["trim"],.3,.62),
        "coat_detail": mat(name+" lapel and cuff",tuple(min(1,c*1.22+.025) for c in cfg["jacket"]),.58,coat=True),
        "claw": mat(name+" blunt claws",(.70,.58,.40),.48),
        "mane": mat(name+" mane deep auburn",(.267,.064,.018),.79,fur=True),
        "mane_dark": mat(name+" mane shadow",(.102,.020,.010),.84,fur=True),
        "mane_light": mat(name+" mane gold locks",(.51,.162,.034),.78,fur=True),
        "mane_highlight": mat(name+" mane strand glints",(.61,.232,.054),.65),
    }


def animate(rig, name, cfg):
    bpy.context.scene.frame_start=1
    bpy.context.scene.frame_end=193
    bpy.context.scene.render.fps=24
    rig.animation_data_create()
    action=bpy.data.actions.new(name+"_Take")
    rig.animation_data.action=action
    for p in rig.pose.bones:
        p.rotation_mode="XYZ"
    def key(frame, bone, rot=(0,0,0), loc=None, scale=None):
        p=rig.pose.bones[bone]
        p.rotation_euler=rot
        if loc is not None: p.location=loc
        if scale is not None: p.scale=scale
        p.keyframe_insert(data_path="rotation_euler",frame=frame,group=bone)
        if loc is not None: p.keyframe_insert(data_path="location",frame=frame,group=bone)
        if scale is not None: p.keyframe_insert(data_path="scale",frame=frame,group=bone)
    gesture_bone="arm.fore."+cfg.get("gesture","R")
    for f,amp in ((1,0),(12,.012),(24,0),(36,-.010),(48,0),(49,0),(54,1),(72,1),(96,.85),(120,0),(144,-.5),(168,0),(192,0),(193,0)):
        key(f,"spine",(amp*.028,0,amp*.018),loc=(0,0,amp*.003),scale=(1,1,1+amp*.006))
        key(f,"head",(amp*.025,amp*.04,amp*.035),loc=(0,0,0))
        # Short forward gesture and attentive settle, all at plausible joint speeds.
        key(f,gesture_bone,(amp*(.18 if name=="Tiger" else .037),0,amp*.054))
        key(f,"tail.02",(0,amp*.12,amp*.15))
    # Timed blinks: lids close briefly then open, including the loop boundary.
    for bone in ("lid.L","lid.R"):
        for f,angle in ((1,0),(24,0),(25,1.03),(27,1.03),(29,0),(54,0),(78,0),(79,1.03),(81,1.03),(83,0),(120,0),(144,0),(168,0),(192,0),(193,0)):
            key(f,bone,(angle,0,0))
    for fc in action.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation="BEZIER"
    action.name="Take"
    track=rig.animation_data.nla_tracks.new()
    track.name="Take"
    track.strips.new("Take",1,action)
    rig.animation_data.action=None
    return action


def stage_render(name, render_path):
    scene=bpy.context.scene
    # Neutral dark teal studio sweep and three broad softboxes are render-only.
    floor=mat("render-only slate floor",(.028,.045,.052),.8)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-.025))
    plane=bpy.context.object; plane.name="RENDER ONLY ground"; plane.data.materials.append(floor)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0,1.6,8.0), rotation=(math.pi/2,0,0))
    backdrop=bpy.context.object; backdrop.name="RENDER ONLY sweep"; backdrop.data.materials.append(floor)
    scene.world.color=(.12,.12,.12)
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.025,.035,.045,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.42
    def area(label,loc,power,color,size,target):
        d=bpy.data.lights.new(label,"AREA"); d.energy=power; d.color=color; d.shape="DISK"; d.size=size
        o=bpy.data.objects.new(label,d); bpy.context.collection.objects.link(o); o.location=loc
        o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler()
    area("RENDER soft warm key",(-2.6,-3.2,3.2),520,(1.0,.72,.48),2.6,(0,0,1.1))
    area("RENDER cool fill",(2.4,-2.4,2.1),390,(.50,.76,1.0),2.3,(0,0,1.0))
    area("RENDER amber rim",(.1,1.8,2.7),650,(1.0,.42,.16),2.0,(0,0,1.1))
    camdata=bpy.data.cameras.new("RENDER hero portrait camera")
    cam=bpy.data.objects.new("RENDER hero portrait camera",camdata); bpy.context.collection.objects.link(cam)
    cam.location=(.22,-2.82,1.52)
    target=Vector((0,-.02,1.13))
    cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    camdata.lens=36; camdata.sensor_fit="VERTICAL"; camdata.clip_start=.05; camdata.clip_end=50
    scene.camera=cam
    scene.render.engine="CYCLES"
    scene.cycles.samples=16
    scene.cycles.use_denoising=True
    scene.view_settings.exposure=-.65
    scene.render.resolution_x=1920; scene.render.resolution_y=1080; scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.filepath=str(render_path)
    scene.render.film_transparent=False
    scene.view_settings.view_transform="AgX"
    scene.render.image_settings.color_mode="RGBA"
    scene.frame_set(64)
    bpy.ops.render.render(write_still=True)
    # Keep stage elements out of the saved master and glTF.
    for o in [plane,backdrop,cam]+[obj for obj in scene.objects if obj.type=="LIGHT"]:
        bpy.data.objects.remove(o,do_unlink=True)


def consolidate_actor_mesh(rig, name):
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH" and not o.name.startswith("RENDER ONLY")]
    if not meshes:
        raise RuntimeError("actor has no mesh geometry")
    for o in meshes:
        # glTF consumes the first UV channel. Joining different UV layer
        # names would silently move painted surfaces to TEXCOORD_1.
        if len(o.data.uv_layers)==1:
            o.data.uv_layers[0].name="UVMap"
        o.parent=rig
        o.matrix_parent_inverse=rig.matrix_world.inverted()
    active=meshes[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active=active
    bpy.ops.object.join()
    active.name=name+"_SkinnedMesh"
    if not any(m.type=="ARMATURE" and m.object==rig for m in active.modifiers):
        mod=active.modifiers.new("Articulated skin","ARMATURE"); mod.object=rig
    return active


def glb_summary(path, actor_name):
    raw=path.read_bytes()
    if raw[:4] != b"glTF": raise RuntimeError(actor_name+" is not a GLB")
    _,version,total=struct.unpack_from("<4sII",raw,0)
    if version != 2 or total != len(raw): raise RuntimeError(actor_name+" has invalid GLB header")
    offset=12
    json_len,json_type=struct.unpack_from("<II",raw,offset)
    if json_type != 0x4E4F534A: raise RuntimeError(actor_name+" GLB JSON chunk missing")
    doc=json.loads(raw[offset+8:offset+8+json_len].decode("utf8").rstrip(" \0"))
    primitives=sum(len(mesh.get("primitives",[])) for mesh in doc.get("meshes",[]))
    missing_colors=[]
    for material in doc["materials"]:
        pbr=material.get("pbrMetallicRoughness",{})
        if "baseColorTexture" in pbr:
            image=doc["images"][doc["textures"][pbr["baseColorTexture"]["index"]]["source"]]
            if "bufferView" not in image or "uri" in image:
                raise RuntimeError(actor_name+" texture is not self contained")
        elif "baseColorFactor" not in pbr:
            missing_colors.append(material.get("name","<unnamed>"))
    if missing_colors:
        raise RuntimeError(actor_name+" GLB materials lack a base colour or embedded paint: "+", ".join(missing_colors))
    animations=[]
    for animation in doc.get("animations",[]):
        maximum=0; minimum=float("inf")
        for sampler in animation.get("samplers",[]):
            acc=doc.get("accessors",[])[sampler["input"]]
            if "max" in acc: maximum=max(maximum,float(acc["max"][0]))
            if "min" in acc: minimum=min(minimum,float(acc["min"][0]))
        animations.append({"name":animation.get("name"),"start_seconds":round(minimum,4),
                           "end_seconds":round(maximum,4),"duration_seconds":round(maximum-minimum,4),
                           "tracks":len(animation.get("channels",[]))})
    nodes=doc.get("nodes",[])
    rig_nodes=[n.get("name","") for n in nodes if n.get("name","").endswith("_Rig")]
    if not animations or animations[0]["name"] != "Take": raise RuntimeError(actor_name+" exported Take clip missing")
    if abs(animations[0]["duration_seconds"]-8.0)>.05: raise RuntimeError(actor_name+" Take duration is not 8 seconds")
    if not rig_nodes: raise RuntimeError(actor_name+" armature root missing from glTF")
    return {"glb_version":version,"bytes":len(raw),"nodes":len(nodes),"mesh_objects":len(doc.get("meshes",[])),
            "draw_primitives":primitives,"skins":len(doc.get("skins",[])),"animations":animations,
            "rig_roots":rig_nodes,"has_camera":bool(doc.get("cameras")),"materials":len(doc.get("materials",[]))}


# Keep the hand-authored sculpt in a separate module for art iteration.
import runpy
portrait = runpy.run_path(str(ART / "portrait.py"),init_globals=dict(
    uv=uv,mesh_obj=mesh_obj,mat=mat,curve_mesh=curve_mesh,attach=attach))
face, mane = portrait["face"], portrait["mane"]


def build_actor(name,cfg,do_render=False):
    # Empty all data between actors to ensure each GLB has exactly one actor.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (bpy.data.meshes,bpy.data.curves,bpy.data.armatures,bpy.data.materials,bpy.data.cameras,bpy.data.lights):
        for block in list(datablocks):
            if block.users==0: datablocks.remove(block)
    name=name.title()
    support=cfg["support"]
    pose={"elbowL":(-.40,-.275,.886),"wristL":(-.247,-.566,.844),
          "elbowR":(.388,-.245,.886),"wristR":(.29,-.561,.844)}
    if support=="left":
        pose.update({"elbowL":(-.36,-.405,.88),"wristL":(-.30,-.44,1.25)})
    elif support=="right":
        pose.update({"elbowR":(.36,-.405,.88),"wristR":(.30,-.44,1.25)})
    if name=="Tiger":
        pose.update({"elbowR":(.35,-.145,.965),"wristR":(.298,-.305,1.076)})
    rig=make_rig(name,pose)
    materials=make_materials(name,cfg)
    # Seated core: rounded torso, shoulder volume and jacket, with no chair or desk.
    uv(name+" lower seated torso",(0,.075,.59),(.34,.27,.30),materials["dark"],rig,"pelvis",32,20)
    for side in (-1,1):
        uv(name+" seated thigh "+str(side),(side*.18,-.06,.34),(.17,.24,.24),materials["jacket"],rig,"pelvis",24,16)
        uv(name+" resting foot "+str(side),(side*.18,-.25,.11),(.14,.20,.075),materials["jacket"],rig,"pelvis",24,14)
    outfit(name,cfg,rig,pose,materials)
    coat_fur(name,cfg,rig,materials)
    face(name,cfg,rig,materials,cfg["fur_kind"])
    if name=="Lion": mane(name,rig,materials)
    tail(name,cfg,rig,materials)
    # Pocket handkerchief and a small lapel pin make the tailoring individual.
    polygon_prism(name+" folded pocket square",[(.19,-.274,.77),(.27,-.262,.78),(.23,-.284,.84),(.19,-.279,.82)],.012,materials["shirt"],rig,"spine")
    uv(name+" lapel pin",(-.22,-.29,.88),(.025,.012,.025),materials["trim"],rig,"spine",14,10)
    animate(rig,name,cfg)
    consolidate_actor_mesh(rig,name)
    actor_mesh=next(o for o in bpy.context.scene.objects if o.type=="MESH" and o.name==name+"_SkinnedMesh")
    runpy.run_path(str(ART.parent/"expression.py"))["attach"](rig,actor_mesh,name)
    degenerate_faces=sum(1 for poly in actor_mesh.data.polygons if poly.area<1e-12)
    if degenerate_faces:
        raise RuntimeError(name+" contains "+str(degenerate_faces)+" zero-area polygons")
    # Export only native actor content, no render camera, lights, floor, or room.
    path=OUT/(name.lower()+".glb")
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in bpy.context.scene.objects:
        if o.type=="MESH" and not o.name.startswith("RENDER ONLY"):
            o.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,
        export_animations=True,export_animation_mode="NLA_TRACKS",export_force_sampling=True,
        export_nla_strips=True,export_skins=True,export_apply=False,export_yup=True,
        export_materials="EXPORT",export_cameras=False,export_lights=False,export_extras=True,
        export_anim_slide_to_zero=True)
    # Save editable master before adding any render staging.
    master=ATELIER/(name.lower()+".blend")
    bpy.ops.wm.save_as_mainfile(filepath=str(master))
    if do_render:
        stage_render(name,ATELIER/(name.lower()+"-hero.png"))
    # Scene stats for compact qualification record.
    tris=sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type=="MESH")
    summary=glb_summary(path,name)
    actual_tris=sum(len(poly.vertices)-2 for poly in actor_mesh.data.polygons)
    summary["master_triangles"]=actual_tris
    if path.stat().st_size>8*1024*1024 or summary["draw_primitives"]>60 or actual_tris>125000:
        raise RuntimeError(name+" exceeds native actor budget: "+str(summary))
    return {"name":name,"glb":str(path.relative_to(ROOT)),"bytes":path.stat().st_size,
            "polygons_in_master":tris,"degenerate_faces":degenerate_faces,
            "animation":"Take","frames":[1,193],"fps":24,"glb_inspection":summary}


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    ATELIER.mkdir(parents=True,exist_ok=True)
    results=[]
    import sys
    args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    chosen = [arg for arg in args if arg in CAST]
    for name,cfg in CAST.items():
        if not chosen or name in chosen:
            results.append(build_actor(name,cfg,do_render="--render" in args))
    refs={}
    for key,filename in (("cat","Cat.jpg"),("cat_portrait","Cat.png"),("tiger","Tiger.jpg"),("tiger_portrait","Tiger.png"),("leopard","Leopard.jpg"),("lion","Lion.jpg"),("lion_portrait","Lion.png")):
        p=ROOT/"private"/"dec31"/"art"/filename
        if p.is_file(): refs[key]={"path":str(p.relative_to(ROOT)),"sha256":hashlib.sha256(p.read_bytes()).hexdigest()}
    report={"schema":"native-felines-build-v1","coordinate_convention":"Blender Z-up, actor faces -Y; glTF exporter Y-up; identity actor root; no camera/light/desk in exports.",
            "references":refs,"actors":results,"source":"native/art/felines/build.py","render":"Cycles proofs only with --render. The shipping engine consumes the unlit GLB.",
            "scope":"procedural original mesh and materials; four feline actors only; engine composition is owned by integration lead."}
    (ART/"build-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2),flush=True)


if __name__=="__main__":
    main()
