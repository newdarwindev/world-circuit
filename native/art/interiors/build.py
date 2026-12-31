#!/usr/bin/env python3
"""Deterministically build the fifteen static World Circuit room-set GLBs."""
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
OUT = ROOT / "native" / "project" / "sets"
WORK = ROOT / "private" / "dec31" / "atelier" / "interiors-rc8"

# Each palette and architectural treatment is a room-level reading of its R1
# frame. References inform color and atmosphere only; no image is imported.
ROOMS = {
    "ganesha": dict(name="Ganesha", mood="carved interview study", wall=(.19,.105,.105), floor=(.25,.14,.10), wood=(.20,.085,.055), trim=(.68,.39,.14), accent=(.56,.18,.20), textile=(.30,.14,.19), glass=(.32,.20,.42), scene="library", shelves=True, arch=True, motif="rosette", props=("books","papers","vines","cup")),
    "owl": dict(name="Owl", mood="violet key-keeper archive", wall=(.10,.075,.20), floor=(.13,.085,.16), wood=(.12,.065,.09), trim=(.79,.57,.18), accent=(.38,.19,.56), textile=(.15,.11,.25), glass=(.20,.16,.42), scene="night", shelves=True, arch=True, motif="keys", props=("books","keys","vines","lamp")),
    "lion": dict(name="Lion", mood="sunset skyline salon", wall=(.20,.12,.10), floor=(.25,.13,.08), wood=(.23,.105,.065), trim=(.77,.49,.20), accent=(.85,.34,.13), textile=(.15,.12,.12), glass=(.36,.20,.20), scene="sunset", shelves=True, arch=False, motif="sunset", props=("books","cup","lamp","plant")),
    "bear": dict(name="Bear", mood="warm walnut reading room", wall=(.22,.14,.09), floor=(.26,.16,.10), wood=(.28,.13,.065), trim=(.72,.46,.22), accent=(.30,.49,.27), textile=(.22,.29,.19), glass=(.24,.28,.20), scene="forest", shelves=True, arch=False, motif="book", props=("books","cup","lamp","plant")),
    "cat": dict(name="Cat", mood="evergreen review desk", wall=(.10,.16,.12), floor=(.14,.12,.08), wood=(.19,.12,.07), trim=(.75,.54,.22), accent=(.27,.43,.31), textile=(.12,.21,.16), glass=(.16,.23,.22), scene="city", shelves=True, arch=False, motif="review", props=("books","cup","lamp","plant")),
    "frog": dict(name="Frog", mood="sunlit glasshouse", wall=(.48,.57,.35), floor=(.28,.31,.19), wood=(.27,.19,.09), trim=(.81,.68,.34), accent=(.25,.62,.31), textile=(.12,.25,.20), glass=(.36,.59,.46), scene="garden", shelves=False, arch=True, motif="leaves", props=("books","vines","plant","papers")),
    "panda": dict(name="Panda", mood="quiet garden lesson room", wall=(.69,.61,.47), floor=(.34,.27,.18), wood=(.27,.17,.095), trim=(.77,.61,.31), accent=(.73,.43,.27), textile=(.50,.39,.26), glass=(.30,.47,.29), scene="garden", shelves=False, arch=True, motif="flowers", props=("cup","plant","books","vines")),
    "otter": dict(name="Otter", mood="riverbank mobile studio", wall=(.19,.25,.25), floor=(.23,.18,.12), wood=(.28,.14,.075), trim=(.73,.50,.27), accent=(.69,.31,.17), textile=(.60,.49,.34), glass=(.13,.35,.42), scene="river", shelves=False, arch=False, motif="ripples", props=("books","cup","plant","papers")),
    "eagle": dict(name="Eagle", mood="alpine proposal room", wall=(.18,.25,.30), floor=(.22,.17,.11), wood=(.18,.12,.08), trim=(.72,.58,.31), accent=(.25,.37,.54), textile=(.10,.18,.31), glass=(.23,.42,.57), scene="mountain", shelves=True, arch=False, motif="mountain", props=("books","cup","papers","plant")),
    "tiger": dict(name="Tiger", mood="amber field-notes workshop", wall=(.29,.18,.10), floor=(.24,.14,.08), wood=(.24,.11,.055), trim=(.78,.48,.18), accent=(.74,.39,.13), textile=(.34,.21,.12), glass=(.30,.31,.24), scene="forest", shelves=False, arch=False, motif="sketches", props=("papers","books","cup","lamp")),
    "bat": dict(name="Bat", mood="moonlit media observatory", wall=(.075,.06,.16), floor=(.11,.07,.17), wood=(.10,.055,.12), trim=(.63,.39,.86), accent=(.35,.20,.58), textile=(.17,.09,.27), glass=(.13,.13,.30), scene="night", shelves=False, arch=True, motif="media-grid", props=("books","vines","lamp","stars")),
    "wolf": dict(name="Wolf", mood="dusk fixture workshop", wall=(.17,.20,.25), floor=(.17,.12,.10), wood=(.20,.10,.055), trim=(.75,.43,.16), accent=(.43,.48,.55), textile=(.13,.15,.19), glass=(.19,.23,.32), scene="mountain", shelves=True, arch=False, motif="constellation", props=("books","lamp","plant","cup")),
    "fox": dict(name="Fox", mood="violet gallery nook", wall=(.24,.105,.22), floor=(.23,.12,.14), wood=(.18,.08,.09), trim=(.82,.54,.24), accent=(.68,.20,.42), textile=(.34,.10,.24), glass=(.34,.17,.40), scene="garden", shelves=True, arch=True, motif="flowers", props=("books","plant","lamp","vines")),
    "leopard": dict(name="Leopard", mood="green-accent interface atelier", wall=(.055,.09,.09), floor=(.09,.095,.08), wood=(.10,.075,.06), trim=(.45,.78,.48), accent=(.17,.52,.38), textile=(.08,.16,.14), glass=(.10,.23,.22), scene="city", shelves=False, arch=False, motif="review", props=("books","papers","plant","lamp")),
    "beetle": dict(name="Beetle", mood="arched garden pixel gallery", wall=(.16,.12,.27), floor=(.22,.14,.18), wood=(.20,.11,.08), trim=(.75,.52,.26), accent=(.42,.27,.65), textile=(.22,.12,.32), glass=(.26,.43,.35), scene="garden", shelves=True, arch=True, motif="pixel-gallery", props=("books","plant","cup","vines")),
}


