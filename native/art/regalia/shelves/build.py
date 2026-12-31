#!/usr/bin/env python3
"""Build fifteen additive, actor-specific bookshelf and window-return GLBs."""
from __future__ import annotations

import hashlib
import json
import math
import struct
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[4]
OUT = ROOT / "private/dec31/atelier/regalia/shelves"
SETS = ROOT / "native/project/sets"
WORK = OUT

# Chosen from each room's existing set palette. All colors are linear PBR values.
PALETTES = {
    "owl": ((.13,.065,.09),(.79,.57,.18),(.38,.19,.56),(.15,.11,.25),(.50,.28,.15),(.12,.08,.23)),
    "bat": ((.10,.055,.12),(.63,.39,.86),(.35,.20,.58),(.17,.09,.27),(.23,.12,.37),(.08,.055,.17)),
    "eagle": ((.18,.12,.08),(.72,.58,.31),(.25,.37,.54),(.10,.18,.31),(.22,.27,.35),(.10,.19,.34)),
    "lion": ((.23,.105,.065),(.77,.49,.20),(.85,.34,.13),(.15,.12,.12),(.43,.16,.11),(.25,.12,.12)),
    "cat": ((.19,.12,.07),(.75,.54,.22),(.27,.43,.31),(.12,.21,.16),(.24,.30,.20),(.10,.16,.12)),
    "frog": ((.27,.19,.09),(.81,.68,.34),(.25,.62,.31),(.12,.25,.20),(.39,.27,.12),(.22,.39,.26)),
    "panda": ((.27,.17,.095),(.77,.61,.31),(.73,.43,.27),(.50,.39,.26),(.39,.25,.14),(.49,.65,.43)),
    "otter": ((.28,.14,.075),(.73,.50,.27),(.69,.31,.17),(.60,.49,.34),(.33,.21,.12),(.13,.35,.42)),
    "ganesha": ((.20,.085,.055),(.68,.39,.14),(.56,.18,.20),(.30,.14,.19),(.45,.16,.08),(.19,.105,.105)),
    "fox": ((.18,.08,.09),(.82,.54,.24),(.68,.20,.42),(.34,.10,.24),(.50,.16,.20),(.24,.105,.22)),
    "leopard": ((.10,.075,.06),(.45,.78,.48),(.17,.52,.38),(.08,.16,.14),(.30,.20,.11),(.045,.11,.12)),
    "beetle": ((.20,.11,.08),(.75,.52,.26),(.42,.27,.65),(.22,.12,.32),(.20,.18,.13),(.16,.12,.27)),
    "bear": ((.28,.13,.065),(.72,.46,.22),(.30,.49,.27),(.22,.29,.19),(.41,.22,.11),(.18,.27,.28)),
    "tiger": ((.24,.11,.055),(.78,.48,.18),(.74,.39,.13),(.34,.21,.12),(.34,.17,.08),(.29,.18,.10)),
    "wolf": ((.20,.10,.055),(.75,.43,.16),(.43,.48,.55),(.13,.15,.19),(.23,.22,.19),(.17,.20,.25)),
}

LAYOUTS = {
    "ganesha":(.92,1.12,1.58,1.65), "owl":(1.27,.82,1.40,1.25),
    "lion":(.80,1.12,2.05,1.62), "bear":(.82,1.12,1.88,1.58),
    "cat":(.82,1.12,1.82,1.58), "frog":(.62,1.10,2.16,1.75),
    "panda":(.58,1.10,2.12,1.72), "otter":(.52,1.08,2.04,1.62),
    "eagle":(.86,1.11,1.94,1.65), "tiger":(.86,1.11,1.90,1.62),
    "bat":(-1.22,1.10,1.24,1.70), "wolf":(.88,1.10,1.92,1.63),
    "fox":(.82,1.10,1.86,1.66), "leopard":(.86,1.10,1.80,1.60),
    "beetle":(.95,1.10,1.62,1.68),
}
SHELVED = {"ganesha","owl","lion","bear","cat","eagle","wolf","fox","beetle"}
NAMES = {
    "owl":"Owl", "bat":"Bat", "eagle":"Eagle", "lion":"Lion", "cat":"Cat",
    "frog":"Frog", "panda":"Panda", "otter":"Otter", "ganesha":"Ganesha",
    "fox":"Fox", "leopard":"Leopard", "beetle":"Beetle", "bear":"Bear",
    "tiger":"Tiger", "wolf":"Wolf",
}


