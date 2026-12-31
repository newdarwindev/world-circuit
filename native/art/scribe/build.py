"""Build Ganesha's seated writing hero, studio proof and portable GLB. Offline Blender only."""
from __future__ import annotations
import hashlib, json, math, os, struct
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "private/dec31/atelier/scribe-final"
MASTER = OUT / "ganesha.blend"
RENDER = OUT / "hero.png"
GESTURE = OUT / "gesture.png"
GLB = OUT / "ganesha-candidate.glb"
EVIDENCE = OUT / "evidence.json"
os.umask(0o077)

# Reset to a deterministic factory scene.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.meshes,bpy.data.curves,bpy.data.materials,bpy.data.armatures,bpy.data.actions):
    for datablock in list(datablocks):
        if datablock.users == 0: datablocks.remove(datablock)
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=28
scene.cycles.use_denoising=True
scene.render.resolution_x=1180
scene.render.resolution_y=1120
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.render.film_transparent=True
scene.render.image_settings.color_mode='RGBA'
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.view_settings.exposure=-.35
scene.render.fps=24
scene.frame_start=0; scene.frame_end=192

actor_objects=[]
def track(obj):
    actor_objects.append(obj); return obj

def material(name, color, rough=.48, metallic=0.0, subsurface=0.0, bump=.0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF'); bs.inputs['Base Color'].default_value=(*color,1)
    bs.inputs['Roughness'].default_value=rough; bs.inputs['Metallic'].default_value=metallic
    if 'Subsurface Weight' in bs.inputs: bs.inputs['Subsurface Weight'].default_value=subsurface
    if bump>0:
        tex=m.node_tree.nodes.new('ShaderNodeTexNoise'); tex.inputs['Scale'].default_value=48; tex.inputs['Detail'].default_value=3.2; tex.inputs['Roughness'].default_value=.72
        fine=m.node_tree.nodes.new('ShaderNodeBump'); fine.inputs['Strength'].default_value=bump; fine.inputs['Distance'].default_value=.018
        m.node_tree.links.new(tex.outputs['Fac'],fine.inputs['Height']); m.node_tree.links.new(fine.outputs['Normal'],bs.inputs['Normal'])
    return m

skin=material('01 · warm rose peach elephant hide',(.43,.265,.223),.72,0,.12,.09)
skin_light=material('02 · soft raised peach skin',(.53,.345,.285),.68,0,.12,.07)
skin_fold=material('03 · warm umber crease',(.255,.145,.125),.78,0,.04,.04)
ear_inner=material('04 · rose velvet inner ear',(.57,.29,.285),.76,0,.11,.07)
shirt=material('05 · embroidered ivory silk cotton',(.78,.675,.515),.68,0,.035,.06)
shirt_trim=material('06 · satin antique gold embroidery',(.72,.47,.19),.43,.24)
jacket=material('07 · rich oxblood wool tailoring',(.145,.018,.035),.82,0,0,.08)
jacket_light=material('08 · burgundy satin seam',(.285,.055,.064),.72,0,0,.06)
pants=material('09 · deep plum trousers',(.055,.026,.039),.82)
hair=material('10 · espresso swept hair',(.052,.027,.021),.62,0,0,.05)
hair_glint=material('11 · warm chestnut hair strands',(.14,.062,.040),.57)
ivory=material('12 · creamy tusk ivory',(.87,.76,.61),.34,0,.02,.06)
eyewhite=material('13 · warm ivory sclera',(.88,.79,.68),.42,0,.015)
iris=material('14 · amber hazel iris',(.38,.19,.068),.34,.02)
pupil=material('15 · deep pupil',(.018,.012,.009),.14,.02)
glint=material('16 · eye catchlight',(.98,.94,.81),.12,.05)
gold=material('17 · brushed antique gold',(.55,.31,.105),.27,.72)
bronze=material('18 · warm fine gold bronze eyewear',(.30,.17,.075),.34,.42)
pen_body=material('19 · lacquered writing pencil',(.83,.84,.78),.24,.18)
graphite=material('20 · graphite tip',(.075,.058,.047),.3,.14)

# Geometry helpers.
def smooth(obj):
    if obj.type=='MESH':
        for p in obj.data.polygons: p.use_smooth=True
    return obj

def uv(name, loc, scale, mat, segments=24, rings=16, sub=0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=loc)
    o=bpy.context.object; o.name=name; o.scale=scale; bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if mat:o.data.materials.append(mat)
    if sub:
        mod=o.modifiers.new('soft sculpt finish','SUBSURF'); mod.levels=sub; mod.render_levels=sub
    smooth(o); return track(o)

def mesh_obj(name, verts, faces, mat, sub=0, smooth_on=True):
    me=bpy.data.meshes.new(name+' mesh'); me.from_pydata(verts,[],faces); me.update()
    o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o)
    if mat: me.materials.append(mat)
    uv_layer=me.uv_layers.new(name='UVMap')
    xs=[v[0] for v in verts]; zs=[v[2] for v in verts]
    dx=max(1e-6,max(xs)-min(xs)); dz=max(1e-6,max(zs)-min(zs))
    for poly in me.polygons:
        for li in poly.loop_indices:
            co=me.vertices[me.loops[li].vertex_index].co
            uv_layer.data[li].uv=((co.x-min(xs))/dx,(co.z-min(zs))/dz)
    if sub:
        mod=o.modifiers.new('sculpt smoothing','SUBSURF'); mod.levels=sub; mod.render_levels=sub
    if smooth_on:smooth(o)
    return track(o)

def curve(name, pts, bevel, mat, cyclic=False, resolution=3):
    cu=bpy.data.curves.new(name+' curve','CURVE'); cu.dimensions='3D'; cu.resolution_u=10; cu.bevel_depth=bevel; cu.bevel_resolution=min(2,resolution)
    sp=cu.splines.new('BEZIER'); sp.bezier_points.add(len(pts)-1)
    for bp,co in zip(sp.bezier_points,pts):
        bp.co=co; bp.handle_left_type='AUTO'; bp.handle_right_type='AUTO'
    sp.use_cyclic_u=cyclic
    ob=bpy.data.objects.new(name,cu); bpy.context.collection.objects.link(ob)
    if mat:cu.materials.append(mat)
    return track(ob)

