"""Author eight additional facial controls into a consolidated Blender actor.

The controls deform the same skin as the underlying head. Weights are measured
in the rest pose in metres. No expression is baked into the supplied Take.
"""
from __future__ import annotations

import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

# Horizontal distance from the midline, height, depth and influence radii.
REGIONS = {
    "brow": (.119,1.576,.283,.073,.029),
    "cheek": (.194,1.395,.241,.080,.062),
    "corner": (.131,1.280,.303,.070,.049),
    "chin": (.0,1.214,.302,.131,.100),
    "snout": (.0,1.360,.378,.077,.073),
}


def smooth(a,b,x):
    t=min(1.,max(0.,(x-a)/(b-a)))
    return t*t*(3.-2.*t)


def attach(rig,mesh,artist):
    origin=-.040 if artist.lower() in ("wolf","bat","fox") else 0.
    head_name=next(b.name for b in rig.data.bones if b.name.lower()=="head")
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.object.mode_set(mode="EDIT")
    parent=rig.data.edit_bones[head_name]
    joint_keys=[]
    for region,(dx,z,dist,_,_) in REGIONS.items():
        for side in (["L","R"] if dx else [""]):
            key="face."+region+("."+side if side else "")
            x=-dx if side=="L" else dx
            b=rig.data.edit_bones.new(key)
            b.head=(x,-dist,z+origin)
            b.tail=(x,-dist,z+origin+.028)
            b.parent=parent
            b.use_connect=False
            joint_keys.append(key)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    matrix=rig.matrix_world.inverted_safe()@mesh.matrix_world
    head=mesh.vertex_groups[head_name].index
    slots={key:mesh.vertex_groups.new(name=key).index for key in joint_keys}
    usage={key:0 for key in joint_keys}
    stats={key:0. for key in joint_keys}
    bm=bmesh.new()
    bm.from_mesh(mesh.data)
    weights=bm.verts.layers.deform.verify()
    ignore={"cornea","temple","spectacle","bronze","eye ","glint","glasses","mane","inner ear","iris","tuft","ear velvet"}
    keep=set()
    for slot,material in enumerate(mesh.data.materials):
        if any(f in material.name.lower() for f in ignore):
            keep.add(slot)
    count=0
    for v in bm.verts:
        w=v[weights]
        if w.get(head,0.)<.9999: continue
        p=matrix@v.co
        x=abs(p.x);z=p.z-origin;depth=-p.y
        if depth<.126 or x>.39 or z>1.686 or z<1.125: continue
        if any(f.material_index in keep for f in v.link_faces): continue
        # Leave the eye surface and lashes in their authored socket.
        if 1.440<z<1.552 and .042<x<.211: continue
        powers=[]
        for region,(cx,cz,_,sx,sz) in REGIONS.items():
            value=math.exp(-((x-cx)/sx)**2-((z-cz)/sz)**2)*smooth(.126,.205,depth)
            if region=="brow":
                value*=smooth(1.544,1.565,z)
            if region=="chin":
                value*=1.-smooth(1.255,1.320,z)
            if region=="snout":
                value*=smooth(.257,.335,depth)
            if value>.016:
                key="face."+region+((".L" if p.x<0 else ".R") if cx else "")
                powers.append((value,key))
        if not powers: continue
        powers.sort(reverse=True)
        powers=powers[:3]
        factor=min(1.,.957/sum(q[0] for q in powers))
        w[head]=1.-sum(t[0]*factor for t in powers)
        for strength,key in powers:
            w[slots[key]]=factor*strength
            usage[key]+=1
            stats[key]=max(stats[key],factor*strength)
        count+=1
    bm.to_mesh(mesh.data)
    bm.free()
    mesh.data.update()
    if min(usage.values())<5 or min(stats.values())<.23:
        raise ValueError(f"{artist} facial controls without meaningful deformation {stats} {usage}")
    rig["expression_version"]="wc-facial/1"
    rig["expression_vertices"]=count
    print("FACE_BIND",artist,count,min(usage.values()),min(stats.values()))