def make_mat(name, color, rough=.42, metal=0.0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*color,1); p.inputs["Roughness"].default_value=rough; p.inputs["Metallic"].default_value=metal
    return m


def cube(name, loc, dims, mat, bevel=0.0, rot=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o=bpy.context.object; o.name=name; o.dimensions=dims; o.rotation_euler[1]=rot
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); o.data.materials.append(mat)
    if bevel:
        b=o.modifiers.new("small eased joinery", "BEVEL"); b.width=bevel; b.segments=2
        o.modifiers.new("weighted carved normals", "WEIGHTED_NORMAL")
    return o


def beam(name, a, b, w, d, mat, bevel=.008):
    a,b=Vector(a),Vector(b); delta=b-a
    o=cube(name,(a+b)*.5,(w,d,delta.length),mat,bevel)
    o.rotation_euler[1]=math.atan2(delta.x,delta.z)
    return o


def sphere(name, loc, scale, mat, segments=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,radius=1,location=loc)
    o=bpy.context.object; o.name=name; o.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); o.data.materials.append(mat)
    for f in o.data.polygons: f.use_smooth=True
    return o


def torus(name, loc, major, minor, mat):
    bpy.ops.mesh.primitive_torus_add(major_radius=major,minor_radius=minor,major_segments=20,minor_segments=8,location=loc,rotation=(math.pi/2,0,0))
    o=bpy.context.object; o.name=name; o.data.materials.append(mat)
    for f in o.data.polygons: f.use_smooth=True
    return o


def placement(key, width):
    if key=="bat":
        # Leave the live media grid fully readable; the narrow shelf is at the
        # extreme return and acts as a book tower beside that special wall.
        return 1.34,"right",.42
    # Camera A centers on x=0 and the actor is at x=-.64. This companion case
    # occupies the upper-right background band behind the screen, away from
    # the head silhouette. Its books and cornice are visible above the device.
    return .57,"upper-right",.82


