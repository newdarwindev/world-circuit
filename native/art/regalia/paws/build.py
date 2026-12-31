#!/usr/bin/env python3
"""Create separate, palette-ready articulated sleeve/hand pieces for portrait casts."""
from __future__ import annotations
import json, math, struct
from pathlib import Path
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/'private'/'dec31'/'atelier'/'regalia'/'paws'
ART=ROOT/'native'/'art'/'regalia'/'paws'
OUT.mkdir(parents=True,exist_ok=True);ART.mkdir(parents=True,exist_ok=True)

MATERIALS=('Coat','Shade','Light','Lining','Trim','Cord','Toggle','Brass','Thread','Paw','PawLight','PawDark','Pad','Claw')

def hexrgb(s):
    s=s.lstrip('#');c=[int(s[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c)

def material(name,color,rough=.55,metal=0.):
    m=bpy.data.materials.new(name);m.diffuse_color=(*hexrgb(color),1);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*hexrgb(color),1)
    p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
    return m

def palette(kind):
    sets={
      'standard':('#65449e','#4c3178','#9477c6','#30233f','#e0a550','#cf8e49','#7a4c2d','#dba64d','#e9c779','#c97e38','#e9aa57','#9c592d','#7d4930','#4f2b22'),
      'frog':('#75a82e','#46651d','#b7d45b','#35451e','#34b1a1','#238f8d','#e0b744','#e8bd4e','#efda83','#91c747','#c3df73','#4d7d31','#d68b2b','#87531e'),
      'elephant':('#bd6126','#88431f','#e3913b','#482c23','#2d9d98','#257b7c','#db5574','#e6b651','#eed08a','#9298a1','#c2c7cd','#5b626c','#754d3a','#e3d4af')}
    vals=sets[kind];return {name:material(name,color,.64 if name in ('Coat','Paw') else .46,.16 if name in ('Brass','Toggle') else 0.) for name,color in zip(MATERIALS,vals)}

def smooth_mesh(name,verts,faces,mat):
    me=bpy.data.meshes.new(name+' mesh');me.from_pydata(verts,[],faces);me.materials.append(mat);me.update()
    ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob)
    for p in me.polygons:p.use_smooth=True
    return ob

def catmull(a,b,c,d,t):
    return .5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t)

def sweep(name,points,radii,mat,ring=18,steps=9,flatten=.83):
    ring=min(ring,18);steps=min(steps,8)
    pts=[Vector(p) for p in points];centers=[];rs=[]
    for seg in range(len(pts)-1):
        p0=pts[max(0,seg-1)];p1=pts[seg];p2=pts[seg+1];p3=pts[min(len(pts)-1,seg+2)]
        for j in range(steps):
            t=j/steps;centers.append(catmull(p0,p1,p2,p3,t))
            q=t*t*(3-2*t);rs.append(radii[seg]*(1-q)+radii[seg+1]*q)
    centers.append(pts[-1]);rs.append(radii[-1])
    verts=[];faces=[]
    for i,c in enumerate(centers):
        tangent=(centers[min(i+1,len(centers)-1)]-centers[max(0,i-1)]).normalized()
        ref=Vector((0,1,0));u=tangent.cross(ref)
        if u.length<.15:u=tangent.cross(Vector((1,0,0)))
        u.normalize();v=tangent.cross(u).normalized()
        for j in range(ring):
            a=2*math.pi*j/ring
            verts.append(tuple(c+rs[i]*(math.cos(a)*u+flatten*math.sin(a)*v)))
        if i:
            old=(i-1)*ring;cur=i*ring
            for j in range(ring):faces.append((old+j,old+(j+1)%ring,cur+(j+1)%ring,cur+j))
    # close soft tips; end faces remain hidden inside the palm/cuff.
    faces.append(tuple(range(ring-1,-1,-1)));base=(len(centers)-1)*ring;faces.append(tuple(base+j for j in range(ring)))
    return smooth_mesh(name,verts,faces,mat)

def loop(name,center,normal,major,minor,mat,n=48,m=10,aspect=1.):
    c=Vector(center);N=Vector(normal).normalized();u=N.cross(Vector((0,0,1)))
    if u.length<.1:u=N.cross(Vector((1,0,0)))
    u.normalize();v=N.cross(u).normalized();verts=[];faces=[]
    for i in range(n):
        a=2*math.pi*i/n;radial=math.cos(a)*u+aspect*math.sin(a)*v
        for j in range(m):
            b=2*math.pi*j/m;verts.append(tuple(c+major*radial+minor*math.cos(b)*radial+minor*math.sin(b)*N))
    for i in range(n):
        for j in range(m):faces.append((i*m+j,i*m+(j+1)%m,((i+1)%n)*m+(j+1)%m,((i+1)%n)*m+j))
    return smooth_mesh(name,verts,faces,mat)

