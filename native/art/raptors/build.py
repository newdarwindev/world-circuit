"""The Key Keeper and the Envoy. World Circuit's native hero pair.

All geometry is authored here in metres, Y extending into the set, Z up.
Run using native/tools/blender_job.py. The proof option keeps work in progress
outside the live content tree. No downloads, bitmap planes or renderer plugins.
"""
import bpy
import math
import random
import sys
import json
import hashlib
import struct
from math import sin, cos, pi, sqrt, atan2
from pathlib import Path
from mathutils import Vector as V, Quaternion as Q

BASE=Path(__file__).resolve().parents[3]
WORK=BASE/'private/dec31/atelier/raptors/v2'
ARGS=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
TARGET=WORK if 'proof' in ARGS else BASE/'native/project/cast'
WORK.mkdir(exist_ok=True,parents=True)
TARGET.mkdir(exist_ok=True,parents=True)
Y=V((0,1,0)); Z=V((0,0,1)); X=V((1,0,0))
FRONT=-Y
TAU=pi*2
def linear(k):
    x=k/255
    return x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4

def rgb(hex_code):
    return tuple(linear(int(hex_code[i:i+2],16)) for i in (0,2,4))

def sgn(x):
    return 1 if x>=0 else -1

def blend(a,b,t):
    return a*(1-t)+b*t

def cubic(start,mid,end,t):
    return V(start)*(1-t)**2+V(mid)*2*t*(1-t)+V(end)*t*t

def path(control,n=12):
    return [cubic(*control,i/n) for i in range(n+1)]