def mat(name, color, rough=.55, metal=0.0, emission=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if emission:
        p.inputs["Emission Color"].default_value = (*color, 1)
        p.inputs["Emission Strength"].default_value = emission
    return m


def cube(name, loc, scale, material, bevel=0.0, rot=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.dimensions = scale
    ob.rotation_euler[1] = rot
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(material)
    if bevel:
        mod = ob.modifiers.new("soft carved edges", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        ob.modifiers.new("corner normals", "WEIGHTED_NORMAL")
    return ob


def sphere(name, loc, scale, material, segments=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(material)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def leaf_mesh(name, loc, scale, material, angle=0.0):
    """A small ridged lance leaf, clearly botanical at game camera scale."""
    outline=[(-.50,0),(-.28,.48),(0,1),(.28,.48),(.50,0),(0,-1)]
    verts=[(u*scale[0],0,v*scale[2]) for u,v in outline]
    verts += [(0,-scale[1],0),(0,scale[1],0)]
    faces=[]
    for i in range(6):
        j=(i+1)%6
        faces.append((i,j,6))
        faces.append((j,i,7))
    mesh=bpy.data.meshes.new(name+" mesh"); mesh.from_pydata(verts,[],faces)
    mesh.materials.append(material); mesh.update()
    ob=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(ob)
    ob.location=loc; ob.rotation_euler[1]=angle
    return ob


def cylinder(name, loc, radius, depth, material, vertices=16, radius2=None, rotation=None):
    if radius2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius2, depth=depth, location=loc)
    ob = bpy.context.object
    ob.name = name
    if rotation:
        ob.rotation_euler = rotation
    ob.data.materials.append(material)
    bevel = ob.modifiers.new("soft edges", "BEVEL")
    bevel.width = min(.025, depth*.12)
    bevel.segments = 2
    ob.modifiers.new("corner normals", "WEIGHTED_NORMAL")
    return ob


def beam(name, a, b, width, depth, material, bevel=0.01):
    a, b = Vector(a), Vector(b)
    d = b-a
    ob = cube(name, (a+b)*.5, (width, depth, d.length), material, bevel)
    ob.rotation_euler[1] = math.atan2(d.x, d.z)
    return ob


def silhouette_ridge(name, cx, y, base, width, heights, depth, material):
    """A crisp, dimensional skyline profile instead of overlapping blobs."""
    n=len(heights)
    xs=[cx-width*.5+i*width/(n-1) for i in range(n)]
    front=[(x,y,base+h) for x,h in zip(xs,heights)]
    back=[(x,y+depth,base+h) for x,h in zip(xs,heights)]
    # Front and back profile surfaces close into a low solid mountain strip.
    verts=front+back+[(cx-width*.5,y,base),(cx+width*.5,y,base),
                      (cx-width*.5,y+depth,base),(cx+width*.5,y+depth,base)]
    f0=2*n; f1=2*n+1; b0=2*n+2; b1=2*n+3
    faces=[tuple([f0,*range(n),f1]),tuple([b0,*range(2*n-1,n-1,-1),b1]),
           (f0,b0,0),(f1,n-1,b1)]
    for i in range(n-1): faces.append((i,n+i,n+i+1,i+1))
    mesh=bpy.data.meshes.new(name+" mesh")
    mesh.from_pydata(verts,[],faces); mesh.materials.append(material); mesh.update()
    ob=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(ob)
    return ob


def armillary(p,x,y,z,scale=.20):
    """Small brass celestial instrument for libraries and observatories."""
    sphere("armillary central globe",(x,y,z),(scale*.42,scale*.42,scale*.42),p["glass"],16,10)
    for rot in ((math.pi/2,0,0),(0,0,0),(.62,0,.62)):
        torus("brass armillary orbit",(x,y,z),scale,scale*.035,p["trim"],rot)
    cylinder("armillary axis",(x,y,z),(scale*.03),scale*2.25,p["trim"],10)
    cylinder("armillary pedestal",(x,y,z-scale*1.35),scale*.28,scale*.40,p["trim"],16)


def torus(name, loc, major, minor, material, rotation=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=20, minor_segments=6, location=loc)
    ob = bpy.context.object
    ob.name = name
    if rotation:
        ob.rotation_euler = rotation
    ob.data.materials.append(material)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def arch_points(cx, y, base, width, height, n=10):
    r = width/2
    pts = [(cx-r,y,base),(cx+r,y,base),(cx+r,y,base+height-r)]
    for i in range(1,n+1):
        t = math.pi*i/n
        pts.append((cx+r*math.cos(t),y,base+height-r+r*math.sin(t)))
    return pts


def arch_frame(name, cx, y, base, width, height, thick, material):
    r = width/2
    beam(name+" left", (cx-r,y,base), (cx-r,y,base+height-r), thick, thick, material, thick*.22)
    beam(name+" right", (cx+r,y,base), (cx+r,y,base+height-r), thick, thick, material, thick*.22)
    segs=12
    for i in range(segs):
        t0,t1=math.pi*i/segs,math.pi*(i+1)/segs
        z0=base+height-r+r*math.sin(t0); z1=base+height-r+r*math.sin(t1)
        x0=cx+r*math.cos(t0); x1=cx+r*math.cos(t1)
        beam(name+" arch", (x0,y,z0),(x1,y,z1), thick, thick, material, thick*.18)


def make_book(x, y, z, width, height, depth, spine, trim, name="book", lying=False):
    if lying:
        cube(name+" pages",(x,y,z+depth*.35),(width,depth*.6,height*.88),spine,.012)
        cube(name+" cover",(x,y-depth*.18,z+depth*.35),(width+.025,depth*.2,height+.035),trim,.014)
        cube(name+" gilded edge",(x+width*.36,y-depth*.18,z+depth*.35),(width*.05,depth*.205,height*.84),spine,.004)
    else:
        cube(name+" block",(x,y,z+height/2),(width*.80,depth,height*.91),spine,.012)
        cube(name+" binding",(x-width*.1,y-depth*.02,z+height/2),(width*.24,depth*1.08,height),trim,.008)
        for frac in (.18,.82):
            cube(name+" gilt line",(x-width*.1,y-depth*.025,z+height*frac),(width*.18,depth*1.1,.012),spine,.003)


def bookcase(m, cfg, palette, x=-1.62):
    y=1.23; z0=.25; w=1.02 if cfg["name"]=="Owl" else .90; h=2.45; d=.30
    cube("bookcase shadow",(x,y,z0+h/2),(w,d,h),palette["wood"],.025)
    shelf_z=(.4,1.0,1.6,2.2,2.7)
    for z in shelf_z:
        cube("bookcase shelf",(x,y-.10,z),(w+.10,.40,.07),palette["trim"],.018)
    for side in (-1,1):
        cube("bookcase stile",(x+side*w*.47,y-.10,z0+h/2),(.06,.38,h),palette["trim"],.014)
    colors=[palette["accent"],palette["glass"],palette["trim"],palette["textile"]]
    rows=(.44,1.04,1.64,2.24,2.74)
    for row,z in enumerate(rows):
        xx=x-w*.36
        for i in range(9):
            bw=.055+(i%3)*.012; bh=.27+((i*7+row*3)%5)*.052
            if xx+bw>x+w*.41: break
            make_book(xx+bw/2,y-.22,z,bw,bh,.22,colors[(i+row)%4],palette["trim"],"archive volume")
            xx += bw+.018
        if cfg["name"]=="Owl":
            cylinder("brass bookend",(x-w*.39,y-.20,z+.07),.025,.17,palette["trim"],10)


def chair(p):
    x,y=-.64,.34
    cube("chair upholstered seat",(x,y,.49),(.70,.66,.15),p["seat"],.08)
    cube("chair seat apron",(x,y,.40),(.64,.58,.12),p["wood"],.035)
    for dx in (-.27,.27):
        for dy in (-.22,.22):
            beam("chair turned leg",(x+dx,y+dy,.05),(x+dx*.92,y+dy*.92,.42),.055,.055,p["trim"],.012)
    cube("chair back cushion",(x,y+.31,.89),(.52,.13,.62),p["seat"],.13)
    cube("chair carved crest",(x,y+.33,1.25),(.78,.15,.10),p["trim"],.05)
    cube("chair lower back rail",(x,y+.33,.59),(.72,.12,.075),p["wood"],.025)
    for dx in (-.31,.31):
        beam("chair back upright",(x+dx,y+.32,.55),(x+dx,y+.32,1.30),.055,.08,p["wood"],.014)
    for dx in (-.17,0,.17):
        beam("chair carved back slat",(x+dx,y+.30,.64),(x+dx,y+.30,1.15),.028,.045,p["trim" if dx==0 else "wood"],.008)
    for dx in (-.17,0,.17):
        for zz in (.76,1.02): sphere("chair brass tuft",(x+dx,y+.235,zz),(.018,.012,.018),p["trim"],8,6)
    if p["check"]:
        # A small, real woven check pattern, kept entirely on the chair back.
        for row in range(6):
            for col in range(6):
                cube("woven chair check",(x-.24+col*.096,y+.212,.61+row*.10),(.045,.015,.045),p["check"][(row+col)%2],.004)


def desk(p):
    # Exact R1 set dimensions and clear central device landing region.
    cube("desk satin top",(.025,-.715,.72),(3.85,.85,.12),p["desk"],.035)
    cube("desk front apron",(.025,-1.075,.665),(3.78,.11,.20),p["wood"],.025)
    for x in (-1.72,1.72):
        for y in (-1.02,-.39):
            cube("desk paneled leg",(x,y,.355),(.17,.16,.71),p["wood"],.025)
            cube("desk foot brass shoe",(x,y,.055),(.18,.17,.08),p["trim"],.018)
    for x in (-1.38,1.38):
        cube("desk drawer",(x,-1.02,.64),(.49,.10,.12),p["desk"],.02)
        cylinder("drawer pull",(x,-1.083,.64),.025,.025,p["trim"],12,rotation=(math.pi/2,0,0))
    # Fine metallic edge inlay and apron corner medallions.
    cube("desk edge inlay",(.025,-1.148,.79),(3.76,.015,.025),p["trim"],.005)
    for x in (-1.75,1.75): sphere("apron rosette",(x,-1.139,.67),(.055,.018,.055),p["trim"],12,8)


def lamp(p, x=-1.47, y=-.67):
    cylinder("lamp foot",(x,y,.8025),.12,.045,p["trim"],24)
    cylinder("lamp stem",(x,y,.94),.025,.25,p["metal"],12)
    beam("lamp arm",(x,y,1.10),(x+.13,y,1.20),.025,.025,p["metal"],.006)
    cylinder("lamp shade",(x+.14,y,1.22),.15,.18,p["trim"],24,.075)
    cylinder("lamp underside",(x+.14,y,1.115),.077,.018,p["glow"],20)


def cup(p, x=1.48, y=-.66):
    cylinder("stoneware tea cup",(x,y,.865),.10,.16,p["cup"],24,.074)
    torus("cup handle",(x+.105,y,.88),.068,.018,p["cup"],(math.pi/2,0,0))
    cylinder("tea surface",(x,y,.949),.075,.008,p["tea"],24)
    cylinder("saucer",(x,y,.79),.145,.025,p["trim"],24,.135)


def potted_plant(p, x=1.58, y=-.65, height=.65):
    cylinder("terracotta planter",(x,y,.88),.15,.20,p["pot"],20,.11)
    cylinder("planter lip",(x,y,.98),.16,.035,p["trim"],20,.16)
    beam("plant stem",(x,y,1.0),(x,y,1.0+height*.65),.025,.025,p["leafstem"],.006)
    for i in range(7):
        ang=i*2.399
        z=1.08+height*(.13+(i%3)*.14)
        dx,dy=math.cos(ang)*(.12+(i%2)*.05),math.sin(ang)*.08
        leaf_mesh("waxed leaf",(x+dx,y+dy,z),(.13,.035,.09),p["leaf"],ang)


def vines(p, x, y, z, span=1.0):
    # Layered leaves climb one side of a frame or shelf; all leaves are geometry.
    beam("vine stem",(x,y,z-.55),(x+span*.20,y,z+.55),.022,.022,p["leafstem"],.004)
    for i in range(9):
        t=i/8; side=-1 if i%2 else 1
        xx=x+span*.20*t+side*(.08+(i%3)*.035)
        zz=z-.50+t*1.0
        leaf_mesh("vine leaf",(xx,y-.015,zz),(.10,.028,.075),p["leaf"],side*.5)


def wall_and_floor(p):
    cube("room floor",(0,.24,-.12),(4.65,3.60,.20),p["floor"],.01)
    cube("rear plaster wall",(0,1.58,1.69),(4.65,.18,3.38),p["wall"],.02)
    cube("left return wall",(-2.28,.38,1.67),(.18,2.45,3.34),p["wall"],.02)
    cube("right return wall",(2.28,.38,1.67),(.18,2.45,3.34),p["wall"],.02)
    cube("baseboard rear",(0,1.45,.15),(4.50,.10,.20),p["trim"],.02)
    cube("crown molding lower",(0,1.40,3.16),(4.58,.20,.08),p["trim"],.025)
    cube("crown molding cove",(0,1.42,3.26),(4.58,.16,.10),p["wood"],.02)
    for side in (-1,1):
        cube("side wall pilaster",(side*2.17,.36,1.66),(.08,2.2,3.15),p["trim"],.018)
    for i in range(10):
        x=-2.12+i*.47
        cube("wall wainscot stile",(x,1.475,.55),(.035,.05,.65),p["wood"],.008)
    cube("wainscot rail",(0,1.47,.89),(4.48,.06,.07),p["trim"],.015)


def landscape(p, kind, cx=.35, base=1.12, width=1.92, height=1.55, y=1.32):
    # A layered, sculpted view beyond the glazing; silhouettes have depth and
    # never use a camera-facing image plane.
    sky=p["sky"]
    cube("window deep reveal",(cx,y,base+height*.48),(width,.10,height),p["glass"],.025)
    cube("window sky well",(cx,y-.065,base+height*.56),(width-.18,.035,height-.18),sky,.01)
    if kind=="night":
        moonmat=p.get("moon",p["glow"])
        mx,mz=cx-width*.27,base+height*.78
        sphere("moon behind violet glass",(mx,y-.18,mz),(.17,.035,.17),moonmat,28,16)
        torus("moon halo in the haze",(mx,y-.205,mz),.23,.009,p["ridge"],(math.pi/2,0,0))
        # Three depth layers of firs frame a small distant town. Varied tiers
        # and warm windows break up the old repeated cone row.
        for layer in range(3):
            for i in range(8):
                x=cx-width*.44+i*width*.125+(layer%2)*.035
                h=.26+((i*7+layer*3)%5)*.06
                yy=y-.13-layer*.085
                cylinder("night garden fir trunk",(x,yy,base+.13+h*.39),.018,h*.78,p["wood"],8)
                for tier in range(3):
                    tz=base+.18+h*.30+tier*h*.20
                    rr=.12-tier*.022+(i%2)*.012
                    cylinder("night fir swept bough",(x,yy-.018,tz),rr,h*.30,p["tree" if layer<2 else "ridge"],10,.012)
                if (i+layer)%3==0:
                    sphere("distant village window",(x,yy-.055,base+.21),(.020,.012,.027),p["glow"],8,6)
        for i in range(8):
            x=cx-width*.40+i*width*.11
            z=base+height*(.52+((i*7)%4)*.09)
            sphere("violet star through glass",(x,y-.16,z),(.014,.010,.014),p.get("moon",p["glow"]),8,6)
        for i in range(4):
            x=cx-width*.34+i*width*.21
            z=base+.18+(i%2)*.045
            cube("moonlit roof silhouette",(x,y-.17,z+.075),(.20,.06,.15),p["wood"],.01)
            beam("village roof pitch",(x-.12,y-.20,z+.12),(x,y-.20,z+.23),.055,.05,p["ridge"],.006)
            beam("village roof pitch",(x,y-.20,z+.23),(x+.12,y-.20,z+.12),.055,.05,p["ridge"],.006)
    elif kind in ("mountain","sunset"):
        if kind=="sunset":
            sphere("setting sun",(cx+.40,y-.10,base+height*.72),(.24,.035,.24),p["sun"],24,14)
        ridge_colors=[p["ridgefar"],p["ridge"],p["tree"]]
        profiles=([.38,.62,.28,.86,.40,.70,.32,.78,.25,.55,.35],
                  [.17,.35,.22,.53,.18,.42,.20,.52,.18,.34,.14],
                  [.10,.18,.12,.25,.11,.20,.12,.27,.10,.18,.09])
        for idx,profile in enumerate(profiles):
            scale=height*(.60 if kind=="mountain" else .40)
            profile=[min(height*.70, v*scale) for v in profile]
            silhouette_ridge("sculpted alpine ridge",cx,y-.09-idx*.075,base+.04,
                             width*(1.02+idx*.08),profile,.12,ridge_colors[idx])
        if kind=="mountain":
            # Faceted snowfields follow the individual peaks, with a pine
            # foothill band and a distant lakeside settlement for scale.
            peaks=((-width*.31,.38),(-width*.12,.62),(width*.10,.49),(width*.31,.70))
            for dx,peak in peaks:
                px=cx+dx; pz=base+peak
                # Three beveled triangular snow facets sit on the ridge face.
                for side in (-1,1):
                    beam("alpine snow cornice",(px,y-.31,pz-.15),(px+side*.11,y-.32,pz-.035),.055,.025,p["snow"],.008)
                sphere("snow in summit saddle",(px,y-.30,pz-.025),(.075,.025,.045),p["snow"],12,7)
            for i in range(9):
                x=cx-width*.44+i*width*.11
                h=.14+((i*11)%4)*.05
                cylinder("alpine foothill fir",(x,y-.35,base+.10+h*.50),.10,h,p["tree"],8,.008)
            # Tiny warm windows imply a mountain village across the valley.
            for i in range(6):
                x=cx-width*.35+i*width*.14
                z=base+.17+(i%3)*.035
                cube("alpine village chalet",(x,y-.40,z+.085),(.12,.07,.17),p["wood"],.012)
                beam("chalet roof left",(x-.08,y-.44,z+.17),(x,y-.44,z+.25),.07,.06,p["trim"],.008)
                beam("chalet roof right",(x,y-.44,z+.25),(x+.08,y-.44,z+.17),.07,.06,p["trim"],.008)
                for side in (-1,1): cube("chalet window glow",(x+side*.03,y-.48,z+.085),(.022,.012,.035),p["glow"],.002)
        else:
            for i in range(8):
                x=cx-width*.42+i*width*.12
                tall=.40+((i*5)%4)*.085
                z=base+.48
                cylinder("sunset skyline tower",(x,y-.33,z+tall*.50),.07,tall,p["wood"],8,.04)
                for row in range(4):
                    cube("sunset tower lantern window",(x,y-.375,z+.055+row*(tall-.10)/4),(.045,.012,.032),p["glow"],.004)
            # A roofline and layered balcony lights cut across the far skyline.
            for i in range(7):
                x=cx-width*.40+i*width*.13
                z=base+.77+(i%3)*.045
                cube("sunset parapet cap",(x,y-.39,z),(.23,.08,.035),p["trim"],.008)
                sphere("sunset street lantern",(x,y-.43,base+.28),(.025,.02,.025),p["glow"],8,6)
    elif kind=="river":
        for z, color, dep in ((base+.26,p["bank"],.13),(base+.43,p["water"],.11),(base+.55,p["waterhi"],.05)):
            cube("river depth band",(cx,y-.15,z),(width-.16,.045,dep),color,.04)
        for i in range(7):
            x=cx-width*.38+i*width*.12
            cube("water glint",(x,y-.21,base+.48+(i%3)*.045),(.16,.015,.012),p["glow"],.004)
        for side in (-1,1):
            tx=cx+side*width*.4
            cylinder("riverbank trunk",(tx,y-.20,base+.51),.055,.70,p["wood"],10)
            for dx,dz in ((-.16,.86),(0,1.01),(.16,.87)):
                sphere("riverbank willow crown",(tx+dx,y-.24,base+dz),(.22,.14,.28),p["tree"],14,9)
            for i in range(4):
                x=cx-width*.33+i*width*.22
                sphere("river lantern boat",(x,y-.24,base+.62+(i%2)*.06),(.13,.045,.035),p["wood"],12,8)
                sphere("boat cabin light",(x,y-.29,base+.67+(i%2)*.06),(.025,.012,.022),p["glow"],8,6)
    elif kind=="forest":
        # A rustic woodland vista with a layered ridge, dense mature trees and
        # fine amber glints between the trunks.
        for layer in range(3):
            for i in range(9):
                x=cx-width*.46+i*width*.115+(layer%2)*.025
                h=.39+((i*11+layer*3)%6)*.055
                yy=y-.12-layer*.085
                cylinder("woodland tree trunk",(x,yy,base+.16+h*.36),.025,h*.72,p["wood"],10)
                for tier in range(3):
                    z=base+.24+h*.26+tier*h*.18
                    r=.16-tier*.026
                    cylinder("layered woodland bough",(x,yy-.018,z),r,h*.28,p["tree" if (i+layer)%3 else "leaf"],10,.012)
                if i%3==layer%3:
                    sphere("amber forest glimmer",(x,yy-.05,base+.23),(.018,.012,.023),p["glow"],8,6)
        for i in range(6):
            x=cx-width*.38+i*width*.15
            sphere("forest canopy highlight",(x,y-.33,base+.57+(i%2)*.09),(.11,.055,.13),p["leaf"],12,8)
    elif kind=="library":
        cube("temple library shadow",(cx,y-.11,base+height*.52),(width-.16,.08,height-.16),p["wood"],.02)
        colors=(p["accent"],p["glass"],p["trim"],p["textile"],p["book"])
        for row in range(4):
            z=base+.22+row*(height-.42)/4
            cube("carved library shelf",(cx,y-.22,z),(width-.04,.18,.065),p["trim"],.018)
            x=cx-width*.43; index=0
            while x<cx+width*.42:
                bw=.075+(index%3)*.018; bh=.24+((index*5+row*3)%4)*.07
                make_book(x+bw*.50,y-.30,z+.035,bw,bh,.14,colors[(index+row)%len(colors)],p["trim"],"temple archive folio")
                x+=bw+.025; index+=1
    elif kind=="city":
        for i in range(8):
            x=cx-width*.43+i*width*.12; h=.38+((i*13)%5)*.11; z=base+.48
            cube("distant city block",(x,y-.16,z+h*.5),(.19,.09,h),p["ridge" if i%2 else "ridgefar"],.012)
            for row in range(1,5):
                if row*.08<h-.02:
                    for col in (-1,1):
                        cube("city window glimmer",(x+col*.045,y-.215,z+.04+row*.08),(.025,.012,.028),p["sun"] if (i+row)%4==0 else p["glow"],.002)
        for i in range(5):
            x=cx-width*.34+i*width*.17
            cube("city skyline parapet",(x,y-.24,base+.47),(.22,.08,.10),p["wood"],.012)
        # A nearer avenue gives the urban view depth; the angled roofline and
        # tiny lamps read behind the actor without becoming a flat skyline.
        for i in range(4):
            x=cx-width*.32+i*width*.21
            h=.42+((i*7)%3)*.12
            z=base+.56
            cube("near skyline tower",(x,y-.31,z+h*.50),(.24,.10,h),p["ridgefar"],.016)
            for row in range(3):
                cube("near tower lit window",(x,y-.37,z+.06+row*.12),(.075,.012,.045),p["glow" if i%2 else "sun"],.003)
        cube("city bridge deck",(cx,y-.32,base+.60),(width*.92,.12,.065),p["wood"],.018)
        for i in range(7):
            x=cx-width*.42+i*width*.14
            beam("city bridge baluster",(x,y-.34,base+.62),(x,y-.34,base+.76),.024,.024,p["trim"],.005)
    else:
        # Glasshouse/courtyard view: layered hedges, flowering trees, and a
        # low garden wall, with leaf clusters modeled as separate facets.
        for band in range(2):
            yy=y-.15-band*.10; zz=base+.24+band*.16
            for i in range(7):
                x=cx-width*.43+i*width*.14
                radius=.105+(i%3)*.018
                sphere("clipped garden hedge",(x,yy,zz), (radius,.12,radius*.78),p["tree" if (i+band)%2 else "leaf"],12,8)
        for i in range(7):
            x=cx-width*.43+i*width*.14
            h=.40+((i*17)%5)*.07
            cylinder("garden tree trunk",(x,y-.22,base+.20+h*.45),.025,h*.9,p["wood"],10)
            for side in (-1,1):
                sphere("garden flowering crown",(x+side*.08,y-.26,base+.55+h*.24),(.18,.11,.23),p["tree" if i%2 else "leaf"],14,9)
            for j in range(4):
                sphere("garden blossom",(x+(j-1.5)*.075,y-.35,base+.54+h*.27+(j%2)*.06),(.025,.018,.026),p["flower"],10,6)
        # A small pergola and stone path furnish the garden depth beneath the
        # glazing. These stay well below eye level.
        cube("courtyard garden wall",(cx,y-.38,base+.22),(width*.98,.12,.10),p["trim"],.018)
        for i in range(6):
            x=cx-width*.38+i*width*.15
            cube("courtyard wall inset",(x,y-.45,base+.22),(.14,.02,.055),p["wood"],.008)
            sphere("courtyard path lamp",(x,y-.39,base+.35),(.035,.03,.055),p["glow"],10,7)
    # Deep jambs, mullions, glazing beads and a projecting sill make the
    # aperture read as a crafted architectural opening from oblique angles.
    arch = p["arch"]
    if arch:
        arch_frame("window carved arch",cx,y-.23,base,width,height,.105,p["trim"])
        arch_frame("window inner bead",cx,y-.31,base+.045,width-.12,height-.09,.025,p["wood"])
    else:
        for x in (cx-width/2,cx+width/2): cube("window jamb",(x,y-.23,base+height/2),(.10,.18,height+.10),p["trim"],.02)
        cube("window head",(cx,y-.23,base+height),(width+.15,.18,.10),p["trim"],.02)
        for x in (cx-width/2-.065,cx+width/2+.065):
            cube("window outer pilaster",(x,y-.18,base+height*.50),(.075,.12,height+.18),p["wood"],.018)
            for z in (base+.12,base+height-.12):
                sphere("window brass rosette",(x,y-.27,z),(.045,.025,.045),p["trim"],12,8)
        cube("window inner head bead",(cx,y-.32,base+height-.075),(width-.02,.055,.045),p["wood"],.012)
    vertical_dividers=(cx,) if p.get("square_window") else (cx-width*.25,cx,cx+width*.25)
    horizontal_dividers=(base+height*.50,) if p.get("square_window") else (base+height*.33,base+height*.66)
    for x in vertical_dividers:
        cube("window mullion",(x,y-.28,base+height*.50),(.045,.14,height*.88),p["trim"],.012)
    for z in horizontal_dividers:
        cube("square pane rail",(cx,y-.29,z),(width*.94,.14,.045),p["trim"],.012)
    cube("deep stone sill",(cx,y-.36,base-.045),(width+.30,.54,.15),p["trim"],.025)
    cube("sill shadow",(cx,y-.21,base+.02),(width+.07,.28,.05),p["wood"],.015)
    cube("sill brass inlay",(cx,y-.635,base+.005),(width+.10,.018,.022),p["metal"],.005)
    for dx in (-width*.43,width*.43):
        cube("sill corbel",(cx+dx,y-.18,base-.14),(.12,.24,.14),p["wood"],.018)


def framed_art(p, x, z, kind="rosette", scale=1.0):
    y=1.33; w=.50*scale; h=.62*scale
    cube("gallery picture backing",(x,y,z),(w,.08,h),p["wood"],.018)
    cube("gallery mat",(x,y-.055,z),(w-.08,.025,h-.08),p["trim"],.01)
    cube("gallery inset",(x,y-.075,z),(w-.14,.012,h-.14),p["wall"],.005)
    if kind in ("rosette","flowers"):
        for i in range(8):
            a=i*math.tau/8
            sphere("inset floral relief",(x+math.cos(a)*.105*scale,y-.09,z+math.sin(a)*.105*scale),(.052*scale,.018,.078*scale),p["accent" if i%2 else "trim"],12,8)
        sphere("inset flower center",(x,y-.10,z),(.065*scale,.02,.065*scale),p["sun"],12,8)
    elif kind=="mountain":
        for i in range(3):
            sphere("mountain miniature",(x+(i-1)*.10*scale,y-.10,z-.03*scale),(.18*scale,.015,.12*scale),p["ridgefar" if i==0 else "ridge"],10,6)
    else:
        cube("abstract inset relief",(x,y-.10,z),(.22*scale,.018,.24*scale),p["accent"],.035)
        cube("relief vertical glint",(x,y-.115,z),(.025*scale,.01,.20*scale),p["trim"],.005)


def add_motif(p, kind, anchor=-1.10):
    if kind=="media-grid":
        # Architecture only: the parent supplies all live media content.
        cx=.64; y=1.29; z0=1.22; cellw=.47; cellh=.42; gap=.065
        for row in range(3):
            for col in range(3):
                x=cx+(col-1)*(cellw+gap); z=z0+row*(cellh+gap)
                cube("media wall recessed well",(x,y,z),(cellw,.07,cellh),p["glass"],.018)
                cube("media wall blank inset",(x,y-.05,z),(cellw-.055,.025,cellh-.055),p["panel"],.008)
                for dx in (-1,1):
                    cube("media grid brass upright",(x+dx*cellw*.48,y-.08,z),(.022,.035,cellh+.02),p["trim"],.006)
        cube("media grid header",(cx,y-.09,3.06),(1.65,.06,.12),p["trim"],.025)
        return
    if kind=="keys":
        # Owl's rack sits in the clear band over the monitor, like the R1
        # reference. Its keys hang at slightly different lengths and each bow
        # has a small clover-like detail rather than a repeated plain ring.
        rail_z=2.38 if p.get("owl_keys_high") else 1.82
        rack_z=2.28 if p.get("owl_keys_high") else 1.53
        rack_h=.50 if p.get("owl_keys_high") else .63
        rack_w=1.30 if p.get("owl_keys_high") else 1.55
        cube("key keeper velvet inset",(anchor,1.40,rack_z),(rack_w,.09,rack_h),p["accent"],.035)
        for side in (-1,1):
            cube("key keeper niche stile",(anchor+side*(rack_w*.51),1.32,rack_z),(.055,.16,rack_h+.09),p["trim"],.018)
        cube("key keeper niche cap",(anchor,1.32,rail_z),(rack_w+.10,.16,.06),p["trim"],.02)
        for i in range(5):
            x=anchor-.42+i*.21; z=rack_z+.09+(i%2)*.035
            torus("antique key bow",(x,1.29,z),.058,.016,p["trim"],(math.pi/2,0,0))
            for side in (-1,1):
                sphere("key clover detail",(x+side*.025,1.274,z+.035),(.020,.010,.023),p["trim"],10,6)
            end=z-.19-(i%3)*.035
            beam("antique key shaft",(x,1.28,z-.05),(x,1.28,end),.022,.025,p["trim"],.005)
            beam("key bit",(x,1.28,end+.045),(x+.06,1.28,end+.045),.022,.025,p["trim"],.004)
            beam("key hanging link",(x,1.28,rail_z-.015),(x,1.28,z+.055),.012,.014,p["trim"],.003)
        cube("key display rail",(anchor,1.29,rail_z-.01),(rack_w-.10,.08,.06),p["wood"],.025)
        for x in (anchor-rack_w*.40,anchor+rack_w*.40):
            cylinder("key rack brass rosette",(x,1.24,rail_z-.01),.055,.04,p["trim"],16,rotation=(math.pi/2,0,0))
        return
    if kind in ("rosette","flowers"):
        framed_art(p,anchor,2.18,kind,1.15)
        framed_art(p,-anchor,2.05,kind,.70)
    elif kind=="sunset":
        pass # Sunset skyline is sculpted inside the deep principal window.
    elif kind in ("book","review"):
        framed_art(p,anchor,2.15,"abstract",1.2)
        cube("decorative textless plaque",(anchor,1.28,2.15),(.24,.025,.32),p["accent"],.03)
        for i in range(4): cube("plaque etched line",(anchor,1.255,2.24-i*.055),(.15,.01,.012),p["trim"],.003)
    elif kind=="leaves":
        vines(p,anchor,1.22,2.10,1.2); vines(p,-anchor,1.22,2.15,-.9)
    elif kind=="ripples":
        for i in range(5): torus("river ripple wall relief",(-.05,1.33,1.64+i*.1),.25+i*.11,.012,p["waterhi"],(math.pi/2,0,0))
    elif kind=="mountain":
        framed_art(p,anchor,2.15,"mountain",1.15)
    elif kind=="sketches":
        for i in range(4):
            framed_art(p,anchor+(i%2)*.73,1.80+(i//2)*.66,"abstract",.78)
            for j in range(3):
                beam("pencil sketch strokes",(anchor-.15+(i%2)*.73+j*.10,1.22,1.69+(i//2)*.66),(anchor-.08+(i%2)*.73+j*.10,1.22,1.72+(i//2)*.66),.009,.009,p["trim"],.002)
    elif kind=="constellation":
        pts=[(anchor-.60,2.45),(anchor-.25,2.68),(anchor+.1,2.48),(anchor+.44,2.7),(anchor+.78,2.52),(anchor+1.12,2.73)]
        for x,z in pts: sphere("constellation pin",(x,1.35,z),(.035,.025,.035),p["glow"],10,6)
        for a,b in zip(pts,pts[1:]): beam("constellation filament",(a[0],1.35,a[1]),(b[0],1.35,b[1]),.009,.009,p["trim"],.002)
    elif kind=="pixel-gallery":
        colors=[p["accent"],p["trim"],p["leaf"],p["glass"]]
        for row in range(4):
            for col in range(7):
                x=anchor-.42+col*.14; z=1.36+row*.14
                cube("pixel art relief tile",(x,1.32,z),(.115,.045,.115),colors[(row*3+col)%4],.009)


def background_dressing(p,key,cx,base,width,height):
    """Visible room-specific architecture and silhouettes behind the actor."""
    if key in ("owl","bear","eagle","wolf","bat"):
        armillary(p,1.34,1.02,1.98,.15)
        cylinder("celestial instrument column",(1.34,1.02,1.70),.030,.36,p["trim"],12)
    if key in ("cat","leopard"):
        # Amber library sconces and a slim urban window bay.
        for x in (cx-width*.50-.13,cx+width*.50+.13):
            cube("city bay pilaster",(x,1.12,base+height*.50),(.10,.16,height+.10),p["wood"],.025)
            sphere("city bay amber lantern",(x,1.00,base+height*.78),(.075,.055,.12),p["glow"],14,9)
    if key in ("frog","panda","fox","beetle","cat","bear"):
        vines(p,cx-width*.50+.06,1.03,base+height*.63,.62)
        vines(p,cx+width*.50-.08,1.06,base+height*.57,-.55)
    if key=="eagle":
        # A narrow carved balcony suggests the proposal overlook without
        # crossing the actor silhouette.
        cube("alpine balcony rail",(cx,1.04,base+.20),(width*.95,.11,.09),p["trim"],.025)
        for i in range(7):
            x=cx-width*.40+i*width*.13
            beam("balcony turned baluster",(x,1.04,base+.21),(x,1.04,base+.48),.035,.035,p["trim"],.008)
    if key=="wolf":
        # Rustic cross beams and pegged joints frame the cold mountain view.
        for x in (cx-width*.50-.17,cx+width*.50+.17):
            cube("wolf timber window post",(x,1.08,base+height*.50),(.12,.20,height+.20),p["wood"],.025)
        for x in (cx-width*.50-.17,cx+width*.50+.17):
            sphere("wolf timber peg",(x,.965,base+height*.76),(.035,.02,.035),p["trim"],10,6)
    if key=="ganesha":
        # Carved library pilasters with lotus-like capital medallions.
        for x in (cx-width*.50-.18,cx+width*.50+.18):
            cube("carved library pilaster",(x,1.17,base+height*.50),(.14,.22,height+.20),p["wood"],.025)
            torus("lotus capital ring",(x,1.035,base+height-.12),.085,.018,p["trim"],(math.pi/2,0,0))
    if key=="bat":
        for i in range(7):
            x=-1.90+i*.32; z=2.78+(.08 if i%2 else 0)
            sphere("observatory star pin",(x,1.25,z),(.018,.014,.018),p["glow"],8,6)


def props(p, items):
    if "books" in items:
        make_book(-1.48,-.66,.79,.26,.34,.20,p["book"],p["trim"],"leather folio")
        make_book(-1.66,-.64,.79,.22,.26,.18,p["accent"],p["book"],"field journal")
    if "papers" in items:
        for i in range(3):
            cube("loose paper stack",(-1.42+i*.025,-.70,.79+i*.018),(.34,.24,.015),p["paper"],.004,rot=(i-1)*.035)
            for j in range(3):
                cube("paper ruling",(-1.42+i*.025,-.65+j*.05,.801+i*.018),(.20,.006,.003),p["ink"],.001)
        cylinder("paperweight",(-1.72,-.52,.81),.045,.06,p["trim"],16)
    if "cup" in items: cup(p)
    if "plant" in items: potted_plant(p)
    if "lamp" in items: lamp(p)
    if "vines" in items:
        vines(p,-1.95,1.23,2.25,1.0)
        potted_plant(p,-1.88,-.67,.50)
    if "keys" in items:
        for i in range(3):
            torus("desk key ring",(1.42+i*.14,-.69,.86),.065,.013,p["trim"],(math.pi/2,0,0))
    if "stars" in items:
        for i in range(12):
            x=-1.85+(i*37%39)*.095; z=1.9+(i*17%12)*.085
            sphere("small observatory star",(x,1.30,z),(.025,.012,.025),p["glow"],8,6)


def wall_sconce(p, x=-.62, z=2.44):
    """Amber glass wall lamp model; intentionally contains no light object."""
    y=1.24
    cube("sconce backplate",(x,y,z),(.28,.08,.36),p["wood"],.045)
    cylinder("sconce brass collar",(x,y-.08,z-.02),.09,.10,p["trim"],20,rotation=(math.pi/2,0,0))
    sphere("amber glass sconce",(x,y-.21,z-.11),(.13,.11,.20),p["glow"],20,12)
    for side in (-1,1):
        beam("sconce brass cage",(x+side*.11,y-.25,z-.27),(x+side*.11,y-.25,z+.06),.018,.018,p["trim"],.004)
    cylinder("sconce crown",(x,y-.20,z+.08),.13,.07,p["trim"],20,.05)


def stylized_shell(p):
    # Corner trim, floor runners, and ceiling ribs give the room real depth at
    # all review angles instead of a flat camera-facing illustration.
    for x in (-2.05,2.05):
        beam("rear corner reed",(x,1.43,.16),(x,1.43,3.13),.09,.08,p["trim"],.02)
        sphere("corner carved cap",(x,1.38,3.09),(.10,.07,.10),p["accent"],12,8)
    for i in range(7):
        x=-1.8+i*.6
        cube("floor parquet plank",(x,-.05,-.012),(.55,2.95,.025),p["floor2"],.006)
    # The fluting belongs on the side walls. The RC7 panels stood across
    # the lens and hid half the shelving. Keep open sightlines to the wings.
    for sign in (-1,1):
        for depth in (-.56,-.21,.14,.49,.84,1.19):
            cube("side-wall vertical fluting",(sign*2.102,depth,1.68),(.042,.078,3.0),p["wood"],.012)


def palette(cfg, key):
    wall=cfg["wall"]; floor=cfg["floor"]; wood=cfg["wood"]; trim=cfg["trim"]; accent=cfg["accent"]
    p={}
    for name, color, rough, metal, emi in [
        ("wall",wall,.88,0,0),("floor",floor,.65,0,0),("floor2",tuple(min(1,c*1.17) for c in floor),.64,0,0),
        ("wood",wood,.34,0,0),("trim",trim,.30,.48,0),("accent",accent,.38,.14,0),
        ("textile",cfg["textile"],.80,0,0),("seat",tuple(min(1,c*1.16) for c in cfg["textile"]),.83,0,0),
        ("glass",cfg["glass"],.25,.15,0),("sky",tuple(min(1,c*1.30) for c in cfg["glass"]),.50,0,0),
        ("sun",(.97,.58,.20),.30,.05,.25),("glow",(.92,.61,.27),.25,.12,.45),
        ("metal",(.66,.46,.22),.24,.78,0),("desk",tuple(min(1,c*1.25) for c in wood),.28,.10,0),
        ("cup",(.73,.75,.70),.23,0,0),("tea",(.24,.105,.045),.30,0,0),("pot",(.53,.20,.12),.70,0,0),
        ("leaf",(.18,.45,.23),.68,0,0),("leafstem",(.11,.26,.15),.57,0,0),("flower",(.91,.52,.70),.48,0,0),
        ("book",(.22,.16,.20),.58,0,0),("paper",(.77,.70,.54),.85,0,0),("ink",(.18,.20,.23),.75,0,0),
        ("panel",(.035,.045,.11),.42,.16,0),("ridgefar",(.16,.24,.31),.76,0,0),("ridge",(.24,.32,.35),.68,0,0),
        ("tree",(.11,.24,.16),.83,0,0),("water",(.07,.30,.43),.25,.15,0),("waterhi",(.28,.70,.76),.26,.18,.06),
        ("bank",(.28,.39,.27),.76,0,0),("snow",(.78,.84,.93),.66,0,0),
    ]:
        p[name]=mat(f"{key} / {name}",color,rough,metal,emi)
    p["arch"]=cfg["arch"]
    p["check"]=[p["wood"],p["trim"]] if key=="otter" else None
    return p


def create_room(key,cfg):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p=palette(cfg,key)
    if key=="owl":
        p["arch"]=False  # the R1 reference uses a square-paned violet window
        p["square_window"]=True
        p["tree"]=mat("owl / moonlit evergreen",(.055,.045,.16),.78)
        p["leaf"]=mat("owl / violet foliage",(.18,.10,.34),.58)
        p["ridge"]=mat("owl / distant purple garden",(.12,.08,.27),.72)
        p["ridgefar"]=mat("owl / moonlit blue haze",(.08,.10,.25),.75)
        p["moon"]=mat("owl / lavender moon",(.70,.68,1.0),.22,.05,.65)
    sky_tones={
        "bat":(.08,.055,.19),"bear":(.18,.27,.28),"beetle":(.18,.32,.17),"owl":(.14,.09,.30),
        "cat":(.13,.22,.31),"eagle":(.23,.42,.66),"fox":(.26,.17,.32),
        "frog":(.52,.69,.42),"ganesha":(.35,.18,.19),"leopard":(.045,.11,.12),
        "lion":(.62,.26,.14),"otter":(.18,.36,.42),"panda":(.49,.65,.43),
        "tiger":(.34,.26,.12),"wolf":(.13,.18,.31),
    }
    p["sky"]=mat(f"{key} / bespoke sky atmosphere",sky_tones[key],.58)
    if key=="ganesha":
        p["leaf"]=mat("ganesha / temple garden leaves",(.12,.27,.17),.68)
        p["tree"]=mat("ganesha / deep courtyard green",(.07,.17,.12),.76)
        p["flower"]=mat("ganesha / marigold and saffron",(.85,.31,.08),.38)
    if key in ("eagle","wolf"):
        p["ridgefar"]=mat(f"{key} / far alpine blue",(.10,.19,.34),.72)
        p["ridge"]=mat(f"{key} / middle alpine blue",(.19,.29,.40),.68)
        p["tree"]=mat(f"{key} / foothill evergreen",(.085,.18,.15),.74)
    wall_and_floor(p)
    stylized_shell(p)
    desk(p)
    chair(p)
    if cfg["shelves"]:
        bookcase(p,cfg,p,-1.76 if key not in ("owl","beetle") else -1.70)
    # A principal aperture is given a distinct view and real depth. Framing is
    # offset from the actor eye line so the camera and later character remain clear.
    layouts={
        "ganesha":(.92,1.12,1.58,1.65), "owl":(1.27,.82,1.40,1.25),
        "lion":(.80,1.12,2.05,1.62), "bear":(.82,1.12,1.88,1.58),
        "cat":(.82,1.12,1.82,1.58), "frog":(.62,1.10,2.16,1.75),
        "panda":(.58,1.10,2.12,1.72), "otter":(.52,1.08,2.04,1.62),
        "eagle":(.86,1.11,1.94,1.65), "tiger":(.86,1.11,1.90,1.62),
        "bat":(-1.22,1.10,1.24,1.70), "wolf":(.88,1.10,1.92,1.63),
        "fox":(.82,1.10,1.86,1.66), "leopard":(.86,1.10,1.80,1.60),
        "beetle":(.95,1.10,1.62,1.68),
    }
    wx,wb,ww,wh=layouts[key]
    landscape(p,cfg["scene"],cx=wx,base=wb,width=ww,height=wh,y=1.31)
    if key=="owl": p["owl_keys_high"]=True
    add_motif(p,cfg["motif"],anchor=(-.06 if key=="owl" else -1.12 if key in ("ganesha","bear","cat","eagle","tiger","wolf","leopard","beetle") else -1.35))
    background_dressing(p,key,wx,wb,ww,wh)
    if key=="owl": wall_sconce(p,.25,1.68)
    props(p,cfg["props"])
    # Cabinet side details and a small carved floor threshold complete the shell.
    for side in (-1,1):
        cube("threshold block",(side*1.96,-1.52,.07),(.28,.18,.14),p["wood"],.025)
    # Preserve explicit room identity in the GLB node tree.
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob["room_animal"] = key
            ob["room_mood"] = cfg["mood"]


def mesh_stats():
    deps=bpy.context.evaluated_depsgraph_get()
    tris=0
    for ob in bpy.data.objects:
        if ob.type=="MESH":
            ev=ob.evaluated_get(deps); me=ev.to_mesh()
            tris += sum(max(0,len(poly.vertices)-2) for poly in me.polygons)
            ev.to_mesh_clear()
    return tris


def merge_static_geometry():
    # Apply bevels and smooth normals before batching. The result is one static
    # mesh with a compact material palette, keeping the per-set draw count low.
    bpy.ops.object.select_all(action="DESELECT")
    meshes=[o for o in bpy.data.objects if o.type=="MESH"]
    for ob in meshes: ob.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.convert(target="MESH")
    meshes=[o for o in bpy.data.objects if o.type=="MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in meshes: ob.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.join()
    ob=bpy.context.object
    ob.name="room static geometry"
    # Bake the joined source-object offset into vertices. The exported room root
    # stays at identity so the actor and device anchors remain world aligned.
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    ob["desk_surface_top_z"]=.78
    ob["desk_bounds_x"]=(-1.90,1.95)
    ob["desk_bounds_y"]=(-1.14,-.29)


def export_room(key, cfg):
    merge_static_geometry()
    path=OUT/f"{key}.glb"
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active=None
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_apply=True,
        export_yup=True,export_cameras=False,export_lights=False,export_animations=False,
        export_skins=False,export_extras=True,export_materials="EXPORT")
    data=path.read_bytes()
    magic,version,total=struct.unpack_from("<4sII",data,0)
    assert magic==b"glTF" and version==2 and total==len(data)
    json_len,chunk_type=struct.unpack_from("<I4s",data,12)
    assert chunk_type==b"JSON"
    gltf=json.loads(data[20:20+json_len].decode("utf-8"))
    node=gltf.get("nodes",[])[0]
    root_transform={k:node.get(k) for k in ("translation","rotation","scale") if k in node}
    desk_index=next(i for i,m in enumerate(gltf.get("materials",[])) if m.get("name")==f"{key} / desk")
    desk_ranges=[]
    for mesh in gltf.get("meshes",[]):
        for primitive in mesh.get("primitives",[]):
            if primitive.get("material")==desk_index:
                accessor=gltf["accessors"][primitive["attributes"]["POSITION"]]
                desk_ranges.append((accessor["min"][1],accessor["max"][1]))
    desk_min=min(x[0] for x in desk_ranges); desk_max=max(x[1] for x in desk_ranges)
    report={"animal":key,"display_name":cfg["name"],"mood":cfg["mood"],"file":str(path.relative_to(ROOT)),
        "sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data),"triangles_pre_export":mesh_stats(),
        "mesh_objects_pre_export":sum(o.type=="MESH" for o in bpy.data.objects),
        "materials_pre_export":sorted({m.name for m in bpy.data.materials}),
        "gltf_meshes":len(gltf.get("meshes",[])),"gltf_nodes":len(gltf.get("nodes",[])),
        "gltf_materials":len(gltf.get("materials",[])),"gltf_cameras":len(gltf.get("cameras",[])),
        "gltf_lights":sum(1 for node in gltf.get("nodes",[]) if "KHR_lights_punctual" in node),
        "contains_external_uris":any("uri" in x for x in gltf.get("buffers",[])+gltf.get("images",[])),
        "root_transform":root_transform,"desk_material_vertical_bounds_gltf_y":[round(desk_min,4),round(desk_max,4)]}
    assert report["bytes"]<7_000_000 and report["triangles_pre_export"]<120_000, report
    assert report["gltf_cameras"]==report["gltf_lights"]==0 and not report["contains_external_uris"], report
    assert report["gltf_meshes"]>0 and report["gltf_materials"]>=12, report
    assert abs(desk_max-.78)<.002, report["desk_material_vertical_bounds_gltf_y"]
    return report


def render_proof(key="owl"):
    # Temporary render-only camera and lights are never selected for export.
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=12
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1920
    scene.render.resolution_y=1080
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.filepath=str(WORK/f"{key}-interior-proof.png")
    if scene.world is None:
        scene.world=bpy.data.worlds.new("interior proof world")
    scene.world.color=(.055,.045,.09)
    bpy.ops.object.camera_add(location=(0,-2.6,1.40))
    cam=bpy.context.object; cam.name="proof camera (not exported)"
    target=Vector((0,0,1.15)); cam.rotation_euler=(target-Vector(cam.location)).to_track_quat("-Z","Y").to_euler()
    cam.data.sensor_fit="VERTICAL"; cam.data.sensor_width=32.5; cam.data.lens=50; scene.camera=cam
    for name, loc, power, size, color in [
        ("large warm key",(-2.8,-2.8,3.8),360,3.1,(1.0,.68,.40)),
        ("cool window fill",(1.8,.8,3.0),180,2.5,(.35,.42,1.0)),
        ("front softbox",(2.8,-3.0,2.1),70,2.0,(1.0,.78,.52)),
    ]:
        bpy.ops.object.light_add(type="AREA",location=loc)
        light=bpy.context.object; light.name=name; light.data.energy=power; light.data.shape="DISK"; light.data.size=size; light.data.color=color
        light.rotation_euler=(Vector((0,.5,1.2))-Vector(loc)).to_track_quat("-Z","Y").to_euler()
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.035,.02,.11,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.18
    scene.view_settings.view_transform="Standard"
    scene.view_settings.look="Medium High Contrast"
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(WORK/f"{key}-interior-review.blend"))


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    WORK.mkdir(parents=True,exist_ok=True)
    entries=[]
    for key,cfg in ROOMS.items():
        create_room(key,cfg)
        entries.append(export_room(key,cfg))
        if key in ("owl","frog","bat"): render_proof(key)
    manifest={"schema":"world-circuit-room-set/1","date":"2026-12-31","authoring":"Blender 4.5.8 procedural static geometry; no imported images, no external URIs",
        "coordinate_system":"Blender Z-up; glTF exported Y-up using standard axis conversion",
        "shared_contract":{"desk_top_z":.78,"desk_bounds_x":[-1.9,1.95],"desk_bounds_y":[-1.14,-.29],"actor_origin":[-.64,0,0],"camera_reference":{"position":[0,-2.6,1.40],"look_at":[0,0,1.15],"vertical_fov_degrees":36},"device_clear_area_x":[-1.08,1.15],"device_clear_area_y":[-1.14,-.29]},
        "scope":"Static rooms include shell, furniture and thematic physical props. No characters, device, camera or lights are present in exported GLBs. Bat media grid has blank recessed wells for lead-owned content.",
        "rooms":entries}
    (ROOT/"native/art/interiors/manifest.json").write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+"\n")
    print(json.dumps({"rooms":len(entries),"bytes_total":sum(x["bytes"] for x in entries),"triangles_max":max(x["triangles_pre_export"] for x in entries),"proof":str(WORK/"owl-interior-proof.png")},indent=2))


if __name__=="__main__": main()
