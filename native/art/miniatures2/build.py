"""Build four original clockwork World Circuit carousel islands."""
from pathlib import Path
import bpy, math, json, struct
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/'native/project/assets/islands'; WORK=ROOT/'private/dec31/atelier/miniatures2'
OUT.mkdir(parents=True,exist_ok=True); WORK.mkdir(parents=True,exist_ok=True)
INK=(.007,.010,.039,1); TEAL=(.017,.521,.434,1); CORAL=(.888,.160,.122,1); IVORY=(.905,.799,.558,1); GOLD=(.672,.392,.078,1)
MATCOL={
 'Ink Enamel':INK,'Midnight Lacquer':(.018,.027,.10,1),'Teal Enamel':TEAL,'Coral Enamel':CORAL,
 'Warm Ivory':IVORY,'Brushed Brass':GOLD,'Molten Amber':(.98,.075,.008,1),'Obsidian Basalt':(.075,.09,.13,1),
 'Deep Sea':(.035,.18,.32,1),'Verdigris':(.08,.38,.34,1),'Ridge Slate':(.17,.23,.30,1),
 'Rose Velvet':(.48,.055,.12,1),'Ivory Light':(1,.88,.57,1),'Shadow':(.018,.02,.045,1),
}
parts=[]; mats={}
def material(name):
 if name in mats:return mats[name]
 m=bpy.data.materials.new(name);m.diffuse_color=MATCOL[name];m.use_nodes=True
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=MATCOL[name];bs.inputs['Metallic'].default_value=.68 if name in ('Brushed Brass','Molten Amber') else (.22 if 'Enamel' in name or 'Lacquer' in name else .05);bs.inputs['Roughness'].default_value=.24 if 'Enamel' in name or 'Lacquer' in name else .35
 mats[name]=m;return m
def finish(obj,mat,semantic=None):
 obj.name=semantic or mat;obj.data.materials.append(material(mat));parts.append(obj);return obj
def bevel(obj,w=.025,seg=3):
 mod=obj.modifiers.new('Machined soft edges','BEVEL');mod.width=w;mod.segments=seg
 mod=obj.modifiers.new('Weighted corner normals','WEIGHTED_NORMAL');bpy.context.view_layer.objects.active=obj;bpy.ops.object.modifier_apply(modifier='Machined soft edges');bpy.ops.object.modifier_apply(modifier='Weighted corner normals')
def cyl(name,loc,r,depth,mat,verts=64,scale=None,be=.012):
 bpy.ops.mesh.primitive_cylinder_add(vertices=verts,radius=r,depth=depth,location=loc);o=bpy.context.object
 if scale:o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if be:bevel(o,min(be,depth*.25,r*.25),3)
 return finish(o,mat,name)
def cube(name,loc,scale,mat,be=.018,rot=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.dimensions=scale
 if rot:o.rotation_euler=rot
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if be:bevel(o,be,3)
 return finish(o,mat,name)
def sphere(name,loc,scale,mat,seg=32,rings=20):
 bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,radius=1,location=loc);o=bpy.context.object;o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 for p in o.data.polygons:p.use_smooth=True
 return finish(o,mat,name)
def torus(name,loc,major,minor,mat,rot=None):
 bpy.ops.mesh.primitive_torus_add(major_segments=64,minor_segments=10,major_radius=major,minor_radius=minor,location=loc,rotation=rot or (0,0,0));o=bpy.context.object
 for p in o.data.polygons:p.use_smooth=True
 return finish(o,mat,name)
def rod(name,a,b,r,mat,verts=16):
 a=Vector(a);b=Vector(b);d=b-a
 bpy.ops.mesh.primitive_cone_add(vertices=verts,radius1=r,radius2=r*.86,depth=d.length,location=(a+b)/2);o=bpy.context.object;o.rotation_mode='QUATERNION';o.rotation_quaternion=d.to_track_quat('Z','Y');bevel(o,min(r*.2,.008),2);return finish(o,mat,name)
def ringdots(rad,z,count,r,mat,phase=0):
 for i in range(count):
  a=2*math.pi*i/count+phase;sphere('Rivet',(rad*math.cos(a),rad*math.sin(a),z),(r,r,r),mat,12,8)