def tube_between(name,a,b,r0,r1,mat,vertices=20):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=r0,radius2=r1,depth=d.length,location=(a+b)*.5)
    o=bpy.context.object; o.name=name; o.rotation_mode='QUATERNION'; o.rotation_quaternion=d.to_track_quat('Z','Y')
    if mat:o.data.materials.append(mat)
    smooth(o); bevel=o.modifiers.new('rounded sculpt edges','BEVEL'); bevel.width=min(r0,r1)*.2; bevel.segments=2
    return track(o)

def parent_bone(obj, arm, bone):
    bpy.context.view_layer.update()
    world=obj.matrix_world.copy(); obj.parent=arm; obj.parent_type='BONE'; obj.parent_bone=bone
    bpy.context.view_layer.update(); obj.matrix_world=world; bpy.context.view_layer.update()

def add_weighted_mesh(obj, arm, weights):
    # weights is [(bone, vertex-indexes, weight)]
    for name,indices,w in weights:
        vg=obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
        if indices:vg.add(indices,w,'REPLACE')
    mod=obj.modifiers.new('articulated hide','ARMATURE'); mod.object=arm
    obj.parent=arm

def torso_mesh(name, sections, mat):
    # Sections are z, half width, half depth, center y. Smooth elliptical cross-sections.
    n=32; verts=[]; faces=[]
    for z,w,d,cy in sections:
        for j in range(n):
            a=2*math.pi*j/n; verts.append((w*math.cos(a),cy+d*math.sin(a),z))
    for r in range(len(sections)-1):
        for j in range(n):
            a=r*n+j; b=r*n+(j+1)%n; faces.append((a,b,b+n,a+n))
    faces.extend([tuple(range(n-1,-1,-1)),tuple((len(sections)-1)*n+j for j in range(n))])
    return mesh_obj(name,verts,faces,mat,2)

TORSO_SECTIONS=[(.39,.23,.18,.04),(.48,.31,.20,.035),(.74,.34,.19,.03),(.92,.38,.18,.03),(1.04,.32,.16,.045)]
def torso_profile(z):
    if z<=TORSO_SECTIONS[0][0]: return TORSO_SECTIONS[0][1:]
    if z>=TORSO_SECTIONS[-1][0]: return TORSO_SECTIONS[-1][1:]
    for a,b in zip(TORSO_SECTIONS,TORSO_SECTIONS[1:]):
        if a[0]<=z<=b[0]:
            t=(z-a[0])/(b[0]-a[0])
            return tuple(a[i]*(1-t)+b[i]*t for i in range(1,4))
    raise AssertionError(z)
def torso_front_y(x,z,push=.006):
    w,d,cy=torso_profile(z)
    q=min(.995,abs(x)/max(w,1e-5))
    return cy-d*math.sqrt(max(.01,1-q*q))-push
def torso_front_point(x,z,push=.012): return (x,torso_front_y(x,z,push),z)
def elliptical_cuff(name,side,center):
    n=48;m=10;rx=.126;rz=.068;minor=.012;verts=[];faces=[]
    for i in range(n):
        a=math.tau*i/n;rad=Vector((rx*math.cos(a),0,rz*math.sin(a))).normalized()
        major=Vector((rx*math.cos(a),0,rz*math.sin(a)))
        for j in range(m):
            b=math.tau*j/m
            p=Vector(center)+major+minor*(rad*math.cos(b)+Vector((0,math.sin(b),0)))
            verts.append(tuple(p))
    for i in range(n):
        for j in range(m):
            a=i*m+j;b=i*m+(j+1)%m;c=((i+1)%n)*m+(j+1)%m;d=((i+1)%n)*m+j
            faces.append((a,b,c,d))
    ob=mesh_obj(name,verts,faces,shirt,0,True);parent_bone(ob,arm,'Hand.L' if side<0 else 'Hand.R')
    return ob

# Armature. Shared names are deliberately straightforward for engine-side control.
adata=bpy.data.armatures.new('Ganesha · articulate rig'); arm=bpy.data.objects.new('Ganesha_Rig',adata); bpy.context.collection.objects.link(arm); track(arm)
arm.show_in_front=True; arm.data.display_type='BBONE'
bpy.context.view_layer.objects.active=arm; arm.select_set(True); bpy.ops.object.mode_set(mode='EDIT')
eb=arm.data.edit_bones
root=eb.new('Root'); root.head=(0,0,0); root.tail=(0,0,.42)
sp=eb.new('Spine'); sp.head=(0,0,.42); sp.tail=(0,0,1.03); sp.parent=root; sp.use_connect=False
neck=eb.new('Neck'); neck.head=(0,0,1.03); neck.tail=(0,0,1.23); neck.parent=sp
headbone=eb.new('Head'); headbone.head=(0,0,1.23); headbone.tail=(0,0,1.58); headbone.parent=neck
trunk_pts=[(0,-.29,1.34),(-.02,-.40,1.23),(-.06,-.52,1.10),(-.09,-.64,.98),(-.045,-.72,.94),(.015,-.735,.985),(.035,-.685,1.035),(-.015,-.63,1.055)]
for i in range(len(trunk_pts)-1):
    n=f'Trunk_{i+1:02d}'; b=eb.new(n); b.head=trunk_pts[i]; b.tail=trunk_pts[i+1]
    b.parent=headbone if i==0 else eb[f'Trunk_{i:02d}']; b.use_connect=False
