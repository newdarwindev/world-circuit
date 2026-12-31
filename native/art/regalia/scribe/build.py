"""Author a sculpted, original Ganesha portrait head from the owner's PNG."""
from pathlib import Path
import bpy, math, json, struct, random
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/'private/dec31/atelier/regalia/scribe'
GLB=OUT/'ganesha-portrait.glb'
OUT.mkdir(parents=True,exist_ok=True)
random.seed(8317)
objects=[]
materials={}

COLORS={
 'Elephant silver':(.30,.28,.31,1), 'Fur highlight':(.40,.38,.41,1),
 'Fur shadow':(.235,.22,.245,1), 'Ear rose':(.48,.235,.245,1),
 'Ear blush':(.62,.32,.31,1), 'Eye socket':(.105,.062,.052,1),
 'Eye ivory':(.82,.68,.49,1), 'Amber iris':(.33,.115,.028,1),
 'Pupil':(.012,.009,.011,1), 'Catchlight':(.95,.86,.68,1),
 'Tusk ivory':(.91,.80,.61,1), 'Tusk shadow':(.58,.43,.30,1),
 'Crown brass':(.68,.35,.075,1), 'Crown highlight':(.93,.60,.18,1),
 'Crown enamel':(.015,.37,.40,1), 'Crown jewel':(.018,.51,.53,1),
 'Tilak vermilion':(.85,.105,.028,1), 'Mouth crease':(.10,.045,.048,1),
}

def mat(name, color=None, rough=.45, metallic=0., coat=0., subsurface=0.):
 if name in materials:return materials[name]
 rgba=color or COLORS[name]
 m=bpy.data.materials.new(name);m.diffuse_color=rgba;m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=rgba;p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metallic
 for key,val in [('Coat Weight',coat),('Coat Roughness',.27),('Subsurface Weight',subsurface)]:
  if key in p.inputs:p.inputs[key].default_value=val
 materials[name]=m;return m

def skin_material():
 m=mat('Elephant silver',COLORS['Elephant silver'],.67,.0,.035,.055)
 # Original, packed fine-grain map: soft cool fur mottling and low-amplitude pore relief.
 n=512;img=bpy.data.images.new('Owner portrait silver-fur grain',width=n,height=n,alpha=True)
 pixels=[]
 for y in range(n):
  for x in range(n):
   u=x/n;v=y/n
   wave=.025*math.sin(u*math.tau*8+math.sin(v*math.tau*5))+.018*math.sin(v*math.tau*17+u*9)
   noise=random.gauss(0,.035)
   fiber=.018*math.sin((u*1.2+v*.38)*math.tau*95+noise*9)
   q=max(.32,min(.72,.53+wave+noise+fiber))
   pixels.extend((q*.95,q*.93,q*1.02,1.))
 img.pixels[:]=pixels;img.pack()
 p=m.node_tree.nodes.get('Principled BSDF')
 tex=m.node_tree.nodes.new('ShaderNodeTexImage');tex.name='Embedded soft silver fur';tex.image=img;tex.interpolation='Linear'
 m.node_tree.links.new(tex.outputs['Color'],p.inputs['Base Color'])
 bump=m.node_tree.nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.11;bump.inputs['Distance'].default_value=.0028
 m.node_tree.links.new(tex.outputs['Color'],bump.inputs['Height']);m.node_tree.links.new(bump.outputs['Normal'],p.inputs['Normal'])
 return m

def register(obj,material,name):
 obj.name=name
 if material:obj.data.materials.append(mat(material))
 objects.append(obj);return obj

def sphere(name,loc,scale,material,segments=40,rings=28,rot=None):
 bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,radius=1,location=loc)
 o=bpy.context.object;o.scale=scale
 if rot:o.rotation_euler=rot
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 for p in o.data.polygons:p.use_smooth=True
 return register(o,material,name)