def base(accent):
 cyl('Island foundation',(0,0,-.075),1,.15,'Midnight Lacquer',128,be=.025)
 torus('Brass perimeter',(0,0,-.015),.975,.018,'Brushed Brass')
 torus('Enamel inlay',(0,0,-.108),.955,.012,accent)
 ringdots(.94,-.04,32,.018,'Brushed Brass',.04)
 cyl('Terrain deck',(0,0,-.019),.895,.05,'Warm Ivory',96,be=.02)
 # radial compass ticks visible at circumference
 for i in range(24):
  a=2*math.pi*i/24
  rod('Compass engraving',(.83*math.cos(a),.83*math.sin(a),.043),(.88*math.cos(a),.88*math.sin(a),.043),.007,'Brushed Brass',8)
def arc(name,cx,cy,z,rad,start,end,tube,mat):
 pts=[]
 for i in range(49):
  a=start+(end-start)*i/48;pts.append((cx+rad*math.cos(a),cy,z+rad*math.sin(a)))
 cu=bpy.data.curves.new(name,'CURVE');cu.dimensions='3D';cu.bevel_depth=tube;cu.bevel_resolution=3;cu.resolution_u=2
 sp=cu.splines.new('POLY');sp.points.add(len(pts)-1)
 for p,co in zip(sp.points,pts):p.co=(*co,1)
 ob=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(ob);bpy.context.view_layer.objects.active=ob;bpy.ops.object.convert(target='MESH');return finish(bpy.context.object,mat,name)
def lava():
 base('Molten Amber')
 # mesa plateaus and layered striated cliffs
 for x,y,r,h in [(-.34,.05,.39,.52),(.34,.13,.31,.38),(.03,-.34,.25,.24)]:
  cyl('Basalt mesa',(x,y,.07+h/2),r,h,'Obsidian Basalt',48,be=.035)
  cyl('Lava lip',(x,y,.08+h),r*.92,.04,'Molten Amber',48,be=.012)
 # molten runnels descend the exposed mesa walls
 for x,y,z0,z1 in [(-.47,-.20,.18,.55),(-.23,-.25,.17,.49),(.25,-.16,.16,.40),(.39,-.12,.17,.38)]:
  rod('Lava wall runnel',(x,y,z0),(x+.025,y,z1),.018,'Molten Amber',10)
  sphere('Runnel droplet',(x+.025,y,z1),(.032,.028,.035),'Ivory Light',14,10)
 # rising volcano core and glowing crater
 cyl('Volcanic cone',(-.30,.12,.81),.20,.52,'Obsidian Basalt',48,scale=(1,1,.8),be=.02)
 cyl('Crater glow',(-.30,.12,1.045),.105,.025,'Molten Amber',40,be=.01)
 torus('Crater rim',(-.30,.12,1.06),.11,.022,'Brushed Brass')
 for i in range(12):
  a=i*math.tau/12;rod('Lava fissure',(.36*math.cos(a),.35*math.sin(a),.106),(.67*math.cos(a+.12),.67*math.sin(a+.12),.106),.012,'Molten Amber',8)
 # escape stepping stones
 for i,(x,y,z) in enumerate([(-.61,-.57,.14),(-.34,-.69,.19),(-.04,-.68,.24),(.26,-.59,.20),(.54,-.45,.15)]):
  cyl('Escape stepping stone',(x,y,z),.12,.10,'Ridge Slate',32,be=.022);torus('Stone brass band',(x,y,z+.045),.095,.009,'Brushed Brass')
 # original molten imp, arms and horns
 sphere('Lava guardian',(.39,.32,.68),(.22,.19,.23),'Molten Amber');sphere('Guardian muzzle',(.39,.14,.65),(.13,.08,.09),'Coral Enamel')
 for x in (.29,.49):
  sphere('Guardian eye',(x,.145,.76),(.045,.026,.05),'Ivory Light',20,12);sphere('Guardian pupil',(x,.12,.76),(.018,.014,.028),'Shadow',16,10)
  rod('Horn',(x,.31,.82),(x+(.05 if x>.4 else -.05),.30,.97),.045,'Obsidian Basalt')
 for x in (.18,.60):rod('Guardian arm',(x,.31,.65),(x+(.12 if x>.3 else -.12),.22,.55),.045,'Molten Amber')
 for i in range(6):sphere('Floating ember',(-.55+i*.18,-.05+(i%2)*.14,.92+(i%3)*.06),(.025,.025,.025),'Ivory Light',12,8)
 for i in range(4):
  z=1.10+i*.075;rod('Volcanic flare',(-.30,.12,z),(-.30+(.035 if i%2 else -.035),.12,z+.11),.045-i*.006,'Molten Amber',12)