def build_one(key):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood_c,brass_c,accent_c,cloth_c,book_c,wall_c=PALETTES[key]
    wood=make_mat("wood",wood_c,.32,.06)
    brass=make_mat("brass",brass_c,.24,.78)
    accent=make_mat("accent",accent_c,.38,.12)
    cloth=make_mat("leather",cloth_c,.63)
    book_a=make_mat("book",book_c,.46)
    book_b=make_mat("book_wine",accent_c,.43)
    book_c2=make_mat("book_oak",wood_c,.43)
    book_d=make_mat("book_night",wall_c,.46)
    pages=make_mat("paper",(.78,.72,.60),.82)
    gilt=make_mat("gilt_tooling",(.80,.61,.27),.26,.68)
    ink=make_mat("ink",(.055,.045,.07),.57)
    accent_hi=make_mat("porcelain",tuple(min(1,c*1.25+.025) for c in accent_c),.25,.10)
    glass=make_mat("glass",tuple(min(1,c*1.35+.06) for c in wall_c),.22,.18)

    width_hint=.88
    x,side,width=placement(key,width_hint)
    y=1.10; depth=.36; z0=.23; ztop=2.88
    case_depth=.28
    # Floating shadows and full backing panel make the unit read as furniture,
    # not as an overlay. The front is -Y and stays behind the seated actor.
    cube("cabinet inset shadow",(x,y+.04,(z0+ztop)*.5),(width+.05,.045,ztop-z0),ink,.022)
    cube("carved bookcase back",(x,y+.01,(z0+ztop)*.5),(width-.055,.07,ztop-z0-.12),cloth,.018)
    cube("bookcase bottom plinth",(x,y-.045,z0+.07),(width+.20,case_depth+.10,.16),wood,.026)
    cube("brass plinth bead",(x,y-.102,z0+.16),(width+.10,.014,.018),brass,.005)
    cube("bookcase crown lower",(x,y-.05,ztop-.20),(width+.13,case_depth+.08,.10),wood,.018)
    cube("crown brass rule",(x,y-.102,ztop-.145),(width+.08,.016,.018),brass,.004)
    cube("bookcase crown cap",(x,y-.055,ztop-.075),(width+.22,case_depth+.12,.16),wood,.035)
    cube("crown gilt inlay",(x,y-.119,ztop-.055),(width+.10,.012,.016),brass,.004)
    # Stiles and inset raised panels have matched molding depth at both sides.
    for s in (-1,1):
        sx=x+s*(width*.5-.055)
        cube("bookcase stile",(sx,y-.055,(z0+ztop)*.5),(.11,case_depth+.06,ztop-z0-.31),wood,.018)
        cube("stile inner bead",(sx-s*.064,y-.093,(z0+ztop)*.5),(.018,.020,ztop-z0-.42),brass,.006)
        for z in (z0+.26,1.48,ztop-.28):
            sphere("stile brass rosette",(sx,y-.125,z),(.028,.014,.028),brass,12,8)
    # Five deep ledges, front edging and carved bracket pairs.
    shelves=[z0+.38,.88,1.39,1.90,2.41,ztop-.30]
    for j,z in enumerate(shelves):
        cube("solid shelf board",(x,y-.02,z),(width-.08,case_depth+.09,.075),wood,.012)
        cube("shelf brass edge",(x,y-.191,z+.013),(width-.12,.016,.018),brass,.004)
        for s in (-1,1):
            beam("shelf corbel",(x+s*(width*.42),y-.04,z-.12),(x+s*(width*.42),y-.19,z-.02),.045,.05,brass,.006)
    # Individually proportioned books with beveled leather covers, visible
    # page blocks, repeated gilt bands and tiny spine cartouches.
    colors=[book_a,book_b,book_c2,book_d,accent]
    for row in range(5):
        z=shelves[row]+.045
        usable=width-.19
        count=7 if width>.70 else 4
        sizes=[.072+((i*7+row*3)%4)*.014 for i in range(count)]
        gap=.018
        total=sum(sizes)+gap*(count-1)
        if total>usable:
            scale=(usable-gap*(count-1))/sum(sizes)
            sizes=[v*scale for v in sizes]
        xx=x-total*.5
        for i,bw in enumerate(sizes):
            bh=.28+((i*5+row*3)%5)*.044
            # Varied tilt, height and binding thickness keep the repeats natural.
            lean=(-1 if (i+row)%4==0 else 1 if (i+row)%5==0 else 0)*.025
            by=y-.155
            cover=cube("molded leather volume",(xx+bw*.5,by,z+bh*.5),(bw,.11,bh),colors[(i+row*2)%len(colors)],.012,rot=lean)
            # Page fore-edge peeks at the right of every binding.
            cube("ivory page fore edge",(xx+bw*.5+bw*.39,by-.002,z+bh*.5),(bw*.16,.092,bh*.82),pages,.004,rot=lean)
            # Two fine gold bands on the spine face.
            for zz in (z+.035,z+bh-.035):
                cube("gilt spine band",(xx+bw*.5,by-.060,zz),(bw*.78,.012,.012),gilt,.003,rot=lean)
            cube("gilt spine cartouche",(xx+bw*.5,by-.064,z+bh*.57),(bw*.45,.012,.045),brass,.005,rot=lean)
            # Raised tooling dots and a central embossed medallion, scaled to
            # remain legible at room distance without visible lettering.
            if bw>.073:
                for zz in (z+bh*.35,z+bh*.68):
                    sphere("gilt spine point",(xx+bw*.5,by-.074,zz),(.009,.006,.009),gilt,8,6)
            xx+=bw+gap
        # Alternating horizontal folios and a sculpted brass bookend.
        if row in (1,3):
            bx=x+width*.27
            cube("horizontal folio pages",(bx,y-.15,z+.065),(.25,.13,.10),pages,.008)
            cube("horizontal folio cover",(bx,y-.225,z+.065),(.27,.025,.11),book_b,.008)
        if row in (0,2,4):
            bx=x-width*.39
            beam("brass bookend arm",(bx,y-.21,z+.02),(bx,y-.21,z+.25),.025,.028,brass,.004)
            torus("bookend ring",(bx,y-.23,z+.28),.045,.009,brass)
    # Distinct top badge per room: relief rings are abstract, non-text marks.
    medx=x; medz=ztop-.075; front_y=y-.145
    torus("crown medallion rim",(medx,front_y,medz),.071,.012,brass)
    sphere("crown enamel cabochon",(medx,front_y-.006,medz),(.041,.015,.041),accent_hi,14,9)
    for i in range(4):
        a=i*math.tau/4
        sphere("crown petal studs",(medx+math.cos(a)*.096,front_y-.004,medz+math.sin(a)*.096),(.014,.010,.014),brass,10,7)
    # Window-side shelf accents differ in silhouette by room and use modest
    # height so the camera's eye line and monitor remain clear.
    if key in ("owl","bat","eagle","wolf"):
        # A tiny armillary-like bookend motif, as a brass ring and axis.
        torus("astral brass bookend",(x,y-.24,ztop-.39),.105,.012,brass)
        beam("bookend meridian",(x,y-.24,ztop-.50),(x,y-.24,ztop-.28),.013,.014,brass,.002)
    elif key in ("ganesha","fox","beetle"):
        for j in range(5):
            z=z0+.30+j*.10
            sphere("garden enamel bead",(x+width*.5+.035,y-.16,z),(.018,.012,.028),accent_hi,10,7)
    else:
        for j in range(3):
            z=z0+.40+j*.14
            cube("spine label gilt bar",(x-width*.5-.012,y-.13,z),(.012,.035,.045),brass,.003)

    # Join by material, apply bevels and preserve a unit-root transform.
    meshes=[o for o in bpy.data.objects if o.type=="MESH"]
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.convert(target="MESH")
    meshes=[o for o in bpy.data.objects if o.type=="MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.join(); root=bpy.context.object; root.name=f"{key} regalia shelving"
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    # Tiny bevels on the narrow bat return can collapse at a few corners.
    # Remove faces below the same area threshold used by the GLB geometry audit.
    bm=bmesh.new(); bm.from_mesh(root.data)
    collapsed=[face for face in bm.faces if face.calc_area() <= 5e-11]
    if collapsed:
        bmesh.ops.delete(bm,geom=collapsed,context="FACES_ONLY")
        loose=[vert for vert in bm.verts if not vert.link_faces]
        if loose: bmesh.ops.delete(bm,geom=loose,context="VERTS")
        bm.to_mesh(root.data)
    bm.free(); root.data.update()
    root["actor"]=key; root["mount_side"]=side; root["mount_x"]=round(x,4); root["mount_y"]=y
    deps=bpy.context.evaluated_depsgraph_get(); ev=root.evaluated_get(deps); me=ev.to_mesh()
    tris=sum(max(0,len(poly.vertices)-2) for poly in me.polygons); ev.to_mesh_clear()
    mats=sorted({m.name for m in root.data.materials})
    if tris>=35000 or len(mats)>16: raise RuntimeError(f"budget {key}: {tris} tris / {len(mats)} materials")
    path=OUT/f"{key}.glb"
    bpy.ops.object.select_all(action="SELECT"); bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_apply=True,export_yup=True,
        export_cameras=False,export_lights=False,export_animations=False,export_skins=False,
        export_extras=True,export_materials="EXPORT")
    data=path.read_bytes(); magic,version,total=struct.unpack_from("<4sII",data,0)
    assert magic==b"glTF" and version==2 and total==len(data)
    n,typ=struct.unpack_from("<I4s",data,12); gltf=json.loads(data[20:20+n].decode())
    assert len(gltf.get("meshes",[]))==1 and len(gltf.get("cameras",[]))==0
    assert sum(1 for q in gltf.get("nodes",[]) if "KHR_lights_punctual" in q)==0
    assert {"wood","book","brass"}.issubset(set(m["name"] for m in gltf.get("materials",[])))
    return {"actor":key,"display_name":NAMES[key],"file":str(path.relative_to(ROOT)),
        "sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data),"triangles":tris,
        "mesh_count":len(gltf.get("meshes",[])),"surface_count":len(gltf["meshes"][0]["primitives"]),
        "materials":mats,"mount":{"side":side,"x":round(x,4),"y":y,"width":round(width,4),"z_min":z0,"z_max":ztop},
        "root_transform":{k:gltf["nodes"][0].get(k) for k in ("translation","rotation","scale") if k in gltf["nodes"][0]}}


