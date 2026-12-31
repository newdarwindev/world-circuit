#!/usr/bin/env python3
"""Procedurally author the Bear/Panda/Otter cast pilot with local Blender only."""
from __future__ import annotations
import json, math, random, struct, sys
from array import array
from pathlib import Path
import bmesh
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/'native'/'project'/'cast'
ATELIER=ROOT/'private'/'dec31'/'atelier'/'round'
OUT.mkdir(parents=True,exist_ok=True);ATELIER.mkdir(parents=True,exist_ok=True)
FPS=24
BONES={
 'Root':((0,0,0),(0,0,.43),None),
 'Spine':((0,0,.42),(0,0,.76),'Root'),
 'Chest':((0,0,.76),(0,0,1.08),'Spine'),
 'Neck':((0,0,1.08),(0,0,1.28),'Chest'),
 'Head':((0,0,1.28),(0,0,1.53),'Neck'),
 'Jaw':((0,-.24,1.31),(0,-.33,1.34),'Head'),
 'Eye.L':((-.17,-.33,1.45),(-.17,-.33,1.50),'Head'),
 'Eye.R':(( .17,-.33,1.45),( .17,-.33,1.50),'Head'),
 'ArmUpper.L':((-.35,0,.98),(-.397,-.229,.879),'Chest'),
 'ArmFore.L':((-.397,-.229,.879),(-.24,-.437,.849),'ArmUpper.L'),
 'Hand.L':((-.24,-.437,.849),(-.24,-.562,.819),'ArmFore.L'),
 'ArmUpper.R':(( .35,0,.98),( .42,-.08,.78),'Chest'),
 'ArmFore.R':(( .42,-.08,.78),( .45,-.32,.92),'ArmUpper.R'),
 'Hand.R':(( .45,-.32,.92),( .52,-.40,1.02),'ArmFore.R'),
 'Tail':((0,.20,.42),(0,.52,.40),'Root')
}


def srgb(hexcode):
    c=hexcode.lstrip('#');v=[int(c[i:i+2],16)/255 for i in (0,2,4)]
    return tuple((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4) for x in v)


def mat(name,color,rough=.46,metal=0.0,texture=None):
    m=bpy.data.materials.new(name);m.diffuse_color=(*srgb(color),1);m.use_nodes=True
    n=m.node_tree.nodes;p=n.get('Principled BSDF');p.inputs['Base Color'].default_value=(*srgb(color),1)
    p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
    if texture:
        image=bpy.data.images.load(str(texture),check_existing=True);image.pack()
        tex=n.new('ShaderNodeTexImage');tex.image=image;tex.interpolation='Linear'
        uv=n.new('ShaderNodeTexCoord');m.node_tree.links.new(uv.outputs['UV'],tex.inputs['Vector'])
        m.node_tree.links.new(tex.outputs['Color'],p.inputs['Base Color'])
    if 'Coat Weight' in p.inputs:p.inputs['Coat Weight'].default_value=.012 if metal<.1 else .12
    if 'Coat Roughness' in p.inputs:p.inputs['Coat Roughness'].default_value=.58
    return m


def patterned(name,base,variant,kind,seed):
    path=ATELIER/(name.lower().replace(' ','_')+'_pattern.png')
    rng=random.Random(seed);n=256;pixels=array('f')
    b=srgb(base);a=srgb(variant)
    for y in range(n):
        for x in range(n):
            wave=(math.sin(x*.42+math.sin(y*.09))*math.sin(y*.14+x*.035))*.32
            grain=(rng.random()-.5)*.060
            if kind=='fur':
                band=(math.sin(y*2.35+math.sin(x*.12)*1.8)+math.sin(x*.68+y*.24))*.018
                w=max(0,min(1,.44+wave*.25+band+grain))
            elif kind=='cloth':
                thread=(.045 if (x%7 in (0,1)) else -.012)+( .025 if y%5==0 else 0)
                w=max(0,min(1,.43+wave*.12+thread+grain))
            else:w=max(0,min(1,.50+wave*.12+grain))
            for j in range(3):pixels.append(max(0,min(1,b[j]*(1-w)+a[j]*w)))
            pixels.append(1.0)
    image=bpy.data.images.new(name+' weave',width=n,height=n,alpha=True)
    image.pixels.foreach_set(pixels);image.filepath_raw=str(path);image.file_format='PNG';image.save();image.pack()
    return mat(name,base,.74 if kind=='fur' else .68,0,path)


def usemat(obj,material):
    obj.data.materials.clear();obj.data.materials.append(material)
    if hasattr(obj.data,'polygons'):
        for p in obj.data.polygons:p.use_smooth=True


