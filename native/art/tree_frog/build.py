"""Build and render the Beetle and Frog native actor pilot, entirely offline."""
from __future__ import annotations

import hashlib
import json
import math
import os
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'private' / 'dec31' / 'atelier' / 'tree_frog' / 'exports'
WORK = ROOT / 'private' / 'dec31' / 'atelier' / 'tree_frog' / 'work'
ASSETS = ROOT / 'private' / 'dec31' / 'art'


def ellipsoid_front_y(x, z, center, scale, inset=0.0):
    cx, cy, cz = center
    sx, sy, sz = scale
    radial = max(.02, 1.0 - ((x - cx) / sx) ** 2 - ((z - cz) / sz) ** 2)
    return cy - sy * math.sqrt(radial) - inset


def mat(name, color, rough=.42, metallic=0.0, coat=0.0, subsurface=0.0, iridescence=0.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*color, 1)
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metallic
    for key, value in (('Coat Weight', coat), ('Coat Roughness', .2), ('Subsurface Weight', subsurface)):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = value
    for key, value in (('Iridescence Weight', iridescence), ('Iridescence IOR', 1.34),
                       ('Iridescence Thickness', 380.0)):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = value
    return material


def prepare_materials(kind):
    if kind == 'beetle':
        return {
            'skin': mat('Beetle · deep jade chitin', (.025, .30, .22), .38, .12, .13),
            'skin_hi': mat('Beetle · leaf green', (.11, .53, .30), .31, .1, .22),
            'shell': mat('Beetle · layered malachite elytra', (.018, .34, .29), .18, .72, .58, iridescence=.78),
            'shell_hi': mat('Beetle · aurora emerald edge', (.07, .67, .42), .2, .63, .48, iridescence=.48),
            'shell_blue': mat('Beetle · petrol chitin shadow', (.018, .12, .25), .2, .73, .54, iridescence=.42),
            'shell_gold': mat('Beetle · burnished shell gold', (.67, .34, .075), .23, .66, .36, iridescence=.22),
            'shell_violet': mat('Beetle · violet shell refraction', (.25, .075, .38), .22, .68, .5, iridescence=.7),
            'coat': mat('Beetle · plum velvet jacket', (.19, .042, .28), .61, .03, .12),
            'coat_hi': mat('Beetle · amethyst piping', (.43, .10, .47), .48, .1, .18),
            'shirt': mat('Beetle · warm linen shirt', (.94, .72, .42), .68),
            'gold': mat('Beetle · engraved brass', (.91, .56, .14), .24, .74, .3),
            'eye_white': mat('Beetle · amber eye rim', (.91, .68, .35), .28, .08, .28),
            'iris': mat('Beetle · honey iris', (.43, .17, .045), .2, .1, .4),
            'pupil': mat('Beetle · polished pupil', (.012, .022, .028), .11, .08, .65),
            'glint': mat('Beetle · eye glints', (.98, .97, .78), .12, .05, .5),
            'mouth': mat('Beetle · smile', (.11, .035, .045), .34),
            'tongue': mat('Beetle · rose mouth interior', (.63, .14, .19), .42, 0, .1),
        }
    return {
        'skin': mat('Frog · pond green enamel', (.17, .53, .095), .44, .035, .08, .025),
        'skin_hi': mat('Frog · lime enamel', (.34, .70, .14), .43, .02, .07, .02),
        'skin_dark': mat('Frog · deep pond pigment', (.055, .25, .09), .42, .02),
        'cream': mat('Frog · warm ivory', (.87, .77, .52), .55, 0, .08),
        'coat': mat('Frog · deep navy coat', (.025, .055, .125), .58, .06, .12),
        'coat_hi': mat('Frog · blue wool edge', (.105, .19, .34), .48, .07, .15),
        'shirt': mat('Frog · saffron shirt', (.90, .56, .15), .52, .04, .12),
        'gold': mat('Frog · warm brass buttons', (.92, .61, .20), .23, .67, .26),
        'eye_white': mat('Frog · golden eye white', (.94, .70, .24), .22, .08, .34),
        'iris': mat('Frog · chestnut iris', (.31, .095, .026), .19, .12, .42),
        'pupil': mat('Frog · deep pupil', (.012, .017, .025), .1, .06, .6),
        'glint': mat('Frog · eye glints', (1, .97, .75), .1, .05, .5),
        'mouth': mat('Frog · smile line', (.15, .045, .04), .37),
        'mouth_interior': mat('Frog · warm open smile interior', (.20, .035, .055), .38, 0, .12),
        'tongue': mat('Frog · coral tongue', (.76, .20, .25), .42, 0, .1),
    }


