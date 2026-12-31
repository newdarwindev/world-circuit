import bpy,json
from collections import defaultdict
ROOT=str(__import__("pathlib").Path(__file__).resolve().parents[3])
out=[]
for actor in ('cat','bear'):
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=f'{ROOT}/native/project/cast/{actor}.glb')
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
    mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH' and o.parent==rig)
    adj=[[] for _ in mesh.data.vertices]
    for e in mesh.data.edges:
        a,b=e.vertices;adj[a].append(b);adj[b].append(a)
    seen=set();components=[]
    for v in range(len(adj)):
        if v in seen:continue
        stack=[v];seen.add(v);ids=[]
        while stack:
            q=stack.pop();ids.append(q)
            for n in adj[q]:
                if n not in seen:seen.add(n);stack.append(n)
        if len(ids)<8:continue
        pts=[mesh.data.vertices[i].co for i in ids]
        bounds=[[min(p[i] for p in pts),max(p[i] for p in pts)] for i in range(3)]
        mids=defaultdict(int)
        iset=set(ids)
        for poly in mesh.data.polygons:
            if poly.vertices and poly.vertices[0] in iset:mids[mesh.data.materials[poly.material_index].name]+=len(poly.vertices)
        components.append({'n':len(ids),'bounds':bounds,'materials':dict(mids)})
    out.append({'actor':actor,'components':sorted(components,key=lambda c:c['n'],reverse=True)})
with open(ROOT+'/native/experiments/moving-rigs/components.json','w') as f:json.dump(out,f,indent=2)