def weight(obj,bone):
    group=obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
    if len(obj.data.vertices):group.add(list(range(len(obj.data.vertices))),1.0,'REPLACE')


def sphere(name,loc,scale,material,bone,rotation=(0,0,0),segments=24,rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=loc,rotation=rotation)
    o=bpy.context.object;o.name=name;o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    usemat(o,material);weight(o,bone);return o


def cube(name,loc,scale,material,bone,rotation=(0,0,0),bevel=.035):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc,rotation=rotation)
    o=bpy.context.object;o.name=name;o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if bevel:
        mod=o.modifiers.new('Soft tailored edges','BEVEL');mod.width=bevel;mod.segments=3
        bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in o.data.polygons:p.use_smooth=True
    usemat(o,material);weight(o,bone);return o


def panel(name,front,depth,material,bone):
    front=[tuple(v) for v in front];back=[(x,y+depth,z) for x,y,z in front];n=len(front)
    verts=front+back;faces=[tuple(range(n)),tuple(range(2*n-1,n-1,-1))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    me=bpy.data.meshes.new(name+' tailored mesh');me.from_pydata(verts,[],faces);me.materials.append(material);me.update()
    o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
    bevel=o.modifiers.new('Soft cloth edge','BEVEL');bevel.width=.008;bevel.segments=2
    bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=bevel.name)
    usemat(o,material);weight(o,bone);return o


def rod(name,a,b,radius,material,bone,radius2=None,vertices=14):
    a,b=Vector(a),Vector(b);direction=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=radius if radius2 is None else radius2,
        radius2=radius,depth=direction.length,location=(a+b)*.5)
    o=bpy.context.object;o.name=name;o.rotation_mode='QUATERNION';o.rotation_quaternion=direction.to_track_quat('Z','Y')
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    bevel=o.modifiers.new('Rounded tube','BEVEL');bevel.width=min(radius*.23,.012);bevel.segments=2
    bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=bevel.name)
    usemat(o,material);weight(o,bone);return o


def sleeve_tube(name,shoulder,elbow,wrist,material,upper_bone,fore_bone):
    """One continuous, smoothly tapered sleeve with a blended elbow weight."""
    pts=[Vector(shoulder),Vector(elbow),Vector(wrist)]
    centers=[];radii=[];samples=18
    def catmull(p0,p1,p2,p3,t):
        return .5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t*t+(-p0+3*p1-3*p2+p3)*t*t*t)
    for seg in range(2):
        p0=pts[max(0,seg-1)];p1=pts[seg];p2=pts[seg+1];p3=pts[min(2,seg+2)]
        for j in range(samples):
            t=j/samples;centers.append(catmull(p0,p1,p2,p3,t))
            r0,r1=((.165,.139) if seg==0 else (.139,.103))
            t2=t*t*(3-2*t);radii.append(r0*(1-t2)+r1*t2)
    centers.append(pts[-1]);radii.append(.103)
    ring=24;verts=[];faces=[];n_total=len(centers)-1
    group_ids={upper_bone:[],fore_bone:[]};group_weights={upper_bone:[],fore_bone:[]}
    for i,c in enumerate(centers):
        tangent=(centers[min(i+1,n_total)]-centers[max(i-1,0)]).normalized()
        ref=Vector((0,1,0));a=tangent.cross(ref)
        if a.length<.1:a=tangent.cross(Vector((1,0,0)))
        a.normalize();b=tangent.cross(a).normalized();r=radii[i]
        for j in range(ring):
            theta=2*math.pi*j/ring
            verts.append(tuple(c+r*(math.cos(theta)*a+.82*math.sin(theta)*b)))
        progress=i/n_total
        fore=max(0.0,min(1.0,(progress-.43)/.14));upper=1.0-fore
        start=i*ring;ids=list(range(start,start+ring))
        group_ids[upper_bone].extend(ids);group_weights[upper_bone].extend([upper]*ring)
        group_ids[fore_bone].extend(ids);group_weights[fore_bone].extend([fore]*ring)
        if i:
            prev=(i-1)*ring
            for j in range(ring):faces.append((prev+j,prev+(j+1)%ring,start+(j+1)%ring,start+j))
    faces.extend([tuple(range(ring-1,-1,-1)),tuple((len(centers)-1)*ring+j for j in range(ring))])
    me=bpy.data.meshes.new(name+' mesh');me.from_pydata(verts,[],faces);me.materials.append(material);me.update()
    ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob)
    for poly in me.polygons:poly.use_smooth=True
    for bone,ids in group_ids.items():
        group=ob.vertex_groups.new(name=bone)
        for idx,weight_value in zip(ids,group_weights[bone]):
            if weight_value>1e-6:group.add([idx],weight_value,'REPLACE')
    return ob