def ellipsoid(name,center,scale,mat,segments=22,rings=14,rotation=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=center)
    o=bpy.context.object;o.name=name;o.scale=scale
    if rotation:o.rotation_euler=rotation
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(mat)
    for p in o.data.polygons:p.use_smooth=True
    return o

def sleeve(side,m):
    s=-1 if side=='left' else 1
    shoulder=(s*.32,0,.923);elbow=(s*.47,-.108,.62);wrist=(s*.536,-.256,1.054)
    # One flowing cut sleeve with tapered elbow-to-cuff silhouette.
    sweep('Tailored sleeve shell',[shoulder,(s*.40,-.055,.79),elbow,(s*.525,-.194,.86),wrist],[.147,.158,.151,.132,.106],m['Coat'],24,8,.91)
    # A fine inner cuff lip and broad turned edge follow the oblique wrist plane.
    axis=Vector(wrist)-Vector((s*.525,-.194,.86))
    loop('Turned cuff piping',wrist,axis,.108,.010,m['Trim'],48,10,.88)
    loop('Cuff inner welt',tuple(Vector(wrist)-axis.normalized()*.028),axis,.097,.006,m['Lining'],40,8,.90)
    # Double seam piping: shoulder to elbow to wrist, laid just proud of cloth.
    for side_offset in (-1,1):
        pts=[(s*.32+side_offset*.078,-.119,.937),(s*.40+side_offset*.085,-.177,.80),
             (s*.47+side_offset*.081,-.251,.64),(s*.525+side_offset*.068,-.319,.86),(s*.536+side_offset*.041,-.355,1.044)]
        sweep('Raised tailored welt',pts,[.0028,.0035,.004,.0035,.0028],m['Trim'],8,8,.65)
        sweep('Fine running thread',[(x,y-.004,z) for x,y,z in pts],[.0008]*5,m['Thread'],6,6,.65)
    # Soft folds radiate from inner elbow and cuff without breaking the sleeve skin.
    for k in range(3):
        t=k-1
        p0=(s*(.42+t*.025),-.176,.80+t*.025)
        p1=(s*(.46+t*.022),-.223,.70+t*.020)
        p2=(s*(.49+t*.018),-.252,.65+t*.018)
        sweep('Gathered elbow fold',[p0,p1,p2],[.003,.004,.002],m['Light'] if k==0 else m['Shade'],8,7,.4)
    # Small coat toggles and brass anchors make the cuff read tailored.
    for dz in (-.052,.052):
        q=Vector(wrist)-axis.normalized()*.07+Vector((0,-.015,dz))
        loop('Cuff toggle eyelet',q,axis,.014,.003,m['Brass'],24,8,.9)
        ellipsoid('Coat toggle',(q.x,q.y-.003,q.z),(.010,.007,.010),m['Toggle'],16,10)
        sweep('Cuff cord',[(q.x-.012,q.y-.006,q.z),(q.x,q.y-.013,q.z+.004),(q.x+.012,q.y-.006,q.z)], [.0025,.003,.0025],m['Cord'],8,8,.8)
    return shoulder,elbow,wrist,axis.normalized()