def tube_mesh(name,points,radii,material,sides=12,samples=6):
 """Centripetal-smoothed swept tube with continuous UVs and tapered ends."""
 ctrl=[Vector(p) for p in points];n=len(ctrl);centers=[];rr=[]
 for k in range((n-1)*samples+1):
  seg=min(n-2,k//samples);t=(k-seg*samples)/samples
  p0=ctrl[max(0,seg-1)];p1=ctrl[seg];p2=ctrl[seg+1];p3=ctrl[min(n-1,seg+2)]
  t2=t*t;t3=t2*t
  c=.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t2+(-p0+3*p1-3*p2+p3)*t3)
  centers.append(c);r0=radii[seg];r1=radii[seg+1];rr.append(r0*(1-t)+r1*t)
 verts=[];faces=[]
 for i,c in enumerate(centers):
  tangent=(centers[min(i+1,len(centers)-1)]-centers[max(i-1,0)]).normalized()
  ref=Vector((0,1,0))
  if abs(tangent.dot(ref))>.92:ref=Vector((1,0,0))
  u=tangent.cross(ref).normalized();v=tangent.cross(u).normalized()
  for j in range(sides):
   a=math.tau*j/sides;pt=c+rr[i]*(u*math.cos(a)+v*math.sin(a));verts.append(tuple(pt))
  if i:
   for j in range(sides):
    a=(i-1)*sides+j;b=(i-1)*sides+(j+1)%sides;d=i*sides+j;cc=i*sides+(j+1)%sides
    faces.append((a,b,cc,d))
 faces.append(tuple(range(sides-1,-1,-1)));faces.append(tuple(range((len(centers)-1)*sides,len(centers)*sides)))
 mesh=bpy.data.meshes.new(name+' surface');mesh.from_pydata(verts,[],faces);mesh.materials.append(mat(material));mesh.update()
 uv=mesh.uv_layers.new(name='UVMap')
 for poly in mesh.polygons:
  for li in poly.loop_indices:
   vi=mesh.loops[li].vertex_index;row=vi//sides;col=vi%sides;uv.data[li].uv=(col/sides,row/(len(centers)-1))
 for p in mesh.polygons:p.use_smooth=True
 o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o);objects.append(o);return o

def line(name,points,radius,material):
 return tube_mesh(name,points,[radius]*len(points),material,sides=8,samples=5)

def ear_mesh(sign):
 # full padded fan, not an open rim. The outer lobe leans out while the
 # lower lobe sweeps back toward the cheek like the supplied portrait.
 n=64;steps=12;verts=[];faces=[]
 for layer in range(2):
  # one center vertex prevents a coincident ring of degenerate edges.
  verts.append((sign*.342,.030-layer*.040,1.520))
  for rstep in range(1,steps+1):
   r=rstep/steps
   for i in range(n):
    a=math.tau*i/n
    lob=1+.10*math.cos(3*a+.48*sign)+.045*math.cos(5*a-.2)
    # asymmetric heart-like fan: attachment high, broad lower petal.
    px=sign*.342+sign*.155*lob*r*math.cos(a)
    pz=1.520+.258*lob*r*math.sin(a)-.026*r*(1-math.cos(a))
    py=.030+.035*r*math.cos(a)-layer*.040
    verts.append((px,py,pz))
 stride=1+steps*n
 for layer in range(2):
  off=layer*stride;first=off+1
  for i in range(n):
   a=off;b=first+i;c=first+(i+1)%n
   faces.append((a,b,c) if layer==0 else (a,c,b))
  for rs in range(steps-1):
   ring=first+rs*n
   for i in range(n):
    a=ring+i;b=ring+(i+1)%n;c=b+n;d=a+n
    faces.append((a,b,c,d) if layer==0 else (d,c,b,a))
  # close the outer rim with a rounded continuous sidewall
  back=(layer+1)*stride
  if layer==0:
   for i in range(n):
    a=1+(steps-1)*n+i;b=1+(steps-1)*n+(i+1)%n
    c=stride+1+(steps-1)*n+(i+1)%n;d=stride+1+(steps-1)*n+i
    faces.append((a,d,c,b))
 mesh=bpy.data.meshes.new('Full padded sculpted ear');mesh.from_pydata(verts,[],faces);mesh.materials.append(mat('Elephant silver'));mesh.update()
 o=bpy.data.objects.new('Full padded ear shell',mesh);bpy.context.collection.objects.link(o)
 # Smooth shading and the already rounded cross-section keep the rim soft;
 # avoid a bevel modifier on this densely tessellated fan surface.
 for p in o.data.polygons:p.use_smooth=True
 objects.append(o)
 # recessed rosy inner bowl on the front, shaped into a soft leaf.
 sphere('Inset rose ear',(sign*.360,-.055,1.515),(.137,.018,.205),'Ear rose',48,32,(0,sign*.11,0))
 sphere('Ear inner glow',(sign*.350,-.071,1.505),(.082,.010,.139),'Ear blush',40,28,(0,sign*.10,0))

