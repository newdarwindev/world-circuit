#!/usr/bin/env python3
"""Add action-only articulated lower limbs to existing studio character GLBs.

Outputs are isolated review assets; this script does not modify its inputs.
Run with the private Blender 4.5.8 binary:
  Blender --background --python build_mobile_lower_bodies.py
"""
import bpy, math, os, json
from mathutils import Vector

ROOT = str(__import__("pathlib").Path(__file__).resolve().parents[3])
IN = ROOT + "/native/project/cast"
OUT = ROOT + "/native/experiments/moving-rigs/assets"
os.makedirs(OUT, exist_ok=True)
ACTORS = {
    "cat": {"fur": "Cat short plush coat", "cloth": "Cat tailored cloth", "x": .18, "round": False},
    "lion": {"fur": "Lion short plush coat", "cloth": "Lion tailored cloth", "x": .18, "round": False},
    "leopard": {"fur": "Leopard short plush coat", "cloth": "Leopard tailored cloth", "x": .18, "round": False},
    "tiger": {"fur": "Tiger short plush coat", "cloth": "Tiger tailored cloth", "x": .18, "round": False},
    "bear": {"fur": "Bear Fur", "cloth": "Bear Jacket", "x": .22, "round": True},
    "panda": {"fur": "Panda Fur", "cloth": "Panda Jacket", "x": .22, "round": True},
}

def clear():
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
    for data in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.actions):
        for item in list(data):
            if item.users == 0: data.remove(item)

def find_armature():
    return next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')

def add_bones(rig, config):
    x=config['x']
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    bones = {}
    parent_name = 'Spine' if config['round'] else 'pelvis'
    for s, sign in (("L", -1), ("R", 1)):
        xx = sign*x
        # The actor faces -Y. Knees track slightly forward; broad paws land toe-first.
        if config['round']:
            chain = [(f"thigh.{s}",(xx,.05,.42),(xx,-.26,.29),parent_name),
                     (f"shin.{s}",(xx,-.26,.29),(xx,-.43,.12),f"thigh.{s}"),
                     (f"foot.{s}",(xx,-.43,.12),(xx,-.65,.10),f"shin.{s}")]
        else:
            chain = [(f"thigh.{s}",(xx,.055,.48),(xx*1.08,-.005,.265),parent_name),
                     (f"shin.{s}",(xx*1.08,-.005,.265),(xx*1.06,-.105,.125),f"thigh.{s}"),
                     (f"foot.{s}",(xx*1.06,-.105,.125),(xx*1.06,-.315,.105),f"shin.{s}")]
        for name, head, tail, parent in chain:
            if name in rig.data.bones: continue
            b = rig.data.edit_bones.new(name); b.head=head; b.tail=tail
            b.parent=rig.data.edit_bones.get(parent)
            b.use_deform = True
            bones[name]=(Vector(head),Vector(tail))
    bpy.ops.object.mode_set(mode='OBJECT')
    return bones

def segment_mesh(name, a, b, r0, r1, group, verts, faces, weights, rings=9, sides=16):
    a,b=Vector(a),Vector(b); axis=(b-a).normalized()
    u=axis.cross(Vector((0,1,0)))
    if u.length < .01: u=axis.cross(Vector((1,0,0)))
    u.normalize(); v=axis.cross(u).normalized()
    start=len(verts)
    for j in range(rings+1):
        t=j/rings; c=a.lerp(b,t); rad=r0*(1-t)+r1*t
        for i in range(sides):
            ang=2*math.pi*i/sides
            p=c+rad*(u*math.cos(ang)+v*math.sin(ang))
            verts.append(tuple(p)); weights.append((group,1.0))
    for j in range(rings):
        for i in range(sides):
            p=start+j*sides+i; q=start+j*sides+(i+1)%sides
            faces.append((p,p+sides,q+sides,q))

def ellipsoid(name, center, scale, group, verts, faces, weights, rings=12, sides=20):
    start=len(verts); cx,cy,cz=center; sx,sy,sz=scale
    for j in range(rings+1):
        phi=math.pi*j/rings
        for i in range(sides):
            th=2*math.pi*i/sides
            verts.append((cx+sx*math.sin(phi)*math.cos(th),cy+sy*math.sin(phi)*math.sin(th),cz+sz*math.cos(phi)))
            weights.append((group,1.0))
    for j in range(rings):
        for i in range(sides):
            p=start+j*sides+i;q=start+j*sides+(i+1)%sides
            faces.append((p,p+sides,q+sides,q))