class Model:
    def __init__(self, kind):
        self.kind = kind
        self.materials = prepare_materials(kind)
        self.parts = {}
        self.rig = None
        self.collection = None

    def stash(self, obj, bone, material):
        obj.name = f'{self.kind}_{bone}_{len(self.parts.get(bone, [])):02d}'
        if material:
            obj.data.materials.clear()
            obj.data.materials.append(self.materials[material])
        self.parts.setdefault(bone, []).append(obj)
        return obj

    def apply(self, obj, bone, material):
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        obj.select_set(False)
        return self.stash(obj, bone, material)

    def sphere(self, name, loc, scale, material, bone, rotation=None, segments=32, rings=20):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=loc)
        obj = bpy.context.object
        obj.name = name
        obj.scale = scale
        if rotation:
            obj.rotation_euler = rotation
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        return self.apply(obj, bone, material)

    def box(self, name, loc, scale, material, bone, rotation=(0, 0, 0), bevel=.035):
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rotation)
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = scale
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if bevel:
            mod = obj.modifiers.new('Tailored softened edges', 'BEVEL')
            mod.width = bevel
            mod.segments = 3
            mod.profile = .5
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=mod.name)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        return self.apply(obj, bone, material)

    def tube(self, name, points, radius, material, bone, resolution=3):
        curve = bpy.data.curves.new(name, 'CURVE')
        curve.dimensions = '3D'
        curve.resolution_u = 8
        curve.bevel_depth = radius
        curve.bevel_resolution = resolution
        spline = curve.splines.new('POLY')
        spline.points.add(len(points) - 1)
        for point, xyz in zip(spline.points, points):
            point.co = (*xyz, 1)
        obj = bpy.data.objects.new(name, curve)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.convert(target='MESH')
        obj = bpy.context.object
        obj.select_set(False)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        return self.apply(obj, bone, material)

    def segment(self, name, a, b, radius, material, bone, depth=None):
        a, b = Vector(a), Vector(b)
        delta = b - a
        mid = (a + b) * .5
        rot = delta.to_track_quat('Z', 'Y').to_euler()
        return self.sphere(name, mid, (radius, depth if depth is not None else radius, max(.025, delta.length * .56)), material, bone, rot, 24, 16)

    def cylinder_between(self, name, a, b, radius, material, bone, vertices=20):
        a, b = Vector(a), Vector(b)
        delta = b - a
        rot = delta.to_track_quat('Z', 'Y').to_euler()
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=delta.length,
                                            location=(a + b) * .5, rotation=rot)
        obj = bpy.context.object
        obj.name = name
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        bevel = obj.modifiers.new('Soft joint edge', 'BEVEL')
        bevel.width = min(radius * .28, .012)
        bevel.segments = 2
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=bevel.name)
        return self.apply(obj, bone, material)

    def torso(self):
        # Tapered, smoothly shaded tailor form instead of an unmodified ball.
        rings = [(.43, .015, .25, .19), (.50, 0, .31, .205),
                 (.70, -.005, .35, .22), (.91, 0, .32, .205),
                 (1.045, .002, .245, .17), (1.105, .0, .17, .135)]
        n = 40
        verts, faces = [], []
        for z, cy, rx, ry in rings:
            for i in range(n):
                a = math.tau * i / n
                verts.append((rx * math.cos(a), cy + ry * math.sin(a), z))
        for row in range(len(rings) - 1):
            for i in range(n):
                a, b = row * n + i, row * n + (i + 1) % n
                c, d = (row + 1) * n + (i + 1) % n, (row + 1) * n + i
                faces.append((a, b, c, d))
        faces.append(tuple(range(n - 1, -1, -1)))
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        mesh = bpy.data.meshes.new('Tailored torso surface')
        mesh.from_pydata(verts, [], faces)
        mesh.materials.append(self.materials['coat'])
        mesh.update()
        obj = bpy.data.objects.new('sculpted tapered jacket torso', mesh)
        bpy.context.collection.objects.link(obj)
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        # Resolve a smooth edge from shoulders to waist in real geometry.
        sub = obj.modifiers.new('Tailor surface continuity', 'SUBSURF')
        sub.levels = 1
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=sub.name)
        return self.apply(obj, 'torso', 'coat')

    def shirt_panel(self):
        levels = [(z, width) for z, width in ((.60, .14), (.68, .19), (.88, .18), (1.00, .10), (1.045, .055))]
        shape = [(.43, .015, .25, .19), (.50, 0, .31, .205),
                 (.70, -.005, .35, .22), (.91, 0, .32, .205),
                 (1.045, .002, .245, .17), (1.105, 0, .17, .135)]
        def dims(z):
            for a, b in zip(shape, shape[1:]):
                if a[0] <= z <= b[0]:
                    u = (z - a[0]) / (b[0] - a[0])
                    return tuple(a[i] * (1-u) + b[i] * u for i in (1, 2, 3))
            return (0, .2, .15)
        verts = []
        for z, width in levels:
            cy, rx, ry = dims(z)
            for sign in (-1, 1):
                xx = sign * width
                yy = cy - ry * math.sqrt(max(.1, 1 - (xx / rx) ** 2)) - .009
                verts.append((xx, yy, z))
        faces = [(row * 2, row * 2 + 1, row * 2 + 3, row * 2 + 2) for row in range(len(levels) - 1)]
        mesh = bpy.data.meshes.new('Inset shirt placket')
        mesh.from_pydata(verts, [], faces)
        mesh.materials.append(self.materials['shirt'])
        mesh.update()
        obj = bpy.data.objects.new('fitted shirt panel', mesh)
        bpy.context.collection.objects.link(obj)
        solid = obj.modifiers.new('Cloth thickness', 'SOLIDIFY')
        solid.thickness = .008
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=solid.name)
        return self.apply(obj, 'torso', 'shirt')

    def tailored_panel(self, name, points, material, bone='torso', thickness=.012, bevel_width=0):
        mesh = bpy.data.meshes.new(name + ' · cut cloth')
        mesh.from_pydata(points, [], [tuple(range(len(points)))])
        mesh.materials.append(self.materials[material])
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        solid = obj.modifiers.new('Lined fabric thickness', 'SOLIDIFY')
        solid.thickness = thickness
        bevel = None
        if bevel_width > 0:
            bevel = obj.modifiers.new('Soft stitched edge', 'BEVEL')
            bevel.width = bevel_width
            bevel.segments = 3
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=solid.name)
        if bevel:
            bpy.ops.object.modifier_apply(modifier=bevel.name)
        for face in obj.data.polygons:
            face.use_smooth = True
        return self.apply(obj, bone, material)

    def mouth_surface(self, material, center_z, rx, head_center, head_scale,
                      top_center=.018, top_corner=-.006, bottom_center=-.090,
                      bottom_corner=-.035, forward=.070):
        """A shallow, continuous smile insert conforming to the muzzle."""
        verts, faces = [], []
        columns = 20
        cx, cy, cz = head_center
        sx, sy, sz = head_scale
        top, bottom = [], []
        for i in range(columns + 1):
            u = -1 + 2 * i / columns
            x = rx * u
            arch = max(0.0, 1 - u * u)
            z0 = center_z + top_corner + (top_center - top_corner) * arch
            z1 = center_z + bottom_corner + (bottom_center - bottom_corner) * arch
            for z, row in ((z0, top), (z1, bottom)):
                radial = max(.12, 1 - ((x-cx)/sx)**2 - ((z-cz)/sz)**2)
                y = cy - sy * math.sqrt(radial) - forward
                row.append(len(verts))
                verts.append((x, y, z))
        for i in range(columns):
            faces.append((top[i], top[i+1], bottom[i+1], bottom[i]))
        mesh = bpy.data.meshes.new('Continuous smile cavity surface')
        mesh.from_pydata(verts, [], faces)
        mesh.materials.append(self.materials[material])
        mesh.update()
        obj = bpy.data.objects.new('warm open smile · inset', mesh)
        bpy.context.collection.objects.link(obj)
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        return self.apply(obj, 'head', material)

    def continuous_throat(self):
        """One contoured surface follows the muzzle, throat and chest front."""
        rows=[(1.345,.145),(1.330,.160),(1.315,.180),(1.290,.196),(1.265,.205),(1.235,.214),
              (1.205,.218),(1.170,.215),(1.135,.207),(1.105,.194),(1.075,.180),(1.045,.160),
              (1.015,.145),(.990,.125),(.965,.100),(.940,.070)]
        head_center,head_scale=(0,.015,1.40),(.35,.30,.31)
        muzzle_center,muzzle_scale=(0,-.205,1.365),(.300,.085,.120)
        neck_center,neck_scale=(0,-.005,1.105),(.145,.15,.16)
        torso_rings=[(.91,0,.32,.205),(1.045,.002,.245,.17),(1.105,0,.17,.135)]
        verts=[];faces=[];columns=32
        for z,width in rows:
            for i in range(columns+1):
                x=width*(-1+2*i/columns); fronts=[]
                for center,scale in ((head_center,head_scale),(muzzle_center,muzzle_scale),(neck_center,neck_scale)):
                    cx,cy,cz=center;sx,sy,sz=scale
                    radial=1-((x-cx)/sx)**2-((z-cz)/sz)**2
                    if radial>.02:fronts.append(cy-sy*math.sqrt(radial))
                for a,b in zip(torso_rings,torso_rings[1:]):
                    if a[0]<=z<=b[0]:
                        t=(z-a[0])/(b[0]-a[0]);cy=a[1]+(b[1]-a[1])*t;rx=a[2]+(b[2]-a[2])*t;ry=a[3]+(b[3]-a[3])*t
                        radial=1-(x/rx)**2
                        if radial>.02:fronts.append(cy-ry*math.sqrt(radial))
                verts.append((x,(min(fronts) if fronts else -.16)-.005,z))
        for row in range(len(rows)-1):
            for i in range(columns):
                a=row*(columns+1)+i;b=a+1;d=(row+1)*(columns+1)+i;c=d+1
                faces.append((a,d,c,b))
        mesh=bpy.data.meshes.new('Unified cream throat skin mesh');mesh.from_pydata(verts,[],faces)
        mesh.materials.append(self.materials['cream']);mesh.update()
        obj=bpy.data.objects.new('Unified cream throat and chin',mesh);bpy.context.collection.objects.link(obj)
        for poly in mesh.polygons:poly.use_smooth=True
        return self.stash(obj,'head','cream')

    def create_rig(self):
        arm = bpy.data.armatures.new(f'{self.kind.title()} · articulated skeleton')
        rig = bpy.data.objects.new(f'{self.kind.title()} · actor rig', arm)
        bpy.context.collection.objects.link(rig)
        self.rig = rig
        bpy.context.view_layer.objects.active = rig
        rig.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bones = {}

        def add(name, head, tail, parent=None, connected=False):
            bone = arm.edit_bones.new(name)
            bone.head = head
            bone.tail = tail
            if parent:
                bone.parent = arm.edit_bones[parent]
                bone.use_connect = connected
            bones[name] = bone

        add('root', (0, 0, 0), (0, 0, .38))
        add('pelvis', (0, 0, .38), (0, 0, .57), 'root', True)
        add('torso', (0, 0, .57), (0, 0, 1.10), 'pelvis', True)
        add('head', (0, 0, 1.10), (0, 0, 1.44), 'torso', True)
        add('lid.L', (-.21, -.18, 1.63), (-.21, -.18, 1.70), 'head')
        add('lid.R', (.21, -.18, 1.63), (.21, -.18, 1.70), 'head')
        if self.kind == 'beetle':
            add('antenna.L', (-.16, -.05, 1.66), (-.24, -.06, 1.86), 'head')
            add('antenna.R', (.16, -.05, 1.66), (.24, -.06, 1.86), 'head')
            add('wing.L', (-.14, .04, 1.20), (-.32, .06, 1.44), 'torso')
            add('wing.R', (.14, .04, 1.20), (.32, .06, 1.44), 'torso')
        for side, sign in (('L', -1), ('R', 1)):
            sh = (sign * .29, -.01, .96)
            el = (sign * .37, -.24, .88)
            wr = (sign * .25, -.45, .81)
            hand = (sign * .24, -.485, .805)
            add(f'armUp.{side}', sh, el, 'torso')
            add(f'armLow.{side}', el, wr, f'armUp.{side}', True)
            add(f'hand.{side}', wr, (hand[0], hand[1] - .075, hand[2]), f'armLow.{side}', True)
            add(f'legUp.{side}', (sign * .15, .015, .45), (sign * .23, -.25, .31), 'pelvis')
            add(f'legLow.{side}', (sign * .23, -.25, .31), (sign * .22, -.37, .10), f'legUp.{side}', True)
            add(f'foot.{side}', (sign * .22, -.37, .10), (sign * .22, -.57, .09), f'legLow.{side}', True)
            hand_x, hand_y, hand_z = hand
            # Four articulated fingers fan into the camera plane for a clear,
            # expressive open-hand silhouette on the frontal stage view.
            for digit, (offset, length) in enumerate(zip((-.060, -.020, .020, .060), (.078, .091, .098, .082)), 1):
                fan = -1.0 + (digit - 1) * (2.0 / 3.0)
                start = (hand_x + offset, hand_y - .012, hand_z)
                mid = (hand_x + offset * 1.35 + fan * .010, hand_y - .032, hand_z + length * .56)
                end = (hand_x + offset * 1.35 - fan * .010, hand_y - .055, hand_z + length * .94)
                base_name = f'finger{digit}.{side}'
                tip_name = f'finger{digit}Tip.{side}'
                add(base_name, start, mid, f'hand.{side}')
                add(tip_name, mid, end, base_name, True)
            add(f'thumb.{side}', (hand_x + sign * .085, hand_y + .005, hand_z),
                (hand_x + sign * .115, hand_y - .055, hand_z - .012), f'hand.{side}')
        bpy.ops.object.mode_set(mode='OBJECT')
        rig.show_in_front = True
        rig.display_type = 'WIRE'
        return rig

    def build_body(self):
        m = self.materials
        self.sphere('soft seated pelvis', (0, .025, .44), (.265, .205, .19), 'coat' if self.kind == 'frog' else 'skin', 'pelvis')
        self.torso()
        self.shirt_panel()
        self.sphere('neck', (0, -.005, 1.105), (.145, .15, .16), 'skin', 'head')
        # Sculpted, lined lapels follow the chest with clean hand-cut edges.
        for sign in (-1, 1):
            self.tailored_panel('left tailored lapel' if sign < 0 else 'right tailored lapel', [
                (sign * .024, -.226, 1.050), (sign * .190, -.222, 1.020),
                (sign * .225, -.233, .920), (sign * .088, -.279, .845),
                (sign * .120, -.270, .960)], 'coat_hi')
        self.tube('center shirt piping', [(0, -.284, .58), (0, -.265, .74), (0, -.258, .96)], .008, 'gold', 'torso', 2)
        for z in (.70, .81, .92):
            self.sphere('small coat button', (.205, -.239, z), (.019, .013, .019), 'gold', 'torso', segments=16, rings=10)
        for side, sign in (('L', -1), ('R', 1)):
            a = (sign * .29, -.01, .96)
            e = (sign * .37, -.24, .88)
            w = (sign * .25, -.45, .81)
            self.segment('upper jacket sleeve', a, e, .12, 'coat', f'armUp.{side}', .115)
            self.segment('forearm jacket sleeve', e, w, .092, 'coat', f'armLow.{side}', .085)
            self.sphere('rounded elbow join', e, (.103, .092, .098), 'coat', f'armLow.{side}', segments=24, rings=16)
            self.sphere('wrist sleeve bridge', (w[0], w[1] - .012, w[2]), (.092, .080, .074), 'coat_hi', f'hand.{side}', segments=24, rings=16)
            self.segment('turned cuff', (w[0], w[1] + .012, w[2]), (w[0], w[1] - .045, w[2] - .006), .097, 'coat_hi', f'hand.{side}', .087)
            self.tube('cuff brass braid', [(w[0] - .075, w[1] - .02, w[2] + .01), (w[0], w[1] - .02, w[2] + .01), (w[0] + .075, w[1] - .02, w[2] + .01)], .006, 'gold', f'hand.{side}', 2)
            self.sphere('sculpted open palm', (w[0], w[1] - .035, w[2] - .006), (.103, .075, .044), 'skin_hi' if self.kind == 'frog' else 'skin', f'hand.{side}')
            # Open webbed fingers sweep toward camera, with visible lateral spread.
            for digit, (offset, length) in enumerate(zip((-.060, -.020, .020, .060), (.078, .091, .098, .082)), 1):
                fan = -1.0 + (digit - 1) * (2.0 / 3.0)
                start = (w[0] + offset, w[1] - .012, w[2])
                mid = (w[0] + offset * 1.35 + fan * .010, w[1] - .032, w[2] + length * .56)
                end = (w[0] + offset * 1.35 - fan * .010, w[1] - .055, w[2] + length * .94)
                finger_material = 'skin_hi' if self.kind == 'frog' else 'skin'
                self.segment('rounded proximal finger', start, mid, .017 if self.kind == 'frog' else .015,
                             finger_material, f'finger{digit}.{side}', .014)
                self.segment('rounded distal finger', mid, end, .014 if self.kind == 'frog' else .012,
                             finger_material, f'finger{digit}Tip.{side}', .013)
                self.sphere('soft fingertip', end, (.014, .015, .014), finger_material,
                            f'finger{digit}Tip.{side}', segments=16, rings=10)
                self.sphere('finger joint cushion', mid, (.016, .016, .016), finger_material,
                            f'finger{digit}.{side}', segments=14, rings=8)
            thumb_start = (w[0] + sign * .078, w[1] + .005, w[2])
            thumb_end = (w[0] + sign * .115, w[1] - .055, w[2] - .012)
            self.segment('thumb', thumb_start, thumb_end, .025, 'skin_hi' if self.kind == 'frog' else 'skin', f'thumb.{side}', .023)
            # Seated trousers and feet remain below the tabletop line.
            self.segment('thigh', (sign * .15, .015, .45), (sign * .23, -.25, .31), .12, 'coat', f'legUp.{side}', .13)
            self.segment('shin', (sign * .23, -.25, .31), (sign * .22, -.37, .10), .085, 'coat_hi' if self.kind == 'frog' else 'coat', f'legLow.{side}', .09)
            self.sphere('soft flat shoe', (sign * .22, -.49, .075), (.13, .20, .075), 'skin' if self.kind == 'frog' else 'coat', f'foot.{side}')
            for toe in range(3):
                tx = sign * .22 + (toe - 1) * .055
                self.sphere('rounded toe', (tx, -.635, .073), (.035, .07, .027), 'skin_hi' if self.kind == 'frog' else 'coat_hi', f'foot.{side}', segments=18, rings=12)
        # Hem stitching gives the two fabrics a fine scale at hero distance.
        for sign in (-1, 1):
            self.tube('hem stitch', [(sign * .19, -.205, .53), (sign * .29, -.13, .55), (sign * .31, -.06, .57)], .004, 'gold' if self.kind == 'beetle' else 'coat_hi', 'torso', 1)

    def build_beetle(self):
        # Deep segmented abdomen and paired overlapping elytra.
        self.sphere('abdomen lower', (0, .17, .91), (.255, .20, .22), 'shell_blue', 'torso')
        for i, (z, sx, sz) in enumerate(((1.04, .265, .18), (1.23, .285, .20), (1.43, .30, .22))):
            self.sphere(f'elytron inner layer {i}', (0, .14 + i * .005, z), (sx, .13, sz), ('shell' if i % 2 == 0 else 'shell_blue'), 'torso')
        for side, sign in (('L', -1), ('R', 1)):
            bone = f'wing.{side}'
            # Distinct shell plates: upper shoulder shields, long outer wing and lower overlapping flap.
            self.sphere('upper wing shield', (sign * .265, .105, 1.43), (.195, .075, .25), 'shell_hi', bone)
            self.sphere('outer wing plate', (sign * .335, .11, 1.24), (.17, .075, .28), 'shell', bone, (0, sign * -.16, 0))
            self.sphere('lower wing overlap', (sign * .30, .125, 1.05), (.135, .065, .18), 'shell_blue', bone, (0, sign * -.10, 0))
            self.tube('elytron gold seam', [(sign * .25, -.005, 1.70), (sign * .39, -.005, 1.49), (sign * .44, -.005, 1.26), (sign * .35, .0, 1.02)], .009, 'shell_gold', bone, 3)
            for vein in range(3):
                x = sign * (.22 + vein * .058)
                self.tube('wing fine vein', [(x, -.006, 1.60), (sign * (.28 + vein * .045), -.006, 1.42), (sign * (.34 + vein * .035), -.003, 1.19)], .004, ('shell_blue', 'shell_gold', 'shell_violet')[vein], bone, 2)
            self.sphere('shell rivet', (sign * .39, -.012, 1.33), (.025, .013, .025), 'shell_gold', bone, segments=16, rings=10)
            # Curved, tapering antenna with a polished club tip.
            ab = f'antenna.{side}'
            self.tube('curved antenna', [(sign * .16, -.12, 1.63), (sign * .18, -.12, 1.73), (sign * .23, -.11, 1.82), (sign * .27, -.10, 1.88)], .013, 'gold', ab, 4)
            self.sphere('antenna luminous club', (sign * .28, -.10, 1.88), (.055, .038, .032), 'shell_gold', ab, (0, sign * .4, 0), 24, 14)
            self.sphere('antenna tip glint', (sign * .29, -.137, 1.89), (.018, .009, .012), 'glint', ab, segments=12, rings=8)
        # Embroidered violet coat: gold leaf-work, piping and a cabochon clasp.
        self.tube('plum lapel scroll left', [(-.28, -.252, .95), (-.22, -.27, 1.02), (-.18, -.28, .94), (-.11, -.275, .89)], .008, 'gold', 'torso', 2)
        self.tube('plum lapel scroll right', [(.28, -.252, .95), (.22, -.27, 1.02), (.18, -.28, .94), (.11, -.275, .89)], .008, 'gold', 'torso', 2)
        for x in (-.27, .27):
            for z in (.65, .69, .73):
                self.sphere('coat cuff stud', (x, -.205, z), (.012, .01, .012), 'gold', 'torso', segments=12, rings=8)
        self.sphere('emerald jacket clasp', (0, -.273, .88), (.041, .018, .046), 'shell_hi', 'torso')
        self.sphere('clasp glint', (-.012, -.311, .90), (.009, .005, .011), 'glint', 'torso', segments=12, rings=8)

    def build_frog(self):
        # Pond-green face and rounded throat, with a bright, open smile.
        self.sphere('frog head', (0, .015, 1.40), (.35, .30, .31), 'skin', 'head', segments=40, rings=28)
        # A broad integrated muzzle gives the mouth a continuous skin bed in profile.
        muzzle_center, muzzle_scale = (0, -.205, 1.365), (.300, .085, .120)
        self.sphere('sculpted frog muzzle bridge', muzzle_center, muzzle_scale, 'skin', 'head', segments=40, rings=26)
        # One contoured cream bib runs from chin into the chest without a bubble edge.
        self.continuous_throat()
        # Broad smile cheeks are the continuation of the muzzle bridge, not separate pads.
        self.mouth_surface('mouth_interior', 1.375, .247, muzzle_center, muzzle_scale,
                           top_center=.010, top_corner=.037, bottom_center=.004, bottom_corner=.031, forward=.007)
        upper_smile=[(-.247,1.404),(-.196,1.386),(-.110,1.369),(0,1.363),(.110,1.369),(.196,1.386),(.247,1.404)]
        lower_smile=[(-.247,1.399),(-.196,1.381),(-.110,1.365),(0,1.359),(.110,1.365),(.196,1.381),(.247,1.399)]
        self.tube('upper curved smile lip', [(x, ellipsoid_front_y(x,z,muzzle_center,muzzle_scale,.004), z) for x,z in upper_smile], .009, 'skin_hi', 'head', 3)
        self.tube('lower smile edge', [(x, ellipsoid_front_y(x,z,muzzle_center,muzzle_scale,.004), z) for x,z in lower_smile], .006, 'cream', 'head', 3)
        # A soft central brow peak rises between the eye sockets.
        self.sphere('sculpted interocular brow peak', (0, -.105, 1.666), (.115, .043, .046), 'skin', 'head', segments=36, rings=24)
        self.sphere('flattened frog snout', (0, -.268, 1.432), (.078, .025, .036), 'skin', 'head', segments=36, rings=22)
        for x in (-.030, .030):
            self.sphere('small nostril', (x, -.287, 1.447), (.007, .005, .005), 'skin_dark', 'head', segments=12, rings=8)
        # Irregular, flush pond-green spotting follows the curved cheek and brow.
        frog_head_center, frog_head_scale = (0, .015, 1.40), (.35, .30, .31)
        for sign in (-1, 1):
            for j, (dx, dz) in enumerate(((.265,1.48),(.300,1.445),(.276,1.405),(.246,1.375),(.301,1.365),(.232,1.445))):
                x = sign * dx
                y = ellipsoid_front_y(x, dz, frog_head_center, frog_head_scale, .002)
                radius = (.006,.002,.006) if j % 3 else (.008,.002,.007)
                self.sphere('flush pond-skin spot', (x, y, dz), radius, 'skin_hi' if j % 2 == 0 else 'skin_dark', 'head', segments=12, rings=8)
        # Elevated frog eyes: golden iris annuli, deep pupils and multiple hard catch lights.
        for side, sign in (('L', -1), ('R', 1)):
            cx, cy, cz = sign * .205, -.12, 1.60
            self.sphere('eye mound', (cx, -.065, 1.565), (.118, .080, .120), 'skin_hi', 'head', segments=36, rings=22)
            self.sphere('eye globe', (cx, cy - .020, cz), (.094, .056, .106), 'eye_white', 'head', segments=40, rings=26)
            self.sphere('iris outer halo', (cx, cy - .062, cz + .003), (.076, .017, .082), 'gold', 'head', segments=36, rings=24)
            self.sphere('rich amber iris', (cx, cy - .075, cz + .002), (.067, .014, .071), 'eye_white', 'head', segments=36, rings=24)
            self.sphere('iris inner ring', (cx, cy - .085, cz + .002), (.057, .012, .062), 'iris', 'head', segments=32, rings=22)
            self.sphere('round pupil', (cx, cy - .094, cz + .003), (.047, .010, .052), 'pupil', 'head', segments=32, rings=22)
            self.sphere('catch light large', (cx - .027, cy - .103, cz + .039), (.017, .007, .019), 'glint', 'head', segments=18, rings=12)
            self.sphere('catch light small', (cx + .024, cy - .103, cz - .026), (.009, .006, .010), 'glint', 'head', segments=14, rings=10)
            # At rest the cap nests just above the globe; the lid bone sweeps
            # this continuous skin shell down and forward over the eye on blink.
            self.sphere('sculpted upper eyelid shell', (cx, cy - .055, cz + .068), (.096, .040, .055), 'skin', f'lid.{side}', segments=40, rings=24)
            lower_lid=[]
            for i in range(9):
                t=-1+2*i/8
                lower_lid.append((cx+.092*t,cy-.080-.020*(1-t*t),cz-.052-.044*(1-t*t)))
            self.tube('soft curved lower eyelid', lower_lid, .0045, 'skin_hi', 'head', 3)
        # Navy wool, saffron shirt and a soft, pointed shirt collar.
        self.tailored_panel('left saffron collar point', [(-.01, -.278, 1.045), (-.102, -.260, 1.042), (-.050, -.285, .998)], 'shirt')
        self.tailored_panel('right saffron collar point', [( .01, -.278, 1.045), ( .102, -.260, 1.042), ( .050, -.285, .998)], 'shirt')
        for sign in (-1, 1):
            self.tube('navy shoulder piping', [(sign * .08, -.22, 1.045), (sign * .22, -.225, 1.02), (sign * .32, -.19, .96)], .009, 'coat_hi', 'torso', 2)
            self.tube('coat lapel seam', [(sign * .07, -.254, 1.02), (sign * .13, -.287, .92), (sign * .26, -.25, .76)], .007, 'gold', 'torso', 2)
            for z in (.69, .80, .91):
                self.sphere('navy coat button', (sign * .205, -.237, z), (.021, .013, .021), 'gold', 'torso', segments=16, rings=10)
        self.tube('shirt front stitch', [(0, -.261, .66), (0, -.275, .80), (0, -.266, .96)], .006, 'gold', 'torso', 2)
        # Frog has vivid webbed hand accents and delicate gold cuff fasteners.
        for side, sign in (('L', -1), ('R', 1)):
            hx = sign * .25
            self.sphere('wrist green bridge', (hx, -.476, .81), (.086, .074, .067), 'skin_hi', f'hand.{side}')
            for digit in range(1, 5):
                self.sphere('webbing crease', (hx + (digit - 2.5) * .026, -.55, .795), (.023, .017, .009), 'skin', f'hand.{side}', segments=14, rings=8)

    def build_beetle_head(self):
        # Broad beetle face, warm mandibles, and a soft, genuinely open smile.
        self.sphere('beetle head', (0, .005, 1.395), (.325, .28, .28), 'skin', 'head', segments=40, rings=28)
        mandible_center, mandible_scale = (0, -.225, 1.328), (.235, .080, .092)
        self.sphere('integrated broad mandibular plate', mandible_center, mandible_scale, 'skin', 'head', segments=40, rings=26)
        self.sphere('rounded lower mandible', (0, -.250, 1.263), (.195, .045, .045), 'skin_hi', 'head', segments=36, rings=24)
        self.sphere('soft clypeal face plate', (0, -.262, 1.400), (.120, .050, .040), 'skin_hi', 'head', segments=32, rings=20)
        for x in (-.032, .032):
            self.sphere('clypeal sensory pit', (x, -.331, 1.374), (.007, .005, .006), 'shell_blue', 'head', segments=10, rings=6)
        self.mouth_surface('mouth', 1.332, .188, mandible_center, mandible_scale,
                           top_center=.018, top_corner=.002, bottom_center=-.029, bottom_corner=-.004, forward=.006)
        self.sphere('rose mouth interior', (0, ellipsoid_front_y(0, 1.321, mandible_center, mandible_scale, .004), 1.321), (.078, .010, .013), 'tongue', 'head', segments=24, rings=14)
        upper_smile=[(-.188,1.346),(-.145,1.352),(-.071,1.354),(0,1.350),(.071,1.354),(.145,1.352),(.188,1.346)]
        lower_smile=[(-.184,1.330),(-.130,1.316),(-.060,1.304),(0,1.303),(.060,1.304),(.130,1.316),(.184,1.330)]
        self.tube('soft upper smile edge', [(x, ellipsoid_front_y(x,z,mandible_center,mandible_scale,.004), z) for x,z in upper_smile], .008, 'skin_hi', 'head', 3)
        self.tube('soft lower smile edge', [(x, ellipsoid_front_y(x,z,mandible_center,mandible_scale,.004), z) for x,z in lower_smile], .006, 'skin_hi', 'head', 3)
        for sign in (-1, 1):
            self.tube('mandible smile crease', [(sign * .24, -.235, 1.34), (sign * .20, -.27, 1.30), (sign * .14, -.29, 1.285)], .009, 'shell_gold', 'head', 2)
        for side, sign in (('L', -1), ('R', 1)):
            cx, cy, cz = sign * .195, -.244, 1.455
            self.sphere('dark eye socket', (cx, cy + .035, cz), (.102, .050, .105), 'shell_blue', 'head', segments=32, rings=22)
            self.sphere('amber sclera', (cx, cy + .008, cz), (.087, .025, .090), 'eye_white', 'head', segments=32, rings=22)
            self.sphere('honey iris', (cx - sign * .008, cy - .028, cz - .004), (.059, .013, .064), 'iris', 'head', segments=32, rings=20)
            self.sphere('pupil', (cx - sign * .008, cy - .040, cz - .002), (.034, .009, .043), 'pupil', 'head', segments=24, rings=16)
            self.sphere('large eye glimmer', (cx - sign * .030, cy - .052, cz + .032), (.015, .006, .018), 'glint', 'head', segments=14, rings=10)
            self.sphere('small eye glimmer', (cx + sign * .022, cy - .050, cz - .025), (.008, .005, .010), 'glint', 'head', segments=12, rings=8)
            self.sphere('upper chitin lid', (cx, cy + .012, cz + .088), (.092, .052, .027), 'skin_hi', f'lid.{side}', segments=28, rings=16)
            self.tube('eye brow shell ridge', [(cx - .12, cy + .01, cz + .075), (cx, cy - .015, cz + .145), (cx + .12, cy + .01, cz + .075)], .012, 'shell_hi', 'head', 3)
        self.tube('forehead gold seam', [(-.16, -.204, 1.59), (0, -.245, 1.63), (.16, -.204, 1.59)], .007, 'shell_gold', 'head', 2)

    def build_legs_and_arms(self):
        # Forearm seams and leg panel piping make the joints read as finished costume.
        for side, sign in (('L', -1), ('R', 1)):
            w = (sign * .25, -.45, .81)
            self.tube('sleeve top seam', [(sign * .30, -.08, .99), (sign * .34, -.15, .94), (sign * .37, -.24, .88)], .005, 'coat_hi', f'armUp.{side}', 1)
            self.tube('forearm seam', [(sign * .37, -.24, .88), (sign * .32, -.35, .85), (sign * .25, -.45, .81)], .005, 'coat_hi', f'armLow.{side}', 1)
            # Two cheeky sleeve rivets, kept clear of the face and desk edge.
            self.sphere('sleeve rivet', (sign * .39, -.27, .90), (.015, .011, .015), 'gold', f'armLow.{side}', segments=12, rings=8)

    def batch_skin(self):
        # Batch geometry by surface material while retaining per-bone weights.
        # This keeps imported glTF draw primitives low without flattening the rig.
        arm = self.rig
        buckets = {}
        materials = {}
        for bone_name, group_objects in self.parts.items():
            for obj in group_objects:
                group = obj.vertex_groups.new(name=bone_name)
                group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
                surface = obj.data.materials[0]
                materials[surface.name] = surface
                buckets.setdefault(surface.name, []).append(obj)
        combined = []
        for mat_name, objects in buckets.items():
            bpy.ops.object.select_all(action='DESELECT')
            for obj in objects:
                obj.select_set(True)
            active = objects[0]
            bpy.context.view_layer.objects.active = active
            if len(objects) > 1:
                bpy.ops.object.join()
            mesh_obj = bpy.context.object
            mesh_obj.name = f'{self.kind}_surface_{mat_name.split("·")[-1].strip().replace(" ", "_")}'
            mesh_obj.data.materials.clear()
            mesh_obj.data.materials.append(materials[mat_name])
            for polygon in mesh_obj.data.polygons:
                polygon.material_index = 0
            # Give every batched surface one deterministic, usable UV set. The
            # projections stay within the actor bounds and keep face islands
            # coherent for the lead's named-material shader treatment.
            mesh = mesh_obj.data
            mesh.update()
            for old_uv in list(mesh.uv_layers):
                mesh.uv_layers.remove(old_uv)
            uv_layer = mesh.uv_layers.new(name='UVMap')
            mins = [min(v.co[i] for v in mesh.vertices) for i in range(3)]
            maxs = [max(v.co[i] for v in mesh.vertices) for i in range(3)]
            spans = [max(.001, maxs[i] - mins[i]) for i in range(3)]
            for polygon in mesh.polygons:
                n = polygon.normal
                if abs(n.y) >= abs(n.x) and abs(n.y) >= abs(n.z):
                    axes = (0, 2)
                elif abs(n.x) >= abs(n.z):
                    axes = (1, 2)
                else:
                    axes = (0, 1)
                for loop_index in polygon.loop_indices:
                    co = mesh.vertices[mesh.loops[loop_index].vertex_index].co
                    uv_layer.data[loop_index].uv = ((co[axes[0]] - mins[axes[0]]) / spans[axes[0]],
                                                     (co[axes[1]] - mins[axes[1]]) / spans[axes[1]])
            mesh.calc_loop_triangles()
            degenerate = sum(tri.area <= 1e-12 for tri in mesh.loop_triangles)
            if degenerate:
                raise RuntimeError(f'{mesh_obj.name}: {degenerate} degenerate triangles')
            mesh_obj.parent = arm
            mesh_obj.matrix_parent_inverse = arm.matrix_world.inverted()
            mesh_obj.location = (0, 0, 0)
            mesh_obj.rotation_euler = (0, 0, 0)
            mesh_obj.scale = (1, 1, 1)
            modifier = mesh_obj.modifiers.new('Actor skeleton skin', 'ARMATURE')
            modifier.object = arm
            modifier.use_vertex_groups = True
            combined.append(mesh_obj)

        collection = bpy.data.collections.new(f'{self.kind.title()} Actor')
        bpy.context.scene.collection.children.link(collection)
        self.collection = collection
        for obj in [*combined, arm]:
            for col in list(obj.users_collection):
                col.objects.unlink(obj)
            collection.objects.link(obj)
        arm.name = f'{self.kind.title()} Rig'
        for bone in arm.data.bones:
            bone.use_deform = bone.name != 'root'
        arm.data.display_type = 'WIRE'
        arm.location = (0, 0, 0)
        arm.rotation_euler = (0, 0, 0)
        arm.scale = (1, 1, 1)
        bpy.context.view_layer.update()

    def animate(self):
        scene = bpy.context.scene
        scene.render.fps = 24
        scene.frame_start, scene.frame_end = 1, 193
        bpy.context.view_layer.objects.active = self.rig
        bpy.ops.object.select_all(action='DESELECT')
        self.rig.select_set(True)
        bpy.ops.object.mode_set(mode='POSE')
        for pbone in self.rig.pose.bones:
            pbone.rotation_mode = 'XYZ'
        if self.rig.animation_data:
            self.rig.animation_data_clear()
        action = bpy.data.actions.new('Take')
        self.rig.animation_data_create()
        self.rig.animation_data.action = action
        self.rig.animation_data.action_slot = action.slots.new(self.rig.id_type, self.rig.name)

        def key(frame, gesture=0.0, breath=0.0, blink=False):
            scene.frame_set(frame)
            bones = self.rig.pose.bones
            for bone in bones:
                bone.rotation_euler = (0, 0, 0)
            bones['torso'].rotation_euler[0] = breath * .025
            bones['torso'].rotation_euler[2] = breath * .012
            bones['head'].rotation_euler[0] = -.025 + breath * .018 - gesture * .060
            bones['head'].rotation_euler[2] = gesture * (-.060 if self.kind == 'beetle' else .050)
            # Open, inviting screen-side gesture with shoulder-to-wrist follow-through.
            bones['armUp.R'].rotation_euler[1] = -gesture * .58
            bones['armUp.R'].rotation_euler[2] = -gesture * .15
            bones['armLow.R'].rotation_euler[1] = gesture * .42
            bones['armLow.R'].rotation_euler[2] = gesture * .15
            bones['hand.R'].rotation_euler[1] = -gesture * .16
            bones['armUp.L'].rotation_euler[1] = gesture * .06
            bones['armLow.L'].rotation_euler[1] = -gesture * .04
            bones['hand.L'].rotation_euler[0] = gesture * .025
            # Individually weighted finger bases and tips fan open, then ease into a relaxed curl.
            for i in range(1, 5):
                flex = gesture * (0.11 if i in (1, 4) else 0.075)
                bones[f'finger{i}.R'].rotation_euler[0] = -flex
                bones[f'finger{i}Tip.R'].rotation_euler[0] = flex * 1.3
                bones[f'finger{i}.L'].rotation_euler[0] = flex * .35
                bones[f'finger{i}Tip.L'].rotation_euler[0] = -flex * .4
            bones['thumb.R'].rotation_euler[0] = -gesture * .12
            bones['thumb.L'].rotation_euler[0] = gesture * .04
            if self.kind == 'beetle':
                bones['antenna.L'].rotation_euler[1] = gesture * .12
                bones['antenna.R'].rotation_euler[1] = -gesture * .12
                bones['wing.L'].rotation_euler[1] = gesture * .025
                bones['wing.R'].rotation_euler[1] = -gesture * .025
            # Three timed lid dips read as natural blinks; both eyes close in sync.
            close = 1.0 if blink else 0.0
            bones['lid.L'].rotation_euler[0] = close * .84
            bones['lid.R'].rotation_euler[0] = close * .84
            for bone in bones:
                bone.keyframe_insert(data_path='rotation_euler', frame=frame, group=bone.name)

        keys = [
            (1, 0.0, .0, False), (12, .0, .5, False), (24, .0, .2, True), (27, .0, .4, False),
            (36, .0, -.25, False), (48, 0.0, .0, False),
            (49, .02, .0, False), (58, .40, .45, False), (72, 1.0, .15, False),
            (96, 1.0, -.15, True), (99, 1.0, .2, False), (108, .94, .0, False),
            (120, .45, -.1, False), (121, .42, -.1, False), (132, .12, .35, False),
            (144, .0, .0, False), (168, .0, .0, True), (171, .0, .2, False),
            (192, .0, .0, False), (193, .0, .0, False),
        ]
        for frame, gesture, breath, blink in keys:
            key(frame, gesture, breath, blink)
        action.name = 'Take'
        self.rig.animation_data.action = action
        bpy.ops.object.mode_set(mode='OBJECT')
        return action

    def build(self):
        self.create_rig()
        self.build_body()
        if self.kind == 'beetle':
            self.build_beetle()
            self.build_beetle_head()
        else:
            self.build_frog()
        self.build_legs_and_arms()
        self.batch_skin()
        self.animate()