def ring_mesh(name,center,tangent,major,minor,material):
 c=Vector(center);tangent=Vector(tangent).normalized();ref=Vector((0,1,0))
 if abs(tangent.dot(ref))>.92:ref=Vector((1,0,0))
 u=tangent.cross(ref).normalized();v=tangent.cross(u).normalized()
 m=32;n=8;verts=[];faces=[]
 for i in range(m):
  a=math.tau*i/m;radial=u*math.cos(a)+v*math.sin(a)
  for j in range(n):
   b=math.tau*j/n;pt=c+(major+minor*math.cos(b))*radial+minor*math.sin(b)*tangent;verts.append(tuple(pt))
 for i in range(m):
  for j in range(n):
   a=i*n+j;b=i*n+(j+1)%n;cc=((i+1)%m)*n+(j+1)%n;d=((i+1)%m)*n+j;faces.append((a,b,cc,d))
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.materials.append(mat(material));me.update()
 for p in me.polygons:p.use_smooth=True
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);objects.append(o);return o

def eye(sign):
 cx=sign*.135;cy=-.312;cz=1.49
 start=len(objects)
 sphere('Socket cushion',(cx,-.278,cz),(.075,.027,.055),'Elephant silver',36,24)
 sphere('Ivory sclera',(cx,cy,cz),(.065,.025,.045),'Eye ivory',40,28)
 sphere('Amber iris',(cx-sign*.004,-.337,cz+.002),(.038,.012,.034),'Amber iris',36,24)
 sphere('Deep pupil',(cx-sign*.006,-.347,cz+.002),(.021,.008,.025),'Pupil',32,20)
 sphere('Eye catchlight',(cx-.012,-.355,cz+.017),(.008,.004,.009),'Catchlight',16,12)
 sphere('Eye glint small',(cx+.014,-.354,cz-.014),(.0035,.0025,.004),'Catchlight',12,8)
 # calm upper lid and tapered outer corner, inlaid into the socket.
 line('Upper lid arc',[(cx-sign*.063,-.315,cz+.006),(cx-sign*.044,-.329,cz+.029),(cx,-.337,cz+.039),(cx+sign*.044,-.326,cz+.028),(cx+sign*.063,-.306,cz+.002)],.006,'Eye socket')
 bpy.ops.object.select_all(action='DESELECT')
 group=objects[start:]
 for o in group:o.select_set(True)
 bpy.context.view_layer.objects.active=group[0]
 if len(group)>1:bpy.ops.object.join()
 obj=bpy.context.object;obj.name='EyeL' if sign<0 else 'EyeR';obj.data.name=obj.name+'_sculpt'
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 bpy.context.scene.cursor.location=(cx,cy,cz);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
 obj.rotation_euler=(0,0,0);obj.scale=(1,1,1)
 objects[:]=[o for o in objects if o not in group];objects.append(obj)