class Silversmith:
    def __init__(self, species):
        self.name=species
        self.random=random.Random(71 if species=='owl' else 133)
        self.v=[];self.f=[];self.m=[];self.b={};self.palette={}
        self.joints={}
        self.paint={}
        self.uvs=[]
        self.skin={}
        self.feature={}
        self.base='Torso'

    def color(self,label,tint,rough=0.69,metal=0.0):
        mat=bpy.data.materials.new(self.name.title()+' / '+label)
        mat.use_nodes=True
        node=mat.node_tree.nodes.get('Principled BSDF')
        mat.diffuse_color=(*rgb(tint),1)
        node.inputs['Base Color'].default_value=mat.diffuse_color
        node.inputs['Roughness'].default_value=rough
        node.inputs['Metallic'].default_value=metal
        node.inputs['Specular IOR Level'].default_value=.25 if rough>.45 else .48
        self.paint[label]=len(self.palette)
        self.palette[label]=mat
        return label

    def vert(self,pt,bone=None,uv=(0,0)):
        i=len(self.v)
        self.v.append(tuple(pt))
        self.uvs.append(uv)
        self.skin.setdefault(bone or self.base,[]).append(i)
        return i

    def face(self,row,tone):
        self.f.append(tuple(row));self.m.append(self.paint[tone])

    def lattice(self,rows,tone,flip=False,wrap=True):
        for j,(a,b) in enumerate(zip(rows,rows[1:])):
            for k in range(len(a)-(not wrap)):
                l=(k+1)%len(a)
                points=[a[k],a[l],b[l],b[k]]
                self.face(points[::-1] if flip else points,tone(j,k) if callable(tone) else tone)

    def ellipsoid(self,p,r,tone,bone=None,seg=22,lat=13,rotate=None):
        p=V(p)
        def loc(x,y,z):
            point=V((x*r[0],y*r[1],z*r[2]))
            return p+(rotate@point if rotate else point)
        rows=[]
        for i in range(1,lat):
            phi=pi*i/lat-pi/2
            row=[]
            for k in range(seg):
                u=k*TAU/seg
                row.append(self.vert(loc(cos(u)*cos(phi),sin(u)*cos(phi),sin(phi)),bone,(k/seg,i/lat)))
            rows.append(row)
        self.lattice(rows,tone)
        for z,row in [(-1,rows[0]),(1,rows[-1])]:
            apex=self.vert(loc(0,0,z),bone,(.5,.5+z*.5))
            for k in range(seg):
                self.face([apex,row[k],row[(k+z)%seg]],tone)

    def loft(self,guide,tone,bone=None,sides=18):
        # Horizontal rings, points supplied bottom to top.
        rows=[]
        for i,(x,y,z,a,b) in enumerate(guide):
            rows.append([self.vert((x+cos(k*TAU/sides)*a,y+sin(k*TAU/sides)*b,z),bone,(k/sides,i/(len(guide)-1))) for k in range(sides)])
        self.lattice(rows,tone)
        self.face(list(reversed(rows[0])),tone)
        self.face(rows[-1],tone)

    def cord(self,pts,r,tone,bone=None,sides=7,flatten=1.0,facing=FRONT,closed=False):
        points=[V(q) for q in pts]
        rows=[]; previous=None
        for i,p in enumerate(points):
            a=points[i-1] if i or closed else points[0]
            b=points[(i+1)%len(points)] if i+1<len(points) or closed else points[-1]
            along=(b-a).normalized()
            local=previous if previous is not None else facing
            x=local.cross(along)
            if x.length<.001: x=(Z if abs(along.z)<.94 else X).cross(along)
            x.normalize()
            y=along.cross(x).normalized()
            previous=y
            rad=r if isinstance(r,(int,float)) else r[i]
            rows.append([self.vert(p+(cos(k*TAU/sides)*x+sin(k*TAU/sides)*y*flatten)*rad,bone,(k/sides,i/(len(points)-1))) for k in range(sides)])
        self.lattice(rows+[rows[0]] if closed else rows,tone)
        if not closed:
            self.face(list(reversed(rows[0])),tone)
            self.face(rows[-1],tone)

    def bead(self,p,rx,rz,r,tone,bone=None,sides=28,angle=0.0):
        rot=Q(Y,angle)
        self.cord([V(p)+rot@V((rx*cos(k*TAU/sides),0,rz*sin(k*TAU/sides))) for k in range(sides)],r,tone,bone,6,1.0,FRONT,True)

    def plate(self,points,tone,bone=None,depth=.012):
        front=[self.vert(V(v),bone,(v[0]*3,v[2]*2)) for v in points]
        back=[self.vert(V(v)+Y*depth,bone,(v[0]*3,v[2]*2)) for v in points]
        # XZ winding seen from the camera.
        winding=sum(a[0]*b[2]-a[2]*b[0] for a,b in zip(points,points[1:]+points[:1]))
        if winding<0: front.reverse();back.reverse()
        self.face(front,tone);self.face(list(reversed(back)),tone)
        self.lattice([back,front],tone)

    def plume(self,start,end,width,tone,bone=None,*,pattern=(),ridge=None,normal=FRONT,curve=.005,tip=.07,fine=False):
        # Closed lenticular cross sections. The raised centre follows the quill.
        p=V(start); q=V(end)
        axis=(q-p).normalized()
        side=axis.cross(V(normal)).normalized()
        front=side.cross(axis).normalized()
        rows=[]
        profile=[(.0,.12),(.3,.74),(.65,.97),(.86,.76),(1,tip)] if fine else [(0,.16),(.19,.63),(.36,.80),(.55,.98),(.68,1),(.76,.94),(.84,.77),(.92,.55),(1,tip)]
        cross=[(-1,0),(0,1),(1,0),(0,-.50)] if fine else [(-1,0),(-.45,.66),(0,1),(.45,.66),(1,0),(.35,-.48),(-.35,-.48)]
        shift=self.random.uniform(-.14,.14)*width
        spine=[]
        for t,w in profile:
            center=blend(p,q,t)+front*(curve*sin(pi*t))+side*(shift*sin(pi*t))
            crown=min(.010,width*.22)*(.16+w*.84)
            spine.append(center+front*(crown+.00065))
            rows.append([self.vert(center+side*s*width*w+front*h*crown,bone,(2.0+(s+1)*.5,t)) for s,h in cross])
        def stripe(j,k):
            if not fine and pattern and j in (1,2): return pattern[0]
            if not fine and len(pattern)>1 and j==3 and k in (0,3,4,6): return pattern[1]
            return tone
        self.lattice(rows,stripe)
        self.face(list(reversed(rows[0])),tone);self.face(rows[-1],tone)
        if ridge:
            self.cord(spine[1:-1],min(.0018,width*.06),ridge,bone,sides=4)

    def bones(self,spec):
        self.joints.update({k:(a,b,p) for k,a,b,p in spec})

    def realize(self):
        mesh=bpy.data.meshes.new(self.name.title()+' couture')
        mesh.from_pydata(self.v,[],self.f)
        for mat in self.palette.values(): mesh.materials.append(mat)
        for i,polygon in enumerate(mesh.polygons):
            polygon.material_index=self.m[i]
            polygon.use_smooth=True
        if mesh.validate(): print('Geometry cleanup',self.name)
        mesh.update()
        uv=mesh.uv_layers.new(name='Groom')
        for loop in mesh.loops: uv.data[loop.index].uv=self.uvs[loop.vertex_index]
        obj=bpy.data.objects.new(self.name.title(),mesh)
        bpy.context.collection.objects.link(obj)
        data=bpy.data.armatures.new(self.name.title()+' Studio rig 2')
        arm=bpy.data.objects.new('Take',data)
        bpy.context.collection.objects.link(arm)
        bpy.context.view_layer.objects.active=arm
        arm.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        for k,(a,b,p) in self.joints.items():
            bone=data.edit_bones.new(k)
            bone.head=a; bone.tail=b
            bone.use_deform=True
            if p: bone.parent=data.edit_bones[p]
        bpy.ops.object.mode_set(mode='OBJECT')
        for k,indices in self.skin.items():
            assert k in self.joints,k
            group=obj.vertex_groups.new(name=k)
            group.add(indices,1.0,'REPLACE')
        mod=obj.modifiers.new('Take','ARMATURE')
        mod.object=arm
        obj.parent=arm
        return obj,arm