# A root-relative writing control keeps the graphite point on the page as the trunk settles.
pen_tip=(-.10,-.82,.83); pen_top=(.11,-.60,1.17)
writing=eb.new('WritingGrip'); writing.head=pen_tip; writing.tail=pen_top; writing.parent=root; writing.use_connect=False
for side,label in [(-1,'L'),(1,'R')]:
    upper=eb.new('UpperArm.'+label); upper.head=(side*.30,0,.94); upper.tail=(side*.53,-.20,.84); upper.parent=sp
    fore=eb.new('Forearm.'+label); fore.head=upper.tail; fore.tail=(side*.39,-.49,.80); fore.parent=upper; fore.use_connect=True
    hand=eb.new('Hand.'+label); hand.head=fore.tail; hand.tail=(side*.34,-.65,.80); hand.parent=fore; hand.use_connect=True
    thigh=eb.new('Thigh.'+label); thigh.head=(side*.16,.01,.48); thigh.tail=(side*.19,-.27,.40); thigh.parent=sp
    calf=eb.new('Shin.'+label); calf.head=thigh.tail; calf.tail=(side*.20,-.28,.14); calf.parent=thigh; calf.use_connect=True
    foot=eb.new('Foot.'+label); foot.head=calf.tail; foot.tail=(side*.20,-.51,.12); foot.parent=calf; foot.use_connect=True
bpy.ops.object.mode_set(mode='OBJECT'); arm.select_set(False)

# Seated torso, trousers and boots. No chair, table, screen, camera or light in the actor export.
torso=torso_mesh('Tailored oxblood jacket body',TORSO_SECTIONS,jacket)
parent_bone(torso,arm,'Spine')
# The shirt is a thin fitted front panel sampled directly from the jacket's
# elliptical cross-sections, so it remains in contact across chest and waist.
shirt_z=[.515,.575,.635,.695,.755,.815,.875,.935,.985,1.015]
verts=[];faces=[];nx=12
for iz,z in enumerate(shirt_z):
    w,_,_=torso_profile(z);half=min(.153,w*.445)
    for ix in range(nx+1):
        x=half*(2*ix/nx-1); verts.append((x,torso_front_y(x,z,.010),z))
for iz in range(len(shirt_z)-1):
    for ix in range(nx):
        a=iz*(nx+1)+ix;faces.append((a,a+1,a+nx+2,a+nx+1))
shirt_panel=mesh_obj('Fitted ivory shirt front',verts,faces,shirt,1,True)
sol=shirt_panel.modifiers.new('Soft woven shirt thickness','SOLIDIFY');sol.thickness=.009
parent_bone(shirt_panel,arm,'Spine')
# Skin fills the former head-to-jacket air gap. It overlaps the cranium above
# and the torso below, with a tailored raised shirt collar hiding the seam.
neck_volume=torso_mesh('Tapered neck blending head to jacket',[(.985,.205,.166,.04),(1.045,.202,.164,.035),(1.105,.182,.148,.025),(1.175,.150,.125,.02)],skin)
parent_bone(neck_volume,arm,'Neck')
# Closed oval collar band with front, back, inner and outer surfaces.
def make_collar():
    n=48; verts=[];faces=[]
    rings=[(.975,.245,.184,.04),(1.075,.218,.168,.025),(.975,.188,.139,.04),(1.075,.181,.132,.025)]
    for z,rx,ry,cy in rings:
        for j in range(n):
            a=math.tau*j/n; verts.append((rx*math.cos(a),cy+ry*math.sin(a),z))
    # outer wall, inner wall, lower rim and upper rim
    for j in range(n):
        k=(j+1)%n
        faces.append((j,k,n+k,n+j))
        faces.append((2*n+j,3*n+j,3*n+k,2*n+k))
        faces.append((j,2*n+j,2*n+k,k))
        faces.append((n+j,n+k,3*n+k,3*n+j))
    ob=mesh_obj('Tailored standing ivory collar',verts,faces,shirt,0,True)
    parent_bone(ob,arm,'Neck')
    # Fine antique-gold piping follows the collar's visible front arc.
    pts=[]
    for j in range(17):
        a=math.pi+j*math.pi/16
        pts.append((.211*math.cos(a),.025+.162*math.sin(a),1.068))
    piping=curve('Collar upper gold piping',pts,.0045,shirt_trim)
    parent_bone(piping,arm,'Neck')
    return ob
make_collar()
# Jacket front panels / lapels, tailored facets.
def panel(name,points,mat,depth=.018):
    # Front-facing polygon, beveled for a stitched, softly padded edge.
    ob=mesh_obj(name,points,[tuple(range(len(points)))],mat,1,False)
    sol=ob.modifiers.new('cloth thickness','SOLIDIFY'); sol.thickness=depth
    bev=ob.modifiers.new('soft lapel edge','BEVEL'); bev.width=.012; bev.segments=2
    return ob
lapel_l=[(-.30,.975),(-.12,.91),(-.018,.79),(-.205,.86),(-.325,.925)]
lapel_r=[(-x,z) for x,z in reversed(lapel_l)]
left_lapel=panel('Left notched lapel',[torso_front_point(x,z,.014) for x,z in lapel_l],jacket_light); parent_bone(left_lapel,arm,'Spine')
right_lapel=panel('Right notched lapel',[torso_front_point(x,z,.014) for x,z in lapel_r],jacket_light); parent_bone(right_lapel,arm,'Spine')
# Narrow woven geometric shirt placket, no symbolic embroidery.
curve('Ivory placket welt',[torso_front_point(0,z,.018) for z in (.55,.74,.94,.99)],.006,shirt_trim)
for z in [.61,.70,.79,.88]:
    uv('Small antique shirt button',(0,torso_front_y(0,z,.027),z),(.018,.009,.018),gold,24,16,0)
# Symmetric, non-symbolic vine and leaf embroidery follows the ivory placket.
for side in [-1,1]:
    curve('Fine shirt embroidery vine',[torso_front_point(side*x,z,.022) for x,z in [(.045,.59),(.072,.66),(.047,.73),(.074,.81),(.047,.91)]],.0035,shirt_trim)
    for z in [.635,.695,.755,.815,.875]:
        x=side*(.055 if z in [.635,.755,.875] else .064)
        curve('Silk embroidered leaf',[torso_front_point(x+side*dx,zz,.024) for dx,zz in [(0,z-.018),(.025,z-.004),(.031,z+.012),(.008,z+.019)]],.003,shirt_trim)
        uv('Silk embroidery knot',(x,torso_front_y(x,z,.030),z),(.005,.003,.005),gold,12,8,0)