def hand_left(m,kind,wrist,axis):
    # Screen-left sleeve bends into a compact palm and pinches at a fixed bead center.
    target=Vector((-.438,-.408,1.345));palm=Vector((-.465,-.351,1.235))
    start=Vector(wrist)-axis.normalized()*.045
    sweep('Furred wrist into pinch palm',[start,Vector(wrist),(-.505,-.320,1.135),palm],[.103,.094,.078,.070],m['Paw'],22,9,.84)
    ellipsoid('Soft palm',(palm.x,palm.y,palm.z),(.095,.060,.119),m['Paw'],36,24,rotation=(.18,-.24,-.22))
    sweep('Pinch palm crease',[(-.488,-.407,1.226),(-.467,-.414,1.231),(-.447,-.405,1.236)],[.0015,.0015,.001],m['PawDark'],8,6,.5)
    sweep('Narrow palm seam',[(-.488,-.404,1.220),(-.466,-.410,1.224),(-.447,-.401,1.229)],[.0012,.0012,.001],m['Pad'],8,6,.5)
    # Thumb opposes index across a 31 mm bead; fingertip center lines preserve front visibility.
    finger_mat=m['PawLight'] if kind!='elephant' else m['Paw']
    paths=[
      ('Pinching index',[(-.500,-.366,1.235),(-.505,-.392,1.284),(-.495,-.418,1.325),(-.489,-.414,1.345)], [.035,.032,.030,.026]),
      ('Pinching thumb',[(-.430,-.372,1.205),(-.407,-.401,1.256),(-.388,-.417,1.309),(-.387,-.413,1.345)], [.039,.035,.032,.026]),
      ('Curled middle finger',[(-.535,-.351,1.222),(-.551,-.390,1.253),(-.538,-.415,1.278),(-.513,-.419,1.274)], [.034,.031,.027,.020]),
      ('Curled ring finger',[(-.518,-.331,1.198),(-.542,-.367,1.224),(-.535,-.397,1.244),(-.512,-.405,1.240)], [.031,.028,.024,.017]),
      ('Curled little finger',[(-.490,-.317,1.187),(-.514,-.350,1.204),(-.509,-.378,1.218),(-.491,-.385,1.214)], [.027,.025,.020,.014])]
    if kind=='elephant':
        # Broad, dexterous elephant palm and trunk-adjacent fingers.
        ellipsoid('Broad elephant palm',(-.466,-.351,1.238),(.105,.066,.132),m['Paw'],36,24,rotation=(.12,-.20,-.18))
        ellipsoid('Elephant palm pad',(-.466,-.414,1.238),(.054,.014,.043),m['Pad'],24,14)
        ellipsoid('Elephant palm crease',(-.466,-.424,1.238),(.025,.006,.016),m['PawDark'],18,10)
        paths[0]=(paths[0][0], [(-.508,-.36,1.235),(-.516,-.392,1.29),(-.503,-.420,1.33),(-.492,-.414,1.345)],[.041,.038,.034,.029])
        paths[1]=(paths[1][0], [(-.426,-.37,1.20),(-.400,-.402,1.255),(-.382,-.419,1.31),(-.386,-.413,1.345)],[.043,.040,.035,.029])
    for name,pts,rs in paths:sweep(name,pts,rs,finger_mat,24,12,.85)
    # Hand-painted tactile knuckle pads and tiny, tucked claws.
    for x,y,z,r in [(-.489,-.414,1.345,.026),(-.387,-.413,1.345,.026),(-.538,-.415,1.278,.020),(-.512,-.405,1.240,.017)]:
        ellipsoid('Soft fingertip pad',(x,y-.003,z),(r,.010,r*.82),m['PawLight'],20,12)
    for x,z in [(-.538,1.278),(-.512,1.240)]:
        sweep('Short inset claw',[(x,-.422,z),(x+.008,-.430,z+.003),(x+.013,-.426,z+.006)],[.005,.003,0.001],m['Claw'],10,6,.7)
    # Delicate fur strokes flow down the back of the hand.
    for i in range(9):
        x=-.535+i*.018;z=1.205+(i%3)*.014
        sweep('Hand fur etch',[(x,-.410,z),(x+.008,-.418,z+.022),(x+.005,-.416,z+.042)],[.0015,.0012,.0003],m['PawLight'],6,5,.45)