def stock(s):
    for name,val in {
       'walnut':'512531','bark':'311824','nutmeg':'873d2b','hazel':'b66a46',
       'wheat':'d08657','almond':'e9b48c','white':'eee5d7','chalk':'f6eee2',
       'ash':'9591a6','shadow':'454058','ink':'161021','indigo':'18172b',
       'pocket':'24213c','silk':'3a3756','lining':'5a385a','brocade':'80513c',
       'vest':'382234','tweed':'604155','aspen':'ddcdbd','slate':'9a7c6b',
       'russet':'ad5125','cream':'edd4b2','warmdown':'d9bbac','sable':'633338','black':'120e17',
       'onyx':'17101d','coffee':'382131','down':'da996b',
       'cinnamon':'9e5c3c','golden':'ffb82b','rind':'aa4911'
    }.items():
        s.color(name,val,.82)
    s.color('bronze','b0652a',.44,.54)
    s.color('gold','ffc66a',.23,.60)
    s.color('stitch','ffe0a1',.42,.30)
    s.color('obsidian','120c16',.22,.13)
    s.color('bill','32202b',.35,.08)
    s.color('honey','ffaf0c',.35,.12)
    s.color('butter','ffe572',.38)
    s.color('amber','e87106',.36)
    s.color('pupil','090613',.13)
    s.color('glint','fff6dc',.28)
    s.color('pearl','b5c0d7',.23,.34)

def skeleton(s,owl):
    s.bones([
        ('Root',(0,0,0),(0,0,.43),None),
        ('Torso',(0,0,.44),(0,0,1.05),'Root'),
        ('Neck',(0,-.08,1.07),(0,-.075,1.32),'Torso'),
        ('Head',(0,-.075,1.32),(0,-.075,1.66),'Neck'),
        ('Bill',(0,-.331,1.422),(0,-.46,1.37),'Head'),
        ('Wing.L',(-.242,-.04,1.065),(-.401,-.355,.901),'Torso'),
        ('Wrist.L',(-.401,-.355,.901),(-.294,-.585,.855),'Wing.L'),
        ('WingTip.L',(-.294,-.585,.855),(.13,-.762,.825),'Wrist.L'),
        ('Wing.R',(.254,-.032,1.03),(.368,-.30,.924),'Torso'),
        ('Wrist.R',(.368,-.30,.924),(.436,-.537,1.018),'Wing.R'),
        ('WingTip.R',(.436,-.537,1.018),(.740,-.55,1.18),'Wrist.R')
    ])
    for side,token in [(-1,'L'),(1,'R')]:
        x=side*(.146 if owl else .132)
        s.bones([
            ('Eye.'+token,(x,-.314,1.491),(x,-.46,1.491),'Head'),
            ('Lid.'+token,(x,-.376,1.58),(x,-.376,1.403),'Head'),
            ('Brow.'+token,(x,-.328,1.568),(x,-.325,1.63),'Head'),
            ('Hip.'+token,(side*.151,.0,.525),(side*.195,-.12,.268),'Root'),
            ('Foot.'+token,(side*.195,-.12,.268),(side*.195,-.32,.117),'Hip.'+token)
        ])