# Stitched lapel seams and pocket square.
for s in [-1,1]:
    curve('Fine lapel stitch',[torso_front_point(s*x,z,.023) for x,z in [(.30,.965),(.13,.91),(.035,.80)]],.0025,gold)
    # Single jacket pocket welt, decorative but non-symbolic.
    curve('Tailored chest pocket welt',[torso_front_point(s*x,z,.020) for x,z in [(.17,.80),(.29,.81)]],.009,jacket_light)
# Ivory folded square at right chest.
scarf=mesh_obj('Folded ivory pocket square',[torso_front_point(x,z,.03) for x,z in [(.19,.82),(.31,.82),(.30,.91),(.24,.875)]],[(0,1,2,3)],shirt,1,False); parent_bone(scarf,arm,'Spine')
curve('Pocket square fold',[torso_front_point(x,z,.038) for x,z in [(.245,.85),(.27,.89)]],.003,shirt_trim)

# Seated thighs and lower legs.
for side,label in [(-1,'L'),(1,'R')]:
    thigh=uv('Trouser thigh.'+label,(side*.20,-.12,.41),(.20,.30,.14),pants); parent_bone(thigh,arm,'Thigh.'+label)
    shin=uv('Trouser lower leg.'+label,(side*.20,-.25,.25),(.115,.14,.20),pants); parent_bone(shin,arm,'Shin.'+label)
    shoe=uv('Soft leather shoe.'+label,(side*.20,-.42,.13),(.145,.22,.09),bronze); parent_bone(shoe,arm,'Foot.'+label)
    curve('Shoe toe welt.'+label,[(side*.09,-.57,.13),(side*.20,-.60,.13),(side*.31,-.57,.13)],.006,gold)

# Sleeves, forearms, cuffs, palms and expressive fingers, all seated at the writing surface.
for side,label in [(-1,'L'),(1,'R')]:
    upper=uv('Jacket shoulder.'+label,(side*.38,-.025,.91),(.245,.205,.20),jacket); parent_bone(upper,arm,'UpperArm.'+label)
    sleeve=tube_between('Jacket sleeve.'+label,(side*.37,-.035,.91),(side*.55,-.36,.82),.155,.125,jacket,28); parent_bone(sleeve,arm,'UpperArm.'+label)
    fore=uv('Jacket forearm.'+label,(side*.48,-.43,.805),(.14,.19,.095),jacket_light); parent_bone(fore,arm,'Forearm.'+label)
    elliptical_cuff('Tailored ivory wrist cuff.'+label,side,(side*.43,-.555,.80))
    palm=uv('Broad resting palm.'+label,(side*.34,-.64,.79),(.13,.12,.060),skin,32,20,1); parent_bone(palm,arm,'Hand.'+label)
    for j in range(4):
        x=side*.34+(j-1.5)*.060
        length=[.16,.19,.18,.14][j]
        finger=uv(f'Rounded finger {j+1}.{label}',(x,-.75-length*.32,.786),(.028,.075+length*.19,.035),skin,24,16,0); parent_bone(finger,arm,'Hand.'+label)
        nail=uv(f'Natural nail {j+1}.{label}',(x,-.82-length*.36,.808),(.017,.032,.008),skin_light,20,12,0); parent_bone(nail,arm,'Hand.'+label)
        curve(f'Finger crease {j+1}.{label}',[(x-.018,-.735,.818),(x+.018,-.735,.818)],.0025,skin_fold)
    thumb=uv('Thumb pad.'+label,(side*.22,-.69,.79),(.052,.082,.045),skin,24,18,0); parent_bone(thumb,arm,'Hand.'+label)

# Sculpted head, cheeks and shaped ear shells.
head=uv('Large rounded elephant head',(0,.015,1.47),(.345,.285,.355),skin,48,32,0); parent_bone(head,arm,'Head')
# Cheek fullness makes the broad muzzle read in three-quarter views.
for side,label in [(-1,'L'),(1,'R')]:
    cheek=uv('Soft cheek.'+label,(side*.235,-.205,1.385),(.155,.12,.155),skin_light,32,24,0); parent_bone(cheek,arm,'Head')
    # Flared leaf-shaped ear silhouette, convex outer shell, inset bowl and raised cartilage.
    def make_ear(label,side,inner=False):
        cx=side*(.445 if not inner else .455); cz=1.485; n=48
        w,h=(.205,.215) if inner else (.285,.30)
        y_outer=-.078 if inner else -.028
        mat=ear_inner if inner else skin
        def outline(r):
            coords=[]
            for j in range(n):
                a=2*math.pi*j/n; c=math.cos(a); s=math.sin(a)
                xx=math.copysign(abs(c)**.78,c)*w*r
                zz=math.copysign(abs(s)**.82,s)*h*r
                yy=y_outer-.035*(1-r)+.018*abs(c)
                coords.append((cx+side*xx,yy,cz+zz))
            return coords
        inner_ring=outline(.43); outer_ring=outline(1.0)
        center_front=(cx,y_outer-.035,cz); center_back=(cx,y_outer+.15,cz)
        back_ring=[(x,y+.12,z) for x,y,z in outer_ring]
        verts=[center_front]+inner_ring+outer_ring+[center_back]+back_ring
        back_center=1+2*n; back_start=back_center+1; faces=[]
        for j in range(n):
            k=(j+1)%n; a=1+j; b=1+k; oa=1+n+j; ob=1+n+k; ba=back_start+j; bb=back_start+k
            if side>0:
                faces.extend([(0,a,b),(a,oa,ob,b),(oa,ba,bb,ob),(back_center,bb,ba)])
            else:
                faces.extend([(0,b,a),(b,ob,oa,a),(ob,bb,ba,oa),(back_center,ba,bb)])
        ear=mesh_obj(('Inset inner ear.' if inner else 'Flared outer ear shell.')+label,verts,faces,mat,2,True)
        parent_bone(ear,arm,'Head'); return ear
    make_ear(label,side,False); make_ear(label,side,True)
    # Soft raised cartilage forks inside the ear, kept abstract and anatomical.
    curve('Ear cartilage stem.'+label,[(side*.31,-.101,1.35),(side*.40,-.105,1.48),(side*.50,-.10,1.61)],.012,skin_light)
    curve('Ear cartilage fork.'+label,[(side*.40,-.104,1.48),(side*.50,-.103,1.47),(side*.56,-.095,1.53)],.009,skin_light)