def clear_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for block in list(bpy.data.collections):
        if block.name != 'Collection' and block.users == 0:
            bpy.data.collections.remove(block)


def setup_preview(kind):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    scene.world.color = (.035, .045, .065)
    scene.world.use_nodes = True
    world_bg = scene.world.node_tree.nodes.get('Background')
    world_bg.inputs['Color'].default_value = (.035, .045, .065, 1)
    world_bg.inputs['Strength'].default_value = .18

    def area(name, loc, energy, color, size, target):
        data = bpy.data.lights.new(name, 'AREA')
        data.energy = energy
        data.color = color
        data.shape = 'DISK'
        data.size = size
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        obj.location = loc
        obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()
        return obj

    area('soft warm key', (-2.8, -3.2, 3.2), 300, (1.0, .76, .52), 2.2, (0, 0, 1.08))
    area('cool face fill', (2.4, -2.7, 1.9), 150, (.51, .72, 1.0), 2.0, (0, -.12, 1.2))
    area('emerald rim', (1.5, 1.4, 2.7), 380, (.28, .84, .76), 1.7, (0, .0, 1.12))
    area('violet bounce', (-1.9, .8, 1.65), 170, (.56, .32, 1.0), 1.8, (0, .0, .92))

    ground = mat('Preview · matte cyclorama', (.032, .045, .065), .77)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -.008))
    floor = bpy.context.object
    floor.name = 'Preview floor · not exported'
    floor.data.materials.append(ground)

    camera_data = bpy.data.cameras.new('Preview lens · 42 mm')
    camera = bpy.data.objects.new('Preview camera · not exported', camera_data)
    bpy.context.collection.objects.link(camera)
    camera.location = (0, -4.3, 1.52)
    target = Vector((0, -.03, .96))
    camera.rotation_euler = (target - camera.location).to_track_quat('-Z', 'Y').to_euler()
    camera.data.lens = 36
    camera.data.sensor_width = 36
    scene.camera = camera
    scene.render.filepath = str(WORK / f'{kind}-hero.png')
    return camera, floor