def hand_right(m,kind,wrist,axis):
    # Screen-right hand is joined through a furred wrist and presented edge-on.
    start=Vector(wrist)-axis.normalized()*.045
    sweep('Furred wrist into greeting palm',[start,Vector(wrist),(.534,-.286,1.145),(.534,-.337,1.237)],[.103,.094,.076,.070],m['Paw'],22,9,.84)
    ellipsoid('Greeting palm',(.534,-.337,1.237),(.052,.078,.124),m['Paw'],36,24,rotation=(.08,-.30,-.10))
    sweep('Subtle palm crease',[(.515,-.410,1.217),(.534,-.414,1.225),(.552,-.402,1.236)],[.002,.002,.001],m['PawDark'],8,6,.5)
    sweep('Narrow palm pad seam',[(.512,-.409,1.220),(.534,-.412,1.219),(.554,-.400,1.226)],[.0015,.0015,.001],m['Pad'],8,6,.5)
    if kind=='frog':
        lengths=[.121,.122,.117,.106]
    elif kind=='elephant':
        lengths=[.119,.122,.117,.107]
    else:lengths=[.121,.122,.117,.106]
    bases=[.493,.518,.543,.568]
    for i,(x,L) in enumerate(zip(bases,lengths)):
        z0=1.270-(.010 if i in (0,3) else 0)
        splay=(i-1.5)*.009
        pts=[(x,-.326,z0),(x+splay*.35,-.345,z0+.045),(x+splay*.65,-.349,z0+L*.70),(x+splay,-.337,z0+L)]
        rad=.032 if kind=='elephant' else .030
        sweep('Greeting finger '+str(i+1),pts,[rad,rad*.96,rad*.79,rad*.54],m['PawLight'],24,12,.84)
        # Distinct knuckles and a softly capped fingertip.
        ellipsoid('Knuckle',(pts[1][0],pts[1][1]-.006,pts[1][2]),(rad*.92,.024,rad*.9),m['Paw'],20,14)
        if kind!='frog':sweep('Inlaid claw',[(pts[-1][0],pts[-1][1]-.008,pts[-1][2]-.009),(pts[-1][0]+.004,pts[-1][1]-.012,pts[-1][2]+.008)],[.004,.001],m['Claw'],10,6,.7)
        else:
            ellipsoid('Frog toe pad',(pts[-1][0],pts[-1][1]-.012,pts[-1][2]-.008),(.028,.013,.019),m['Pad'],20,12)
            sweep('Frog pad crease',[(pts[-1][0]-.007,pts[-1][1]-.022,pts[-1][2]-.009),(pts[-1][0]+.007,pts[-1][1]-.022,pts[-1][2]-.009)],[.0015,.0015],m['Claw'],6,5,.5)
    # Inward-curled thumb gives the palm an approachable greeting silhouette.
    thumb=[(.475,-.326,1.244),(.444,-.355,1.280),(.426,-.365,1.318),(.438,-.355,1.342)]
    sweep('Greeting thumb',thumb,[.036,.034,.030,.024],m['Paw'],26,12,.84)
    ellipsoid('Thumb pad',(thumb[-1][0],thumb[-1][1]-.009,thumb[-1][2]),(.025,.014,.024),m['PawLight'],20,14)
    for i in range(6):
        x=.494+i*.016
        sweep('Palm fur etch',[(x,-.383,1.208),(x+.003,-.386,1.232),(x+.002,-.376,1.255)],[.0014,.0012,.0002],m['PawLight'],6,5,.45)

def inspect_glb(path):
    data=path.read_bytes();magic,version,length=struct.unpack_from('<4sII',data,0)
    if magic!=b'glTF' or length!=len(data):raise RuntimeError('invalid GLB '+path.name)
    size,tag=struct.unpack_from('<I4s',data,12)
    if tag!=b'JSON':raise RuntimeError('GLB JSON chunk missing')
    doc=json.loads(data[20:20+size].decode('utf-8').rstrip(' \0'))
    tris=sum(doc['accessors'][p['indices']]['count']//3 if 'indices' in p else doc['accessors'][p['attributes']['POSITION']]['count']//3 for mesh in doc.get('meshes',[]) for p in mesh.get('primitives',[]))
    names=sorted(m.get('name','') for m in doc.get('materials',[]))
    missing=sorted(set(MATERIALS)-set(names))
    if tris>24000:raise RuntimeError(f'{path.name} exceeds 24k triangles: {tris}')
    if missing:raise RuntimeError(f'{path.name} is missing named materials: {missing}')
    if len(doc.get('meshes',[]))!=1:raise RuntimeError(f'{path.name} must export one mesh surface')
    if doc.get('animations'):raise RuntimeError(f'{path.name} should not add independent animations')
    return {'triangles':tris,'meshCount':len(doc.get('meshes',[])),'materials':names,'nodes':len(doc.get('nodes',[])),'externalUris':[b.get('uri') for b in doc.get('buffers',[]) if b.get('uri')]}

def build_one(side,kind,prefix):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m=palette(kind)
    shoulder,elbow,wrist,axis=sleeve(side,m)
    if side=='left':hand_left(m,kind,wrist,axis)
    else:hand_right(m,kind,wrist,axis)
    # Join all islands into one palette-separated surface. No body, lights or helper node exported.
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:o.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0];bpy.ops.object.join()
    obj=bpy.context.object;obj.name=f'{prefix} {side.title()} Sleeve and Hand';obj.data.name=f'{prefix} {side.title()} Surface'
    # identity node transform; the runtime may rotate the group about its elbow attachment.
    obj.location=(0,0,0);obj.rotation_euler=(0,0,0);obj.scale=(1,1,1)
    path=OUT/(f'{prefix.lower()}-{side}.glb' if prefix!='Portrait' else f'{side}.glb')
    bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);bpy.context.view_layer.objects.active=obj
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_image_format='AUTO',export_extras=False,export_cameras=False,export_lights=False)
    audit=inspect_glb(path)
    return {'path':str(path.relative_to(ROOT)),'bytes':path.stat().st_size,'boundsBlender':bounds(obj),**audit}