# Head bridge and eyes, oriented toward the page below and just left of camera.
for side,label in [(-1,'L'),(1,'R')]:
    eye=uv('Sclera.'+label,(side*.155,-.255,1.535),(.091,.041,.064),eyewhite,40,28,0); parent_bone(eye,arm,'Head')
    iris_o=uv('Hazel iris.'+label,(side*.14,-.292,1.520),(.034,.014,.037),iris,36,24,0); parent_bone(iris_o,arm,'Head')
    pupil_o=uv('Round pupil.'+label,(side*.14,-.304,1.521),(.017,.008,.024),pupil,28,20,0); parent_bone(pupil_o,arm,'Head')
    catch=uv('Eye catchlight.'+label,(side*.132,-.312,1.539),(.008,.004,.009),glint,20,14,0); parent_bone(catch,arm,'Head')
    # Upper and lower lids curve over eye silhouette.
    curve('Upper lid.'+label,[(side*.060,-.280,1.535),(side*.15,-.301,1.585),(side*.25,-.280,1.535)],.010,skin_fold)
    curve('Lower lid.'+label,[(side*.065,-.278,1.51),(side*.15,-.293,1.477),(side*.245,-.278,1.51)],.007,skin_light)
    curve('Soft natural brow.'+label,[(side*.052,-.274,1.631),(side*.145,-.288,1.660),(side*.255,-.272,1.637)],.014,hair)

# Small saffron and vermilion tilak, explicitly present in the approved R1 portrait.
tilak_gold=material('21 · muted saffron tilak pigment',(.70,.29,.105),.58,0,.02)
tilak_red=material('22 · vermilion tilak pigment',(.48,.075,.045),.62,0,.02)
tilak=curve('Saffron tilak outer',[(0,-.285,1.655),(0,-.292,1.680),(0,-.290,1.696)],.009,tilak_gold); parent_bone(tilak,arm,'Head')
tilak=curve('Vermilion tilak center',[(0,-.297,1.659),(0,-.300,1.681),(0,-.298,1.691)],.0045,tilak_red); parent_bone(tilak,arm,'Head')

# Bespoke rounded-rectangle spectacles, thin warm bronze with bridge and temple arms.
for side,label in [(-1,'L'),(1,'R')]:
    pts=[]
    for i in range(32):
        a=2*math.pi*i/32
        c=math.cos(a); s=math.sin(a)
        pts.append((side*.155+.119*math.copysign(abs(c)**.60,c),-.317,1.532+.073*math.copysign(abs(s)**.60,s)))
    frame=curve('Rounded rectangular spectacle rim.'+label,pts,.0065,bronze,True,2); parent_bone(frame,arm,'Head')
    # Small hinge and side arm disappear naturally behind the ear.
    hinge=uv('Spectacle hinge.'+label,(side*.278,-.309,1.532),(.012,.008,.012),gold,16,12,0); parent_bone(hinge,arm,'Head')
    curve('Spectacle temple.'+label,[(side*.274,-.319,1.54),(side*.35,-.285,1.55),(side*.44,-.19,1.53)],.006,bronze)
bridge=curve('Spectacle bridge',[(-.022,-.335,1.536),(0,-.342,1.545),(.022,-.335,1.536)],.007,bronze)
# Tiny nose pads, warm-clear, no marks or letters.
for side in [-1,1]:
    uv('Spectacle nose pad',(side*.035,-.352,1.523),(.022,.009,.012),gold,16,12,0)

# Tusks: sculpted ivory curves sweep out, then tip slightly upward.
for side,label in [(-1,'L'),(1,'R')]:
    tusk=curve('Curved ivory tusk.'+label,[(side*.22,-.30,1.31),(side*.30,-.37,1.35),(side*.36,-.39,1.43),(side*.38,-.37,1.52)],.047,ivory,False,3)
    # Taper the final points on the curve for a carved tooth tip.
    for i,bp in enumerate(tusk.data.splines[0].bezier_points): bp.radius=[1,.82,.52,.025][i]
    parent_bone(tusk,arm,'Head')
    rootpad=uv('Tusk root cushion.'+label,(side*.205,-.264,1.315),(.065,.045,.060),skin_light,24,16,0); parent_bone(rootpad,arm,'Head')

# Softly groomed espresso hair cap and tapered swept locks.
cap=uv('Soft sculpted espresso hair cap',(0,.025,1.755),(.318,.267,.135),hair,56,36,0); parent_bone(cap,arm,'Head')
for i in range(9):
    x=-.224+i*.056
    z=1.812 + .026*math.sin((i/8)*math.pi)
    strand=curve(f'Swept chestnut lock {i+1:02d}',[(x,.00,1.79),(x+.025,-.075,z+.035),(x+.070,-.125,z+.018),(x+.125,-.075,1.785)],.0065 if i%3 else .009,hair_glint if i%3==0 else hair,False,3)
    parent_bone(strand,arm,'Head')
# A few curved forelock tufts frame the glasses without hiding the ears.
for side in [-1,1]:
    curve('Temple curl',[(side*.25,-.20,1.70),(side*.29,-.17,1.77),(side*.24,-.12,1.82)],.027,hair)