def tailoring(s,owl):
    # The double-breasted coat is a shell following a seated pear shape.
    s.base='Torso'
    s.loft([(0,.02,.416,.23,.18),(0,.02,.44,.327,.22),(0,.0,.61,.358,.246),
            (0,.0,.835,.348,.260),(0,0,.96,.366,.273),
            (0,.012,1.043,.385,.239),(0,.015,1.096,.32,.210),
            (0,.0,1.140,.257,.198),(0,0,1.18,.191,.163)],'indigo',sides=42)
    s.ellipsoid((0,-.065,.908),(.236,.223,.257),'vest')
    s.ellipsoid((0,-.094,1.01),(.207,.203,.20),'tweed')
    for side in [-1,1]:
        k='Hip.L' if side<0 else 'Hip.R'
        s.ellipsoid((side*.175,-.023,.408),(.138,.172,.186),'ink',k)
        s.cord([(side*.17,.002,.421),(side*.187,-.09,.275),(side*.18,-.098,.14)],[.109,.093,.063],'bark',k,12)
        k='Foot.L' if side<0 else 'Foot.R'
        s.ellipsoid((side*.18,-.168,.078),(.121,.172,.068),'coffee',k)
        for i in range(-1,2):
            q=side*.18+i*.063
            s.cord([(q,-.226,.082),(q+i*.008,-.32,.061),(q+i*.009,-.345,.038)],[.038,.022,.005],'bronze',k,sides=9)
    # Dark silk lapels, gilt hand-sewn edge and brass fittings.
    for side in (-1,1):
        def p(x,y,z):return (x*side,y,z)
        lapel=[p(.25,-.241,1.17),p(.337,-.215,1.085),p(.235,-.269,1.05),
               p(.318,-.246,1.027),p(.057,-.313,.828),p(.037,-.311,.839)]
        s.plate(lapel,'pocket',depth=.028)
        s.cord([V(t)-Y*.005 for t in lapel[:-1]],.0048,'bronze',sides=6)
        s.cord([p(.242,-.247,1.166),p(.187,-.305,1.060),p(.048,-.317,.834)],.004,'gold',sides=5)
        if not owl:
            s.cord([p(.218,-.258,1.163),p(.163,-.302,1.057),p(.036,-.314,.843)],.002,'stitch',sides=4)
        for j in range(3):
            c=p(.048,-.301+(j*.003),.977-j*.083)
            s.ellipsoid(c,(.018,.009,.018),'gold',seg=16,lat=8)
            s.bead(V(c)-Y*.007,.013,.013,.0022,'bronze',sides=16)
    s.plate([(-.070,-.293,1.069),(.06,-.294,1.069),(0,-.309,.986)],'cream')
    # Small embroidered chevrons along the collar.
    for side in [-1,1]:
        for n in range(8):
            x=side*(.305-.022*n);z=1.025-.016*n
            s.cord([(x,-.282-n*.004,z),(x-.009*side,-.283-n*.004,z-.014)],.0015,'stitch',sides=4)
    if owl:
        a=V((-.21,-.325,1.091));b=a+V((.055,-.012,-.142))
        s.bead(a,.025,.025,.0065,'gold',sides=30)
        for i in range(3):
            pos=a+V((.022*cos(i*TAU/3+.22),-.003,.022*sin(i*TAU/3+.22)))
            s.bead(pos,.013,.013,.0035,'stitch',sides=14)
        s.cord([a+V((.009,0,-.023)),b],.0063,'gold',sides=9)
        for step in (.79,.90,.976):
            c=blend(a,b,step)
            s.cord([c,c+V((.022,0,.007))],.0056,'stitch',sides=7)
        s.ellipsoid(a,(.008,.009,.008),'bronze',seg=12,lat=7)
    else:
        for j in range(3):
            s.plume((-.125,-.316,1.003-j*.013),(-.244+j*.019,-.299,1.067-j*.02),.012,'gold',fine=True)
        s.bead((-.125,-.322,.999),.015,.015,.005,'stitch')
    for i in range(7):
        x=(i-3)*.051
        s.plume((x,.143,.666),(x*1.77,.397,.283+abs(x)*.36),.081,'bark',pattern=('coffee','hazel'),normal=Y)

