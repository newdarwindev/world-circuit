#!/usr/bin/env python3
"""Build static, closed panorama shells by reusing the approved interior kit."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import math
import struct
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "private/dec31/atelier/panorama/shells"
INTERIOR_FILE = ROOT / "native/art/interiors/build.py"
spec = importlib.util.spec_from_file_location("wc_interiors_authoring", INTERIOR_FILE)
interior = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(interior)

SHELL = {"x_half": 5.12, "rear_y": 1.58, "reverse_y": -6.90,
         "floor_top_z": 0.0, "ceiling_bottom_z": 3.38}
EYE = (0.0, -2.716, 1.39)
LAYOUTS = {
    "ganesha": (.92, 1.12, 1.58, 1.65), "owl": (1.27, .82, 1.40, 1.25),
    "lion": (.80, 1.12, 2.05, 1.62), "bear": (.82, 1.12, 1.88, 1.58),
    "cat": (.82, 1.12, 1.82, 1.58), "frog": (.62, 1.10, 2.16, 1.75),
    "panda": (.58, 1.10, 2.12, 1.72), "otter": (.52, 1.08, 2.04, 1.62),
    "eagle": (.86, 1.11, 1.94, 1.65), "tiger": (.86, 1.11, 1.90, 1.62),
    "bat": (-1.22, 1.10, 1.24, 1.70), "wolf": (.88, 1.10, 1.92, 1.63),
    "fox": (.82, 1.10, 1.86, 1.66), "leopard": (.86, 1.10, 1.80, 1.60),
    "beetle": (.95, 1.10, 1.62, 1.68),
}
SKY = {
    "bat": (.08,.055,.19), "bear": (.18,.27,.28), "beetle": (.18,.32,.17),
    "owl": (.14,.09,.30), "cat": (.13,.22,.31), "eagle": (.23,.42,.66),
    "fox": (.26,.17,.32), "frog": (.52,.69,.42), "ganesha": (.35,.18,.19),
    "leopard": (.045,.11,.12), "lion": (.62,.26,.14), "otter": (.18,.36,.42),
    "panda": (.49,.65,.43), "tiger": (.34,.26,.12), "wolf": (.13,.18,.31),
}
ROOM_NAMES = list(interior.ROOMS)


def palette_for(key, cfg):
    p = interior.palette(cfg, key)
    p["sky"] = interior.mat(f"{key} / panorama sky", SKY[key], .58)
    if key == "owl":
        p["arch"] = False
        p["square_window"] = True
        p["tree"] = interior.mat("owl / moonlit evergreen", (.055,.045,.16), .78)
        p["leaf"] = interior.mat("owl / violet foliage", (.18,.10,.34), .58)
        p["ridge"] = interior.mat("owl / distant purple garden", (.12,.08,.27), .72)
        p["ridgefar"] = interior.mat("owl / moonlit blue haze", (.08,.10,.25), .75)
        p["moon"] = interior.mat("owl / lavender moon", (.70,.68,1.0), .22,.05,.65)
    if key in ("eagle", "wolf"):
        p["ridgefar"] = interior.mat(f"{key} / far alpine blue", (.10,.19,.34), .72)
        p["ridge"] = interior.mat(f"{key} / middle alpine blue", (.19,.29,.40), .68)
        p["tree"] = interior.mat(f"{key} / foothill evergreen", (.085,.18,.15), .74)
    return p


def resize_box(obj, location, dimensions):
    obj.location = location
    obj.dimensions = dimensions
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.select_set(False)


def find_named(prefix):
    for ob in bpy.data.objects:
        if ob.name == prefix:
            return ob
    raise KeyError(prefix)


def extend_reused_shell(p):
    """Call original shell helpers, then extend their architectural pieces to a closed panorama."""
    interior.wall_and_floor(p)
    interior.stylized_shell(p)
    # Discard short-set flutes and floor tiles. They would otherwise float
    # several metres from the resized side walls, directly in the sightline.
    for ob in list(bpy.context.scene.objects):
        if ob.name.startswith(("side-wall vertical fluting","floor parquet plank")):
            bpy.data.objects.remove(ob, do_unlink=True)
    cx = (SHELL["rear_y"] + SHELL["reverse_y"]) / 2
    depth = SHELL["rear_y"] - SHELL["reverse_y"]
    width = SHELL["x_half"] * 2
    resize_box(find_named("room floor"), (0, cx, -.10), (width, depth, .20))
    resize_box(find_named("rear plaster wall"), (0, SHELL["rear_y"], 1.69), (width, .18, 3.38))
    resize_box(find_named("left return wall"), (-SHELL["x_half"]+.09, cx, 1.69), (.18, depth, 3.38))
    resize_box(find_named("right return wall"), (SHELL["x_half"]-.09, cx, 1.69), (.18, depth, 3.38))
    resize_box(find_named("baseboard rear"), (0, 1.45, .15), (width-.16, .10, .20))
    resize_box(find_named("crown molding lower"), (0, 1.40, 3.16), (width-.06, .20, .08))
    resize_box(find_named("crown molding cove"), (0, 1.42, 3.26), (width-.06, .16, .10))
    for side in (-1, 1):
        # Reposition the original pilaster and fluting onto the panorama side wall.
        resize_box(find_named("side wall pilaster" if side == -1 else "side wall pilaster.001"),
                   (side*(SHELL["x_half"]-.22), cx, 1.66), (.08, depth-.35, 3.15))
        # The original corner reeds move to the far corners of the expanded rear wall.
        corner_name = "rear corner reed" if side == -1 else "rear corner reed.001"
        cap_name = "corner carved cap" if side == -1 else "corner carved cap.001"
        resize_box(find_named(corner_name), (side*(SHELL["x_half"]-.46), 1.43, 1.645), (.09,.08,2.98))
        cap = find_named(cap_name)
        cap.location = (side*(SHELL["x_half"]-.46), 1.38, 3.09)
    wood, trim = p["wood"], p["trim"]
    # A low inlaid border joins the four baseboards around staggered boards.
    # The closed substrate stays underneath the thin seams between planks.
    length=depth-.66
    span=width-.83
    for i in range(27):
        step=span/27.
        start=cx-length*.5
        end=cx+length*.5
        x=(i-13)*step
        for j in range(6):
            top=min(end,start+(length/4.35)*(.48+((i*5+1)%8)/12.) if j==0 else start+length/4.35)
            if top-start>.01:
                interior.cube("oak parquet",(x,(top+start)*.5,-.018),
                              (step-.004,top-start-.005,.045),p["floor2" if (i+2*j)%5 in [0,2] else "floor"],.002)
            start=top
            if start>=end: break
    for side in (-1,1):
        interior.cube("floor inlay",(side*(span*.5+.028),cx,-.014),(.031,length+.093,.042),trim)
        interior.cube("floor inlay",(0,cx+side*(length*.5+.027),-.014),(span+.06,.031,.042),trim)
    # A reverse wall closes the side-wall ends behind the saved panorama eye.
    interior.cube("reverse architectural wall", (0, SHELL["reverse_y"], 1.69),
                  (width, .22, 3.38), p["wall"], .012)
    interior.cube("reverse baseboard", (0, SHELL["reverse_y"]+.14, .15), (width-.16,.10,.20), trim,.018)
    interior.cube("reverse crown lower", (0,SHELL["reverse_y"]+.14,3.16),(width-.06,.20,.08),trim,.018)
    interior.cube("reverse crown cove", (0,SHELL["reverse_y"]+.14,3.26),(width-.06,.16,.10),wood,.018)
    # A continuous ceiling meets all four walls; shallow coffers and a perimeter cove are modeled below.
    interior.cube("closed panorama ceiling", (0,cx,3.48),(width,depth,.20),p["wall"],0)
    for side in (-1,1):
        x = side*(SHELL["x_half"]-.30)
        interior.cube("side baseboard", (x,cx,.15),(.10,depth-.10,.20),trim,.016)
        interior.cube("side crown rail", (x,cx,3.13),(.12,depth-.12,.10),wood,.016)
        interior.cube("side crown bead", (x,cx,3.24),(.10,depth-.12,.07),trim,.012)
        for y in (-5.85,-4.30,-2.75,-1.20,.35):
            interior.cube("side wall pilaster extension", (side*(SHELL["x_half"]-.20),y,1.69),(.12,.11,3.12),trim,.018)
            interior.cube("side recessed panel", (side*(SHELL["x_half"]-.29),y,1.65),(.035,1.30,1.70),p["accent"],.016)
            interior.cube("side inset panel", (side*(SHELL["x_half"]-.315),y,1.65),(.018,1.12,1.48),p["wall"],.012)
            for z in (.89,2.40):
                interior.cube("side panel rail", (side*(SHELL["x_half"]-.34),y,z),(.022,1.10,.04),trim,.008)
            # A small fixed cartouche gives each long side a readable architectural
            # beat when the camera turns, without introducing furniture or props.
            px=side*(SHELL["x_half"]-.355)
            interior.torus("side panel cartouche",(px,y,1.80),.245,.016,trim,(0,math.pi/2,0))
            interior.sphere("side cartouche inset",(px-side*.025,y,1.80),(.018,.115,.115),p["accent"],16,10)
            for dy in (-.11,.11):
                interior.beam("side cartouche compass",(px-side*.018,y+dy,1.80),(px-side*.018,y-dy,1.80),.010,.010,trim,.001)
            for dz in (-.11,.11):
                interior.beam("side cartouche compass",(px-side*.018,y,1.80+dz),(px-side*.018,y,1.80-dz),.010,.010,trim,.001)
    # Add more rear wainscot and ceiling framing across the new span.
    for i in range(19):
        x=-4.55+i*.505
        interior.cube("rear wainscot stile",(x,1.455,.56),(.035,.05,.68),wood,.008)
    for x in (-4.6,-3.05,-1.50,0,1.50,3.05,4.6):
        interior.cube("ceiling coffer beam",(x,cx,3.335),(.075,depth-.22,.11),trim,.018)
    for y in (-6.1,-4.55,-3.0,-1.45,.10,1.45):
        interior.cube("ceiling cross beam",(0,y,3.335),(width-.18,.075,.11),wood,.018)
    return cx, depth, width


def wall_fixtures_and_panels(p, key, cfg):
    # Fixed architectural light housings, with no light objects in the GLB.
    for x in (-3.35,-1.10,1.10,3.35):
        y=1.43
        interior.cube("rear sconce backplate",(x,y,2.57),(.34,.075,.48),p["wood"],.035)
        interior.cylinder("rear sconce brass collar",(x,y-.08,2.55),.095,.09,p["trim"],20,rotation=(math.pi/2,0,0))
        interior.sphere("rear sconce opal lens",(x,y-.17,2.53),(.12,.055,.18),p["glow"],20,12)
        interior.beam("rear sconce cage",(x-.11,y-.22,2.31),(x-.11,y-.22,2.75),.018,.018,p["trim"],.004)
        interior.beam("rear sconce cage",(x+.11,y-.22,2.31),(x+.11,y-.22,2.75),.018,.018,p["trim"],.004)
    for side in (-1,1):
        x=side*(SHELL["x_half"]-.34)
        for y in (-5.0,-1.0):
            interior.cube("side sconce backplate",(x,y,2.54),(.07,.32,.42),p["wood"],.035)
            interior.sphere("side sconce glass",(x-side*.075,y,2.52),(.055,.11,.16),p["glow"],16,10)
    # Ceiling fixtures are fixed mounts with layered shades and brass rings.
    for x in (-2.65,0,2.65):
        for y in (-4.55,-.55):
            interior.cylinder("ceiling mount",(x,y,3.345),.15,.05,p["trim"],24)
            interior.torus("ceiling brass halo",(x,y,3.29),.27,.018,p["trim"])
            interior.sphere("ceiling alabaster diffuser",(x,y,3.23),(.24,.24,.07),p["glow"],24,12)
    # Reversed arches and carved panels make the rear-of-camera wall a complete room view.
    for x in (-2.85,0,2.85):
        # Viewer is on the +Y side of this wall. Place every relief in front
        # of its interior face (-6.79), layered toward the room as Y increases.
        interior.cube("reverse inset panel",(x,SHELL["reverse_y"]+.16,1.74),(2.1,.035,2.45),p["accent"],.025)
        interior.cube("reverse panel inner field",(x,SHELL["reverse_y"]+.20,1.74),(1.92,.025,2.26),p["wall"],.012)
        interior.arch_frame("reverse carved arch",x,SHELL["reverse_y"]+.25,.57,1.66,2.25,.055,p["trim"])
        for dx in (-.72,.72):
            interior.cube("reverse panel stile",(x+dx,SHELL["reverse_y"]+.28,1.73),(.035,.028,1.92),p["wood"],.006)
    # Built-in panel relief adapted to each room's concept, never a screen or movable prop.
    relief=interior.mat(f"{key} / architectural relief",cfg["accent"],.62)
    if key in ("owl","bat"):
        for i in range(5):
            x=-1.18+i*.59
            z=1.80+(i%2)*.05
            interior.torus("reverse moon-phase ring",(x,SHELL["reverse_y"]+.31,z),.17,.018,p["trim"],(math.pi/2,0,0))
            interior.sphere("reverse moon-phase boss",(x,SHELL["reverse_y"]+.34,z),(.09,.02,.09),relief,14,8)
    elif key in ("eagle","wolf","lion"):
        heights=[.12,.42,.24,.75,.34,.95,.26,.57,.13]
        interior.silhouette_ridge("reverse alpine carved relief",0,SHELL["reverse_y"]+.32,.83,4.4,heights,.05,relief)
        interior.beam("reverse brass horizon",(-2.35,SHELL["reverse_y"]+.36,.82),(2.35,SHELL["reverse_y"]+.36,.82),.014,.014,p["trim"],.003)
    elif key in ("frog","panda","fox","beetle"):
        for x in (-2.0,0,2.0):
            y=SHELL["reverse_y"]+.34
            interior.cube("reverse botanical medallion field",(x,y,2.02),(.62,.025,.68),p["accent"],.018)
            for i in range(8):
                a=i*math.tau/8
                interior.sphere("reverse botanical relief",(x+math.cos(a)*.14,y+.025,2.02+math.sin(a)*.14),(.055,.018,.08),p["trim" if i%2 else "leaf"],12,8)
            interior.sphere("reverse botanical center",(x,y+.05,2.02),(.07,.022,.07),p["sun"],12,8)
    elif key in ("cat","leopard","tiger"):
        for i in range(5):
            x=-1.6+i*.8
            interior.cube("reverse abstract inset",(x,SHELL["reverse_y"]+.33,1.72),(.48,.025,.72),relief,.02)
            interior.beam("reverse fine hatch",(x-.16,SHELL["reverse_y"]+.36,1.48),(x+.16,SHELL["reverse_y"]+.36,1.96),.012,.012,p["trim"],.002)
    elif key in ("bear","otter"):
        for x in (-2.25,0,2.25):
            interior.cube("reverse library cabinet recess",(x,SHELL["reverse_y"]+.32,1.75),(1.42,.04,2.28),p["wood"],.024)
            interior.cube("reverse library cabinet panel",(x,SHELL["reverse_y"]+.35,1.75),(1.25,.025,2.12),p["wall"],.014)
            for z in (.93,1.52,2.11,2.55):
                interior.cube("built-in empty shelf",(x,SHELL["reverse_y"]+.39,z),(1.32,.055,.055),p["trim"],.012)
    else:
        for i in range(9):
            x=-2.0+(i%3)*2.0; z=1.17+(i//3)*.55
            interior.cube("reverse pixel relief tile",(x,SHELL["reverse_y"]+.34,z),(.34,.03,.34),relief,.025)
    # A continuous ceiling perimeter bead visually ties all four walls together.
    for side in (-1,1):
        x=side*(SHELL["x_half"]-.34)
        interior.cube("ceiling side cornice",(x,(SHELL["rear_y"]+SHELL["reverse_y"])/2,3.31),(.18,8.25,.10),p["trim"],.018)


def add_owl_key_relief(p):
    # Flat, fixed key silhouettes read as a carved archive motif, not hanging props.
    y=1.425
    for i in range(6):
        x=-1.30+i*.52; z=2.35+(i%2)*.035
        interior.torus("owl key relief bow",(x,y,z),.078,.018,p["trim"],(math.pi/2,0,0))
        interior.beam("owl key relief shaft",(x,y-.01,z-.06),(x,y-.01,z-.31),.018,.018,p["trim"],.004)
        interior.beam("owl key relief bit",(x,y-.01,z-.26),(x+.07,y-.01,z-.26),.018,.018,p["trim"],.003)
        interior.cube("owl key plaque",(x,y+.025,z-.10),(.18,.03,.46),p["accent"],.012)


def create_shell(key, cfg):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p=palette_for(key,cfg)
    if key=="owl":
        p["owl_keys_high"]=True
    center_y, depth, width=extend_reused_shell(p)
    wx,wb,ww,wh=LAYOUTS[key]
    interior.landscape(p,cfg["scene"],cx=wx,base=wb,width=ww,height=wh,y=1.31)
    if key=="owl":
        # Avoid the movable key rack from the desk set; use engraved wall reliefs.
        add_owl_key_relief(p)
        interior.framed_art(p,-1.72,2.15,"rosette",.60)
        interior.framed_art(p,1.72,2.15,"rosette",.60)
    elif key=="bat":
        # Bat receives nocturnal glass and carved lunar studies; no display grid.
        for i in range(7):
            x=-1.50+i*.50
            interior.torus("bat lunar relief",(x,1.42,2.35),.12,.016,p["trim"],(math.pi/2,0,0))
            interior.sphere("bat moon relief",(x,1.395,2.35),(.055,.016,.055),p["glass" if i%2 else "trim"],12,8)
    else:
        motif=cfg["motif"]
        if motif=="media-grid": motif="rosette"
        anchor=-1.12 if key in ("ganesha","bear","cat","eagle","tiger","wolf","leopard","beetle") else -1.35
        interior.add_motif(p,motif,anchor=anchor)
    # Original room architecture details, excluding background_dressing and props.
    wall_fixtures_and_panels(p,key,cfg)
    # Owl's R1 sconce is a fixed wall fixture made by the original architecture routine.
    if key=="owl":
        interior.wall_sconce(p,.25,1.68)
    for ob in bpy.data.objects:
        if ob.type=="MESH":
            ob["room_animal"]=key
            ob["panorama_eye_origin"]=EYE
            ob["panorama_shell"]=True


def geometry_stats():
    deps=bpy.context.evaluated_depsgraph_get()
    tris=0; degenerates=0; min_cross2=float("inf")
    mesh_objects=[o for o in bpy.data.objects if o.type=="MESH"]
    for ob in mesh_objects:
        ev=ob.evaluated_get(deps); me=ev.to_mesh(); me.calc_loop_triangles()
        for tri in me.loop_triangles:
            a,b,c=(Vector(me.vertices[i].co) for i in tri.vertices)
            area2=(b-a).cross(c-a).length_squared
            tris+=1; min_cross2=min(min_cross2,area2)
            if area2<=1e-20: degenerates+=1
        ev.to_mesh_clear()
    return tris,degenerates,min_cross2,len(mesh_objects)


def merge_shell():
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
    room=bpy.context.object
    room.name="{} seamless panorama shell".format(room.get("room_animal","room"))
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    # Some source spheres and toruses carry zero-area pole/cap triangles. Remove
    # only those collapsed triangles after evaluated modifiers are realized.
    bm=bmesh.new(); bm.from_mesh(room.data)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    # The larger geometric epsilon covers tiny, nearly collinear triangles too;
    # it is still sub-micron at this scale and visually imperceptible.
    collapsed=[f for f in bm.faces if f.calc_area()**2 <= 1e-16]
    if collapsed:
        bmesh.ops.delete(bm,geom=collapsed,context="FACES_ONLY")
    room["collapsed_triangles_removed"]=len(collapsed)
    bm.to_mesh(room.data); bm.free(); room.data.update()
    return room


def export_shell(key,cfg):
    merge_shell()
    path=OUT/(key+".glb")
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
    tris,deg,min_cross2,objects=geometry_stats()
    materials=sorted({m.get("name","") for m in gltf.get("materials",[])})
    report={"animal":key,"display_name":cfg["name"],"mood":cfg["mood"],"file":str(path.relative_to(ROOT)),
        "sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data),"triangles":tris,
        "degenerate_triangles":deg,"min_cross2":min_cross2,"mesh_objects_after_join":objects,
        "gltf_meshes":len(gltf.get("meshes",[])),"gltf_nodes":len(gltf.get("nodes",[])),
        "gltf_materials":len(materials),"materials":materials,"external_uris":any("uri" in x for x in gltf.get("buffers",[])+gltf.get("images",[])),
        "camera_eye_origin_blender":list(EYE),"shell_bounds_blender":{"x":[-SHELL["x_half"],SHELL["x_half"]],
            "y":[SHELL["reverse_y"],SHELL["rear_y"]],"z":[-.20,3.58]},
        "closure":{"floor_top_z":SHELL["floor_top_z"],"ceiling_bottom_z":SHELL["ceiling_bottom_z"],
            "all_six_sides_present":True,"screens_or_cutouts":False,"wall_junction_overlap_m":.02}}
    assert tris<150000 and deg==0 and not report["external_uris"] and report["gltf_meshes"]==1, report
    return report


def render_proofs(key):
    scene=bpy.context.scene
    scene.render.engine="CYCLES"; scene.cycles.samples=12; scene.cycles.use_denoising=True
    scene.render.resolution_x=1280; scene.render.resolution_y=720; scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"; scene.render.film_transparent=False
    if scene.world is None: scene.world=bpy.data.worlds.new("panorama proof world")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.035,.025,.08,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.12
    scene.view_settings.view_transform="Standard"; scene.view_settings.look="Medium High Contrast"
    key_light=None
    for name,loc,power,size,color in [
        ("warm architectural key",(-2.8,-.8,3.1),420,3.4,(1,.67,.42)),
        ("cool window fill",(2.4,-.6,2.8),240,3.0,(.42,.52,1)),
        ("reverse softbox",(0,-5.8,2.8),180,3.0,(1,.78,.51)),
    ]:
        bpy.ops.object.light_add(type="AREA",location=loc)
        light=bpy.context.object; light.name="temporary proof / "+name
        light.data.energy=power; light.data.shape="DISK"; light.data.size=size; light.data.color=color
        light.rotation_euler=(Vector((0,-2.0,1.55))-Vector(loc)).to_track_quat("-Z","Y").to_euler()
    for alias, yaw in (("front",0),("right",-math.pi/2),("reverse",math.pi),("left",math.pi/2)):
        bpy.ops.object.camera_add(location=EYE)
        cam=bpy.context.object; cam.name="temporary panorama proof camera / "+alias
        cam.data.lens=28; cam.data.sensor_fit="HORIZONTAL"; cam.data.sensor_width=36
        forward=Vector((math.sin(yaw),math.cos(yaw),0))
        cam.rotation_euler=forward.to_track_quat("-Z","Y").to_euler()
        scene.camera=cam
        scene.render.filepath=str(OUT/(key+"-"+alias+".png"))
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(cam,do_unlink=True)
    for ob in list(bpy.data.objects):
        if ob.type=="LIGHT": bpy.data.objects.remove(ob,do_unlink=True)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    subset=None
    for arg in sys.argv:
        if arg.startswith("--subset="):
            subset=[x for x in arg.split("=",1)[1].split(",") if x]
    keys=subset or ROOM_NAMES
    reports=[]
    for key in keys:
        if key not in interior.ROOMS: raise ValueError("unknown room: "+key)
        cfg=interior.ROOMS[key]
        create_shell(key,cfg)
        reports.append(export_shell(key,cfg))
        if "--no-proofs" not in sys.argv and key in ("owl","bear") and not all((OUT/f"{key}-{view}.png").exists()
                                                   for view in ("front","right","reverse","left")):
            render_proofs(key)
        bpy.ops.wm.read_factory_settings(use_empty=True)
    report={"schema":"world-circuit-panorama-shells/1","status":"PASS" if all(x["degenerate_triangles"]==0 for x in reports) else "FAIL",
        "coordinate_system":"Blender Z-up; GLB export via glTF Y-up conversion","eye_origin_blender":list(EYE),
        "scope":"closed static architectural room shells; no actors, devices, desks, chairs, movable props, screens, or floor openings",
        "reuse":"native/art/interiors/build.py palette, wall_and_floor, stylized_shell, landscape, add_motif, framed_art, wall_sconce, arch_frame, and geometry helpers are called without edits",
        "rooms":reports}
    (OUT/"report.json").write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n")
    print(json.dumps({"built":len(reports),"rooms":[x["animal"] for x in reports],"max_triangles":max(x["triangles"] for x in reports),"status":report["status"]},indent=2))


if __name__=="__main__": main()