# Two shallow, dark nostril cups at the trunk root, legible without a painted symbol.
for side in [-1,1]:
    nostril=uv('Natural trunk-root nostril',(side*.066,-.423,1.301),(.024,.009,.035),skin_fold,20,12,0)
    nostril.rotation_euler[1]=side*.22; parent_bone(nostril,arm,'Head')

# Trunk tube: a continuous weighted hide mesh with visible transverse sculpted folds.
# Centerline deliberately descends, sweeps toward the writer's left and curls around the pencil.
control=[Vector(p) for p in trunk_pts]
def catmull(p0,p1,p2,p3,t):
    return .5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t*t+(-p0+3*p1-3*p2+p3)*t*t*t)
centers=[]
steps=7
for s in range(steps):
    for j in range(6): centers.append(catmull(control[max(0,s-1)],control[s],control[s+1],control[min(steps,s+2)],j/6))
centers.append(control[-1])
verts=[]; faces=[]; ring_n=32; ring_groups={f'Trunk_{i+1:02d}':[] for i in range(steps)}
for ri,c in enumerate(centers):
    t=ri/(len(centers)-1); tangent=(centers[min(ri+1,len(centers)-1)]-centers[max(ri-1,0)]).normalized()
    ref=Vector((1,0,0)); n=tangent.cross(ref)
    if n.length<.1:n=Vector((0,0,1)).cross(tangent)
    n.normalize(); b=tangent.cross(n).normalized()
    radius=.155*(1-t)+.058*t
    # Gentle raised transverse folds are built into the sculpt, strongest over the distal half.
    fold=.018*math.sin(t*math.pi*14)**8 if .12<t<.9 else 0
    radius*=1+fold*.22
    for k in range(ring_n):
        a=2*math.pi*k/ring_n
        v=c+radius*(math.cos(a)*n+math.sin(a)*b)
        verts.append(tuple(v))
    # Smoothly transfer the hide across named trunk joints.
    q=t*steps; idx=min(steps-1,int(q)); frac=q-idx
    ring_groups[f'Trunk_{idx+1:02d}'].extend(range(ri*ring_n,(ri+1)*ring_n))
    if idx+1<steps and frac>.02:
        ring_groups[f'Trunk_{idx+2:02d}'].extend(range(ri*ring_n,(ri+1)*ring_n))
    if ri:
        prev=(ri-1)*ring_n
        for k in range(ring_n): faces.append((prev+k,prev+(k+1)%ring_n,ri*ring_n+(k+1)%ring_n,ri*ring_n+k))
faces.append(tuple(range(ring_n-1,-1,-1))); faces.append(tuple((len(centers)-1)*ring_n+k for k in range(ring_n)))
trunk=mesh_obj('Continuous articulated trunk',verts,faces,skin,0)
# Blend two adjacent segments per section (avoid per-vertex hard seams).
for ri in range(len(centers)):
    t=ri/(len(centers)-1); q=t*steps; idx=min(steps-1,int(q)); frac=q-idx
    if ri==len(centers)-1: frac=0.0
    ids=list(range(ri*ring_n,(ri+1)*ring_n))
    g=trunk.vertex_groups.new(name=f'Trunk_{idx+1:02d}'); g.add(ids,1-frac,'REPLACE')
    if idx+1<steps and frac>.001:
        g2=trunk.vertex_groups.get(f'Trunk_{idx+2:02d}') or trunk.vertex_groups.new(name=f'Trunk_{idx+2:02d}')
        g2.add(ids,frac,'REPLACE')
mod=trunk.modifiers.new('Trunk chain deformation','ARMATURE'); mod.object=arm; trunk.parent=arm

# Transverse skin folds remain in the trunk silhouette as low-amplitude sculpted radii.

# Pencil/stylus with fine graphite tip, ferrule, lacquer body and eraser.
pen=tube_between('Slim writing pencil',pen_tip,pen_top,.019,.023,pen_body,20)
parent_bone(pen,arm,'WritingGrip')
graphite_tip=tube_between('Graphite writing point',pen_tip,Vector(pen_tip)+.055*(Vector(pen_top)-Vector(pen_tip)).normalized(),.001,.019,graphite,20)
parent_bone(graphite_tip,arm,'WritingGrip')
# More visible gold band and cap at the upper barrel.
dir=(Vector(pen_top)-Vector(pen_tip)).normalized()
band_center=Vector(pen_tip)+.84*(Vector(pen_top)-Vector(pen_tip))
band=tube_between('Pencil gold ferrule',band_center-dir*.014,band_center+dir*.014,.024,.024,gold,20); parent_bone(band,arm,'WritingGrip')
cap=uv('Pencil rounded cap',pen_top,(.024,.024,.028),gold,20,12,0); parent_bone(cap,arm,'WritingGrip')

# Arm weights for sleeves/hands are rigid bone children; face and wardrobe parts follow their named controls.
for obj in actor_objects:
    if obj is arm or obj is trunk: continue
    if obj.parent is None:
        name=obj.name
        if any(key in name for key in ['Head','cheek','ear','Spectacle','Sclera','iris','pupil','catchlight','lid','brow','tusk','Tusk','hair','Hair','Temple','Ear cartilage']): parent_bone(obj,arm,'Head')
        elif any(key in name for key in ['Jacket shoulder','Jacket sleeve']): parent_bone(obj,arm,'UpperArm.L' if '.L' in name else 'UpperArm.R')
        elif any(key in name for key in ['Jacket forearm']): parent_bone(obj,arm,'Forearm.L' if '.L' in name else 'Forearm.R')
        elif any(key in name for key in ['cuff','Cuff','palm','finger','Finger','nail','Thumb']): parent_bone(obj,arm,'Hand.L' if '.L' in name else 'Hand.R')
        elif any(key in name for key in ['Trouser thigh']): parent_bone(obj,arm,'Thigh.L' if '.L' in name else 'Thigh.R')
        elif any(key in name for key in ['lower leg']): parent_bone(obj,arm,'Shin.L' if '.L' in name else 'Shin.R')
        elif any(key in name for key in ['shoe','Shoe']): parent_bone(obj,arm,'Foot.L' if '.L' in name else 'Foot.R')
        elif any(key in name for key in ['lapel','Lapels','pocket','Pocket','placket','button','Button']): parent_bone(obj,arm,'Spine')