def wings(s,owl):
    # Near sleeve curls onto the desk. The leading wing arcs around the
    # bezel, leaving the movement plane of the tips in front of the display.
    s.base='Wing.L'
    s.ellipsoid((-.306,-.04,.944),(.173,.201,.181),'indigo')
    s.cord([(-.304,-.069,1.038),(-.374,-.165,1.028),(-.434,-.269,.956),(-.406,-.365,.901)],[.134,.156,.141,.13],'indigo',sides=22)
    s.base='Wrist.L'
    s.ellipsoid((-.399,-.38,.904),(.134,.152,.122),'indigo')
    s.cord([(-.413,-.358,.899),(-.408,-.439,.89),(-.350,-.546,.889),(-.295,-.58,.875)],[.115,.13,.119,.125],'pocket',sides=21)
    # Angled cuff stripes, vine embroidery, and running stitch.
    def braid(at,rad,width,axis,color):
        a=V(axis).normalized()
        u=a.cross(Z).normalized();v=a.cross(u)
        centre=V(at)
        s.cord([centre+rad*(cos(j*TAU/28)*u+sin(j*TAU/28)*v) for j in range(28)],width,color,sides=6,closed=True,facing=a)
    for j in range(2):
        braid((-.343+j*.024,-.543-j*.024,.895),.128,.006 if j==0 else .003,(.7,-.8,0),'gold')
    s.cord(path([(-.475,-.405,.984),(-.419,-.47,1.056),(-.32,-.52,1.003)],12),.005,'bronze',sides=6)
    for i in range(6):
        c=cubic((-.485,-.404,.99),(-.42,-.477,1.062),(-.335,-.526,1.012),i/6)
        s.plume(c,c+V((-.023,-.016,.019)),.007,'gold',normal=Z,fine=True)
    s.base='WingTip.L'
    s.ellipsoid((-.215,-.653,.88),(.129,.095,.058),'nutmeg' if owl else 'shadow')
    for layer in range(3):
        n=15-layer*2
        for i in range(n):
            t=i/(n-1)
            offset=layer*.084
            a=(-.306-offset*.12,-.570-t*.121,.873+layer*.033)
            wing_x=.374-.545*t**1.57-offset*(1.44-.64*t)
            wing_z=(.793+.012*sin(t*3)+.004*s.random.random() if owl else .813+.252*(1-t)**1.5)+.029*layer
            b=(wing_x,-.605-.338*t+.36*offset,wing_z)
            tones=['nutmeg','cinnamon','hazel','russet'] if owl else ['slate','aspen','ash','cream']
            primary=tones[(i+layer)%4]
            s.plume(a,b,.048-.005*layer,primary if owl else 'warmdown' if layer<2 else 'shadow',
                pattern=('coffee','bark') if owl else ('aspen','slate'),normal=(0,-.58,.82),
                ridge='brocade' if owl else 'cream',curve=.053-.008*layer,tip=.116)
    for row in range(3):
        for i in range(9):
            u=(i-.25*row)/8
            x=-.343+u*.135
            z=.893+.027*row+.015*sin(3*u)
            a=(x,-.582-.026*row,z-.018)
            b=(x+.099+.12*u,-.855+.081*u+.055*row,z-.041+.015*u)
            s.plume(a,b,.034,['hazel','cinnamon','nutmeg'][i%3] if owl else 'slate',
               pattern=('coffee','walnut') if owl else (),tip=.18,curve=.049,normal=(0,-.73,.64))
    if not owl:
        # The raised eagle wing is behind the display. Keep the wrist and
        # crest clear of the presenting forearm and the screen's plane.
        s.joints.update({
            'Wing.R':((.252,.052,1.044),(.334,.105,1.194),'Torso'),
            'Wrist.R':((.334,.105,1.194),(.493,.177,1.411),'Wing.R'),
            'WingTip.R':((.493,.177,1.411),(.911,.245,1.101),'Wrist.R')})
        s.base='Wing.R'
        s.ellipsoid((.256,.089,1.038),(.163,.133,.149),'pocket')
        s.cord([(.285,.046,1.062),(.328,.092,1.156),(.377,.133,1.258)],
               [.129,.104,.126],'shadow',sides=24)
        s.base='Wrist.R'
        s.cord([(.334,.119,1.189),(.371,.139,1.311),(.47,.193,1.409),(.538,.205,1.438)],
               [.108,.117,.128,.096],'coffee',sides=21)
        s.base='WingTip.R'
        for j in range(3):
            for i in range(14):
                t=i/13
                x=.321+.225*t
                z=1.218+.248*sin(t*1.732)
                offset=.015*j
                p=(x,.098-.026*j,z-.035)
                b=(x+.037+.383*t-.040*j,.063+.142*t-.056*j,z-.443+.134*t+.092*j)
                tone=['coffee','shadow','slate'][j]
                s.plume(p,b,.062-.004*j,tone,pattern=('bark','aspen') if j==2 else (),
                    curve=.040,normal=(.065,-1,0),ridge='slate' if j!=2 else 'aspen')
        for i in range(18):
            t=i/17
            p=(.311+.245*t,.011,1.284+.218*sin(t*1.85))
            b=(.353+.374*t,-.035+.059*t,1.13+.293*t)
            s.plume(p,b,.037,'cream' if i%3!=0 else 'white',curve=.036,ridge='aspen')
        return
    s.base='Wing.R'
    s.ellipsoid((.286,-.04,.936),(.151,.177,.19),'indigo')
    s.cord([(.277,-.042,1.009),(.346,-.15,.963),(.368,-.302,.926)],[.115,.121,.106],'indigo',sides=19)
    s.base='Wrist.R'
    s.cord([(.368,-.302,.926),(.37,-.439,.943),(.413,-.52,1.008)],[.110,.109,.094],'pocket',sides=23)
    for i in range(2):
        braid((.394+i*.016,-.488-i*.023,.983+i*.016),.100,.005 if i==0 else .003,(.32,-.68,.73),'gold')
    s.base='WingTip.R'
    s.ellipsoid((.441,-.554,1.037),(.099,.061,.075),'cinnamon' if owl else 'cream')
    for layer in range(3):
        for j in range(8-layer):
            u=j/(7-layer)
            tone=['wheat','hazel','cinnamon','wheat'][(j+layer)%4] if owl else ['chalk','cream','white','aspen'][(j+layer)%4]
            a=(.413,-.535-.022*layer,1.027+.040*u)
            b=(.537+.255*u-.078*layer +.046*sin(u*pi),-.572-.038*u-.029*layer,.936+.273*u+.010*layer)
            s.plume(a,b,.042+.004*u,tone,pattern=('cinnamon','nutmeg') if owl else ('aspen','cream'),
                    curve=.025,ridge='cream' if not owl else 'hazel',tip=.18)
    s.plume((.414,-.587,1.072),(.514,-.599,1.203),.033,'wheat' if owl else 'chalk',pattern=('nutmeg','hazel') if owl else ())