def proof_owl():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SETS/"owl.glb"))
    bpy.ops.import_scene.gltf(filepath=str(OUT/"owl.glb"))
    scene=bpy.context.scene; scene.render.engine="CYCLES"; scene.cycles.samples=12
    scene.render.resolution_x=1408; scene.render.resolution_y=912; scene.render.resolution_percentage=75
    scene.render.image_settings.file_format="PNG"; scene.render.filepath=str(WORK/"owl-room-plus-shelves-cpu.png")
    scene.world=bpy.data.worlds.new("quiet indigo proof"); scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.035,.026,.085,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.22
    bpy.ops.object.camera_add(location=(.64,-2.6,1.40)); cam=bpy.context.object
    target=Vector((.64,0,1.15)); cam.rotation_euler=(target-Vector(cam.location)).to_track_quat("-Z","Y").to_euler()
    cam.data.sensor_fit="VERTICAL"; cam.data.sensor_width=32.5; cam.data.lens=50; scene.camera=cam
    for name,loc,power,size,color in [("warm key",(-2.6,-2.4,3.4),420,3,(1,.68,.43)),("cool window",(1.8,.7,2.8),220,2.2,(.38,.46,1))]:
        bpy.ops.object.light_add(type="AREA",location=loc); light=bpy.context.object; light.name=name
        light.data.energy=power; light.data.shape="DISK"; light.data.size=size; light.data.color=color
        light.rotation_euler=(Vector((.64,.6,1.1))-Vector(loc)).to_track_quat("-Z","Y").to_euler()
    scene.view_settings.view_transform="Standard"; scene.view_settings.look="Medium High Contrast"
    bpy.ops.render.render(write_still=True)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    argv=sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    actor=argv[0] if argv else None
    if actor is not None and actor not in NAMES:
        raise SystemExit(f"unknown actor {actor}")
    if actor:
        current=json.loads((ROOT/"native/art/regalia/shelves/manifest.json").read_text())
        rows=[row for row in current["rooms"] if row["actor"] != actor]
        rows.append(build_one(actor)); rows.sort(key=lambda row:list(NAMES).index(row["actor"]))
    else:
        rows=[build_one(k) for k in NAMES]
    report={"schema":"wc-regalia-shelves/1","date":"2026-12-31",
        "authoring":"Procedural Blender 4.5.8 closed static geometry, joined by material, no image planes or external URIs",
        "placement":"GLTF standard Y-up conversion; root identity. Units align to native/project/sets; front faces -Y in Blender before export.",
        "integration":"Load assets/<actor>.glb as a child of the room production root at identity; each bookcase occupies only its computed window-side return.",
        "rooms":rows}
    (ROOT/"native/art/regalia/shelves/manifest.json").write_text(json.dumps(report,indent=2)+"\n")
    if actor is None:
        proof_owl()
    print(json.dumps({"rooms":len(rows),"actor":actor,"max_triangles":max(r["triangles"] for r in rows),"max_surfaces":max(r["surface_count"] for r in rows),"max_bytes":max(r["bytes"] for r in rows)},indent=2))


if __name__=="__main__": main()