# Slightly domed cheek pads and brows are already on the head. Tiny pores and cheek freckles are modeled.
for side in [-1,1]:
    for j in range(4):
        x=side*(.235+j*.018); z=1.36-(j%2)*.025
        dot=uv('Soft cheek pore',(x,-.316,z),(.004,.003,.004),skin_fold,12,8,0); parent_bone(dot,arm,'Head')

# Consolidate rigid props by material and driver bone for a compact portable draw list.
# The continuously weighted trunk stays independent so its articulated chain remains intact.
for obj in list(actor_objects):
    if obj.type=='CURVE':
        bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active=obj
        bpy.ops.object.convert(target='MESH')
groups={}
for obj in list(actor_objects):
    if obj.type!='MESH' or obj==trunk or obj.parent!=arm or len(obj.data.materials)==0: continue
    parent_key=(obj.parent_type,obj.parent_bone)
    key=(parent_key,obj.data.materials[0].name)
    groups.setdefault(key,[]).append(obj)
merged=[]
for key,objs in groups.items():
    if len(objs)==1:
        merged.append(objs[0]); continue
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objs: obj.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join()
    objs[0].name='Merged · '+key[1]+' · '+(key[0][1] or 'rigid')
    merged.append(objs[0])
actor_objects=[arm]+[o for o in list(scene.objects) if o!=arm and (o==trunk or o.parent==arm)]

# Facial blink lids: sculpted skin curves are static; articulated head, neck and trunk drive the expression.
# Animations are a single scene take with neutral start/end and a deliberate attentive writing beat.
scene.frame_set(0)
pose=arm.pose.bones
for n in pose: n.rotation_mode='XYZ'
def key(n,fr,rot=(0,0,0)):
    p=pose[n]; p.rotation_euler=rot; p.keyframe_insert(data_path='rotation_euler',frame=fr-1,group=n)
# Deterministic, loop-matched breathing and writing attention.
for fr,spine,headrot,neckrot in [
    (1,(0,0,0),(0,0,0),(0,0,0)),(24,(.002,0,0),(.006,0,-.006),(.002,0,0)),(48,(0,0,0),(0,0,0),(0,0,0)),
    (49,(0,0,0),(0,0,0),(0,0,0)),(64,(.001,0,0),(.008,.004,-.008),(.004,0,0)),(88,(0,0,0),(.009,.006,-.012),(.004,0,0)),
    (120,(.001,0,0),(.006,.004,-.006),(.002,0,0)),(121,(0,0,0),(.005,.002,-.005),(.002,0,0)),(144,(0,0,0),(0,0,0),(0,0,0)),(168,(.002,0,0),(.005,0,-.004),(0,0,0)),(193,(0,0,0),(0,0,0),(0,0,0))]:
    key('Spine',fr,spine); key('Head',fr,headrot); key('Neck',fr,neckrot)
# Trunk expressive curl: a poised resting hold, controlled writing stroke, and calm return.
for i in range(1,8):
    distal=max(0.0,(i-4)/3)
    for fr,amp in [(1,0),(24,0),(48,0),(49,0),(60,.001),(72,.002),(88,.003),(104,.002),(120,.001),(121,.001),(144,0),(168,0),(193,0)]:
        a=amp*distal
        key(f'Trunk_{i:02d}',fr,(a*.24,0,a*(1 if i%2 else -.8)))
# A composed 18 mm by 6 mm finishing stroke lies within the page plane; the grip
# is independent of head breathing so the writing point never lifts from the tablet.
writing_basis=pose['WritingGrip'].bone.matrix_local.to_3x3().inverted()
for fr,dx,dy in [(1,0,0),(24,0,0),(48,0,0),(49,0,0),(60,0,0),(72,.010,.002),(88,.018,.006),(104,.008,.003),(120,0,0),(121,0,0),(144,0,0),(168,0,0),(193,0,0)]:
    p=pose['WritingGrip']; p.location=writing_basis @ Vector((dx,dy,0)); p.keyframe_insert(data_path='location',frame=fr-1,group='WritingGrip')
# A thoughtful, page-directed settle; the writing hand shifts by a few millimetres only.
for side,label in [(-1,'L'),(1,'R')]:
    for fr,rot in [(1,(0,0,0)),(24,(.008,0,.008*side)),(48,(0,0,0)),(49,(0,0,0)),(72,(.018,0,.018*side)),(88,(.015,0,.014*side)),(120,(.01,0,.01*side)),(121,(.01,0,.01*side)),(144,(0,0,0)),(168,(.005,0,0)),(193,(0,0,0))]:
        key('Hand.'+label,fr,rot)
# Set smooth cubic motion curves; matching endpoint poses form the eight second loop.
if arm.animation_data and arm.animation_data.action:
    act=arm.animation_data.action; act.name='Take'
    for fc in act.fcurves:
        for kp in fc.keyframe_points: kp.interpolation='BEZIER'; kp.handle_left_type='AUTO'; kp.handle_right_type='AUTO'

# Add only studio objects for a private renderer proof. They are never exported.
def studio_mat(name,color,rough): return material(name,color,rough)
backmat=studio_mat('Studio backdrop · desaturated midnight',(.025,.046,.064),.88)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,1.25,1.05)); backdrop=bpy.context.object; backdrop.name='STUDIO ONLY · backdrop'; backdrop.rotation_euler[0]=math.pi/2; backdrop.data.materials.append(backmat)
# Matte ground seamlessly joins the backdrop for the local proof.
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0)); ground=bpy.context.object; ground.name='STUDIO ONLY · ground'; ground.data.materials.append(backmat)
def aim(obj,point): obj.rotation_euler=(Vector(point)-obj.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(.48,-3.85,1.54)); cam=bpy.context.object; cam.name='STUDIO ONLY · camera'; cam.data.lens=47; aim(cam,(0,-.20,.98)); scene.camera=cam
for name,loc,power,size,color in [
    ('STUDIO ONLY · warm key',(-3,-2.4,3.2),360,3.2,(1.0,.78,.61)),
    ('STUDIO ONLY · soft fill',(2.6,-2.0,2.1),250,2.8,(.62,.76,1.0)),
    ('STUDIO ONLY · rim',(0,1.2,2.8),430,2.2,(1.0,.55,.29))]:
    bpy.ops.object.light_add(type='AREA',location=loc); l=bpy.context.object; l.name=name; l.data.energy=power; l.data.shape='DISK'; l.data.size=size; l.data.color=color; aim(l,(0,0,1.0))