def mantle(s,owl):
    s.base='Neck'
    s.ellipsoid((0,-.025,1.194),(.273,.221,.212),'nutmeg' if owl else 'aspen')
    for layer in range(3):
        n=30
        for j in range(n):
            u=(j+.17*(layer%2))*TAU/n
            a=V((sin(u),-cos(u),0))
            z=1.054+layer*.060+.133*abs(sin(u))+.042*s.random.random()
            upper=(a.x*.236,a.y*.195-.054,1.308+layer*.017)
            bottom=(a.x*(.297-layer*.009),a.y*(.226+.013*layer)-.076,z)
            tint=['hazel','almond','wheat','cinnamon','down'][j%5] if owl else ['white','chalk','cream','white'][j%4]
            s.plume(upper,bottom,.043,tint,pattern=('walnut','nutmeg') if owl else (),
                    curve=.018,normal=a,fine=layer==2)
    s.base='Head'
    # A rounded skull with a flatter brow on the eagle and raised ear tufts
    # on the owl. The feather discs overlap beneath the eye sockets.
    s.ellipsoid((0,-.065,1.468),(.342 if owl else .312,.283,.298 if owl else .294),
                'walnut' if owl else 'cream',seg=44,lat=30)
    for side in (-1,1):
        s.ellipsoid((side*.129,-.253,1.451),(.178,.111,.183),
                  'down' if owl else 'white',seg=29,lat=19,rotate=Q(Y,-side*.22))
    for j in range(4):
        for i in range(28):
            u=i*TAU/28+j*.064
            n=V((sin(u),-cos(u),0))
            phi=.32+j*.275
            p=V((n.x*.302*sin(phi),n.y*.264*sin(phi)-.065,1.464+.302*cos(phi)))
            phi+=.35
            end=V((n.x*.351*sin(phi),n.y*.291*sin(phi)-.065,1.464+.305*cos(phi)))
            col=['hazel','nutmeg','coffee','bark','cinnamon','nutmeg'][i%6] if owl else ['cream','white','chalk','white'][i%4]
            s.plume(p,end,.021+.009*j,col,normal=(n.x,n.y,.58),curve=.014,fine=True)
    for j in range(4):
        for i in range(36):
            a=(i+j*.23)*TAU/36
            n=V((sin(a),-cos(a),0))
            z=1.235+j*.095+.035*abs(cos(a))+.043*s.random.random()
            if n.y<-.54 and j>0: continue
            st=V((n.x*.257,n.y*.227-.064,1.47+j*.069))
            end=V((n.x*(.337+.018*sin(i)),n.y*.283-.064,z))
            color=['nutmeg','hazel','cinnamon','wheat','bark'][(i+j*3)%5] if owl else ['white','aspen','cream','chalk'][(i+j)%4]
            s.plume(st,end,.043,color,normal=n,curve=.015,fine=True)
    for side in (-1,1):
        for j in range(32):
            # Fine radial facial disk bordering each cheek.
            a=-.73+j*3.23/31
            u=sin(a);v=-cos(a)
            x=.135+.139*u
            z=1.459+.17*v
            p=(side*x,-.340+.035*u, z)
            end=(side*(x+.064*u),-.339+.119*u+.055*abs(v),z+.04*v+.02*s.random.uniform(-1,1))
            col=['hazel','nutmeg','down','almond','bark'][j%5] if owl else ['cream','aspen','chalk'][j%3]
            s.plume(p,end,.019,col,normal=(side*.43,-1.,0),fine=True)
        if owl:
            for i in range(10):
                a=i/9.0
                s.plume((side*(.091+.062*a),-.232+.219*a,1.587),
                         (side*(.407-.098*a),-.095+.17*a,1.859-.102*a+.022*sin(a*11)),
                         .044-.015*a,['walnut','wheat','walnut','nutmeg'][i%4],
                         normal=(side*.20,-1,.13),pattern=('coffee','bark'),ridge='hazel',curve=.012)
        else:
            for j in range(19):
                u=j/18
                s.plume((side*(.087+.064*u),-.177+.079*u,1.633-.10*u),
                         (side*(.229+.081*u),.186+.089*u+.025*sin(68*u),1.691-.316*u-.034*sin(25*u)),.052,
                         'chalk' if j%3==0 else 'white',
                         normal=(side*.67,-.3,.65),curve=.056,tip=.05)
    # Radial coverts fill the face disk and curve gently away from each
    # eye. Quills here are smaller and paler than the outer flight feathers.
    for side in (-1,1):
        for band in range(3 if owl else 1):
            for i in range(43):
                a=-.96+(i+.33*band)*3.685/43
                tangent=sin(a)
                v=-cos(a)
                def at(t,offset):
                    x=.129+t*.173*tangent
                    z=1.451+t*.176*v
                    y=-.253-.111*sqrt(max(.0,1.0-.904*t*t))
                    return (x*side,y+offset,z)
                u=.635+.105*band
                p=at(u-.17,-.022)
                goal=at(u+.106+s.random.random()*.030,-.021)
                col=['down','almond','cream','down','wheat','almond'][i%6] if owl else ['white','white','chalk','cream','white'][i%5]
                s.plume(p,goal,.009+.004*band,col,normal=(side*tangent*.46,-1,v*.64),
                    curve=.008,fine=True,tip=.07)
    for i in range(27):
        u=(i-13)/13
        headband=(u*.267,-.14+.055*u*u,1.738-.115*u*u)
        end=(u*.194,-.35+.10*u*u,1.521+.11*abs(u)+.039*s.random.random())
        s.plume(headband,end,.029,['walnut','cinnamon','nutmeg','coffee'][i%4] if owl else 'white',
                 curve=.026,pattern=('nutmeg','wheat') if owl else ('cream','chalk'),tip=.18)