def windowball():
 base('Teal Enamel')
 # stadium bowl terrace and circular pitch
 cyl('Arena outer terrace',(0,0,.13),.77,.16,'Midnight Lacquer',96,be=.03)
 torus('Arena brass rim',(0,0,.22),.72,.024,'Brushed Brass')
 cyl('Arena pitch',(0,0,.235),.65,.045,'Verdigris',96,be=.012)
 torus('Centre circle',(0,0,.262),.20,.012,'Warm Ivory');rod('Centre stripe',(-.62,0,.263),(.62,0,.263),.008,'Warm Ivory')
 for side in (-1,1):
  y=side*.54
  for x in (-.14,0,.14):cube('Goal frame',(x,y,.36),(.025,.035,.25),'Brushed Brass',.008)
  cube('Goal crossbar',(0,y,.48),(.31,.035,.025),'Brushed Brass',.008)
 # three distinctive portal windows around the pitch
 for i,(x,y,z,rad,accent) in enumerate([(-.48,.20,.58,.23,'Coral Enamel'),(.49,.19,.62,.25,'Teal Enamel'),(0,.49,.98,.27,'Warm Ivory')]):
  arc('Brass portal arch',x,y,z,rad,0,math.pi,.035,'Brushed Brass');rod('Portal sill',(x-rad,y,z),(x+rad,y,z),.026,'Brushed Brass')
  sphere('Portal glass',(x,y,z+.05),(.105,.024,.145),accent,28,18)
  torus('Portal inner trim',(x,y-.015,z+.06),rad*.72,.012,'Ivory Light',(math.pi/2,0,0))
 # central airborne orb in rally
 sphere('Rally orb',(.06,-.12,.70),(.11,.11,.11),'Coral Enamel',40,24)
 torus('Orb brass seam',(.06,-.12,.70),.112,.008,'Warm Ivory',(math.pi/2,.4,.2))
 # tiny clockwork players on opposite sides
 for x,y,mat in [(-.40,-.27,'Warm Ivory'),(.40,.27,'Coral Enamel')]:
  sphere('Player body',(x,y,.39),(.10,.075,.14),mat);sphere('Player head',(x,y-.015,.56),(.105,.09,.105),'Warm Ivory')
  for dx in (-.045,.045):sphere('Player eye',(x+dx,y-.095,.57),(.018,.012,.022),'Shadow',14,10)
  for dx in (-.12,.12):rod('Player arm',(x,y,.43),(x+dx,y-.02,.35),.025,mat)
 # window-like brass satellite rims
 for x,y in [(-.70,.05),(.70,.05)]:torus('Dial frame',(x,y,.30),.075,.012,'Brushed Brass');sphere('Dial jewel',(x,y-.01,.30),(.035,.025,.035),'Ivory Light',16,10)