scene.world.color=(.08,.08,.08)
scene.render.filepath=str(RENDER)
scene.frame_set(1)
# Save inspection master (studio objects are clearly named and excluded from export).
MASTER.parent.mkdir(parents=True,exist_ok=True); bpy.ops.wm.save_as_mainfile(filepath=str(MASTER))
# Render proof at a realistic hero frame. Cycles CPU is bounded by the wrapper's three threads.
scene.render.filepath=str(RENDER); scene.cycles.samples=28; scene.frame_set(0)
bpy.ops.render.render(write_still=True)
# A second render captures the attentive writing curl at its hold.
scene.render.filepath=str(GESTURE); scene.cycles.samples=12; scene.frame_set(87)
bpy.ops.render.render(write_still=True)
scene.cycles.samples=28; scene.frame_set(0)
# Sample the actual evaluated pencil point over the writing beat against the horizontal page plane.
page_z=.83; sample_frames=[1,24,48,49,60,64,72,80,88,96,104,112,120,121,144,168,193]
tip_samples=[]; pen_len=(Vector(pen_top)-Vector(pen_tip)).length
for fr in sample_frames:
    scene.frame_set(fr-1); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
    pe=pen.evaluated_get(dg); tip=pe.matrix_world @ Vector((0,0,-pen_len*.5))
    tip_samples.append((fr,tuple(round(float(v),6) for v in tip)))
normal_error=max(abs(p[2]-page_z) for _,p in tip_samples)
assert normal_error<=.005,(normal_error,tip_samples)
scene.frame_set(0)
# Export only actor mesh/rig hierarchy: no cameras, lights, floor or backdrop.
bpy.ops.object.select_all(action='DESELECT')
for o in actor_objects:
    if o.name in bpy.context.scene.objects:
        o.select_set(True)
arm.select_set(True); bpy.context.view_layer.objects.active=arm
GLB.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(GLB),export_format='GLB',use_selection=True,export_animations=True,
    export_animation_mode='ACTIONS',export_nla_strips=False,export_force_sampling=True,export_frame_range=True,
    export_skins=True,export_materials='EXPORT',export_cameras=False,export_lights=False,export_yup=True)
# Inspect the binary deliverable itself instead of inferring its clip or draw inventory from Blender.
blob=GLB.read_bytes(); assert blob[:4]==b'glTF'
chunk_len,chunk_type=struct.unpack_from('<I4s',blob,12); assert chunk_type==b'JSON'
gltf=json.loads(blob[20:20+chunk_len])
clip_names=[a.get('name','') for a in gltf.get('animations',[])]
assert clip_names==['Take'],clip_names
assert not gltf.get('cameras') and not gltf.get('extensions',{}).get('KHR_lights_punctual',{}).get('lights'), 'studio leaked into actor export'
root_node=gltf['nodes'][gltf['scenes'][0]['nodes'][0]]
assert not any(k in root_node for k in ('translation','rotation','scale')),root_node
times=[v for a in gltf['animations'] for s in a['samplers'] for v in gltf['accessors'][s['input']].get('min',[])+gltf['accessors'][s['input']].get('max',[])]
gltf_range=[min(times),max(times)] if times else []
# Compact build evidence, truthful and machine-readable.
mesh_tri=0
for o in actor_objects:
    if o.type=='MESH':
        dg=bpy.context.evaluated_depsgraph_get(); ev=o.evaluated_get(dg); me=ev.to_mesh(); mesh_tri+=sum(max(0,len(p.vertices)-2) for p in me.polygons); ev.to_mesh_clear()
EVIDENCE.parent.mkdir(parents=True,exist_ok=True)
draw_units=sum(1 for o in actor_objects if o.type=='MESH')
assert mesh_tri<=155000 and draw_units<=60,(mesh_tri,draw_units)
EVIDENCE.write_text(json.dumps({"asset":"Ganesha","source":"native/art/scribe/build.py","glb":"private/dec31/atelier/scribe-final/ganesha-candidate.glb","glb_sha256":hashlib.sha256(blob).hexdigest(),"glb_bytes":len(blob),"master":"private/dec31/atelier/scribe-final/ganesha.blend","render":"private/dec31/atelier/scribe-final/hero.png","gesture_render":"private/dec31/atelier/scribe-final/gesture.png","triangle_estimate_with_modifiers":mesh_tri,"draw_units":draw_units,"gltf_nodes":len(gltf.get('nodes',[])),"gltf_meshes":len(gltf.get('meshes',[])),"gltf_skins":len(gltf.get('skins',[])),"gltf_animation_names":clip_names,"gltf_time_range_seconds":gltf_range,"root_transform":"identity","fps":24,"frames":[0,192],"duration_seconds":8,"writing_contact_blender_local":list(pen_tip),"writing_plane_blender_local":{"normal":[0,0,1],"z":page_z},"sampled_tip_positions":tip_samples,"max_perpendicular_contact_error_m":normal_error,"clip":"Take","animation":"single scene take; authored idle, attentive writing curl, finishing stroke, settle; matching endpoints","scope":"procedural original 3D geometry with UVMap meshes, no image planes, no external assets, no environment in GLB; studio render objects excluded from export","tilak":"small warm saffron/vermilion modeled mark from approved R1 portrait"},indent=2)+"\n")
print('SCRIBE_GANESHA_BUILD',GLB,mesh_tri)