def torus(name,loc,major,minor,material,bone,rotation=(math.pi/2,0,0),major_segments=32,minor_segments=8):
    bpy.ops.mesh.primitive_torus_add(major_segments=major_segments,minor_segments=minor_segments,
        major_radius=major,minor_radius=minor,location=loc,rotation=rotation)
    o=bpy.context.object;o.name=name;usemat(o,material);weight(o,bone);return o


def curve(name,points,radius,material,bone,cyclic=False):
    data=bpy.data.curves.new(name,'CURVE');data.dimensions='3D';data.resolution_u=8;data.bevel_depth=radius;data.bevel_resolution=3
    s=data.splines.new('BEZIER');s.bezier_points.add(len(points)-1)
    for p,co in zip(s.bezier_points,points):p.co=co;p.handle_left_type='AUTO';p.handle_right_type='AUTO'
    s.use_cyclic_u=cyclic;o=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o=bpy.context.object
    usemat(o,material);weight(o,bone);return o


def make_bones():
    bpy.ops.object.armature_add(enter_editmode=True,location=(0,0,0));rig=bpy.context.object;rig.name='Cast_Rig';rig.data.name='Cast_Skeleton'
    for bone in list(rig.data.edit_bones):rig.data.edit_bones.remove(bone)
    created={}
    for name,(head,tail,parent) in BONES.items():
        b=rig.data.edit_bones.new(name);b.head=head;b.tail=tail;b.use_deform=True;created[name]=b
        if parent:b.parent=created[parent]
    bpy.ops.object.mode_set(mode='OBJECT');rig.show_in_front=True
    return rig


def setmat_palette(tag,colors):
    fur=patterned(tag+' Fur',colors['fur'],colors['fur_light'],'fur',colors['seed'])
    coat=patterned(tag+' Jacket',colors['coat'],colors['coat_light'],'cloth',colors['seed']+1)
    shirt=patterned(tag+' Knit',colors['shirt'],colors['shirt_light'],'cloth',colors['seed']+2)
    mats={
      'fur':fur,'fur2':mat(tag+' Fur Tufts',colors['fur_light'],.80),
      'muzzle':mat(tag+' Muzzle',colors['muzzle'],.62),'patch':mat(tag+' Markings',colors['patch'],.58),
      'coat':coat,'coat2':mat(tag+' Tailoring',colors['coat_light'],.43),'shirt':shirt,
      'seam':mat(tag+' Stitching',colors['seam'],.5),'metal':mat(tag+' Brushed Brass',colors['metal'],.24,.62),
      'dark':mat(tag+' Nose and Mouth',colors['dark'],.38,.035),
      'eye':mat(tag+' Warm Sclera','#f4dfbf',.40),'iris':mat(tag+' Iris',colors['iris'],.31),
      'pupil':mat(tag+' Pupil','#140e0b',.23),'glint':mat(tag+' Catchlight','#ffffff',.16),
      'tongue':mat(tag+' Tongue','#ad4054',.33),'inside':mat(tag+' Inner Ear',colors['inside'],.61),
      'glass':mat(tag+' Fine Spectacle Bronze',colors['glass'],.36,.34),
      'glass_lens':mat(tag+' Clear Lens',colors['lens'],.15,.10),
      'pad':mat(tag+' Paw Pads',colors['pad'],.44)
    }
    return mats


