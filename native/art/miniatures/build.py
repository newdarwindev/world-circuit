#!/usr/bin/env python3
"""Build four tactile, static World Circuit carousel miniatures."""
from __future__ import annotations

import hashlib
import json
import math
import struct
from pathlib import Path

import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/"native/project/assets/islands"
WORK=ROOT/"private/dec31/atelier/miniatures"
PALETTE={
    "ink":("#151a38",.32,.25,0.0),
    "enamel_teal":("#24bfb0",.24,.42,.06),
    "coral":("#f26f62",.28,.12,.025),
    "ivory":("#f4e7c5",.54,.02,0.0),
    "brass":("#d6a84f",.23,.82,.0),
    "sea":("#176a83",.26,.32,.04),
    "sea_light":("#40b9c0",.22,.26,.09),
    "wood":("#65434a",.55,.12,0.0),
    "paper":("#e8d2a2",.7,.0,0.0),
    "glass":("#69ddd1",.16,.18,.35),
    "frog":("#46bd69",.31,.04,.015),
    "lime":("#a8d878",.33,.0,.0),
    "rose":("#ec8caa",.36,.05,.025),
    "snow":("#d7e6f1",.65,.0,.0),
    "violet":("#7968c5",.30,.18,.08),
}
IDS=("portal-arcade","zoo-shift","game-mutation","camera-tag")


def material(name):
    hex_color,rough,metal,emission=PALETTE[name]
    def linear(v): return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
    color=tuple(linear(int(hex_color[i:i+2],16)/255) for i in (1,3,5))
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=(*color,1)
    bs.inputs["Roughness"].default_value=rough
    bs.inputs["Metallic"].default_value=metal
    if emission:
        bs.inputs["Emission Color"].default_value=(*color,1)
        bs.inputs["Emission Strength"].default_value=emission
    return m