def eyes(s,owl):
    for side,suffix in [(-1,'L'),(1,'R')]:
        x=side*(.146 if owl else .132)
        z=1.489 if owl else 1.486
        r=.079 if owl else .048
        bone='Eye.'+suffix
        s.ellipsoid((x,-.344,z),(r*1.13,.046,r*1.09),'bark' if owl else 'coffee','Head',26,17)
        s.ellipsoid((x,-.368,z),(r,.047,r*.986),'obsidian','Head',28,17)
        # Concentric iris dome with individually angled, radial amber flecks.
        rows=[]
        for radius,depth in [(.036,.430),(.41,.425),(.59,.422),(.77,.416),(.895,.405),(.948,.394)]:
            row=[]
            for k in range(48):
                a=k*TAU/48
                row.append(s.vert((x+cos(a)*r*radius,-depth,z+sin(a)*r*radius),bone,(k/48,radius)))
            rows.append(row)
        def pigment(j,k):
            if k<24 and 5<=k<=18: return 'rind' if j<4 else 'coffee'
            if j==4: return 'rind'
            return (['honey','golden','honey','butter','amber','honey'] if owl else ['golden','butter','butter','honey','honey','butter'])[(k+2*j)%6]
        s.lattice(rows,pigment,True)
        pupil=r*(.52 if owl else .56)
        s.ellipsoid((x,-.421,z+.006),(pupil,.013,pupil*1.10),'pupil',bone,32,14)
        for dx,dz,rad in [(-.29,.34,.127),(.225,-.26,.043)]:
            s.ellipsoid((x+dx*r,-.435,z+dz*r),(r*rad,.003,r*rad),'glint',bone,12,8)
        lid='Lid.'+suffix
        # Hinged lid retracts behind the brow in the open state.
        s.ellipsoid((x,-.437,z),(1.08*r,.011,r*1.1),'cinnamon' if owl else 'white',lid,28,14)
        s.cord([(x+r*cos(j*pi/20),-.445,z-.91*r*sin(j*pi/20)) for j in range(21)],.004,'coffee',lid,6)
        s.cord([(x+.98*r*cos(j*pi/19),-.397,z-.98*r*sin(j*pi/19)) for j in range(20)],.0055,'black','Head',5)
        brow='Brow.'+suffix
        # Raked brows break the sphere contour at each temple.
        a=(side*.028,-.413,1.481)
        b=(side*.298,-.362,1.612 if owl else 1.58)
        mid=(side*.123,-.446,1.541 if owl else 1.538)
        pts=path([a,mid,b],17)
        s.cord(pts,[.006+.018*sin(i*pi/17)**.65 for i in range(18)],'bark' if owl else 'cream',brow,11,.66)
        s.cord([v+V((0,-.012,-.007)) for v in pts],[.003+.007*sin(i*pi/17) for i in range(18)],'black',brow,7)
        for j in range(12):
            u=j/12.
            a=(side*(.046+.15*u),-.392,1.505+.062*u)
            b=(side*(.164+.177*u),-.381+.159*u,1.628+.071*u+.02*sin(u*17))
            s.plume(a,b,.026,['nutmeg','bark','wheat','walnut'][j%4] if owl else ['white','cream','chalk'][j%3],brow,
                    normal=(side*.32,-1,.25),curve=.021,fine=True)
        # Cream lower eye border.
        pts=[(x+r*1.08*cos(j*pi/19),-.381,z-r*1.10*sin(j*pi/19)-.007) for j in range(20)]
        s.cord(pts,.007,'almond' if owl else 'white','Head',6)
    s.base='Head'
    if owl:
        s.loft([(0,-.429,1.338,.009,.010),(0,-.407,1.389,.047,.049),(0,-.364,1.418,.061,.052)],'coffee','Bill',sides=18)
        s.loft([(0,-.469,1.330,.002,.004),(0,-.449,1.363,.017,.025),
                (0,-.427,1.401,.041,.047),(0,-.397,1.445,.061,.069),
                (0,-.371,1.475,.058,.061),(0,-.35,1.491,.026,.023)],'bill',sides=22)
        s.cord([(0,-.429,1.478),(0,-.466,1.447),(0,-.476,1.413),(0,-.475,1.366),(0,-.473,1.33)],[.005,.010,.010,.006,.001],'obsidian',sides=8)
    else:
        s.loft([(0,-.555,1.282,.002,.004),(0,-.532,1.331,.025,.040),
                (0,-.491,1.368,.082,.088),(0,-.449,1.406,.112,.101),
                (0,-.401,1.449,.105,.103),(0,-.384,1.477,.062,.074),(0,-.337,1.525,.042,.055)],'honey',sides=28)
        s.loft([(0,-.435,1.319,.035,.035),(0,-.425,1.343,.080,.091),(0,-.394,1.382,.117,.108)],'amber','Bill',sides=22)
        for side in [-1,1]:
            s.cord(path([(side*.128,-.344,1.388),(side*.088,-.432,1.35),(side*.005,-.526,1.338)],11),.005,'coffee','Bill',sides=7)
            s.ellipsoid((side*.060,-.493,1.445),(.014,.007,.009),'rind','Head',14,8)
        s.cord([(0,-.426,1.5),(0,-.473,1.472),(0,-.522,1.431),(0,-.563,1.37)],
                [.005,.011,.009,.003],'butter',sides=7)