def bounds(obj):
    pts=[obj.matrix_world@Vector(corner) for corner in obj.bound_box]
    return {'min':[min(p[i] for p in pts) for i in range(3)],'max':[max(p[i] for p in pts) for i in range(3)]}

def render_pair(kind='standard',view='front'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=True
    scene.render.resolution_x=1280;scene.render.resolution_y=900;scene.render.resolution_percentage=100
    if scene.world is None:scene.world=bpy.data.worlds.new('Proof world')
    scene.world.color=(.08,.06,.11)
    def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
    camera_pos=(0,-3.4,1.42) if view=='front' else (-2.0,-3.0,1.42)
    bpy.ops.object.camera_add(location=camera_pos);cam=bpy.context.object;cam.name='PROOF camera';aim(cam,(0,-.18,1.18));cam.data.lens=46 if view=='front' else 48;scene.camera=cam
    for name,loc,power,color,size in [('key',(-2,-2,2.4),520,(1,.76,.48),2.4),('fill',(1.2,-1,2),360,(.55,.70,1),2.1),('rim',(0,1.2,2.3),500,(1,.49,.23),1.8)]:
        bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name='PROOF '+name;o.data.energy=power;o.data.color=color;o.data.shape='DISK';o.data.size=size;aim(o,(-.25,-.12,1.15))
    bpy.ops.mesh.primitive_plane_add(size=5,location=(0,0,.38));floor=bpy.context.object;floor.name='PROOF floor';floor.data.materials.append(material('Proof ground','#241d2a',.7))
    # Proof-only pair and a 31 mm contact bead show the requested meet point.
    mats=palette(kind)
    for side in ('left','right'):
        sleeve(side,mats)
        hand_left(mats,kind,(-.536,-.256,1.054),Vector((-.47,-.108,.62))-Vector((-.536,-.256,1.054))) if side=='left' else hand_right(mats,kind,(.536,-.256,1.054),Vector((.47,-.108,.62))-Vector((.536,-.256,1.054)))
    bead_color={'standard':'#7bb8e8','frog':'#f3cb4d','elephant':'#39b9ad'}[kind]
    bead=material('Proof-only 31 mm bead',bead_color,.22,.08)
    ellipsoid('Proof-only contact bead',(-.438,-.408,1.345),(.031,.031,.031),bead,28,18)
    scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG';base={'standard':'pair-proof','frog':'frog-proof','elephant':'elephant-proof'}[kind]
    scene.render.filepath=str(OUT/(base+'.png' if view=='front' else base+'-angled.png'))
    bpy.ops.render.render(write_still=True)

def main():
    records={}
    for kind,prefix in [('standard','Portrait'),('frog','Frog'),('elephant','Elephant')]:
        for side in ('left','right'):
            records[f'{prefix.lower()}-{side}']=build_one(side,kind,prefix)
    render_pair('standard');render_pair('standard','angled');render_pair('frog');render_pair('frog','angled');render_pair('elephant');render_pair('elephant','angled')
    evidence={'schema':'regalia-paws/1','authoring':'Blender 4.5.8 offline; custom swept sleeve/hand meshes; separate left/right GLBs; no body or external assets.','contact':{'beadCenterBlender':[-.438,-.408,1.345],'fingerRadius':.031,'screenRightHandTargetMaxZ':1.40,'shoulderCenters':{'left':[-.32,0,.923],'right':[.32,0,.923]},'elbowCenters':{'left':[-.47,-.108,.62],'right':[.47,-.108,.62]},'wristCenters':{'left':[-.536,-.256,1.054],'right':[.536,-.256,1.054]}},'models':records,'proofs':['private/dec31/atelier/regalia/paws/pair-proof.png','private/dec31/atelier/regalia/paws/frog-proof.png','private/dec31/atelier/regalia/paws/elephant-proof.png','private/dec31/atelier/regalia/paws/pair-proof-angled.png','private/dec31/atelier/regalia/paws/frog-proof-angled.png','private/dec31/atelier/regalia/paws/elephant-proof-angled.png']}
    (ART/'manifest.json').write_text(json.dumps(evidence,indent=2)+'\n')
    (OUT/'left.blend').write_bytes(b'') if False else None
    print(json.dumps(evidence,indent=2))

if __name__=='__main__':main()
