#!/usr/bin/env python3
"""Create separate, palette-ready articulated sleeve/hand pieces for portrait casts."""
from __future__ import annotations
import json, math, struct
from pathlib import Path
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/'private'/'dec31'/'atelier'/'atelier_paws'
ART=ROOT/'native'/'art'/'atelier_paws'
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
    sweep('Tailored sleeve shell',[shoulder,(s*.40,-.055,.79),elbow,(s*.525,-.194,.86),wrist],[.144,.139,.112,.124,.102],m['Coat'],24,10,.91)
    # A plush rolled cuff is layered across the same oblique wrist plane.
    axis=Vector(wrist)-Vector((s*.525,-.194,.86))
    loop('Broad turned cloth cuff',wrist,axis,.111,.019,m['Light'],48,12,.88)
    loop('Turned cuff piping',tuple(Vector(wrist)+axis.normalized()*.007),axis,.114,.007,m['Trim'],48,10,.88)
    loop('Cuff inner welt',tuple(Vector(wrist)-axis.normalized()*.030),axis,.096,.008,m['Lining'],40,10,.90)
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
    # Shallow cloth gathers lead into the turned cuff and read in profile.
    for k in range(3):
        dz=(k-1)*.026
        sweep('Wrist cloth fold',[(s*.485,-.268,.94+dz),(s*.515,-.291,.98+dz),(s*.535,-.315,1.025+dz)],
              [.0035,.004,.002],m['Light'] if k==1 else m['Shade'],8,7,.5)
    # Small coat toggles and brass anchors make the cuff read tailored.
    for dz in (-.052,.052):
        q=Vector(wrist)-axis.normalized()*.07+Vector((0,-.015,dz))
        loop('Cuff toggle eyelet',q,axis,.014,.003,m['Brass'],24,8,.9)
        ellipsoid('Coat toggle',(q.x,q.y-.003,q.z),(.010,.007,.010),m['Toggle'],16,10)
        sweep('Cuff cord',[(q.x-.012,q.y-.006,q.z),(q.x,q.y-.013,q.z+.004),(q.x+.012,q.y-.006,q.z)], [.0025,.003,.0025],m['Cord'],8,8,.8)
    return shoulder,elbow,wrist,axis.normalized()

def fuse_hand(core,name):
    # Fuse wrist, palm and digit bases into one continuous organic surface.
    bpy.ops.object.select_all(action='DESELECT')
    for ob in core: ob.select_set(True)
    bpy.context.view_layer.objects.active=core[0]
    if len(core)>1: bpy.ops.object.join()
    ob=bpy.context.object;ob.name=name
    ob.data.remesh_voxel_size=.009
    bpy.ops.object.voxel_remesh()
    for poly in ob.data.polygons: poly.use_smooth=True
    return ob