def animate(arm,owl):
    scene=bpy.context.scene
    scene.render.fps=24
    scene.frame_start=0
    scene.frame_end=192
    keys=sorted(set([*range(0,193,4),*range(23,31),*range(94,102),*range(152,160)]))
    for frame in keys:
        a=frame/192*TAU
        t=min(1,max(0,(frame-36)/88))
        attending=sin(pi*t)**2
        reply=sin(a*2)*.5+.5
        for bone in arm.pose.bones:
            bone.rotation_mode='QUATERNION'
            name=bone.name
            right=1 if name.endswith('.R') else -1
            local=bone.bone.matrix_local.to_quaternion()
            rot=Q()
            if name=='Head':
                rot=Q(Z,(.094 if owl else .57)+.046*sin(a)+.081*attending)@Q(Y,(.137 if owl else .012)+.034*sin(2*a)-.071*attending)@Q(X,.012*sin(a*4)+(.025 if owl else -.04))
            elif name=='Neck': rot=Q(X,.019*sin(2*a))
            elif name=='Torso': rot=Q(X,.009*sin(2*a))@Q(Z,.032+.018*attending)
            elif name=='Wing.R': rot=Q(X,-.027*attending)@Q(Y,.044-.077*attending if owl else .025*reply)
            elif name=='Wrist.R': rot=Q(Y,-.069*attending)@Q(X,.032*sin(3*a))
            elif name=='WingTip.R':
                rot=Q(Y,.477-.141*attending+.026*sin(a*2) if owl else -.105*attending)@Q(X,-.075*attending)
            elif name=='WingTip.L': rot=Q(X,.012*sin(2*a))
            elif name.startswith('Brow.'):
                rot=Q(Y,right*(-.036*reply+.063*attending))
            elif name.startswith('Eye.'):
                # Move the focal point toward the card, then back to the viewer.
                rot=Q(Z,-.035+.115*attending+.016*sin(3*a))
            elif name=='Bill': rot=Q(X,.041*attending)
            elif name.startswith('Lid.'):
                eye=max(max(0,1-abs(frame-c)/2.8) for c in (26,97,155))
                eye=eye*eye*(3-2*eye)
                bone.scale=(.04+.96*eye,.015+.985*eye,.06+.94*eye)
                bone.keyframe_insert(data_path='scale',frame=frame)
            if name not in ('Root','Hip.L','Hip.R','Foot.L','Foot.R'):
                bone.rotation_quaternion=local.inverted()@rot@local
                bone.keyframe_insert(data_path='rotation_quaternion',frame=frame)
    scene.frame_set(0)


def inspect(glb):
    data=glb.read_bytes()
    assert data[:4]==b'glTF'
    doc=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
    clips=doc['animations']
    count=sum(doc['accessors'][p['indices']]['count']//3 for mesh in doc['meshes'] for p in mesh['primitives'])
    duration=max(doc['accessors'][t['input']]['max'][0] for t in clips[0]['samplers'])
    assert len(clips)==1 and clips[0]['name']=='Take' and abs(duration-8.0)<.00001
    return dict(bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),joints=len(doc['skins'][0]['joints']),
        triangles=count,seconds=duration,materials=len(doc['materials']),meshes=len(doc['meshes']))


def main():
    result={}
    for animal in ['owl','eagle']:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        s=Silversmith(animal)
        owl=animal=='owl'
        stock(s);skeleton(s,owl)
        tailoring(s,owl);wings(s,owl);mantle(s,owl);eyes(s,owl)
        model,rig=s.realize()
        animate(rig,owl)
        bpy.ops.object.select_all(action='DESELECT')
        rig.select_set(True)
        model.select_set(True)
        bpy.context.view_layer.objects.active=rig
        glb=TARGET/(animal+'.glb')
        bpy.ops.wm.save_as_mainfile(filepath=str(WORK/(animal+'.blend')))
        bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=True,export_animations=True,
             export_animation_mode='SCENE',export_frame_range=True,export_force_sampling=True,export_yup=True,
             export_apply=False,export_materials='EXPORT',export_image_format='AUTO',export_cameras=False,export_lights=False)
        result[animal]=inspect(glb)
        print('RAPTOR',animal,result[animal])
    out=WORK if 'proof' in ARGS else Path(__file__).resolve().parent
    (out/'build-evidence.json').write_text(json.dumps(result,indent=2)+'\n')

if __name__=='__main__': main()