def perspective():
 base('Teal Enamel')
 # two mountain ridge masses, faceted and stacked with snow caps
 for x,y,z,r,h,mat in [(-.46,.12,.58,.30,.78,'Ridge Slate'),(.40,.20,.80,.34,.96,'Midnight Lacquer'),(.05,.49,.31,.24,.48,'Verdigris')]:
  cyl('Mountain footing',(x,y,.09),r*1.10,.11,'Obsidian Basalt',40,be=.018)
  bpy.ops.mesh.primitive_cone_add(vertices=7,radius1=r,radius2=.035,depth=h,location=(x,y,z));o=bpy.context.object;finish(o,mat,'Mountain ridge')
  # irregular snow facets on summit
  for j in range(3):sphere('Snow glint',(x+(j-1)*.08,y-.04,z+h*.42+j*.018),(.09,.065,.045),'Warm Ivory',16,10)
 # bridge spans impossible gap, floating blocks with brass joints
 for i in range(7):
  x=-.20+i*.067;y=-.12-i*.005;z=.62+(.12 if i in (2,3,4) else 0)
  cube('Floating bridge tile',(x,y,z),(.12,.30,.075),'Warm Ivory',.025,rot=(0,.10*(-1 if i<3 else 1),.08*(i-3)))
  sphere('Bridge pivot',(x,y-.16,z),(.027,.027,.027),'Brushed Brass',16,10)
 # three levitating puzzle monoliths with glowing runes (geometric motifs)
 for x,y,z,ang in [(-.60,-.30,.58,-.18),(.58,-.20,.72,.22),(.12,.42,.96,-.12)]:
  cube('Floating rune block',(x,y,z),(.18,.16,.23),'Teal Enamel',.025,rot=(ang,.16,ang))
  cube('Ivory rune',(x,y-.09,z),(.085,.018,.025),'Ivory Light',.005,rot=(0,0,ang))
  cube('Rune branch',(x+.03,y-.095,z+.025),(.02,.018,.09),'Ivory Light',.004,rot=(0,0,ang))
 # small compass gyroscope over the bridge
 torus('Gyroscope outer',(-.02,-.05,.93),.16,.018,'Brushed Brass',(math.pi/2,.2,0));torus('Gyroscope inner',(-.02,-.05,.93),.105,.012,'Coral Enamel',(0,math.pi/2,.3))
 sphere('Gyroscope heart',(-.02,-.05,.93),(.055,.055,.055),'Ivory Light',24,16)
 # stylized ridge pines
 for x,y,z in [(-.70,.40,.35),(.66,.40,.42),(-.68,-.25,.25)]:
  cyl('Pine trunk',(x,y,z),.025,.22,'Brushed Brass',12,be=.004)
  for h,r in [(0,.12),(.10,.09),(.18,.06)]:
   bpy.ops.mesh.primitive_cone_add(vertices=7,radius1=r,radius2=0,depth=.18,location=(x,y,z+.15+h));finish(bpy.context.object,'Verdigris','Ridge pine crown')
def directors():
 base('Coral Enamel')
 # tiny mesa/stage plinth with layered proscenium
 cyl('Stage mesa',(.03,.13,.17),.67,.23,'Obsidian Basalt',64,be=.035)
 cyl('Stage deck',(.03,.13,.30),.61,.045,'Warm Ivory',64,be=.014)
 # tall proscenium posts and lintel
 for x in (-.46,.52):cube('Stage pillar',(x,.12,.75),(.085,.10,.92),'Brushed Brass',.025)
 cube('Proscenium crown',(.03,.12,1.20),(1.08,.13,.12),'Brushed Brass',.03)
 cube('Inner stage shadow',(.03,.035,.74),(.86,.06,.76),'Midnight Lacquer',.02)
 # curtains, gathered scallop valance and cord tassels
 for x in (-.34,.40):
  for j in range(5):sphere('Velvet curtain fold',(x+j*.025,.00,.73),(.05,.065,.39),'Rose Velvet',20,14)
 arc('Curtain swag',.03,.00,1.06,.43,0,math.pi,.035,'Coral Enamel')
 for x in (-.43,.49):sphere('Curtain tassel',(x,-.01,.50),(.035,.035,.08),'Brushed Brass')
 # comic marionette monster on stage, horns and mimic smile
 sphere('Mimic monster torso',(.03,-.12,.57),(.20,.13,.23),'Verdigris')
 sphere('Mimic monster head',(.03,-.13,.86),(.25,.16,.20),'Teal Enamel')
 sphere('Mimic jaw',(.03,-.235,.78),(.18,.055,.075),'Coral Enamel')
 for x in (-.075,.075):sphere('Mimic eye',(x,-.285,.89),(.045,.025,.052),'Ivory Light',20,12);sphere('Mimic pupil',(x,-.31,.89),(.016,.012,.025),'Shadow',12,8)
 for x,sgn in [(-.15,-1),(.15,1)]:rod('Monster horn',(x,-.13,.99),(x+sgn*.08,-.13,1.12),.04,'Brushed Brass');rod('Monster arm',(x,-.12,.66),(x+sgn*.18,-.15,.52),.035,'Teal Enamel')
 # marionette strings down from a tiny crossbar
 cube('Puppet control bar',(.03,-.13,1.31),(.42,.045,.035),'Brushed Brass',.01)
 for x,z in [(-.13,.99),(.03,1.03),(.17,.97)]:rod('Marionette string',(x,-.13,1.29),(x,-.13,z),.006,'Warm Ivory',8)
 # film reel and perforated arc at front-right
 cyl('Film reel hub',(.57,-.34,.43),.12,.05,'Brushed Brass',48,be=.008)
 torus('Film reel ring',(.57,-.34,.43),.17,.018,'Midnight Lacquer',(math.pi/2,0,0))
 for i in range(8):
  a=i*math.tau/8;sphere('Reel spoke',(.57+.12*math.cos(a),-.38,.43+.12*math.sin(a)),(.025,.014,.025),'Warm Ivory',12,8)
 # spotlight reflector and cone implied with layered enamel lens; no actual transparency
 cyl('Spotlight lens',(-.48,-.23,1.31),.075,.055,'Ivory Light',32,be=.01)
 torus('Spotlight rim',(-.48,-.23,1.31),.085,.012,'Brushed Brass',(math.pi/2,0,0))