def glb_json(path):
    data = path.read_bytes()
    if data[:4] != b'glTF':
        raise RuntimeError(f'{path.name}: invalid GLB signature')
    offset = 12
    json_data = None
    binary_data = None
    while offset < len(data):
        size, chunk_type = struct.unpack_from('<I4s', data, offset)
        offset += 8
        chunk = data[offset:offset + size]
        offset += size
        if chunk_type == b'JSON':
            json_data = json.loads(chunk.decode('utf-8').rstrip('\x00 '))
        elif chunk_type == b'BIN\x00':
            binary_data = chunk
    if json_data is None:
        raise RuntimeError(f'{path.name}: missing glTF JSON chunk')
    if binary_data is None:
        raise RuntimeError(f'{path.name}: missing glTF binary chunk')

    def accessor_values(accessor_index):
        accessor = json_data['accessors'][accessor_index]
        view = json_data['bufferViews'][accessor['bufferView']]
        fmt, component_bytes = {5121: ('B', 1), 5123: ('H', 2), 5125: ('I', 4), 5126: ('f', 4)}[accessor['componentType']]
        width = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[accessor['type']]
        packed_bytes = component_bytes * width
        stride = view.get('byteStride', packed_bytes)
        base = view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
        return [struct.unpack_from('<' + fmt * width, binary_data, base + row * stride)
                for row in range(accessor['count'])]
    primitives = [p for mesh in json_data.get('meshes', []) for p in mesh.get('primitives', [])]
    triangles = 0
    degenerate_triangles = 0
    for primitive in primitives:
        positions = accessor_values(primitive['attributes']['POSITION'])
        indices = accessor_values(primitive['indices']) if 'indices' in primitive else [(i,) for i in range(len(positions))]
        count = len(indices)
        triangles += count // 3
        for offset in range(0, count - 2, 3):
            a, b, c = (positions[int(indices[offset + corner][0])] for corner in range(3))
            ab = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
            ac = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
            cross = (ab[1] * ac[2] - ab[2] * ac[1],
                     ab[2] * ac[0] - ab[0] * ac[2],
                     ab[0] * ac[1] - ab[1] * ac[0])
            if sum(value * value for value in cross) <= 1e-20:
                degenerate_triangles += 1
    tracks = sorted({channel['target']['node'] for animation in json_data.get('animations', []) for channel in animation.get('channels', [])})
    duration = 0.0
    position_bounds = []
    for primitive in primitives:
        index = primitive.get('attributes', {}).get('POSITION')
        if index is not None:
            position_bounds.append(json_data['accessors'][index])
    bounds_min = [min(a.get('min', [0, 0, 0])[axis] for a in position_bounds) for axis in range(3)] if position_bounds else [0, 0, 0]
    bounds_max = [max(a.get('max', [0, 0, 0])[axis] for a in position_bounds) for axis in range(3)] if position_bounds else [0, 0, 0]
    for animation in json_data.get('animations', []):
        for sampler in animation.get('samplers', []):
            acc = json_data['accessors'][sampler['input']]
            duration = max(duration, acc.get('max', [0])[-1])
    return {
        'sha256': hashlib.sha256(data).hexdigest(),
        'bytes': len(data), 'nodes': len(json_data.get('nodes', [])),
        'meshes': len(json_data.get('meshes', [])), 'primitives': len(primitives),
        'triangles': triangles, 'degenerate_triangles': degenerate_triangles,
        'skins': len(json_data.get('skins', [])),
        'animations': [a.get('name') for a in json_data.get('animations', [])],
        'animated_nodes': len(tracks), 'duration_seconds': round(duration, 4),
        'position_min': [round(v, 4) for v in bounds_min], 'position_max': [round(v, 4) for v in bounds_max],
        'uv_primitives': sum('TEXCOORD_0' in p.get('attributes', {}) for p in primitives),
        'materials': [m.get('name', '') for m in json_data.get('materials', [])],
        'extensions': json_data.get('extensionsUsed', []),
    }


