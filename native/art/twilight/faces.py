"""Original canine and bat faces for the Atelier rig, with painted UVs."""
import math
import runpy
import bpy
from math import cos,sin,pi,tau,exp
from mathutils import Vector
from pathlib import Path


def surface(name,color,rough=.68,metallic=0.,**kw):
    return material(name,(*color[:3],1.),rough,metallic)


def sphere(name,loc,scale,pigment,rig,bone,seg=24,rings=16):
    return ball(name,loc,scale,pigment,bone,seg,rings)


def wire(name,lines,radius,pigment,rig,bone,**kwargs):
    for points in lines:
        stroke(name,points,radius,pigment,bone)


def body(name,vertices,faces,pigment,rig,bone):
    obj=ring_mesh(name,vertices,faces,pigment,bone)
    data=obj.data
    if len(data.uv_layers)==0:
        layer=data.uv_layers.new(name="UVMap")
        for i,loop in enumerate(data.loops):
            p=data.vertices[loop.vertex_index].co
            layer.data[i].uv=(p.x+.5,p.z-1.)
    return obj


lib=runpy.run_path(str(Path(__file__).resolve().parents[1]/"felines"/"portrait.py"),
    init_globals={"mat":surface,"mesh_obj":body,"uv":sphere,"curve_mesh":wire})
pt=lib["pt"]
bezier=lib["bezier"]
taper=lib["taper"]


def pinna(name,s,m):
    bat=name=="Bat"
    fox=name=="Fox"
    bone="ear.L" if s<0 else "ear.R"
    width=.149 if bat else .120
    height=.204 if bat else .166
    base=.302 if bat else .242 if fox else .245
    tilt=.112 if bat else .083
    n=56
    def point(r,a):
        t=sin(a)
        wid=width*(.94-.41*t)
        x=s*(base+wid*r*cos(a)+r*t*tilt)
        z=(1.697 if bat else 1.721)+t*r*height
        y=-.034-(.099 if bat else .121)*(r**1.64)+.007*cos(a)+.012*r*t
        return (x,y,z)
    for level,(lo,hi,dye) in enumerate([(.041,.62,"deep"),(.62,.79,"blush"),(.79,.969,"warm"),(.969,1.,"shadow"),(1.,1.04,"back")]):
        verts=[]
        faces=[]
        for j in range(6):
            r=lo+(hi-lo)*j/5
            for i in range(n):
                a=i*tau/n
                p=Vector(point(r,a))
                if level==4:
                    p.y+=.124*(j/5)**1.55
                    p.z-=.03*max(0.,sin(a))*j/5
                verts.append(tuple(p))
                if j:
                    v=j*n+i;w=j*n+(i+1)%n
                    face=(v-n,v,w,w-n)
                    faces.append(face if s>0 else face[::-1])
        if level in (0,4):
            start=0 if level==0 else 5*n
            centre=len(verts)
            verts.append((s*base,-.035 if not level else .06,1.7))
            for i in range(n):
                f=(centre,start+i,start+(i+1)%n)
                faces.append(f if (s<0)==(level==4) else f[::-1])
        body(name+" cupped ear "+dye,verts,faces,m[dye],None,bone)
    if bat:
        for j in range(4):
            curve=[]
            for k in range(18):
                a=.05+.99*j/4-3.10*k/17
                r=.22+j*.152
                curve.append(Vector(point(r,a))+Vector((0,-.005,0)))
            taper("Bat fine ear fold",curve,.005,m["blush"],None,6,.55,bone)
    else:
        for j in range(11):
            a=2.55+.118*j
            p=Vector(point(.79,a))
            pts=bezier([p,p+Vector((s*.034,-.017,.019)),p+Vector((s*.049,-.038,.030)),
                        p+Vector((s*(.049+.017*cos(j)),-.052,.044-.004*j))],8)
            taper(name+" winter ear down",pts,.009,m["white" if j%3 else "warm"],None,6,.89,bone)