def crown_band():
 nx=40;verts=[];faces=[]
 for row in range(4):
  for i in range(nx+1):
   x=-.30+.60*i/nx
   u=x/.30
   zlow=1.704+.024*(1-u*u)
   zhigh=1.778+.100*(1-u*u)
   yfront=-.244+.052*u*u
   if row==0: y,z=yfront,zlow
   elif row==1:y,z=yfront,zhigh
   elif row==2:y,z=yfront+.052,zhigh
   else:y,z=yfront+.052,zlow
   verts.append((x,y,z))
 for row in range(4):
  nr=(row+1)%4
  for i in range(nx):
   a=row*(nx+1)+i;b=a+1;c=nr*(nx+1)+i+1;d=c-1;faces.append((a,b,c,d))
 mesh=bpy.data.meshes.new('Arched chased diadem');mesh.from_pydata(verts,[],faces);mesh.materials.append(mat('Crown brass'));mesh.update()
 sol=mesh
 o=bpy.data.objects.new('Arched chased diadem',mesh);bpy.context.collection.objects.link(o)
 bev=o.modifiers.new('Rounded gold rim','BEVEL');bev.width=.012;bev.segments=3
 bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=bev.name)
 for p in o.data.polygons:p.use_smooth=True
 objects.append(o)
 # two continuous bright rails frame the crown's crown.
 line('Upper chased rail',[( -.30+.60*i/30,-.246+.052*(((-.30+.60*i/30)/.30)**2),1.778+.100*(1-((-.30+.60*i/30)/.30)**2)) for i in range(31)],.012,'Crown highlight')
 line('Lower chased rail',[(-.30+.60*i/30,-.25+.052*(((-.30+.60*i/30)/.30)**2),1.706+.024*(1-((-.30+.60*i/30)/.30)**2)) for i in range(31)],.009,'Crown highlight')
 # original decorative lines follow the curved band; no lettering or extra symbols.
 for sign in (-1,1):
  for k in range(3):
   x=sign*(.105+.050*k)
   z=1.755+.028*k
   line('Turquoise crown filigree',[(x-sign*.018,-.267,z-.025),(x,-.279,z),(x+sign*.018,-.267,z+.027)],.006,'Crown enamel')
 # cabochon with a brass bezel and smaller temple stones.
 bpy.ops.mesh.primitive_torus_add(major_radius=.065,minor_radius=.012,major_segments=48,minor_segments=12,location=(0,-.281,1.825),rotation=(math.pi/2,0,0));register(bpy.context.object,'Crown highlight','Central jewel bezel')
 sphere('Central turquoise cabochon',(0,-.293,1.825),(.051,.020,.051),'Crown jewel',36,24)
 for sign in (-1,1):
  sphere('Temple cabochon',(sign*.263,-.234,1.765),(.027,.018,.044),'Crown jewel',24,16)
  sphere('Temple bezel',(sign*.263,-.221,1.765),(.041,.012,.059),'Crown highlight',24,16)
 # fine gold rivets and enamel beads along the diadem's brow.
 for i in range(9):
  x=-.24+i*.06;u=x/.30;z=1.735+.020*(1-u*u);y=-.270+.052*u*u
  sphere('Diadem granule',(x,y,z),(.008,.006,.008),'Crown highlight',12,8)

def tilak():
 # faithfully echoes only the orange U and descending drop visible in the supplied art.
 y=-.305
 line('Tilak left stroke',[(-.027,y,1.744),(-.030,y,1.714),(-.025,y,1.687),(0,y,1.678)],.008,'Tilak vermilion')
 line('Tilak right stroke',[(.027,y,1.744),(.030,y,1.714),(.025,y,1.687),(0,y,1.678)],.008,'Tilak vermilion')
 line('Tilak central drop',[(0,y-.002,1.679),(0,y-.004,1.656),(0,y-.006,1.633)],.008,'Tilak vermilion')
 sphere('Tilak jewel dot',(0,y-.008,1.622),(.015,.010,.015),'Crown highlight',16,12)