def jacket_and_body(kind,m):
    sphere('Seat hip',(0,.015,.39),(.34,.24,.25),m['coat'],'Root')
    # Folded trouser legs and soft feet read as a seated figure without a chair.
    for side in (-1,1):
        sphere('Trouser thigh',(side*.22,-.01,.29),(.235,.31,.16),m['coat'],'Spine',rotation=(.20,0,side*.08))
        sphere('Trouser cuff',(side*.22,-.25,.16),(.15,.20,.12),m['coat2'],'Spine')
        sphere('Shoe-paw',(side*.22,-.42,.105),(.17,.24,.095),m['fur'],'Spine')
        for j in range(3):sphere('Toe',(side*.22+(j-1)*.065,-.57,.10),(.045,.065,.045),m['fur2'],'Spine',segments=12,rings=8)
    cube('Tailored jacket body',(0,0,.75),(.76,.43,.62),m['coat'],'Chest',bevel=.19)
    sphere('Shirt chest',(0,-.222,.82),(.235,.055,.33),m['shirt'],'Chest')
    # Offset lapels form a crisp V over the knit shirt.
    for side in (-1,1):
        panel('Tailored lapel',[(side*.045,-.282,1.075),(side*.34,-.255,1.015),(side*.225,-.290,.80),(side*.045,-.305,.985)],.030,m['coat2'],'Chest')
        curve('Lapel topstitch',[(side*.07,-.315,1.06),(side*.31,-.291,1.005),(side*.215,-.325,.825)],.0032,m['seam'],'Chest')
        cube('Pocket',(side*.225,-.254,.67),(.205,.052,.13),m['coat2'],'Chest',rotation=(0,side*.05,0),bevel=.035)
        curve('Pocket stitch',[(side*.32,-.288,.71),(side*.225,-.292,.70),(side*.13,-.288,.71)],.0035,m['seam'],'Chest')
        for j in range(3):
            sphere('Cuff button',(side*.30,-.29,.56+j*.035),(.012,.009,.012),m['metal'],'Chest',segments=10,rings=6)
    curve('Center seam',[(0,-.282,.50),(0,-.286,.71),(0,-.285,.91),(0,-.25,1.05)],.004,m['seam'],'Chest')
    for z in (.58,.72,.87,1.00):sphere('Jacket button',(.035,-.291,z),(.018,.012,.018),m['metal'],'Chest',segments=12,rings=8)
    # Knit collar and species-specific neck trim.
    sphere('Short throat',(0,.012,1.143),(.195,.170,.164),m['muzzle'],'Neck')
    torus('Soft knit collar',(0,-.025,1.075),.189,.030,m['shirt'],'Neck',rotation=(0,0,0),major_segments=40,minor_segments=10)
    for side in (-1,1):
        panel('Shirt collar point',[(side*.045,-.30,1.105),(side*.16,-.296,1.035),(side*.09,-.31,.985)],.025,m['shirt'],'Chest')
    if kind=='otter':
        # A single close ribbed collar replaces the oversized stacked neck ring.
        for j in range(7):
            x=-.15+j*.05
            curve('Fine otter collar rib',[(x,-.165,1.103),(x,-.171,1.065)],.0022,m['seam'],'Neck')
    # The continuous sleeve mesh supplies the shoulder contour without detached pads.
    return


def add_arm(kind,side,m):
    sign=-1 if side=='L' else 1
    upper='ArmUpper.'+side;fore='ArmFore.'+side;hand='Hand.'+side
    if kind=='otter' and side=='R':
        wrist=(.48,-.37,1.00);elbow=(.42,-.20,.83);shoulder=(.38,-.02,.94)
    elif kind=='panda' and side=='R':
        wrist=(.258,-.311,1.136);elbow=(.43,-.20,1.02);shoulder=(.37,-.02,.96)
    else:
        wrist=(sign*.24,-.437,.849) if side=='L' else (sign*.448,-.33,1.012)
        elbow=(sign*.397,-.229,.879);shoulder=(sign*.37,-.02,.95)
    # One smooth tailored sleeve follows shoulder, elbow and wrist without visible seams.
    sleeve_tube('Continuous tailored sleeve',shoulder,elbow,wrist,m['coat'],upper,fore)
    sphere('Tailored wrist cuff',wrist,(.093,.082,.066),m['coat2'],fore,segments=24,rings=16)
    return {'shoulder':shoulder,'elbow':elbow,'wrist':wrist}


def rig_mesh(parts,rig):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        if len(o.data.uv_layers)==1:o.data.uv_layers[0].name="UVMap"
        o.select_set(True)
    active=parts[0];bpy.context.view_layer.objects.active=active
    bpy.ops.object.join();mesh=bpy.context.object;mesh.name='Sculpted_Character';mesh.data.name='Sculpted_Surface'
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    # Weld coincident primitive tips and dissolve zero-area edges before export.
    bm=bmesh.new();bm.from_mesh(mesh.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=5e-7)
    bmesh.ops.dissolve_degenerate(bm,dist=1e-7,edges=list(bm.edges))
    bm.to_mesh(mesh.data);bm.free();mesh.data.update()
    mod=mesh.modifiers.new('Articulated cast rig','ARMATURE');mod.object=rig
    mesh.parent=rig;mesh.matrix_parent_inverse=rig.matrix_world.inverted()
    for p in mesh.data.polygons:p.use_smooth=True
    return mesh