def merge_pivot_node(name,before,pivot):
    parts=[o for o in bpy.data.objects if o not in before and o.type=="MESH"]
    if not parts: raise RuntimeError("No parts to merge for "+name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active=parts[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    ob=bpy.context.object; ob.name=name; ob.data.name=name+" mesh"
    bpy.context.scene.cursor.location=pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    ob["motion_node"]=name
    ob["motion_pivot_blender"]=[float(x) for x in pivot]
    return ob


def cube(name,loc,dim,ma,bevel=.02,rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object; o.name=name; o.dimensions=dim; o.rotation_euler=rot
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(ma)
    if bevel:
        b=o.modifiers.new("machined chamfer","BEVEL"); b.width=bevel; b.segments=2
        o.modifiers.new("weighted finish normals","WEIGHTED_NORMAL")
    return o


def sphere(name,loc,scale,ma,segments=20,rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,radius=1,location=loc)
    o=bpy.context.object; o.name=name; o.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(ma)
    for p in o.data.polygons: p.use_smooth=True
    return o


def cylinder(name,loc,radius,depth,ma,vertices=32,radius2=None,rotation=(0,0,0),bevel=.012):
    if radius2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=depth,location=loc)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=radius,radius2=radius2,depth=depth,location=loc)
    o=bpy.context.object; o.name=name; o.rotation_euler=rotation; o.data.materials.append(ma)
    if bevel:
        b=o.modifiers.new("edge glint","BEVEL"); b.width=bevel; b.segments=2
        o.modifiers.new("weighted finish normals","WEIGHTED_NORMAL")
    return o


def beam(name,a,b,width,depth,ma,bevel=.01):
    a,b=Vector(a),Vector(b); delta=b-a
    o=cube(name,(a+b)*.5,(width,depth,delta.length),ma,bevel)
    o.rotation_euler[1]=math.atan2(delta.x,delta.z)
    return o


def torus(name,loc,major,minor,ma,rotation=(0,0,0),segments=48):
    bpy.ops.mesh.primitive_torus_add(major_radius=major,minor_radius=minor,major_segments=segments,minor_segments=6,location=loc)
    o=bpy.context.object; o.name=name; o.rotation_euler=rotation; o.data.materials.append(ma)
    for p in o.data.polygons: p.use_smooth=True
    return o


def island_base(m):
    # Top is z=0 exactly, with a deep ink skirt and two restrained brass bands.
    cylinder("round island top",(0,0,-.030),1.0,.060,m["ink"],64,bevel=.018)
    cylinder("continuous island skirt",(0,0,-.105),.992,.090,m["ink"],64,bevel=.012)
    torus("upper brass perimeter",(0,0,-.015),.976,.018,m["brass"],segments=64)
    torus("lower brass reveal",(0,0,-.135),.963,.012,m["brass"],segments=64)
    torus("enamel crown pinstripe",(0,0,.008),.936,.008,m["enamel_teal"],segments=64)
    for i in range(32):
        a=math.tau*i/32; r=.976
        sphere("skirt brass fastener",(r*math.cos(a),r*math.sin(a),-.092),(.018,.018,.018),m["brass"],10,6)
    # A radial paving apron stays level with the island top.
    cylinder("circular paving inset",(0,0,.002),.90,.014,m["wood"],64,bevel=.006)
    cylinder("inner enamel floor",(0,0,.011),.865,.010,m["ink"],64,bevel=.004)
    for i in range(24):
        a=math.tau*i/24
        sphere("perimeter enamel stud",(.875*math.cos(a),.875*math.sin(a),.020),(.022,.022,.014),m["ivory"],12,8)


def lily_pad(m,x,y,z=.035,r=.17,angle=0):
    cylinder("scalloped lily raft",(x,y,z),r,.035,m["frog"],48,bevel=.012)
    # A tiny dark notch and raised central vein distinguish each pad silhouette.
    beam("lily pad split notch",(x,y-r*.62,z+.022),(x+math.cos(angle)*r*.65,y+math.sin(angle)*r*.65,z+.022),.025,.012,m["sea"],.004)
    beam("lily pad vein",(x-r*.43,y,z+.024),(x+r*.40,y,z+.024),.012,.010,m["lime"],.003)


def dock(m,x,y,length=.72,width=.40,z=.035):
    cube("harbor dock underframe",(x,y,z),(length,width,.08),m["wood"],.025)
    n=8
    for i in range(n):
        yy=y-width*.43+i*width*.86/(n-1)
        cube("individual dock plank",(x,yy,z+.054),(length-.025,width*.095,.035),m["paper" if i%3==0 else "wood"],.008)
    for xx in (x-length*.40,x+length*.40):
        cylinder("dock mooring post",(xx,y-width*.52,.14),.045,.25,m["wood"],16,bevel=.012)
        cylinder("bollard brass cap",(xx,y-width*.52,.274),.052,.035,m["brass"],20,bevel=.008)
    for side in (-1,1):
        for i in range(4):
            xx=x-length*.33+i*length*.22
            torus("mooring rope eye",(xx,y+side*width*.45,z+.078),.025,.006,m["brass"],(math.pi/2,0,0),24)


def arched_portal(m,x,y,z=.69,r=.41):
    # Round portal is built from a machined luminous ring, outer ribs and bolts.
    rot=(math.pi/2,0,0)
    cylinder("portal luminous heart",(x,y+.035,z),r*.79,.022,m["glass"],64,rotation=rot,bevel=.006)
    torus("portal inner halo",(x,y,z),r*.81,.028,m["enamel_teal"],rot,64)
    torus("portal coral halo",(x,y-.018,z),r*.94,.045,m["coral"],rot,64)
    torus("portal brass edge",(x,y-.038,z),r*1.08,.035,m["brass"],rot,64)
    for i in range(20):
        a=math.tau*i/20
        sphere("portal bezel rivet",(x+r*1.08*math.cos(a),y-.075,z+r*1.08*math.sin(a)),(.018,.014,.018),m["ivory"],10,6)
    for a in (.25,.75,1.25,1.75,2.25,2.75,3.25,3.75,4.25,4.75,5.25,5.75):
        sphere("portal orbit mote",(x+r*.62*math.cos(a),y-.02,z+r*.62*math.sin(a)),(.015,.012,.015),m["coral" if int(a*4)%2 else "ivory"],10,6)
    for side in (-1,1):
        beam("portal footing",(x+side*r*.86,y,z-.50),(x+side*r*.86,y,z-.08),.085,.10,m["ink"],.018)
        cube("portal foot gold plate",(x+side*r*.86,y-.008,z-.48),(.18,.13,.045),m["brass"],.015)


def frog_leap(m):
    # Original small frog, stretched into a clear mid-leap pose over lily pads.
    sphere("frog torso",(.39,-.43,.30),(.18,.22,.17),m["frog"])
    sphere("frog head",(.40,-.53,.48),(.19,.18,.17),m["frog"])
    sphere("frog belly",(.40,-.586,.31),(.12,.07,.11),m["lime"])
    for dx in (-.115,.115):
        sphere("frog raised eye stalk",(.40+dx,-.59,.63),(.052,.055,.105),m["frog"],16,10)
        sphere("frog ivory eye",(.40+dx,-.633,.66),(.047,.025,.050),m["ivory"],16,10)
        sphere("frog dark pupil",(.40+dx,-.656,.663),(.020,.012,.028),m["ink"],12,8)
        sphere("frog catchlight",(.393+dx,-.666,.677),(.008,.006,.009),m["ivory"],8,6)
    beam("frog curved smile",(.30,-.655,.45),(.50,-.655,.45),.012,.010,m["ink"],.003)
    # Folded rear legs and reaching front feet.
    for side in (-1,1):
        x=.39+side*.11
        beam("frog spring thigh",(x,0.0,.26),(x+side*.14,.02,.16),.075,.065,m["frog"],.028)
        beam("frog long rear shin",(x+side*.14,.02,.16),(.48+side*.06,-.28,.085),.052,.05,m["lime"],.018)
        sphere("frog rear toe",(.48+side*.06,-.30,.085),(.055,.035,.025),m["coral"],12,8)
        beam("frog reaching arm",(.40+side*.13,-.52,.40),(.40+side*.22,-.66,.34),.038,.04,m["frog"],.012)
        sphere("frog hand",(.40+side*.22,-.66,.34),(.045,.045,.035),m["lime"],12,8)


def build_portal(m):
    island_base(m)
    # Canal moat is etched into the paving; docks and bollards define a harbor.
    for i in range(12):
        a=math.tau*i/12
        x,y=.73*math.cos(a),.73*math.sin(a)
        torus("canal ripple inlay",(x,y,.025),.065,.008,m["sea_light"],segments=24)
    dock(m,-.12,.42,.76,.34,.03)
    arched_portal(m,-.10,.24,.72,.39)
    for x,y,r in ((.31,-.45,.17),(.54,-.21,.13),(.17,-.63,.12)):
        lily_pad(m,x,y,.045,r,x*4)
    before=set(bpy.data.objects)
    frog_leap(m)
    merge_pivot_node("Leap",before,(.40,-.48,.39))
    # Four lantern pylons bridge the harbor and portal landing.
    for x,y in ((-.65,.43),(.65,.42),(-.64,-.20),(.65,.15)):
        cylinder("harbor lamp plinth",(x,y,.16),.075,.25,m["ink"],20)
        cylinder("harbor lamp brass collar",(x,y,.30),.088,.04,m["brass"],20)
        sphere("harbor lantern glass",(x,y,.43),(.07,.07,.09),m["glass"],16,10)
        cylinder("lantern cap",(x,y,.53),.09,.05,m["brass"],20,radius2=.05)
    # A pair of wave crests and pearl buoys articulate the outer edge.
    for i in range(7):
        a=math.tau*i/7+.2; x=.76*math.cos(a); y=.76*math.sin(a)
        sphere("harbor pearl buoy",(x,y,.065),(.035,.035,.035),m["ivory"],12,8)
        torus("buoy wake ring",(x,y,.028),.07,.006,m["sea_light"],segments=24)


def conveyor(m,x,y,z=.25,length=.94):
    cube("conveyor shadow chassis",(x,y,z),(length,.30,.15),m["ink"],.045)
    cube("conveyor teal apron",(x,y-.012,z+.05),(length-.08,.31,.07),m["enamel_teal"],.025)
    cube("parcel belt",(x,y-.012,z+.093),(length-.10,.27,.025),m["ink"],.010)
    for i in range(11):
        xx=x-length*.44+i*length*.088
        cylinder("conveyor roller",(xx,y,z+.102),.030,.25,m["brass" if i%3==0 else "ivory"],16,rotation=(math.pi/2,0,0),bevel=.005)
    for side in (-1,1):
        cube("roller side guard",(x,y+side*.155,z+.12),(length,.025,.07),m["brass"],.008)
    for xx in (x-length*.38,x+length*.38):
        cylinder("conveyor drive hub",(xx,y-.18,z+.08),.055,.035,m["brass"],20,rotation=(math.pi/2,0,0),bevel=.006)


def parcel(m,loc,size,accent):
    x,y,z=loc; sx,sy,sz=size
    cube("parcel wrapped carton",loc,size,m["paper"],.018)
    cube("parcel cross ribbon",(x,y-.003,z+sz*.5+.002),(sx*.14,sy+.008,.008),accent,.003)
    cube("parcel side strap",(x,y-sy*.5-.006,z),(sx*.14,.008,sz*.96),accent,.003)
    cube("parcel blank label",(x+sx*.20,y-sy*.5-.009,z+sz*.12),(sx*.28,.012,sz*.22),m["ivory"],.004)
    sphere("parcel wax seal",(x-sx*.27,y-sy*.5-.013,z+sz*.28),(.025,.010,.025),m["coral"],12,8)


def warehouse(m):
    # A harbor-side sorting shed with a ribbed awning and glazed clerestory.
    cube("sorting shed lower hull",(.23,.43,.49),(.90,.42,.75),m["ink"],.045)
    cube("sorting shed facade enamel",(.23,.203,.52),(.78,.035,.60),m["enamel_teal"],.018)
    for x in (-.18,.07,.32,.57):
        cube("shed facade upright",(x,.174,.50),(.032,.04,.61),m["brass"],.007)
        for z in (.37,.60,.76): sphere("shed rivet",(x,.145,z),(.014,.012,.014),m["ivory"],8,6)
    cube("shed awning lintel",(.23,.12,.86),(1.00,.15,.10),m["coral"],.025)
    for x in (-.24,-.04,.16,.36,.56,.76):
        cube("shed awning rib",(x,.08,.90),(.025,.22,.025),m["brass"],.005,rot=(.0,.18,0))
    # Sawtooth roofline makes the workshop legible at carousel scale.
    beam("shed roof left",(-.27,.37,.92),(.20,.37,1.16),.10,.53,m["wood"],.018)
    beam("shed roof right",(.20,.37,1.16),(.72,.37,.92),.10,.53,m["coral"],.018)
    cube("roof ridge brass cap",(.20,.08,1.17),(.12,.60,.06),m["brass"],.018)
    for x in (-.12,.52):
        cube("clerestory pane",(x,.105,1.02),(.20,.025,.15),m["glass"],.012)
        cube("clerestory mullion",(x,.08,1.02),(.025,.035,.16),m["brass"],.006)
    # Sorting chute and two marked-but-textless dispatch bays.
    for x,ma in ((-.02,m["coral"]),(.45,m["ivory"])):
        cube("dispatch bay panel",(x,.162,.32),(.31,.04,.20),ma,.018)
        torus("dispatch bay ring",(x,.132,.33),.055,.010,m["brass"],(math.pi/2,0,0),28)


def crane(m):
    for x in (-.69,-.69+.95):
        beam("harbor crane upright",(x,.53,.09),(x,.53,1.23),.075,.08,m["brass"],.014)
        cube("crane foot shoe",(x,.53,.12),(.17,.18,.12),m["ink"],.022)
    beam("crane high gantry",(-.69,.53,1.22),(.26,.53,1.22),.085,.10,m["ink"],.018)
    beam("crane coral trim",(-.69,.475,1.18),(.26,.475,1.18),.018,.018,m["coral"],.004)
    for i in range(5):
        x=-.60+i*.18
        cylinder("gantry trolley wheel",(x,.43,1.16),.045,.04,m["brass"],16,rotation=(math.pi/2,0,0),bevel=.006)
    beam("crane hoist cable",(-.17,.49,1.12),(-.17,.49,.78),.018,.018,m["ivory"],.003)
    torus("crane lifting hook",(-.17,.49,.75),.055,.014,m["coral"],(math.pi/2,0,0),24)


def build_zoo(m):
    island_base(m)
    dock(m,.0,.48,.82,.35,.03)
    warehouse(m)
    conveyor(m,.05,-.39,.23,.90)
    for i,(x,y,z,ma) in enumerate(((-.39,-.39,.42,m["coral"]),(.02,-.39,.45,m["ivory"]),(.40,-.39,.41,m["enamel_teal"]))):
        before=set(bpy.data.objects)
        parcel(m,(x,y,z),(.19,.19,.17),ma)
        if i==1: merge_pivot_node("Parcel",before,(x,y,z))
    # A hoist on the left and cargo stacks on the right create a tall harbor silhouette.
    crane(m)
    for i,(x,y,z) in enumerate(((.67,.18,.16),(.70,.18,.34),(.68,.18,.51))):
        cube("stacked cargo crate",(x,y,z),(.22,.23,.27),m["wood" if i%2 else "paper"],.018)
        for dx in (-.06,0,.06): cube("crate face slat",(x+dx,y-.122,z),(.014,.012,.22),m["brass"],.003)
        for zz in (z-.10,z+.10): cube("crate band",(x,y-.13,zz),(.23,.014,.018),m["coral"],.004)
    # Small route lights run from the harbor boards to the dispatch bay.
    for i in range(5):
        x=-.65+i*.30
        cylinder("route marker stem",(x,-.68,.11),.018,.15,m["brass"],12)
        sphere("route marker lamp",(x,-.68,.20),(.035,.035,.035),m["glass"],12,8)


def ridge_mesh(name,profile,y,depth,ma):
    n=len(profile); xs=[-0.82+i*1.64/(n-1) for i in range(n)]
    verts=[(x,y,z) for x,z in zip(xs,profile)]+[(x,y+depth,z) for x,z in zip(xs,profile)]
    verts += [(-.82,y,.03),(.82,y,.03),(-.82,y+depth,.03),(.82,y+depth,.03)]
    f0,f1,b0,b1=2*n,2*n+1,2*n+2,2*n+3
    faces=[tuple([f0,*range(n),f1]),tuple([b0,*range(2*n-1,n-1,-1),b1]),(f0,b0,0),(f1,n-1,b1)]
    for i in range(n-1): faces.append((i,n+i,n+i+1,i+1))
    mesh=bpy.data.meshes.new(name+" mesh"); mesh.from_pydata(verts,[],faces); mesh.materials.append(ma); mesh.update()
    obj=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(obj)
    return obj


def rule_card(m,loc,rot,shape):
    x,y,z=loc
    cube("floating enamel rule card",loc,(.27,.045,.36),m["paper"],.024,rot=rot)
    cube("card ink inset",(x,y-.026,z),(.215,.012,.29),m["ink"],.012,rot=rot)
    if shape=="diamond":
        cube("card diamond rule",(x,y-.038,z),(.11,.016,.11),m["enamel_teal"],.008,rot=(rot[0],rot[1],rot[2]+math.pi/4))
    elif shape=="circle":
        torus("card circle rule",(x,y-.04,z),.065,.014,m["coral"],(math.pi/2+rot[0],rot[1],rot[2]),24)
    else:
        for i in range(3): cube("card rule bars",(x,y-.04,z-.055+i*.055),(.14,.012,.012),m["brass"],.003,rot=rot)
    for dx in (-.085,.085):
        for dz in (-.135,.135): sphere("card corner rivet",(x+dx,y-.04,z+dz),(.012,.01,.012),m["brass"],8,6)


def build_mutation(m):
    island_base(m)
    # Layered circular mountain escarpment wraps the little observatory.
    ridge_mesh("far midnight mountain chain",[.12,.31,.16,.44,.20,.37,.14,.48,.20,.31,.10],.49,.18,m["violet"])
    ridge_mesh("near enamel mountain chain",[.08,.20,.10,.33,.12,.25,.10,.31,.12,.22,.08],.37,.16,m["sea"])
    for x,z in ((-.43,.38),(-.12,.50),(.25,.43),(.58,.35)):
        sphere("ivory mountain snow glint",(x,.32,z),(.06,.028,.028),m["snow"],12,8)
    cylinder("observatory plinth",(0,.12,.28),.39,.45,m["ink"],64,bevel=.025)
    cylinder("observatory lower brass gallery",(0,.12,.49),.43,.065,m["brass"],64,bevel=.012)
    cylinder("observatory enamel drum",(0,.12,.71),.34,.43,m["enamel_teal"],64,bevel=.018)
    for i in range(12):
        a=math.tau*i/12
        x=.346*math.cos(a); y=.12+.346*math.sin(a)
        cube("observatory wall rib",(x,y,.71),(.045,.045,.38),m["ink"],.010,rot=(0,0,a))
        sphere("observatory brass bolt",(.36*math.cos(a),.12+.36*math.sin(a),.57),(.022,.022,.022),m["brass"],10,6)
    cylinder("observatory crown",(0,.12,.95),.39,.075,m["ink"],64,bevel=.018)
    cylinder("observatory glass dome",(0,.12,1.04),.31,.13,m["glass"],48,radius2=.23,bevel=.008)
    cylinder("dome brass finial",(0,.12,1.13),.055,.08,m["brass"],20,bevel=.006)
    # Three rule cards orbit a brass gyroscope in different planes.
    torus("mutation orbit equator",(0,.12,.83),.57,.016,m["brass"],(math.pi/2,0,0),64)
    torus("mutation orbit meridian",(0,.12,.83),.50,.014,m["coral"],(0,math.pi/2,0),64)
    card_layout=((-0.58,-.43,.72,"diamond",-.12),(0,-.61,.82,"circle",0),(.58,-.43,.72,"bars",.12))
    for i,(x,y,z,shape,tilt) in enumerate(card_layout,1):
        before=set(bpy.data.objects)
        rule_card(m,(x,y,z),(0,0,tilt),shape)
        merge_pivot_node("Rule"+str(i),before,(x,y,z))
        beam("card display standoff",(x*.78,y*.70,.79),(x,y,z-.19),.025,.025,m["brass"],.005)
    # Geometric observatory antenna and star marks.
    beam("telescope barrel",(-.22,.18,1.01),(-.43,-.04,1.30),.10,.10,m["ink"],.018)
    cylinder("telescope objective rim",(-.43,-.04,1.30),.085,.05,m["brass"],32,rotation=(.45,0,0),bevel=.008)
    sphere("telescope objective",(-.43,-.06,1.30),(.055,.02,.055),m["glass"],16,10)
    beam("telescope cradle",(-.12,.12,.95),(-.32,.10,.95),.07,.07,m["brass"],.012)
    for i in range(8):
        a=math.tau*i/8
        sphere("observatory star",(.79*math.cos(a),.79*math.sin(a),.05),(.018,.018,.018),m["ivory"],8,6)


def pennant(m,a,z):
    # Faceted triangular pennant on a scaled mast.
    x=.79*math.cos(a); y=.79*math.sin(a)
    beam("chase course pennant pole",(x,y,.10),(x,y,z),.025,.025,m["brass"],.005)
    x2=x+.16*math.cos(a); y2=y+.16*math.sin(a)
    verts=[(x,y,z-.04),(x2,y2,z-.01),(x,y,z-.18)]
    mesh=bpy.data.meshes.new("harbor pennant mesh"); mesh.from_pydata(verts,[],[(0,1,2)])
    mesh.materials.append(m["coral"] if int(a*12)%2 else m["enamel_teal"]); mesh.update()
    ob=bpy.data.objects.new("triangular chase pennant",mesh); bpy.context.collection.objects.link(ob)


def build_camera(m):
    island_base(m)
    dock(m,0,.50,.78,.32,.03)
    # A compact film camera is the unmistakable vertical hero silhouette.
    cube("camera lower pedestal",(0,.10,.26),(.62,.48,.34),m["wood"],.06)
    cylinder("camera rotating yoke",(0,.10,.47),.28,.20,m["brass"],48,bevel=.02)
    before=set(bpy.data.objects)
    cube("camera enamel body",(0,.12,.91),(.68,.45,.68),m["ink"],.08)
    cube("camera side enamel panel",(.352,.11,.91),(.035,.30,.42),m["enamel_teal"],.012)
    for side in (-1,1):
        x=side*.25
        # twin film reels, open spokes and hub pins
        cylinder("camera reel axle",(x,.10,1.19),.045,.18,m["brass"],20,rotation=(math.pi/2,0,0),bevel=.008)
        torus("camera film reel rim",(x,.10,1.19),.205,.025,m["brass"],(math.pi/2,0,0),48)
        for i in range(8):
            a=math.tau*i/8
            beam("camera reel spoke",(x+.025*math.cos(a),.10,1.19+.025*math.sin(a)),(x+.178*math.cos(a),.10,1.19+.178*math.sin(a)),.018,.018,m["ivory"],.004)
            sphere("reel perforation",(x+.14*math.cos(a),.10+side*.006,1.19+.14*math.sin(a)),(.018,.012,.018),m["ink"],10,6)
        cylinder("reel central boss",(x,.10+side*.018,1.19),.055,.045,m["coral"],24,rotation=(math.pi/2,0,0),bevel=.008)
    # Lens stack points toward the front (-Y), with layered brass rings.
    rot=(math.pi/2,0,0)
    cylinder("lens mounting plate",(0,-.115,.91),.245,.085,m["brass"],48,rotation=rot,bevel=.012)
    cylinder("lens barrel rear",(0,-.205,.91),.205,.16,m["ink"],48,rotation=rot,bevel=.015)
    cylinder("lens barrel forward",(0,-.31,.91),.18,.12,m["brass"],48,rotation=rot,bevel=.012)
    torus("lens focus ring",(0,-.39,.91),.158,.018,m["coral"],rot,48)
    cylinder("lens glass",(0,-.405,.91),.145,.018,m["glass"],48,rotation=rot,bevel=.004)
    sphere("lens specular iris",(0,-.418,.91),(.078,.012,.078),m["violet"],20,12)
    for i in range(12):
        a=math.tau*i/12
        sphere("lens brass screw",(.225*math.cos(a),-.17,.91+.225*math.sin(a)),(.015,.012,.015),m["ivory"],10,6)
    # Side buttons and a leather-wrapped hand grip.
    for i in range(3):
        sphere("camera side control",(.382,-.02,.78+i*.12),(.025,.035,.025),m["coral" if i==0 else "ivory"],12,8)
    cube("camera leather grip",(-.385,.08,.90),(.10,.27,.45),m["wood"],.035)
    for i in range(5): cube("camera grip ribs",(-.442,-.015,.74+i*.07),(.018,.18,.018),m["brass"],.006)
    cube("camera viewfinder",(-.23,.17,1.24),(.16,.18,.12),m["enamel_teal"],.025)
    merge_pivot_node("Lens",before,(0,.10,.47))
    # Route loop, gates and pennants create a miniature chase course.
    for rad in (.62,.70): torus("camera chase course lane",(0,-.02,.035),rad,.012,m["coral" if rad<.66 else "ivory"],segments=48)
    for i in range(8):
        a=math.tau*i/8
        if i in (0,2,4): pennant(m,a,1.12 if i==2 else .62)
        x=.60*math.cos(a); y=.60*math.sin(a)
        cylinder("course marker stanchion",(x,y,.11),.025,.16,m["brass"],12)
        sphere("course marker lamp",(x,y,.205),(.04,.04,.04),m["glass"],12,8)
    # Harbor bollards on the course and small spray/wake beads.
    for i in range(8):
        a=math.tau*i/8
        x=.80*math.cos(a); y=.80*math.sin(a)
        torus("camera harbor wake",(x,y,.027),.055,.006,m["sea_light"],segments=16)
        if i%3==0: cylinder("harbor bollard",(x,y,.09),.035,.16,m["wood"],14,bevel=.006)


def mesh_triangles():
    deps=bpy.context.evaluated_depsgraph_get(); total=0
    for o in bpy.data.objects:
        if o.type=="MESH":
            e=o.evaluated_get(deps); me=e.to_mesh()
            total+=sum(max(0,len(p.vertices)-2) for p in me.polygons)
            e.to_mesh_clear()
    return total


def merge_room(key):
    objs=[o for o in bpy.data.objects if o.type=="MESH" and not o.get("motion_node")]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.convert(target="MESH")
    objs=[o for o in bpy.data.objects if o.type=="MESH" and not o.get("motion_node")]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join()
    ob=bpy.context.object; ob.name="Static island"
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    ob["island_id"]=key
    ob["island_radius_limit"]=1.06
    ob["skirt_bottom_z"]=-.15


def export_island(key):
    path=OUT/(key+".glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active=None
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_apply=True,export_yup=True,
        export_cameras=False,export_lights=False,export_animations=False,export_skins=False,
        export_extras=True,export_materials="EXPORT")
    data=path.read_bytes(); magic,version,total=struct.unpack_from("<4sII",data,0)
    assert magic==b"glTF" and version==2 and total==len(data)
    jl,jt=struct.unpack_from("<I4s",data,12); assert jt==b"JSON"
    gltf=json.loads(data[20:20+jl].decode())
    tris=mesh_triangles(); positions=[]
    for mesh in gltf.get("meshes",[]):
        for prim in mesh["primitives"]:
            ac=gltf["accessors"][prim["attributes"]["POSITION"]]
            positions.append((ac["min"],ac["max"]))
    mins=[min(p[0][i] for p in positions) for i in range(3)]
    maxs=[max(p[1][i] for p in positions) for i in range(3)]
    world_verts=[o.matrix_world@v.co for o in bpy.data.objects if o.type=="MESH" for v in o.data.vertices]
    radius=max(math.hypot(v.x,v.y) for v in world_verts)
    min_z=min(v.z for v in world_verts); max_z=max(v.z for v in world_verts); height=max_z-min_z
    mats=len(gltf.get("materials",[])); nodes=gltf.get("nodes",[])
    by_name={n.get("name"):n for n in nodes}
    expected={
        "portal-arcade":{"Leap":(.40,.39,.48)},
        "zoo-shift":{"Parcel":(.02,.45,.39)},
        "game-mutation":{"Rule1":(-.58,.72,.43),"Rule2":(0,.82,.61),"Rule3":(.58,.72,.43)},
        "camera-tag":{"Lens":(0,.47,-.10)},
    }[key]
    pivots={}
    for name,want in expected.items():
        node=by_name.get(name)
        assert node is not None, {"missing_motion_node":name,"nodes":[n.get("name") for n in nodes]}
        got=node.get("translation",[0,0,0])
        assert all(abs(got[i]-want[i])<.002 for i in range(3)), {name:got,"expected":want}
        assert node.get("rotation", [0,0,0,1]) == [0,0,0,1], (name, node.get("rotation"))
        assert node.get("scale", [1,1,1]) == [1,1,1]
        pivots[name]=got
    static_node=by_name.get("Static island",{})
    static_transform={k:static_node[k] for k in ("translation","rotation","scale") if k in static_node}
    report={"id":key,"file":str(path.relative_to(ROOT)),"sha256":hashlib.sha256(data).hexdigest(),
        "bytes":len(data),"triangles":tris,"gltf_meshes":len(gltf.get("meshes",[])),
        "gltf_nodes":len(nodes),"materials":mats,"material_names":[m["name"] for m in gltf.get("materials",[])],
        "gltf_cameras":len(gltf.get("cameras",[])),"gltf_lights":sum(1 for n in nodes if "KHR_lights_punctual" in n),
        "external_uris":any("uri" in v for v in gltf.get("buffers",[])+gltf.get("images",[])),
        "static_transform":static_transform,"motion_pivots_gltf":pivots,"accessor_bounds_min":mins,"accessor_bounds_max":maxs,
        "xy_radius_from_world_vertices":round(radius,4),"world_z_bounds":[round(min_z,4),round(max_z,4)],"z_span_from_world_vertices":round(height,4)}
    assert 18_000<=tris<=48_000,report
    assert mats<=26 and len(gltf.get("meshes",[]))<=5,report
    assert not static_transform and not report["gltf_cameras"] and not report["gltf_lights"] and not report["external_uris"],report
    assert radius<=1.06 and abs(min_z+.15)<.025,report
    assert 1.30<=height<=1.575,report
    return report


def render_proof(key):
    scene=bpy.context.scene; scene.render.engine="CYCLES"; scene.cycles.samples=12; scene.cycles.use_denoising=True
    scene.render.resolution_x=1300; scene.render.resolution_y=1100; scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"; scene.render.filepath=str(WORK/(key+"-proof.png"))
    scene.view_settings.view_transform="Standard"; scene.view_settings.look="Medium High Contrast"
    if scene.world is None: scene.world=bpy.data.worlds.new("proof world")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get("Background"); bg.inputs["Color"].default_value=(.035,.045,.11,1); bg.inputs["Strength"].default_value=.24
    bpy.ops.object.camera_add(location=(0,-4,2.2)); cam=bpy.context.object; cam.name="proof camera only"
    target=Vector((0,0,.56)); cam.rotation_euler=(target-Vector(cam.location)).to_track_quat("-Z","Y").to_euler()
    cam.data.sensor_fit="VERTICAL"; cam.data.lens=50; cam.data.sensor_width=32.5; scene.camera=cam
    for name,loc,power,size,color in (("warm key",(-3,-3,4),450,3.5,(1.0,.72,.48)),
                                      ("cool fill",(2,1,3.4),260,2.8,(.42,.62,1.0)),
                                      ("front glint",(3,-3,1.8),85,2.0,(1.0,.84,.66))):
        bpy.ops.object.light_add(type="AREA",location=loc); l=bpy.context.object; l.name=name
        l.data.energy=power; l.data.shape="DISK"; l.data.size=size; l.data.color=color
        l.rotation_euler=(Vector((0,0,.45))-Vector(loc)).to_track_quat("-Z","Y").to_euler()
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(WORK/(key+"-review.blend")))