def hand_left(m,kind,wrist,axis):
    # Continuous palm and bent fingers lightly close around the same Strand.GRASP bead.
    start=Vector(wrist)-axis.normalized()*.045
    core=[sweep('Continuous bead-hand wrist',[start,Vector(wrist),(-.505,-.320,1.145),(-.465,-.351,1.235)],
                [.099,.091,.083,.080],m['Paw'],24,10,.86),
          ellipsoid('Bead-hand palm core',(-.465,-.351,1.235),(.101,.076,.119),m['Paw'],32,22,rotation=(.12,-.20,-.18))]
    index=[(-.514,-.350,1.243),(-.509,-.380,1.292),(-.495,-.402,1.329),(-.488,-.408,1.345)]
    thumb=[(-.414,-.354,1.220),(-.398,-.385,1.261),(-.390,-.405,1.309),(-.388,-.408,1.345)]
    core.append(sweep('Bead pinch index',index,[.035,.033,.029,.025],m['Paw'],24,12,.86))
    core.append(sweep('Bead pinch thumb',thumb,[.041,.037,.031,.025],m['Paw'],24,12,.86))
    folded=[
      ('Folded middle finger',[(-.531,-.328,1.247),(-.552,-.352,1.273),(-.540,-.382,1.278),(-.514,-.396,1.269)],[.034,.031,.026,.020]),
      ('Folded ring finger',[(-.519,-.321,1.218),(-.541,-.348,1.242),(-.532,-.377,1.248),(-.510,-.391,1.240)],[.031,.029,.024,.018]),
      ('Folded little finger',[(-.499,-.316,1.194),(-.522,-.340,1.213),(-.518,-.368,1.222),(-.499,-.379,1.216)],[.028,.026,.021,.016])]
    for name,pts,rs in folded: core.append(sweep(name,pts,rs,m['Paw'],22,10,.86))
    fuse_hand(core,'Unified articulated bead-grip hand')
    # Small warm pads finish the two contact tips while preserving exact bead centers.
    ellipsoid('Index contact pad',(-.488,-.408,1.345),(.022,.012,.021),m['PawLight'],18,12)
    ellipsoid('Thumb contact pad',(-.388,-.408,1.345),(.022,.012,.021),m['PawLight'],18,12)
    if kind=='frog':
        sweep('Frog bead-grip crease',[(-.488,-.417,1.213),(-.466,-.424,1.220),(-.445,-.416,1.226)],[.0015,.0013,.001],m['PawDark'],8,6,.5)
        for x in (-.489,-.387):
            x=-.488 if x<-.4 else -.388
            ellipsoid('Frog bead fingertip pad',(x,-.408,1.345),(.022,.010,.021),m['Pad'],18,12)
            sweep('Frog fingertip crease',[(x-.007,-.418,1.344),(x+.007,-.418,1.344)],[.0014,.0014],m['Claw'],6,5,.5)
    elif kind=='elephant':
        ellipsoid('Elephant pinch pad',(-.438,-.425,1.327),(.031,.008,.021),m['Pad'],20,12)
        sweep('Elephant palm crease',[(-.489,-.418,1.214),(-.466,-.425,1.223),(-.444,-.416,1.230)],[.0015,.0013,.001],m['PawDark'],8,6,.5)
        sweep('Elephant tucked nail',[(-.516,-.398,1.264),(-.511,-.403,1.268)],[.0025,.001],m['Claw'],8,5,.6)
    else:
        sweep('Soft palm crease',[(-.493,-.421,1.215),(-.469,-.429,1.223),(-.444,-.421,1.231)],[.0018,.0015,.001],m['PawDark'],8,6,.5)
        sweep('Palm inset seam',[(-.488,-.423,1.206),(-.466,-.430,1.213),(-.446,-.422,1.220)],[.0012,.0012,.001],m['Pad'],8,6,.5)
        sweep('Tucked nail accent',[(-.516,-.400,1.264),(-.511,-.405,1.268)],[.0025,.001],m['Claw'],8,5,.6)
    # Fine fur etching stays sparse on the back, away from articulated finger joints.
    for i in range(5):
        x=-.514+i*.022;z=1.205+(i%2)*.016
        sweep('Soft hand fur etch',[(x,-.406,z),(x+.005,-.414,z+.018),(x+.004,-.412,z+.031)],[.0012,.001,.0002],m['PawLight'],6,5,.45)