def normalize_animation_name(path, name):
    data = path.read_bytes()
    if data[:4] != b'glTF':
        raise RuntimeError(f'{path.name}: invalid GLB signature')
    version, total = struct.unpack_from('<II', data, 4)
    if version != 2 or total != len(data):
        raise RuntimeError(f'{path.name}: invalid GLB header')
    chunks, offset = [], 12
    while offset < len(data):
        size, kind = struct.unpack_from('<I4s', data, offset)
        offset += 8
        chunks.append((kind, data[offset:offset + size]))
        offset += size
    for i, (kind, payload) in enumerate(chunks):
        if kind == b'JSON':
            document = json.loads(payload.decode('utf-8').rstrip('\x00 '))
            if len(document.get('animations', [])) != 1:
                raise RuntimeError(f'{path.name}: expected one exported action')
            document['animations'][0]['name'] = name
            payload = json.dumps(document, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
            payload += b' ' * ((-len(payload)) % 4)
            chunks[i] = (kind, payload)
            break
    body = b''.join(struct.pack('<I4s', len(payload), kind) + payload for kind, payload in chunks)
    path.write_bytes(struct.pack('<4sII', b'glTF', 2, 12 + len(body)) + body)


def export_actor(model, glb):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in model.collection.objects:
        obj.select_set(True)
    model.rig.select_set(True)
    bpy.context.view_layer.objects.active = model.rig
    op = bpy.ops.export_scene.gltf
    available = {p.identifier for p in op.get_rna_type().properties}
    kwargs = {
        'filepath': str(glb), 'export_format': 'GLB', 'use_selection': True,
        'export_animations': True, 'export_animation_mode': 'ACTIVE_ACTIONS',
        'export_frame_range': True, 'export_force_sampling': True, 'export_anim_slide_to_zero': True,
        'export_skins': True, 'export_materials': 'EXPORT', 'export_yup': True,
        'export_apply': False, 'export_texcoords': True, 'export_normals': True,
        'export_tangents': False, 'export_lights': False, 'export_cameras': False,
        'export_extras': False, 'export_morph': False, 'export_morph_normal': False,
        'export_morph_tangent': False, 'export_keep_originals': False,
        'export_nla_strips': False, 'export_current_frame': False,
    }
    op(**{key: value for key, value in kwargs.items() if key in available})
    normalize_animation_name(glb, 'Take')
    bpy.ops.object.select_all(action='DESELECT')
    return glb_json(glb)


def render_imported(kind, glb):
    # Remove only source actor objects; preserve preview camera and lights.
    collection = bpy.data.collections.get(f'{kind.title()} Actor')
    if collection:
        for obj in list(collection.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(collection)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    scene = bpy.context.scene
    scene.frame_set(72)
    scene.render.filepath = str(WORK / f'{kind}-hero-frame072.png')
    bpy.ops.render.render(write_still=True)
    return scene.render.filepath


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    WORK.mkdir(parents=True, exist_ok=True)
    evidence = {
        'tool': bpy.app.version_string,
        'sources': {name: hashlib.sha256((ASSETS / name).read_bytes()).hexdigest()
                    for name in ('Beetle.jpg', 'Frog.jpg', 'Frog.png')},
        'actors': {},
    }
    for kind in ('frog',):
        clear_scene()
        model = Model(kind)
        model.build()
        camera, floor = setup_preview(kind)
        # Save an editable master before importing the exported product for its final proof render.
        bpy.context.scene.frame_set(72)
        master = WORK / f'{kind}-hero.blend'
        bpy.ops.wm.save_as_mainfile(filepath=str(master))
        glb = OUT / f'{kind}.glb'
        glb_info = export_actor(model, glb)
        if glb_info['animations'] != ['Take']:
            raise RuntimeError(f'{kind}: expected one Take animation, got {glb_info["animations"]}')
        if glb_info['degenerate_triangles']:
            raise RuntimeError(f'{kind}: exported GLB contains {glb_info["degenerate_triangles"]} degenerate triangles')
        if glb_info['primitives'] > 60 or glb_info['triangles'] > 125000 or glb_info['bytes'] > 8 * 1024 * 1024:
            raise RuntimeError(f'{kind}: export exceeds art budget: {glb_info}')
        if abs(glb_info['duration_seconds'] - 8.0) > 0.001:
            raise RuntimeError(f'{kind}: expected an 8-second Take, got {glb_info["duration_seconds"]}')
        if glb_info['uv_primitives'] != glb_info['primitives']:
            raise RuntimeError(f'{kind}: every primitive must export TEXCOORD_0')
        evidence['actors'][kind] = {'glb': str(glb.relative_to(ROOT)), 'master': str(master.relative_to(ROOT)), **glb_info}
        render_imported(kind, glb)
    path = ROOT / 'native' / 'art' / 'tree_frog' / 'evidence.json'
    path.write_text(json.dumps(evidence, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(evidence, indent=2))


if __name__ == '__main__':
    main()