def animate(rig,kind):
    # Sampling 0..192 yields exactly eight seconds at 24 fps in Godot as well
    # as in the Blender scene; frame 193 remains an authored matching wrap key.
    scene=bpy.context.scene;scene.frame_start=0;scene.frame_end=192;scene.render.fps=FPS;scene.render.fps_base=1
    rig.animation_data_create();action=bpy.data.actions.new('Take');rig.animation_data.action=action
    poses={n:rig.pose.bones[n] for n in rig.pose.bones.keys()}
    for p in poses.values():p.rotation_mode='XYZ'
    channels=['location','rotation_euler','scale']
    def reset():
        for p in poses.values():p.location=(0,0,0);p.rotation_euler=(0,0,0);p.scale=(1,1,1)
    def key(frame):
        scene.frame_set(frame)
        for name in ('Spine','Chest','Neck','Head','Jaw','Eye.L','Eye.R','ArmUpper.L','ArmFore.L','Hand.L','ArmUpper.R','ArmFore.R','Hand.R','Tail'):
            p=poses[name]
            for ch in channels:p.keyframe_insert(data_path=ch,frame=frame,group=name)
    reset();key(0);key(1)
    reset();poses['Chest'].rotation_euler[1]=.018;key(24)
    reset();poses['Chest'].rotation_euler[1]=-.012;poses['Eye.L'].scale[2]=.08;poses['Eye.R'].scale[2]=.08;key(36)
    reset();poses['Eye.L'].scale[2]=1;poses['Eye.R'].scale[2]=1;poses['Head'].rotation_euler[2]=.025;key(40)
    reset();poses['Chest'].rotation_euler[1]=.02;poses['Head'].rotation_euler[2]=-.015;key(48)
    reset();poses['Chest'].rotation_euler[1]=.015;poses['Head'].rotation_euler[2]=-.025
    poses['Eye.L'].location[0]=-.018;poses['Eye.R'].location[0]=-.018
    if kind=='bear':
        poses['ArmUpper.R'].rotation_euler[1]=-.18;poses['ArmFore.R'].rotation_euler[0]=-.12;poses['Hand.R'].rotation_euler[2]=-.12
        poses['ArmUpper.L'].rotation_euler[1]=.06
    elif kind=='panda':
        poses['ArmUpper.R'].rotation_euler[1]=-.30;poses['ArmFore.R'].rotation_euler[0]=-.20;poses['Hand.R'].rotation_euler[2]=.10
        poses['Head'].rotation_euler[2]=.025
    else:
        poses['ArmUpper.R'].rotation_euler[1]=-.24;poses['ArmFore.R'].rotation_euler[0]=-.12;poses['Hand.R'].rotation_euler[2]=-.20
        poses['Tail'].rotation_euler[1]=.12
    key(64)
    for name,val in (('ArmUpper.R',-.34),('ArmFore.R',-.18),('Hand.R',-.12)):
        poses[name].rotation_euler[1]=val;poses[name].rotation_euler[0]=.18
    poses['Head'].rotation_euler[2]=-.015;poses['Eye.L'].location[0]=.012;poses['Eye.R'].location[0]=.012
    if kind=='panda':poses['Jaw'].rotation_euler[0]=-.08
    if kind=='otter':poses['Tail'].rotation_euler[1]=-.08
    key(96)
    reset();poses['Chest'].rotation_euler[1]=.012;poses['Head'].rotation_euler[2]=.018
    if kind=='bear':poses['ArmUpper.R'].rotation_euler[1]=-.10;poses['Hand.R'].rotation_euler[2]=-.05
    elif kind=='panda':poses['ArmUpper.R'].rotation_euler[1]=-.16;poses['ArmFore.R'].rotation_euler[0]=-.1
    else:poses['ArmUpper.R'].rotation_euler[1]=-.12;poses['Tail'].rotation_euler[1]=.06
    key(120)
    reset();poses['Chest'].rotation_euler[1]=-.012;poses['Eye.L'].scale[2]=.08;poses['Eye.R'].scale[2]=.08;key(144)
    reset();poses['Chest'].rotation_euler[1]=.018;poses['Eye.L'].scale[2]=1;poses['Eye.R'].scale[2]=1;key(152)
    reset();poses['Chest'].rotation_euler[1]=-.012;key(176)
    reset();key(192);key(193)
    for fc in action.fcurves:
        for kp in fc.keyframe_points:kp.interpolation='BEZIER';kp.handle_left_type='AUTO_CLAMPED';kp.handle_right_type='AUTO_CLAMPED'
    action.name='Take'
    scene.frame_set(96)
    return action