def hand_right(m,kind,wrist,axis):
    # Open greeting hand. Fingers fan across the palm's Y width so they remain
    # distinct in the portrait's side-profile camera instead of collapsing edge-on.
    start=Vector(wrist)-axis.normalized()*.045
    core=[sweep('Continuous greeting wrist',[start,Vector(wrist),(.534,-.304,1.150),(.534,-.340,1.244)],
                [.098,.091,.078,.072],m['Paw'],24,10,.86),
          ellipsoid('Open greeting palm core',(.534,-.340,1.244),(.060,.105,.104),m['Paw'],32,22,rotation=(.05,-.12,-.08))]
    # The four fingers spread across the palm plane (Y); this is the visible
    # width in the approved side profile. Their centers remain below z=1.40.
    finger_y=[-.435,-.375,-.305,-.245]
    tips=[-.475,-.415,-.305,-.225]
    top_z=[1.369,1.383,1.383,1.369]
    for i,(y,yt,zt) in enumerate(zip(finger_y,tips,top_z)):
        x=.534+(i-1.5)*.006
        p=[(x,y,1.272-(.006 if i in (0,3) else 0)),
           (x+(i-1.5)*.003,y+(yt-y)*.38,1.315),
           (x+(i-1.5)*.005,yt,zt-.034),
           (x+(i-1.5)*.004,yt,zt)]
        r=.024 if i in (1,2) else .022
        core.append(sweep('Open greeting finger '+str(i+1),p,[r,r*.94,r*.82,r*.60],m['Paw'],22,11,.88))
    # Thumb opens outward from the palm, with its pad turned toward the viewer.
    thumb=[(.515,-.407,1.246),(.500,-.444,1.269),(.501,-.459,1.302),(.518,-.447,1.319)]
    core.append(sweep('Open greeting thumb',thumb,[.032,.030,.026,.021],m['Paw'],22,11,.88))
    fuse_hand(core,'Unified open greeting hand')
    if kind=='frog':
        sweep('Frog greeting palm crease',[(.521,-.424,1.217),(.534,-.430,1.231),(.547,-.419,1.244)],[.0015,.0013,.001],m['PawDark'],8,6,.5)
        for y,z in zip(tips,top_z):
            ellipsoid('Frog greeting fingertip pad',(.534,y,z-.010),(.014,.020,.010),m['Pad'],16,10)
            sweep('Frog toe-pad crease',[(.534,y-.008,z-.012),(.534,y+.008,z-.012)],[.0012,.0012],m['Claw'],6,5,.5)
    elif kind=='elephant':
        sweep('Elephant greeting palm crease',[(.521,-.424,1.217),(.534,-.430,1.231),(.547,-.419,1.244)],[.0015,.0013,.001],m['PawDark'],8,6,.5)
        ellipsoid('Elephant greeting palm pad',(.534,-.433,1.238),(.040,.008,.034),m['Pad'],20,12)
        for y,z in zip(tips,top_z):
            sweep('Soft elephant nail',[(.534,y,z-.010),(.538,y,z-.002)],[.004,.001],m['Claw'],8,5,.7)
    else:
        sweep('Open palm crease',[(.520,-.431,1.215),(.534,-.435,1.232),(.548,-.425,1.248)],[.0018,.0015,.001],m['PawDark'],8,6,.5)
        sweep('Open palm pad seam',[(.520,-.432,1.210),(.534,-.437,1.224),(.548,-.426,1.241)],[.0012,.0012,.001],m['Pad'],8,6,.5)
        for y,z in zip(tips,top_z):
            sweep('Short inset greeting claw',[(.534,y,z-.009),(.538,y,z-.002)],[.0035,.001],m['Claw'],8,5,.7)
    # Fine fur etch on the back of the upright hand.
    for i in range(5):
        y=-.397+i*.027
        sweep('Greeting hand fur etch',[(.595,y,1.205),(.597,y,1.232),(.590,y,1.258)],[.0012,.001,.0002],m['PawLight'],6,5,.45)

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
    # Read exported position/index accessors and count zero-area triangles.
    bin_off=20+size;bin_len,bin_tag=struct.unpack_from('<I4s',data,bin_off)
    if bin_tag!=b'BIN\x00':raise RuntimeError('GLB binary chunk missing')
    binary=data[bin_off+8:bin_off+8+bin_len];degenerate=0
    def accessor_values(ai,fmt,arity):
        ac=doc['accessors'][ai];bv=doc['bufferViews'][ac['bufferView']]
        start=bv.get('byteOffset',0)+ac.get('byteOffset',0);stride=bv.get('byteStride',struct.calcsize(fmt)*arity)
        out=[]
        for i in range(ac['count']):out.append(struct.unpack_from('<'+fmt*arity,binary,start+i*stride))
        return out
    for mesh in doc.get('meshes',[]):
        for prim in mesh.get('primitives',[]):
            pos=accessor_values(prim['attributes']['POSITION'],'f',3)
            if 'indices' in prim:
                ia=doc['accessors'][prim['indices']];fmt={5123:'H',5125:'I'}.get(ia['componentType'])
                ids=[q[0] for q in accessor_values(prim['indices'],fmt,1)]
            else:ids=list(range(len(pos)))
            for i in range(0,len(ids)-2,3):
                a=Vector(pos[ids[i]]);b=Vector(pos[ids[i+1]]);c=Vector(pos[ids[i+2]])
                if (b-a).cross(c-a).length_squared<1e-18:degenerate+=1
    return {'triangles':tris,'degenerateTriangles':degenerate,'meshCount':len(doc.get('meshes',[])),'materials':names,'nodes':len(doc.get('nodes',[])),'externalUris':[b.get('uri') for b in doc.get('buffers',[]) if b.get('uri')]}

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
    evidence={'schema':'regalia-paws/1','authoring':'Blender 4.5.8 offline; custom swept sleeve/hand meshes; separate left/right GLBs; no body or external assets.','contact':{'beadCenterBlender':[-.438,-.408,1.345],'fingerRadius':.031,'screenRightHandTargetMaxZ':1.40,'shoulderCenters':{'left':[-.32,0,.923],'right':[.32,0,.923]},'elbowCenters':{'left':[-.47,-.108,.62],'right':[.47,-.108,.62]},'wristCenters':{'left':[-.536,-.256,1.054],'right':[.536,-.256,1.054]}},'models':records,'proofs':['private/dec31/atelier/atelier_paws/pair-proof.png','private/dec31/atelier/atelier_paws/frog-proof.png','private/dec31/atelier/atelier_paws/elephant-proof.png','private/dec31/atelier/atelier_paws/pair-proof-angled.png','private/dec31/atelier/atelier_paws/frog-proof-angled.png','private/dec31/atelier/atelier_paws/elephant-proof-angled.png']}
    (ART/'manifest.json').write_text(json.dumps(evidence,indent=2)+'\n')
    (OUT/'left.blend').write_bytes(b'') if False else None
    print(json.dumps(evidence,indent=2))

if __name__=='__main__':main()