def tusk(sign):
 pts=[(sign*.118,-.290,1.325),(sign*.145,-.330,1.292),(sign*.185,-.359,1.286),(sign*.217,-.368,1.310),(sign*.231,-.367,1.350)]
 tube_mesh('Tapered ivory tusk',pts,[.054,.051,.040,.026,.004],'Tusk ivory',16,7)
 # subtle root warmth sits inside cheek, not as a dark separate socket.
 sphere('Tusk root',(sign*.116,-.286,1.326),(.058,.045,.055),'Tusk shadow',28,18)

def trunk():
 start=len(objects)
 points=[(0,-.268,1.405),(-.006,-.316,1.333),(-.010,-.355,1.245),(.008,-.391,1.165),(.048,-.422,1.104),(.103,-.437,1.064),(.151,-.437,1.067),(.174,-.437,1.087),(.168,-.437,1.112),(.148,-.437,1.126),(.133,-.437,1.112),(.133,-.437,1.087)]
 radii=[.103,.103,.094,.083,.071,.061,.053,.044,.035,.027,.018,.004]
 tube_mesh('Trunk swept sculpt',points,radii,'Elephant silver',32,8)
 # delicate circumferential creases follow local trunk cross-sections.
 ctrl=[Vector(p) for p in points];samples=8
 centers=[]
 for k in range((len(ctrl)-1)*samples+1):
  seg=min(len(ctrl)-2,k//samples);t=(k-seg*samples)/samples;t2=t*t;t3=t2*t
  p0=ctrl[max(0,seg-1)];p1=ctrl[seg];p2=ctrl[seg+1];p3=ctrl[min(len(ctrl)-1,seg+2)]
  c=.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t2+(-p0+3*p1-3*p2+p3)*t3);centers.append(c)
 for k in range(12,74,5):
  c=centers[k];tangent=(centers[k+1]-centers[k-1]).normalized();major=radii[min(len(radii)-1,k//samples)]*.985
  ring_mesh('Trunk ring crease',c,tangent,major,.0022,'Fur shadow')
 # upper bridge cushions the trunk root into the face.
 sphere('Trunk bridge',(0,-.267,1.398),(.122,.064,.097),'Elephant silver',36,24)
 group=objects[start:]
 bpy.ops.object.select_all(action='DESELECT')
 for o in group:o.select_set(True)
 bpy.context.view_layer.objects.active=group[0]
 if len(group)>1:bpy.ops.object.join()
 obj=bpy.context.object;obj.name='Curl';obj.data.name='Curved trunk and crease mesh'
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 bpy.context.scene.cursor.location=(0,-.268,1.405);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
 obj.rotation_euler=(0,0,0);obj.scale=(1,1,1)
 objects[:]=[o for o in objects if o not in group];objects.append(obj)

def fur_strokes():
 # fine directional micro-fur, sparse and face-safe, in one lightweight mesh.
 verts=[];faces=[];mids=[];count=420
 for i in range(count):
  z=random.uniform(1.17,1.735);phi=random.uniform(-1.32,1.32)
  # sample only the front hemisphere of the cranium ellipsoid
  q=(z-1.44)/.345
  if abs(q)>=.96:continue
  x=.306*math.sqrt(1-q*q)*math.sin(phi)
  y=.040-.245*math.sqrt(1-q*q)*math.cos(phi)
  if abs(x)>.29 and z>1.67:continue
  if abs(abs(x)-.135)<.095 and abs(z-1.49)<.085:continue
  if abs(x)<.12 and z<1.38:continue
  normal=Vector((x/(.306**2),(y-.04)/(.245**2),(z-1.44)/(.345**2))).normalized()
  p=Vector((x,y,z));tangent=normal.cross(Vector((0,0,1)))
  if tangent.length<.1:tangent=normal.cross(Vector((0,1,0)))
  tangent.normalize();side=normal.cross(tangent).normalized()
  length=random.uniform(.006,.011);width=random.uniform(.0006,.0012)
  a=p-normal*.002;b=p+normal*length+tangent*length*.22
  base=len(verts);verts.extend((tuple(a-side*width),tuple(a+side*width),tuple(b+side*width*.15),tuple(b-side*width*.15)))
  faces.append((base,base+1,base+2,base+3));mids.append(random.randrange(3))
 mesh=bpy.data.meshes.new('Directional silver micro-fur');mesh.from_pydata(verts,[],faces);mesh.materials.append(mat('Fur highlight'));mesh.materials.append(mat('Elephant silver'));mesh.materials.append(mat('Fur shadow'));mesh.update()
 for p,mi in zip(mesh.polygons,mids):p.material_index=mi
 obj=bpy.data.objects.new('Subtle sculpted fur strokes',mesh);bpy.context.collection.objects.link(obj);objects.append(obj)

def join_static():
 # Main export node retains world-space vertices around the origin.
 moving={o for o in objects if o.name in ('EyeL','EyeR','Curl')}
 static=[o for o in objects if o not in moving]
 bpy.ops.object.select_all(action='DESELECT')
 for o in static:o.select_set(True)
 bpy.context.view_layer.objects.active=static[0]
 if len(static)>1:bpy.ops.object.join()
 obj=bpy.context.object;obj.name='CrownHead';obj.data.name='Ganesha portrait cranium, ears and crown'
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
 bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
 obj.location=(0,0,0);obj.rotation_euler=(0,0,0);obj.scale=(1,1,1)
 for p in obj.data.polygons:p.use_smooth=True
 objects[:]=[obj,*sorted(moving,key=lambda o:o.name)]
 return obj

def scene_setup():
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=20;scene.cycles.use_denoising=True
 scene.render.resolution_x=1280;scene.render.resolution_y=1280;scene.render.resolution_percentage=100
 scene.render.image_settings.file_format='PNG';scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
 scene.world=bpy.data.worlds.new('Portrait proof world');scene.world.color=(.025,.022,.026);scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.025,.022,.026,1);scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.25
 for name,loc,power,color,size,target in [('Warm key',(-2.4,-3,2.8),330,(1,.73,.48),2.7,(0,-.1,1.45)),('Soft fill',(2,-2.5,1.8),170,(.55,.72,1),2.3,(0,-.1,1.4)),('Crown rim',(0,1.7,2.8),420,(1,.47,.20),2.0,(0,0,1.55))]:
  bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name='Preview '+name;o.data.energy=power;o.data.color=color;o.data.shape='DISK';o.data.size=size;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
 bpy.ops.object.camera_add(location=(0,-3.96,1.34));cam=bpy.context.object;cam.name='Preview portrait camera';target=Vector((0,-.03,1.45));cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=62;scene.camera=cam
 scene.render.filepath=str(OUT/'ganesha-portrait-proof.png')
 return cam

def audit(path):
 d=path.read_bytes();size,kind=struct.unpack_from('<I4s',d,12);doc=json.loads(d[20:20+size].decode().rstrip(' \0'))
 prim=[p for m in doc.get('meshes',[]) for p in m.get('primitives',[])];tri=sum(doc['accessors'][p['indices']]['count']//3 if 'indices' in p else doc['accessors'][p['attributes']['POSITION']]['count']//3 for p in prim)
 nodes=[]
 for n in doc.get('nodes',[]):nodes.append({'name':n.get('name',''),'translation':n.get('translation',[0,0,0]),'rotation':n.get('rotation',[0,0,0,1]),'scale':n.get('scale',[1,1,1])})
 return {'bytes':len(d),'triangles':tri,'meshCount':len(doc.get('meshes',[])),'primitiveCount':len(prim),'nodeCount':len(nodes),'nodes':nodes,'materials':[m.get('name','') for m in doc.get('materials',[])],'images':len(doc.get('images',[])),'externalUris':[x.get('uri') for x in doc.get('images',[]) if x.get('uri')],'rootIdentity':all(n['rotation']==[0,0,0,1] and n['scale']==[1,1,1] for n in nodes) and next((n['translation']==[0,0,0] for n in nodes if n['name']=='CrownHead'),False)}

def main():
 bpy.ops.wm.read_factory_settings(use_empty=True)
 skin_material()
 # Soft cranium with gentle cheek volume and temple fullness.
 sphere('Cranium',(0,.040,1.44),(.306,.245,.345),'Elephant silver',64,48)
 for sign in (-1,1):
  sphere('Temple cheek',(sign*.203,-.102,1.395),(.115,.143,.172),'Elephant silver',40,28,(0,sign*.08,0))
  sphere('Brow cushion',(sign*.137,-.166,1.552),(.098,.050,.069),'Elephant silver',36,24)
  ear_mesh(sign)
  tusk(sign)
 # subtle smile corners and soft lower-lip volume around the trunk.
 sphere('Lower muzzle',(0,-.195,1.255),(.193,.086,.095),'Elephant silver',40,28)
 sphere('Soft chin',(0,-.143,1.185),(.185,.100,.095),'Elephant silver',40,28)
 line('Smile left',[(-.202,-.250,1.286),(-.164,-.279,1.270),(-.118,-.306,1.278)],.006,'Mouth crease')
 line('Smile right',[(.118,-.306,1.278),(.164,-.279,1.270),(.202,-.250,1.286)],.006,'Mouth crease')
 for sign in (-1,1):
  line('Kind arched brow',[(sign*.070,-.225,1.558),(sign*.117,-.232,1.584),(sign*.168,-.220,1.579),(sign*.205,-.199,1.552)],.011,'Eye socket')
 # High, decorative crown and one precise orange forehead mark.
 crown_band()
 tilak()
 for sign in (-1,1):
  line('Crown side flourish',[(sign*.19,-.279,1.752),(sign*.22,-.267,1.777),(sign*.255,-.238,1.786)],.006,'Crown enamel')
 # Separate eye groups use the owner-specified centers and exact node labels.
 eye(-1);eye(1)
 # Curved trunk, soft dimensional tusks, fur strands and crown complete the portrait.
 trunk();fur_strokes();join_static()
 cam=scene_setup()
 # Editable local master and rendered CPU proof.
 bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'ganesha-portrait.blend'))
 bpy.ops.render.render(write_still=True)
 # Export only the four production meshes; preview lights/camera are not selected.
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0]
 bpy.ops.export_scene.gltf(filepath=str(GLB),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_texcoords=True,export_normals=True,export_cameras=False,export_lights=False,export_animations=False,export_skins=False,export_image_format='AUTO',export_extras=False,export_loglevel=-1)
 report=audit(GLB)
 if report['triangles']>90000 or report['externalUris'] or not report['rootIdentity'] or not {'CrownHead','EyeL','EyeR','Curl'}.issubset({n['name'] for n in report['nodes']}):raise RuntimeError('Portrait GLB verification failed: '+json.dumps(report))
 (OUT/'ganesha-portrait-audit.json').write_text(json.dumps(report,indent=2)+'\n')
 (ROOT/'native/art/regalia/scribe/NOTES.md').write_text('# Ganesha portrait head\n\nBuilt offline from the verified owner portrait only. The glTF is head-only and contains the named `CrownHead`, `EyeL`, `EyeR`, and `Curl` nodes. The separately authored eye centers remain at x=±0.135, y=-0.312, z=1.49. Crown, sculpted ears, tusks, tilak, face and trunk are 3D geometry. The silver fur-grain image is generated in the Blender source and packed into the GLB.\n\nRun from the workspace root: `umask 077 && python3 -B native/tools/blender_job.py native/art/regalia/scribe/build.py`. The Blender master, proof render, GLB and exact audit are under `private/dec31/atelier/regalia/scribe/`.\n')
 print(json.dumps(report,indent=2))
if __name__=='__main__':main()