def muzzle(name,m):
    fw={"Wolf":.057,"Fox":.043,"Bat":.046}[name]
    height=1.365 if name!="Bat" else 1.375
    sign=1 if name=="Bat" else -1
    def shape(a,b):
        q=max(0.,1.-a*a-b*b)
        width=fw*(1.+b*.21)
        z=height+(.037 if name!="Fox" else .030)*b+.008*a*a
        return pt(width*a,z,name,.001+.027*q**.66)
    verts=[shape(0,0)]
    faces=[]
    n=44
    for j in range(1,11):
        for i in range(n):
            v=1+(j-1)*n+i;w=1+(j-1)*n+(i+1)%n
            verts.append(shape(j/10*cos(i*tau/n),j/10*sin(i*tau/n)))
            faces.append((0,v,w) if j==1 else (v-n,v,w,w-n))
    body(name+" rounded nose",verts,faces,m["nose"],None,"head")
    for s in [-1,1]:
        nostril=[]
        for j in range(14):
            a=j/13
            nostril.append(Vector(shape(s*(.32+.52*a),-.20+.21*a+.17*sin(a*pi)))+Vector((0,-.002,0)))
        taper(name+" nostril",nostril,.0075,m["line"],None,8,.8,flare=.41)
        smirk=[]
        for j in range(28):
            t=j/27
            x=s*(.112 if name=="Bat" else .164)*t
            z=1.276-.011*sin(t*pi)+(.053 if s==1 else .044)*t*t
            if name=="Bat": z+=.026
            smirk.append(pt(x,z,name,.0035))
        taper(name+" smile",smirk,.0052,m["line"],None,7,.96,flare=.95)
        if name=="Bat":
            top=Vector(smirk[18])+Vector((0.,-.005,.005))
            fang=[top,top+Vector((.001*s,-.001,-.009)),top+Vector((-.007*s,.0,-.027))]
            taper("Bat ivory tooth",fang,.008,m["ivory"],None,9,.69,flare=.9)
        else:
            for i in range(5):
                x=s*(.067+.011*(i%3))
                z=1.327-.013*(i//3)+.004*(i%3)
                sphere(name+" follicle",pt(x,z,name,.001),(.0028,.002,.0028),m["shadow"],None,"head",8,6)
    lip=1.302 if name=="Bat" else 1.276
    wire("Nose crease",[[pt(0,lip+(height-.026-lip)*j/16,name,.003) for j in range(17)]],
        .0026,m["line"],None,"head")


def fringes(name,s,m):
    bat=name=="Bat"
    for j in range(15):
        t=j/14
        length=(.094 if bat else (.102 if name=="Fox" else .162))*(1-.29*t)+.012*sin(j*3.76)
        root_x=.219+.025*sin(t*pi)
        root_z=1.530-.242*t+.016*sin(5*j)
        start=Vector((s*root_x,-.097-.013*cos(5.65*j),root_z))
        tip=Vector((s*length,-.104+.039*sin(j*1.93),.045-.154*t+.037*cos(4.*j)))
        path=bezier([start,start+Vector((s*.028,-.064,.038*sin(j*5.22))),start+tip*.55+Vector((s*.054,-.085,-.032+.026*cos(j*5.23))),start+tip],12)
        tone=m["face" if j<5 else "white"]
        if j%4==0 and j<8: tone=m["warm"]
        if bat: tone=m["face" if j%2==0 else "back"]
        taper(name+" soft lateral ruff",path,.023 if bat else (.027 if name=="Fox" else .030),tone,None,7,.92,flare=.46)
        taper(name+" cheek highlights",[p+Vector((0,-.022,.004*sin(i/4))) for i,p in enumerate(path)],
              .008,m["warm" if bat or j<3 else "white"],None,5,.69,flare=.65)
    for j in range(15):
        t=j/14
        z=1.35-.225*t
        p=Vector((s*(.102+.058*cos(t*pi)),.02-.186*t,z))
        end=p+Vector((s*(.19-.14*t),-.063,.018-.13*t))
        path=bezier([p,p+Vector((s*.11,-.046,-.045)),end+Vector((s*.01,-.042,-.032)),end],10)
        taper(name+" throat layers",path,.036,m["warm" if bat else ("white" if j%3 else "throat")],None,6,1.,flare=.56)


def crown(name,s,m):
    if name!="Fox":
        for j in range(17):
            t=j/16
            length=.096 if name=="Wolf" else .083
            x=s*.21*t
            z=1.725+.044*cos(t*pi*.57)
            base=Vector((x,-.074+.036*t,z))
            tip=Vector((s*(.071+.037*t)+.043,-.063,(1.-t)*length+.025*sin(j*3.453)))
            pts=bezier([base,base+Vector((-.009,-.047,.031)),base+tip*.66+Vector((0.,-.011,.024)),base+tip],9)
            taper(name+" crown",pts,.026,m["face" if j%3 else "back"],None,7,1.12)
        return
    for i in range(5):
        drift=i*.033
        a=(s*(.011+i*.006),-.242+drift*.7,1.653+drift*.45)
        b=(s*(.085+.018*i),-.276-drift*.12,1.817+drift*.61+.051*cos(i*2.3))
        c=(s*(.197+.026*i),-.20+drift*.29,1.646+.010*i+.035*sin(i*1.5))
        d=(s*(.400-.012*i),-.153+drift,1.497+.022*i)
        path=bezier([a,b,c,d],23)
        taper("Fox swept curl",path,.054,m["amber" if i%2 else "copper"],None,10,.88,flare=.57)
        taper("Fox smooth glint",[p+Vector((0.,-.039*sin(j*pi/23),.008)) for j,p in enumerate(path)],
              .0042,m["amber"],None,6,.84,flare=.42)
    for j in range(7):
        q=j/6
        root=Vector((s*(.18+.10*q),.095-.255*q,1.708-.132*q))
        p=bezier([root,root+Vector((s*(.335+.080*cos(j*2.35)),-.088,-.195)),root+Vector((s*(-.022+.053*sin(1.93*j)),-.114,-.25)),
            root+Vector((s*(.106+.057*cos(q*pi)),-.08,-.414))],18)
        q2=bezier([p[-1],p[-1]+Vector((s*(.132+.095*sin(j)),-.068,-.099)),p[-1]+Vector((s*(-.095+.069*cos(j)),-.17,-.165)),p[-1]+Vector((s*.066,-.171,-.323+.158*q))],15)
        path=p[:-1]+q2
        taper("Fox flowing cascades",path,.055,m["copper" if j%3 else "chestnut"],None,8,1.2,flare=.61)
        taper("Fox lit cascade",[p+Vector((-.018*s,-.043*sin(i*pi/(len(path)-1)),0.)) for i,p in enumerate(path)],
              .009,m["amber"],None,5,.85,flare=.52)


def build(name,cfg):
    source=lib["PROFILE"]
    if name=="Bat":
        source[:,1]*=.937
        source[:,2]*=.926
    if name=="Fox":
        source[:5,1]*=.94
        source[5:8,1]*=.98
    if name=="Wolf":
        source[2:5,1]*=1.02
    tint={
        "Wolf":{"face":"776F6B","warm":"BCB0A0","shadow":"312929","back":"4B4242","white":"E6DACA",
                "deep":"594240","blush":"B69B89","nose":"30262C","throat":"978B83"},
        "Bat":{"face":"372537","warm":"5D3B43","shadow":"1C1021","back":"27152A","white":"6D4140",
               "deep":"793E50","blush":"994E5F","nose":"98515A","throat":"512E38"},
        "Fox":{"face":"CD4B18","warm":"FB8E36","shadow":"5F1913","back":"992111","white":"FFE0BA",
               "deep":"803635","blush":"F88D62","nose":"43242A","throat":"D3976B",
               "copper":"8A2D1A","chestnut":"5F1D17","amber":"B54A1E"}
    }[name]
    tint.update({"line":"22121C","ivory":"F8E4D8"})
    m={key:surface(name+(" nose" if key=="nose" else " lash" if key=="line" else " "+key+" fur"),lib["colour"](t).tolist(),
                .32 if key=="nose" else .77) for key,t in tint.items()}
    m["lens"]=lib["paint_mat"](name+" painted cornea",lib["eye_tint"](name),.19)
    lib["cranium"](name,None)
    muzzle(name,m)
    for side in [-1,1]:
        lib["eye"](name,side,None,m)
        pinna(name,side,m)
        fringes(name,side,m)
        crown(name,side,m)


def tailored(name,cfg):
    """Continuous cloth over the rib cage, with a concealed rolled edge."""
    dye=cfg["jacket"]
    wool=surface(name+" satin lapel cloth",tuple(min(1.,x*1.21+.012) for x in dye[:3]),.62)
    shirt=surface(name+" pressed shirt cloth",cfg["shirt"],.68)
    seam=surface(name+" edge piping",tuple(min(1.,x*1.17+.045) for x in dye[:3]),.65)
    bronze=surface(name+" brooch gold",cfg["trim"],.28,.64)
    neck=surface(name+" throat fur",cfg["light"],.74)
    points=[]
    for s in (-1,1):
        # From the upper shoulder around the rolled notch to the hip.
        def pattern(u,v,white=False):
            if white:
                z=.724+.322*v+.006*sin(pi*u)
                x=s*(.018+.137*v)*u
            else:
                z=.685+.374*v+.017*u*sin(pi*v)+.012*u
                x=s*(.01+.106*v+.035*v*v+u*(.083+.050*sin(pi*v)))
                x-=s*.039*max(0.,1.-abs(v-.708)*18.)*u*u
            deep=.283-.118*(x/.341)**2-.058*((z-.760)/.300)**2
            if white: deep+=.005*sin(10.0*u+.48*v)
            else: deep+=.015+.028*sin(pi*u)+.009*sin(6.9*v-1.4*u)
            return (x,-deep,z)
        for white in (True,False):
            vertices=[];faces=[];n=11
            for j in range(25):
                for i in range(n):
                    vertices.append(pattern(i/(n-1),j/24,white))
                    if i*j:
                        k=j*n+i
                        f=(k-n-1,k-n,k,k-1)
                        faces.append(f if s>0 else f[::-1])
            body(name+" tailored lapel" if not white else name+" pressed shirt",vertices,faces,
                 shirt if white else wool,None,"spine")
        for u in (.025,.975):
            wire("Narrow rolled seam",[[pattern(u,v/32) for v in range(33)]],.0024,seam,None,"spine")
        p=Vector(pattern(.53,.68))
        if s==-1:
            for j in range(6):
                t=tau*j/6
                sphere(name+" brooch",(p.x+.011*cos(t),p.y-.004,p.z+.012*sin(t)),
                       (.004,.004,.007),bronze,None,"spine",10,6)
            sphere(name+" brooch centre",p+Vector((0,-.006,0)),(.008,.007,.008),bronze,None,"spine",12,8)
        for i in range(12):
            t=i/11
            x=s*(.144-.133*t)
            p=Vector((x,-.105,1.168))
            off=Vector((s*.026*(1.-t),-.127,-.137-.049*t))
            path=bezier([p,p+Vector((s*.037,-.108,-.050)),p+off*.91,p+off],8)
            taper(name+" collar fur",path,.033,neck,None,7,.85,"neck",.68)
    for z in [.814,.882,.950]:
        sphere(name+" tiny button",(0,-.288+.052*((z-.76)/.3)**2,z),(.009,.006,.009),bronze,None,"spine",12,7)


def fly(name):
    """Softly tented, scalloped wing membranes share the authored wing joints."""
    wine=surface(name+" translucent wine membrane",(.127,.038,.160),.68)
    mulberry=surface(name+" plum wing membrane",(.182,.063,.209),.61)
    rib=surface(name+" dark wing finger",(.062,.012,.048),.49)
    for side in [-1,1]:
        bone="wing.L" if side<0 else "wing.R"
        origin=Vector((side*.474,.209,1.366))
        tips=[Vector((side*x,y,z)) for x,y,z in [
            (.18,.135,1.147),(.288,.181,.920),(.419,.192,.876),(.560,.093,.851),(.738,.033,.906)]]
        for j in range(4):
            def point(t,u):
                t=.058+.942*t
                destination=tips[j].lerp(tips[j+1],u)
                out=origin.lerp(destination,t)
                out.y+=.068*sin(t*pi)-.032*sin(pi*u)*t
                out.x+=side*.023*t*sin(pi*t)
                out.z+=.079*sin(pi*u)*t*t
                return tuple(out)
            verts=[];faces=[]
            for r in range(16):
                for c in range(12):
                    verts.append(point(r/15,c/11))
                    if r*c:
                        k=12*r+c
                        f=(k-13,k-1,k,k-12)
                        faces.append(f if side>0 else f[::-1])
            body("Fan membrane",verts,faces,mulberry if j%2 else wine,None,bone)
            wire("Wing edge",[[point(1.,c/25) for c in range(26)]],.004,rib,None,bone)
            for u in ([0.,1.] if j==3 else [0.]):
                taper("Wing finger",[tuple(origin)]+[point(k/18,u) for k in range(19)],.014,rib,None,7,1.,bone,.88)
        wire("Wing radius",[bezier([(side*.18,.13,1.05),(side*.245,.18,1.20),(side*.40,.196,1.356),origin])],.023,rib,None,bone)


def hands(name,cfg,arms):
    """Planted left palm and a right hand articulated for a particular device."""
    fur=surface(name+" forepaw fur",cfg["fur"],.80)
    pale=surface(name+" forepaw highlights",cfg["light"],.73)
    wristband=surface(name+" turned cuff",cfg["shirt"],.57)
    cloth=surface(name+" sleeve wool",cfg["jacket"],.66)
    brass=surface(name+" watch rim",cfg["trim"],.22,.66)
    for sign,(root,knee,heel,tip) in zip([-1,1],arms):
        s="L" if sign<0 else "R"
        b="hand."+s
        u="shoulder."+s
        f="forearm."+s
        joint=Vector(knee)
        ankle=Vector(heel)
        axis=(ankle-joint).normalized()
        sphere("Sleeve head",root,(.117,.132,.119),cloth,None,u,20,14)
        line=[Vector(root).lerp(joint,i/12)+Vector((sign*.031,.0,-.031))*sin(i*pi/12) for i in range(13)]
        taper("Jacket shoulder",line,.129,cloth,None,14,.96,u,.92)
        sphere("Folded elbow",knee,(.101,.108,.098),cloth,None,f,20,14)
        begin=joint-axis*.046
        end=ankle-axis*.021
        # Tailored sleeve with a fabric roll and shirt cuff.
        n=24
        ref=axis.cross(Vector((0.,0.,1.)))
        if ref.length<.18: ref=axis.cross(Vector((.0,1.,0.)))
        ref.normalize()
        vertical=axis.cross(ref).normalized()
        for rings,dye in [([(0,.090),(.15,.104),(.35,.093),(.395,.097),(.42,.096),(.49,.102),(.62,.094),(.84,.092),(.96,.094),(1.,.092)],cloth),
                          ([(.97,.08),(1.04,.078),(1.08,.074)],wristband)]:
            verts=[];faces=[]
            for i,(t,r) in enumerate(rings):
                for k in range(n):
                    a=tau*k/n
                    p=begin.lerp(end,t)+(ref*cos(a)+vertical*sin(a))*r
                    verts.append(tuple(p))
                    if i:
                        v=i*n+k
                        vn=i*n+(k+1)%n
                        faces.append((v-n,vn-n,vn,v))
            body("Cut sleeve",verts,faces,dye,None,f)
        for index in range(2):
            p=begin.lerp(end,.78+.112*index)+ref*sign*.088
            sphere("Coat sleeve button",p,(.010,.010,.007),brass,None,f,10,7)
        if sign==-1:
            centre=Vector((-.279,-.466,.841))
            sphere("Relaxed palm",centre,(.111,.114,.061),fur,None,b,28,18)
            for i in range(4):
                x=centre.x+(i-1.5)*.045
                y=-.548+.008*abs(i-1.5)
                sphere("Resting digit",(x,y,.820),(.028,.067,.039),fur,None,b,16,12)
            sphere("Thumb",(-.194,-.487,.828),(.044,.058,.039),fur,None,b,16,12)
        elif name=="Wolf":
            # The palm faces up beneath the left handle. Keep all fingertips
            # below the display plane, including through the wrist gesture.
            sphere("Silver palm",(.388,-.485,.843),(.126,.103,.045),pale,None,b,24,14)
            for i in range(4):
                d=.391+.039*i
                sphere("Silver digit",(d,-.541+.02*i,.877),(.040,.052,.019),pale,None,b,16,12)
            sphere("Left thumb",(.305,-.445,.896),(.034,.066,.047),fur,None,b,16,10)
        elif name=="Fox":
            sphere("Russet palm",(.694,-.458,1.149),(.094,.076,.103),fur,None,b,24,18)
            for i in range(4):
                z=1.093+i*.036
                pts=bezier([(.685,-.478,z),(.747,-.518,z-.014),(.760,-.568,z+.017),(.794,-.576,z+.007)],12)
                taper("Phone grip",pts,.023,fur,None,8,.84,b,.82)
                sphere("Finger pad",tuple(pts[-2]),(.013,.015,.015),fur,None,b,12,8)
        else:
            sphere("Supporting hand",heel,(.075,.071,.082),fur,None,b,24,16)
            for i in range(4):
                px=.310+.021*i
                pts=bezier([(px,-.245,1.149),(px,-.305,1.238),(px-.009,-.303,1.272-.008*i),
                            (px-.078,-.301,1.274-.011*i)],12)
                taper("Bent finger",pts,.022,fur,None,7,.95,b,.97)
                sphere("Fingertip",tuple(pts[-2]),(.018,.017,.017),fur,None,b,12,8)
