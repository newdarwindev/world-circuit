import bpy, json, sys
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parent
ROOT = Path(__file__).resolve().parents[2] / 'project'
bpy.context.scene.render.threads_mode = 'FIXED'
bpy.context.scene.render.threads = 2
rows = []
for who in ('cat','lion','bear','otter','panda','leopard','tiger'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = ROOT / 'cast' / (who + '.glb')
    bpy.ops.import_scene.gltf(filepath=str(path))
    row = {'actor': who, 'objects': []}
    for obj in bpy.context.scene.objects:
        if obj.type == 'ARMATURE':
            row['armature'] = obj.name
            row['bones'] = []
            for bone in obj.data.bones:
                row['bones'].append({'name':bone.name,'parent':bone.parent.name if bone.parent else '',
                    'head':list(bone.head_local),'tail':list(bone.tail_local)})
        elif obj.type == 'MESH':
            groups = {}
            for vg in obj.vertex_groups:
                groups[vg.name] = sum(1 for v in obj.data.vertices if any(g.group==vg.index for g in v.groups))
            regions = {}
            for poly in obj.data.polygons:
                key = obj.data.materials[poly.material_index].name if poly.material_index < len(obj.data.materials) and obj.data.materials[poly.material_index] else 'none'
                coords = [obj.matrix_world @ obj.data.vertices[i].co for i in poly.vertices]
                rec = regions.setdefault(key, {'faces':0,'z_min':1e9,'z_max':-1e9,'x_min':1e9,'x_max':-1e9})
                rec['faces'] += 1
                rec['z_min'] = min(rec['z_min'], *(v.z for v in coords)); rec['z_max'] = max(rec['z_max'], *(v.z for v in coords))
                rec['x_min'] = min(rec['x_min'], *(v.x for v in coords)); rec['x_max'] = max(rec['x_max'], *(v.x for v in coords))
            row['objects'].append({'name':obj.name,'vertices':len(obj.data.vertices),'faces':len(obj.data.polygons),
                'bounds':[list(obj.matrix_world @ Vector(c)) for c in obj.bound_box], 'groups':groups,
                'materials':[m.name if m else '' for m in obj.data.materials], 'material_regions':regions})
    rows.append(row)
(OUT/'rig-inspection.json').write_text(json.dumps(rows,indent=2)+'\n')
print('INSPECTED',len(rows),'rigs')