def studio_render(kind):
    scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=18;scene.cycles.use_denoising=True
    scene.render.threads_mode='FIXED';scene.render.threads=3
    scene.render.resolution_x=1200;scene.render.resolution_y=1100;scene.render.resolution_percentage=100
    if scene.world is None:scene.world=bpy.data.worlds.new('Review studio world')
    scene.world.color=(.055,.07,.105)
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0));floor=bpy.context.object;floor.name='REVIEW_ONLY_floor'
    fm=mat('Review floor','#1b2532',.58);usemat(floor,fm)
    def aim(obj,point):obj.rotation_euler=(Vector(point)-obj.location).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add(location=(.38,-3.20,1.43));camera=bpy.context.object;camera.name='REVIEW_ONLY_camera';aim(camera,(0,-.05,.98));camera.data.lens=52;scene.camera=camera
    def light(name,loc,power,color,size):
        bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name='REVIEW_ONLY_'+name;o.data.energy=power;o.data.color=color;o.data.shape='DISK';o.data.size=size;aim(o,(0,0,1.0));return o
    light('key',(-2.5,-3.0,3.4),480,(1.0,.76,.55),3.0)
    light('fill',(2.1,-2.0,2.4),300,(.47,.68,1.0),2.2)
    light('rim',(.4,1.6,2.7),600,(1.0,.46,.25),2.0)
    light('top',(-.3,-.1,3.0),220,(1.0,.92,.78),1.7)
    scene.view_settings.view_transform='AgX'
    scene.camera.data.dof.use_dof=False
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA'
    scene.render.filepath=str(ATELIER/(kind+'_hero.png'))
    bpy.ops.render.render(write_still=True)


def export_glb(path,rig,mesh):
    bpy.ops.object.select_all(action='DESELECT');rig.select_set(True);mesh.select_set(True);bpy.context.view_layer.objects.active=rig
    op=bpy.ops.export_scene.gltf
    props={p.identifier for p in op.get_rna_type().properties}
    want={
      'filepath':str(path),'export_format':'GLB','use_selection':True,'export_yup':True,
      'export_animations':True,'export_animation_mode':'ACTIONS','export_force_sampling':True,
      'export_frame_range':True,'export_skins':True,'export_morph':False,'export_materials':'EXPORT',
      'export_image_format':'AUTO','export_apply':True,'export_cameras':False,'export_lights':False,
      'export_current_frame':False,'export_extras':False,'export_loglevel':-1
    }
    kwargs={k:v for k,v in want.items() if k in props}
    op(**kwargs)


def inspect_glb(path):
    data=path.read_bytes();magic,version,length=struct.unpack_from('<4sII',data,0)
    if magic!=b'glTF' or length!=len(data):raise RuntimeError('invalid GLB header '+path.name)
    size,kind=struct.unpack_from('<I4s',data,12)
    if kind!=b'JSON':raise RuntimeError('GLB JSON chunk missing '+path.name)
    doc=json.loads(data[20:20+size].decode('utf-8').rstrip(' \0'))
    binary_at=20+size+8
    animations=doc.get('animations',[])
    names=[a.get('name','') for a in animations]
    if not names or names[0]!='Take':raise RuntimeError(f'{path.name}: first clip is not Take: {names}')
    primitives=[p for mesh in doc.get('meshes',[]) for p in mesh.get('primitives',[])]
    accessor=doc.get('accessors',[])
    triangles=0;degenerate=0
    views=doc.get('bufferViews',[])
    def position(accessor_id,index):
        a=accessor[accessor_id];v=views[a['bufferView']]
        off=binary_at+v.get('byteOffset',0)+a.get('byteOffset',0)+index*v.get('byteStride',12)
        return struct.unpack_from('<fff',data,off)
    def indices(accessor_id,count):
        a=accessor[accessor_id];v=views[a['bufferView']];formats={5121:('B',1),5123:('H',2),5125:('I',4)}
        fmt,width=formats[a['componentType']];start=binary_at+v.get('byteOffset',0)+a.get('byteOffset',0)
        return [struct.unpack_from('<'+fmt,data,start+i*width)[0] for i in range(count)]
    for p in primitives:
        count=accessor[p['indices']]['count'] if 'indices' in p else accessor[p['attributes']['POSITION']]['count']
        triangles+=count//3
        if p.get('mode',4)!=4:continue
        ids=indices(p['indices'],count) if 'indices' in p else list(range(count))
        pos_id=p['attributes']['POSITION']
        for i in range(0,len(ids)-2,3):
            a,b,c=(position(pos_id,ids[i+j]) for j in range(3));u=tuple(b[k]-a[k] for k in range(3));v=tuple(c[k]-a[k] for k in range(3))
            cross=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
            if sum(q*q for q in cross)<1e-18:degenerate+=1
    # glTF accessors expose input-time bounds directly; the sampler input value
    # is an accessor index, not a duration.
    duration=max((accessor[s['input']].get('max',[0])[0]-accessor[s['input']].get('min',[0])[0]
                  for a in animations for s in a.get('samplers',[]) if 'input' in s),default=0)
    return {'bytes':len(data),'animationNames':names,'tracks':sum(len(a.get('channels',[])) for a in animations),
            'durationSeconds':duration,'meshes':len(doc.get('meshes',[])),'primitives':len(primitives),'triangles':triangles,
            'degenerateTriangles':degenerate,
            'materials':len(doc.get('materials',[])),'nodes':len(doc.get('nodes',[])),'skins':len(doc.get('skins',[])),
            'externalUris':[b.get('uri') for b in doc.get('buffers',[]) if b.get('uri')],
            'imageUris':[i.get('uri') for i in doc.get('images',[]) if i.get('uri')]}