def join_and_export(slug):
 groups=[]
 # Explicit world-space pivots; origin changes preserve every vertex in place.
 definitions={
  'world-anarchy':[('Flame',(-.30,.12,1.06),lambda n:n.startswith('Volcanic flare'))],
  'windowball':[('Ball',(.06,-.12,.70),lambda n:n.startswith('Rally orb') or n.startswith('Orb brass seam'))],
  'perspective-break':[('Compass',(-.02,-.05,.93),lambda n:n.startswith('Gyroscope outer') or n.startswith('Gyroscope inner') or n.startswith('Gyroscope heart'))],
  'director-cut':[('Mimic',(.03,-.12,.70),lambda n:n.startswith(('Mimic monster torso','Mimic monster head','Mimic jaw','Mimic eye','Mimic pupil','Monster horn','Monster arm'))),('Strings',(.03,-.13,1.31),lambda n:n.startswith('Marionette string'))],
 }
 remaining=list(parts)
 for node_name,pivot,predicate in definitions[slug]:
  picked=[o for o in remaining if predicate(o.name)]
  if not picked:raise RuntimeError(f'{slug}: no geometry found for moving node {node_name}')
  remaining=[o for o in remaining if o not in picked]
  bpy.ops.object.select_all(action='DESELECT')
  for o in picked:o.select_set(True)
  bpy.context.view_layer.objects.active=picked[0]
  if len(picked)>1:bpy.ops.object.join()
  obj=bpy.context.object;obj.name=node_name;obj.data.name=node_name+'_Mesh'
  bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
  bpy.context.scene.cursor.location=pivot
  bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
  obj.rotation_mode='XYZ';obj.rotation_euler=(0,0,0);obj.scale=(1,1,1)
  for poly in obj.data.polygons:poly.use_smooth=True
  groups.append(obj)
 if remaining:
  bpy.ops.object.select_all(action='DESELECT')
  for o in remaining:o.select_set(True)
  bpy.context.view_layer.objects.active=remaining[0]
  if len(remaining)>1:bpy.ops.object.join()
  obj=bpy.context.object;obj.name='Island_'+slug.replace('-','_');obj.data.name='Scenery_'+slug.replace('-','_')
  bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
  for poly in obj.data.polygons:poly.use_smooth=True
  groups.append(obj)
 # Render the assembled nodes before removing preview-only camera/lights.
 bpy.ops.object.camera_add(location=(0,-4,2.2));cam=bpy.context.object;cam.name='PREVIEW_camera';cam.rotation_euler=(Vector((0,0,.56))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=52;bpy.context.scene.camera=cam
 for loc,power,size,color in [((-2,-3,3),480,3,(1,.79,.55)),((2,-1,2.5),360,2,(.38,.78,1)),((0,2,2.4),520,2.5,(1,.35,.20))]:
  bpy.ops.object.light_add(type='AREA',location=loc);l=bpy.context.object;l.data.energy=power;l.data.shape='DISK';l.data.size=size;l.data.color=color;l.rotation_euler=(Vector((0,0,.5))-l.location).to_track_quat('-Z','Y').to_euler()
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=16;scene.render.resolution_x=1000;scene.render.resolution_y=1000;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 if scene.world is None:scene.world=bpy.data.worlds.new('Miniature studio world')
 scene.world.color=(.025,.035,.08);scene.view_settings.view_transform='AgX'
 scene.render.filepath=str(WORK/f'{slug}.png');bpy.ops.render.render(write_still=True)
 bpy.data.objects.remove(cam,do_unlink=True)
 for o in list(bpy.data.objects):
  if o.type=='LIGHT':bpy.data.objects.remove(o,do_unlink=True)
 bpy.ops.object.select_all(action='DESELECT')
 for o in groups:o.select_set(True)
 bpy.context.view_layer.objects.active=groups[-1]
 path=OUT/f'{slug}.glb'
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_cameras=False,export_lights=False,export_animations=False,export_skins=False,export_image_format='AUTO',export_extras=False,export_loglevel=-1)
 d=path.read_bytes();sz,_=struct.unpack_from('<I4s',d,12);doc=json.loads(d[20:20+sz].decode().rstrip(' \0'));base=20+sz+8
 prim=[p for me in doc.get('meshes',[]) for p in me['primitives']];tris=sum(doc['accessors'][p['indices']]['count']//3 for p in prim)
 node_by_mesh={n['mesh']:n for n in doc.get('nodes',[]) if 'mesh' in n}
 all_pos=[];radius=0.0;transforms=[]
 for mi,mesh in enumerate(doc.get('meshes',[])):
  node=node_by_mesh.get(mi,{})
  t=node.get('translation',[0,0,0]);rot=node.get('rotation',[0,0,0,1]);scale=node.get('scale',[1,1,1])
  transforms.append({'name':node.get('name',''),'translation':t,'rotation':rot,'scale':scale})
  for pr in mesh['primitives']:
   a=doc['accessors'][pr['attributes']['POSITION']];v=doc['bufferViews'][a['bufferView']];start=base+v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',12)
   for q in range(a['count']):
    x,y,z=struct.unpack_from('<fff',d,start+q*stride);point=(x*scale[0]+t[0],y*scale[1]+t[1],z*scale[2]+t[2]);all_pos.append(point);radius=max(radius,math.hypot(point[0],point[2]))
 lo=[min(p[k] for p in all_pos) for k in range(3)];hi=[max(p[k] for p in all_pos) for k in range(3)]
 moving={x['name']:x for x in transforms if x['name'] in {'Flame','Ball','Compass','Mimic','Strings'}}
 identity=all(x['rotation']==[0,0,0,1] and x['scale']==[1,1,1] for x in transforms) and any(x['name']=='Island_'+slug.replace('-','_') and x['translation']==[0,0,0] for x in transforms)
 audit={'bytes':len(d),'triangles':tris,'materials':len(doc.get('materials',[])),'meshes':len(doc.get('meshes',[])),'primitives':len(prim),'nodes':len(doc.get('nodes',[])),'nodeNames':[n.get('name','') for n in doc.get('nodes',[])],'nodeTransforms':transforms,'movingNodes':moving,'rootAndAxesIdentity':identity,'positionBounds':{'min':lo,'max':hi},'height':hi[1]-lo[1],'horizontalRadius':radius,'externalUris':[b.get('uri') for b in doc.get('buffers',[]) if b.get('uri')],'imageUris':[i.get('uri') for i in doc.get('images',[]) if i.get('uri')]}
 expected={'world-anarchy':{'Flame'},'windowball':{'Ball'},'perspective-break':{'Compass'},'director-cut':{'Mimic','Strings'}}[slug]
 if tris<18000 or tris>48000 or audit['materials']>26 or audit['meshes']!=len(groups) or not identity or set(moving)!=expected or radius>1.06 or lo[1]<-.151 or hi[1]>1.58 or audit['externalUris'] or audit['imageUris']:raise RuntimeError(f'{slug} failed budget: {audit}')
 return audit

def reset():
 global parts,mats
 bpy.ops.wm.read_factory_settings(use_empty=True);parts=[];mats={}

def main():
 audit={}
 for slug,fn in [('world-anarchy',lava),('windowball',windowball),('perspective-break',perspective),('director-cut',directors)]:
  reset();base_materials={n:material(n) for n in MATCOL}
  fn();audit[slug]=join_and_export(slug)
 report={'schema':'wc-miniatures2/1','view':'(0,-4,2.2) toward (0,0,.56)','audit':audit,'notes':'Four original joined 3D miniatures, GLB PBR materials only, preview cameras/lights excluded.'}
 (ROOT/'native/art/miniatures2/audit.json').write_text(json.dumps(report,indent=2)+'\n')
 print(json.dumps(audit,indent=2))
if __name__=='__main__':main()