def main():
    OUT.mkdir(parents=True,exist_ok=True); WORK.mkdir(parents=True,exist_ok=True)
    mats={n:material(n) for n in PALETTE}; reports=[]
    builders={"portal-arcade":build_portal,"zoo-shift":build_zoo,"game-mutation":build_mutation,"camera-tag":build_camera}
    for key in IDS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mats={n:material(n) for n in PALETTE}
        # Each gameplay-specific builder authors a complete island.
        builders[key](mats)
        tris=mesh_triangles()
        merge_room(key)
        reports.append(export_island(key))
        render_proof(key)
    manifest={"schema":"wc-carousel-miniatures/1","palette_hex":{"ink":"#151a38","enamel_teal":"#24bfb0","coral":"#f26f62","ivory":"#f4e7c5","brass":"#d6a84f"},
        "authoring":"Blender 4.5.8 static geometry, stock glTF 2.0 binary, no external assets",
        "contract":{"top_z":0,"skirt_bottom_z":-.15,"radius_limit":1.06,"camera_position":[0,-4,2.2],"camera_target":[0,0,.56]},"islands":reports}
    (ROOT/"native/art/miniatures/manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps({"islands":len(reports),"max_bytes":max(r["bytes"] for r in reports),"max_triangles":max(r["triangles"] for r in reports)},indent=2))


if __name__=="__main__": main()