def create_character(kind,colors):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if kind=='bear':
        # Align this pivot to the pressed cuff instead of the generic
        # pointing joint. The stage mounts it in console coordinates.
        BONES["ArmFore.R"]=((.42,-.08,.78),(.448,-.33,1.012),"ArmUpper.R")
        BONES["Hand.R"]=((.448,-.33,1.012),(.568,-.395,1.016),"ArmFore.R")
    else:
        BONES["ArmFore.R"]=((.42,-.08,.78),(.45,-.32,.92),"ArmUpper.R")
        BONES["Hand.R"]=((.45,-.32,.92),(.52,-.40,1.02),"ArmFore.R")
    mats=setmat_palette(kind.title(),colors);rig=make_bones();parts=[]
    global _parts
    _parts=parts
    def add(*args,**kwargs):
        o=sphere(*args,**kwargs);parts.append(o);return o
    # Actor silhouettes, clothing and hands are full-volume geometry, not planes.
    jacket_and_body(kind,mats)
    parts.extend([o for o in bpy.context.scene.objects if o.type=='MESH'])
    # Make sure only character objects are in the collection before adding details.
    import runpy
    face=runpy.run_path(str(ROOT/"native/art/round/atelier.py"),
        init_globals=dict(sphere=sphere,usemat=usemat,weight=weight))
    face["build"](kind,mats)
    if kind=="otter":
        curve("Tail",[(0,.18,.43),(.14,.36,.38),(.15,.51,.43),(.08,.61,.52),(-.02,.62,.51)],.075,mats["fur"],"Tail")
    parts=[o for o in bpy.context.scene.objects if o.type in {'MESH','CURVE'} and not o.name.startswith('REVIEW_ONLY')]
    left=add_arm(kind,'L',mats);right=add_arm(kind,'R',mats)
    # Add left and right hands at the required common table contact and expressive species pose.
    # Rebuild from arm-end to hand so the contact points stay intentional.
    glove=mats['patch' if kind=='panda' else 'fur']
    sphere('Resting paw',(-.24,-.497,.849),(.115,.108,.069),glove,'Hand.L')
    for j in range(4):
        sphere('Resting digit',(-.24+(j-1.5)*.048,-.569+.006*abs(j-1.5),.824),(.029,.063,.043),glove,'Hand.L',segments=16,rings=10)
    if kind=='bear':
        # One wrap over the near handle, with visible scallops where the
        # fingers curl around its outside lip. The thumb counters behind.
        def grip(label,x,y,z,rx,ry,rz,tilt=0.,bend=0.,dye=None):
            sphere(label,(.448+x,-.33-z,1.012+y),(rx,rz,ry),dye or glove,
                   'Hand.R',rotation=(0,tilt,bend),segments=18,rings=12)
        grip('Wrist',.017,.002,.028,.069,.082,.067)
        grip('Palm',.050,.009,.064,.071,.100,.071,.03,-.32)
        grip('Thumb',.045,.071,-.037,.043,.056,.085,.25)
        for j in range(4):
            y=.075-j*.045
            x=(.137,.158,.155,.134)[j]
            rise=(.091,.094,.093,.087)[j]
            grip('Knuckle',.092,y,.098,.056,.029,.034,-.10+j*.02,-.1)
            grip('Curled digit',x-.020,y+.005,rise,.041,.024,.028,.08,-.09)
            grip('Fingertip',x+.002,y+.004,rise-.013,.025,.021,.022,.1,-.05)
            grip('Honey fur',x-.018,y+.012,rise+.024,.017,.003,.002,.1,-.05,mats['fur2'])
    elif kind=='panda':
        sphere('Thinking paw',(.237,-.346,1.138),(.091,.074,.075),glove,'Hand.R')
        for j in range(4):
            sphere('Curled digit',(.218+(j-1.5)*.035,-.376,1.170-.010*j),(.023,.051,.034),glove,'Hand.R',segments=15,rings=10)
    else:
        sphere('Offering palm',(.511,-.416,1.081),(.097,.078,.073),glove,'Hand.R')
        for j in range(4):
            sphere('Offering finger',(.543+(j-1.5)*.039,-.475,1.111+.011*abs(j-1.5)),(.026,.049,.037),glove,'Hand.R',rotation=(0,0,(j-1.5)*.14),segments=14,rings=10)
        sphere('Thumb',(.435,-.46,1.103),(.032,.049,.031),glove,'Hand.R',rotation=(0,0,-.40),segments=14,rings=10)
    parts=[o for o in bpy.context.scene.objects if o.type=='MESH' and o!=rig]
    mesh=rig_mesh(parts,rig)
    runpy.run_path(str(ROOT/"native/art/expression.py"))["attach"](rig,mesh,kind)
    animate(rig,kind)
    # Parent object and skeleton transforms must remain identity at the export root.
    rig.location=(0,0,0);rig.rotation_euler=(0,0,0);rig.scale=(1,1,1)
    mesh.location=(0,0,0);mesh.rotation_euler=(0,0,0);mesh.scale=(1,1,1)
    bpy.context.scene.unit_settings.system='METRIC';bpy.context.scene.unit_settings.scale_length=1
    if "--exports-only" not in sys.argv: studio_render(kind)
    blend=ATELIER/(kind+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    glb=OUT/(kind+'.glb');export_glb(glb,rig,mesh)
    inspected=inspect_glb(glb)
    if inspected['triangles']>125000 or inspected['degenerateTriangles']:
        raise RuntimeError(f'{kind} violates geometry budget: {inspected}')
    if abs(inspected['durationSeconds']-8.0)>.001:raise RuntimeError(f'{kind} Take is not exactly 8 seconds: {inspected}')
    return {'blend':str(blend.relative_to(ROOT)),'glb':str(glb.relative_to(ROOT)),**inspected,
            'rigged':True,'rootTransformIdentity':True,'render':None if '--exports-only' in sys.argv else str((ATELIER/(kind+'_hero.png')).relative_to(ROOT))}


def main():
    palette={
      'bear':{'seed':31,'fur':'#80502f','fur_light':'#b67a4c','muzzle':'#d5ae79','patch':'#422719','coat':'#273b30','coat_light':'#60704b','shirt':'#d7c4a1','shirt_light':'#f0dec0','seam':'#b0a16f','metal':'#b8965d','dark':'#24150f','iris':'#76502d','inside':'#9e5e4b','glass':'#56422c','lens':'#c8c6ad','pad':'#5b3527'},
      'panda':{'seed':43,'fur':'#f1eadb','fur_light':'#fff9ea','muzzle':'#fff4df','patch':'#262421','coat':'#98704a','coat_light':'#c49a69','shirt':'#546043','shirt_light':'#89946c','seam':'#d7b778','metal':'#bb8d45','dark':'#1c1917','iris':'#855a34','inside':'#6d3f3b','glass':'#33302b','lens':'#c4baa4','pad':'#2c2926'},
      'otter':{'seed':57,'fur':'#65402b','fur_light':'#a66a42','muzzle':'#dfc8a2','patch':'#41251b','coat':'#9a3c23','coat_light':'#d07542','shirt':'#e0d4b6','shirt_light':'#f3ead4','seam':'#e2aa61','metal':'#b8894f','dark':'#291811','iris':'#815129','inside':'#a5684c','glass':'#56402c','lens':'#c4bca6','pad':'#4b2e23'}
    }
    builds={}
    for kind in ('bear','panda','otter'):
        if '--bear-only' in sys.argv and kind!='bear':continue
        builds[kind]=create_character(kind,palette[kind])
    evidence={'schema':'wc-native-cast-round/1','source':'Deterministic local Blender 4.5.8 authoring; no external art or texture files used.',
      'artInputs':{'bear':'R1 Bear.jpg inspected; green tailored jacket and round spectacles resolve the R1/CANONICAL portrait clothing difference.',
                   'panda':'R1 Panda.jpg and Panda.png inspected; face patches retained, tan tailored jacket, thoughtful raised paw.',
                   'otter':'R1 Otter.jpg inspected; no canonical PNG portrait exists; provisional dark fur, whiskers, rust jacket and knit collar follow R1.'},
      'models':builds,'limits':['Studio light/camera/floor used only in .blend inspection scenes and excluded from glTF exports.','Animation authored as one repeating 24 fps Take action; no engine playback or camera integration tested.']}
    path=ROOT/'native'/'art'/'round'/'manifest.json'
    if '--bear-only' in sys.argv and path.is_file():
        previous=json.loads(path.read_text())
        previous['models'].update(builds)
        evidence=previous
    path.write_text(json.dumps(evidence,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(evidence,indent=2))

if __name__=='__main__':main()