def make_limbs(actor, config, rig):
    fur=bpy.data.materials.get(config['fur']); cloth=bpy.data.materials.get(config['cloth'])
    if fur is None or cloth is None: raise RuntimeError(actor+" missing original fur/cloth materials")
    # Reweight the source sculpt's exact seated thigh and paw shells. This
    # preserves their original shape, materials, and bind-pose silhouette.
    source_mesh = next(o for o in bpy.context.scene.objects if o.type=='MESH' and o.vertex_groups and o.parent==rig)
    pelvis = source_mesh.vertex_groups.get('pelvis') or source_mesh.vertex_groups.get('Root') or source_mesh.vertex_groups.get('Spine')
    thigh_groups={s:source_mesh.vertex_groups.new(name='thigh.'+s) for s in ('L','R')}
    foot_groups={s:source_mesh.vertex_groups.new(name='foot.'+s) for s in ('L','R')}
    shin_groups={s:source_mesh.vertex_groups.new(name='shin.'+s) for s in ('L','R')}
    adjacency=[[] for _ in source_mesh.data.vertices]
    for edge in source_mesh.data.edges:
        a,b=edge.vertices;adjacency[a].append(b);adjacency[b].append(a)
    seen=set()
    for seed in range(len(adjacency)):
        if seed in seen: continue
        stack=[seed];seen.add(seed);ids=[]
        while stack:
            q=stack.pop();ids.append(q)
            for n in adjacency[q]:
                if n not in seen: seen.add(n);stack.append(n)
        if len(ids)<100: continue
        pts=[source_mesh.data.vertices[i].co for i in ids]
        bounds=[(min(p[k] for p in pts),max(p[k] for p in pts)) for k in range(3)]
        center=[(a+b)*.5 for a,b in bounds]
        half=[(b-a)*.5 for a,b in bounds]
        # Classify complete disconnected sculpt components. This avoids
        # accidentally selecting nearby jacket, cuff, or torso vertices.
        for s,sign in (('L',-1),('R',1)):
            cx=sign*config['x']
            targets=[]
            if config['round']:
                targets=[('thigh', (cx,-.01,.29),(.235,.31,.16)),
                         ('shin',(cx,-.25,.16),(.15,.20,.12)),
                         ('foot',(cx,-.42,.105),(.17,.24,.095))]
            else:
                targets=[('thigh',(cx,-.06,.34),(.17,.24,.24)),
                         ('foot',(cx,-.25,.11),(.14,.20,.075))]
            for kind,c,h in targets:
                if all(abs(center[k]-c[k])<.025 and abs(half[k]-h[k])<.03 for k in range(3)):
                    group={'thigh':thigh_groups[s],'shin':shin_groups[s],'foot':foot_groups[s]}[kind]
                    if pelvis:
                        pelvis.add(ids,.15,'REPLACE')
                    group.add(ids,.85,'REPLACE')
                    break

    verts=[]; faces=[]; weights=[]; face_material=[]
    for s,sign in (("L",-1),("R",1)):
        x=sign*config['x']; thigh=f"thigh.{s}"; shin=f"shin.{s}"; foot=f"foot.{s}"
        # A short forward-facing calf emerges below the existing rounded thigh.
        if not config['round']:
            before=len(faces)
            segment_mesh(shin,(x*1.08,-.245,.285),(x*1.06,-.285,.115),.073,.058,shin,verts,faces,weights,10,18)
            face_material += [0]*(len(faces)-before)
        # Paw shells and toe pads remain part of the original sculpt.
    if faces:
        mesh=bpy.data.meshes.new(actor+" mobile lower mesh"); mesh.from_pydata(verts,[],faces); mesh.update()
        obj=bpy.data.objects.new(actor+" mobile lower",mesh); bpy.context.collection.objects.link(obj)
        mesh.materials.append(fur); mesh.materials.append(cloth)
        for p,mi in zip(mesh.polygons,face_material): p.material_index=mi; p.use_smooth=True
        names=sorted({g for g,w in weights})
        groups={n:obj.vertex_groups.new(name=n) for n in names}
        for idx,(g,w) in enumerate(weights): groups[g].add([idx],w,'REPLACE')
        mod=obj.modifiers.new("studio action skin","ARMATURE"); mod.object=rig; mod.use_vertex_groups=True
        obj.parent=rig

def export(actor):
    clear()
    bpy.ops.import_scene.gltf(filepath=f"{IN}/{actor}.glb")
    rig=find_armature(); add_bones(rig,ACTORS[actor]); make_limbs(actor,ACTORS[actor],rig)
    bpy.context.scene.render.threads_mode='FIXED'; bpy.context.scene.render.threads=2
    for o in bpy.context.scene.objects: o.select_set(o.type in ('ARMATURE','MESH'))
    bpy.context.view_layer.objects.active=rig
    path=f"{OUT}/{actor}_mobile.glb"
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',use_selection=True,export_animations=True,export_skins=True,export_yup=True,export_apply=False,export_attributes=True)
    return path

if __name__=='__main__':
    results=[]
    requested = [x for x in __import__('sys').argv if x in ACTORS] or list(ACTORS)
    for actor in requested:
        results.append({"actor":actor,"file":export(actor)})
    with open(OUT+"/manifest.json","w") as f: json.dump({"schema":"moving-rigs-v1","outputs":results},f,indent=2)
