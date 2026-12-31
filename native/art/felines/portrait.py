"""Sculpted, UV-painted feline heads and swept, ridged mane locks.
Executed by build.py within Blender. Coordinates are absolute in the bind pose.
"""
from __future__ import annotations

import math
import random
from math import sin, cos, sqrt, pi, exp, tau
import bpy
import numpy as np
from mathutils import Vector

# Height above floor, half breadth, neutral front and rear profiles.
PROFILE = np.array([
    (1.132,.018,.187,.065), (1.148,.075,.232,.103),
    (1.189,.147,.262,.135), (1.246,.215,.277,.178),
    (1.325,.283,.283,.215), (1.413,.328,.278,.255),
    (1.510,.309,.269,.278), (1.596,.300,.266,.265),
    (1.672,.274,.227,.235), (1.735,.217,.177,.191),
    (1.778,.138,.106,.126), (1.799,.073,.041,.077),
    (1.806,.012,-.005,.032)
])
ZMIN, ZMAX = PROFILE[0,0], PROFILE[-1,0]
EYE = .126
HEIGHT = 1.495
SLOPE = .16


def profile(z, key):
    levels = PROFILE[:,0]
    i = np.clip(np.searchsorted(levels,z)-1,0,len(levels)-2)
    a,b = levels[i],levels[i+1]
    t = (z-a)/(b-a)
    p = PROFILE[:,key]
    tangent = np.gradient(p,levels)
    return ((1.-t)**2 * ((1+2*t)*p[i]+(b-a)*t*tangent[i]) +
            t*t*((3-2*t)*p[i+1]+(b-a)*(t-1)*tangent[i+1]))


def depth(x, z, species, c=None):
    """Continuous, broad malar ridge, bridge, eye socket and muzzle in one skin."""
    if c is None:
        c = np.sqrt(np.maximum(.001, 1-(x/profile(z,1))**2))
    front, back = profile(z,2),profile(z,3)
    neutral = (front-back)*.5+(front+back)*.5*c
    d = np.abs(x)
    orbit = z-HEIGHT-(d-EYE)*SLOPE
    relief = (.029*np.exp(-((d-.202)/.105)**2-((z-1.404)/.092)**2)
        + .035*np.exp(-((d-.124)/.097)**2-((orbit-.064)/.040)**2)
        - .024*np.exp(-((d-.121)/.068)**2-(orbit/.033)**2))
    if species in ("Bear","Panda","Otter"):
        # The maxilla and chin grow together from a continuous cheek volume.
        spread=.152 if species!="Otter" else .130
        gain=.105 if species=="Bear" else (.077 if species=="Panda" else .112)
        relief += (gain*np.exp(-(x/spread)**2-((z-1.370)/.119)**2)
                   + .037*np.exp(-((d-.088)/.077)**2-((z-1.340)/.082)**2)
                   + .026*np.exp(-(x/.175)**2-((z-1.251)/.10)**2))
        return neutral+relief*np.clip(c*1.45,0.,1.)
    if species in ("Wolf","Fox","Bat"):
        amount,bridge,tip={
            "Wolf":(.154,.099,.078), "Fox":(.139,.094,.066), "Bat":(.060,.068,.049)
        }[species]
        relief += (amount*np.exp(-(x/bridge)**2-((z-1.374)/.108)**2)
                   + tip*np.exp(-(x/.126)**2-((z-1.306)/.082)**2)
                   + .029*np.exp(-((d-.063)/.075)**2-((z-1.334)/.060)**2))
        return neutral+relief*np.clip(c*1.45,0.,1.)
    strength = .78 if species=="Cat" else 1.0
    relief += strength * (.075*np.exp(-(d/.077)**2-((z-1.408)/.120)**2)
        + .094*np.exp(-((d-.071)/.087)**2-((z-1.322)/.073)**2)
        + .041*np.exp(-(d/.128)**2-((z-1.252)/.082)**2)
        + .008*np.exp(-((d-.012)/.020)**2-((z-1.362)/.019)**2))
    return neutral+relief*np.clip(c*1.45,0.,1.)


def pt(x,z,species,offset=0.):
    return (x,-float(depth(x,z,species))-offset,z)


def colour(hex_):
    return np.array([int(hex_[i:i+2],16)/255 for i in (0,2,4)],dtype=np.float32)**2.2


def mix(image, value, opacity):
    return image+(value-image)*np.clip(opacity,0.,1.)[...,None]


def bell(x,z,cx,cz,wx,wz):
    return np.exp(-((x-cx)/wx)**2-((z-cz)/wz)**2)


def paint(species):
    """Parametric UV coat. No photographs or reference planes."""
    w,h = 1536,768
    rng = np.random.default_rng(719+len(species))
    az = (np.arange(w,dtype=np.float32)+.5)/w*tau-pi
    z = ZMIN+(ZMAX-ZMIN)*(np.arange(h,dtype=np.float32)[:,None]+.5)/h
    u = np.sin(az)*profile(z,1)
    x = np.abs(u)
    fore = np.clip(np.cos(az)*2.4,0.,1.)
    phase = u*3680 - 44*np.sin(9*z+7*u)-11*np.cos(27*u-35*z)
    grain = .038*np.sin(phase)+.026*np.sin(phase*.674+np.sin(u*251+z*86))
    grain += rng.normal(0.,.042,size=u.shape)
    jitter = (.0008*np.sin(phase*.64)+.0014*np.sin(phase*.27+104*z)+
              .0012*np.sin(phase*.12-21*z)+rng.normal(0.,.0008,size=u.shape))
    x = x+jitter
    z = z+.90*jitter
    warm, shade, blaze, tip, ink = {
        "Lion": ("CE7932","86441E","FAB55B","FFDB9B","4B2116"),
        "Tiger":("D96718","A74111","FF9737","FFF2D3","21131A"),
        "Cat":("887973","4D4849","B0A49B","F8E5CE","352C32"),
        "Leopard":("D68939","925020","F9BF64","FFE4B6","211418"),
        "Wolf":("77737A","383545","C6BCAC","F0E4CE","281B21"),
        "Fox":("D95119","981E0A","FB7822","FFE9CC","32110F"),
        "Bat":("54384E","28172D","88565B","975A63","211021"),
        "Bear":("A45E32","633314","E0965B","EDB876","402315"),
        "Panda":("EEE5D3","C7B6A6","F9F8F4","FFF4E8","100E17"),
        "Otter":("7D4221","432214","A56032","F5D1A7","46201A")
    }[species]
    base = colour(warm)+np.zeros((h,w,3),dtype=np.float32)
    base = mix(base,colour(shade),.57*np.clip(x/.25,0.,1.)+.45*bell(x,z,.08,1.75,.20,.11))
    base = mix(base,colour(blaze),fore*(.92*bell(x,z,0,1.484,.098,.179)
        +.53*bell(x,z,.167,1.565,.081,.072)+.56*bell(x,z,.181,1.382,.081,.084)))
    def oval(cx,cz,wx,wz,taper=5.):
        return np.clip((1-((x-cx)/wx)**2-((z-cz)/wz)**2)*taper+.5,0.,1.)
    jaw = np.clip((1.-(x/.171)**2-((z-1.226)/.158)**2)*3.8,0.,1.)
    cream = np.maximum(oval(.073,1.313,.096,.088,3.4),jaw)
    if species!="Lion":
        cream=np.maximum(cream,oval(.197,1.305,.146,.080,1.55))
        cream=np.maximum(cream,oval(.154,1.55,.101,.042,1.3))
        cream=np.maximum(cream,.84*oval(.169,1.451,.094,.051,1.2))
    if species=="Cat":
        cream=np.maximum(cream,.94*oval(0.,1.397,.050,.124,1.8))
    if species in ("Wolf","Fox"):
        # A V of winter white flows from the muzzle out to the sideburns.
        boundary=1.375+.068*np.sin((x-.002)*4.5)+.010*np.cos(x*30)
        cream=np.clip((boundary-z)/.012+.5,0.,1.)
        cream=np.maximum(cream,.38*oval(.178,1.445,.125,.049,2.5))
        if species=="Wolf":
            hood=np.clip((.048+.32*np.maximum(z-1.51,0.)-x)/.035,0.,1.)
            saddle=bell(x,z,0.,1.635,.089,.180)
            base=mix(base,colour("38343B"),fore*(hood*.37+.29*saddle))
            base=mix(base,colour("E3D8BF"),fore*(.91*oval(.145,1.56,.093,.078,1.32)))
            base=mix(base,colour("373137"),fore*(.71*bell(x,z,.137,1.472,.113,.059)))
            cream*=1.-.87*bell(x,z,0.,1.408,.078,.096)
        else:
            base=mix(base,colour("FF962C"),fore*(.76*bell(x,z,.151,1.570,.105,.055)))
            cream*=1.-.78*bell(x,z,.0,1.416,.068,.1)
    if species=="Bat":
        cream=.4*oval(0.,1.333,.153,.087,1.1)
        base=mix(base,colour("815062"),fore*.56*bell(x,z,.154,1.535,.085,.058))
    if species in ("Wolf","Fox","Bat"):
        cream=np.clip(cream+.067*np.sin(phase*.11)+.023*np.sin(phase*.55),.0,1.)
    if species=="Bear":
        cream=np.clip((1.-(x/.180)**2-((z-1.328)/.163)**2)*5.3,0.,1.)
        base=mix(base,colour("462618"),fore*.39*oval(.132,1.478,.089,.073,2.75))
    elif species=="Panda":
        cream=.58*oval(.0,1.335,.151,.17)
        dx=(x-.158)
        dz=(z-1.462)
        patches=((.87*dx+.49*dz)/.087)**2+((.87*dz-.49*dx)/.132)**2
        patch=np.clip((1.05-patches)*6.7,0.,1.)
        base=mix(base,colour("211D24"),patch*fore)
        cream*=1.-patch
    elif species=="Otter":
        height=1.39+.052*np.exp(-(x/.112)**2)-.064*np.sin(10.*x)+.116*(x/.34)
        cream=np.clip((height-z+jitter)/.028+.40,0.,1.)
        base=mix(base,colour("542A1A"),fore*.63*oval(.133,1.475,.091,.060,1.78))
    base=mix(base,colour(tip),cream*fore)
    dark = np.zeros_like(x)
    def stroke(x0,z0,x1,z1,r,sweep=0.,power=1.):
        dx=x1-x0
        dz=z1-z0
        length=math.hypot(dx,dz)
        t=np.clip(((x-x0)*dx+(z-z0)*dz)/(length*length),.0,1.)
        cx=x0+t*dx-sweep*(dz/length)*np.sin(t*pi)
        cz=z0+t*dz+sweep*(dx/length)*np.sin(t*pi)
        dist=np.hypot(x-cx,z-cz)/(r*(.12+.88*np.sin(pi*np.power(t,.75))**.83))
        return np.clip(4.7*(1.-dist),0.,1.)*power
    if species in ("Tiger","Cat"):
        stripes = [(0,1.787,.012,1.579,.013, .011),(.052,1.767,.071,1.568,.020,-.016),
            (.118,1.76,.127,1.637,.017,.018),(.224,1.702,.120,1.604,.024,-.012),
            (.286,1.638,.213,1.541,.022,-.015),(.316,1.551,.169,1.427,.016,-.013),
            (.321,1.491,.196,1.386,.019,.005),(.315,1.416,.209,1.343,.013,-.010),
            (.262,1.355,.192,1.285,.016,-.010)]
        for line in stripes:
            dark=np.maximum(dark,stroke(*line,.82 if species=="Cat" else 1.))
        if species=="Tiger":
            dark=np.maximum(dark,stroke(.195,1.726,.196,1.65,.016,.007))
            dark=np.maximum(dark,stroke(.296,1.476,.261,1.405,.019,.017))
    if species=="Leopard":
        for cx,cz,rx,rz in [(.051,1.655,.025,.027),(.123,1.691,.043,.031),(.194,1.632,.030,.046),
                (.253,1.585,.032,.024),(.264,1.506,.021,.027),(.268,1.432,.031,.038),
                (.316,1.417,.035,.019),(.233,1.355,.021,.027),(.17,1.365,.010,.015),
                (.213,1.434,.010,.016),(.073,1.597,.013,.012),(.017,1.573,.005,.011),
                (.104,1.616,.010,.015),(.044,1.713,.016,.017),(.24,1.49,.017,.011),
                (.162,1.645,.014,.012),(.024,1.602,.008,.009),(.018,1.687,.009,.010)]:
            hdir=np.arctan2(z-cz,x-cx)
            rad=np.hypot((x-cx)/rx,(z-cz)/rz)+.11*np.sin(4*hdir+cx*23)
            pattern=(1-np.clip((rad-.81)*5.,0.,1.))
            if rx>.02:
                pattern*=np.clip((rad-.26+.13*np.sin(5*hdir))*4.,.28,1.)
                pattern*=np.clip(1.26+np.sin(3*hdir+cz*27),.22,1.)
            dark=np.maximum(dark,pattern)
    aid=.28 if species in ("Wolf","Fox","Bat") else (1.0 if species!="Lion" else .48)
    dark=np.maximum(dark,stroke(.067,1.478,.084,1.407,.007,.008,.8*aid))
    dark=np.maximum(dark,stroke(.161,1.500,.242,1.548,.010,-.01,.95))
    orbit = z-HEIGHT-(x-EYE)*SLOPE
    shade_lid=np.clip((1.-((x-EYE)/.083)**2-(orbit/.046)**2)*2.6,0,1)
    dark=np.maximum(dark,shade_lid*.82)
    base=mix(base,colour(ink),fore*dark)
    base=mix(base,colour(shade),fore*.43*bell(x,z,.0,1.355,.067,.030))
    base *= (1.+grain*1.43)[...,None]
    return np.clip(base,.0001,1.)


def paint_mat(name, pixels, rough=.77):
    size_y, size_x, _ = pixels.shape
    image=bpy.data.images.new(name+" paint",width=size_x,height=size_y,alpha=False)
    image.colorspace_settings.name="sRGB"
    img=np.ones((size_y,size_x,4),np.float32)
    img[:,:,:3]=np.clip(pixels,0.,1.)**(1./2.2)
    image.pixels.foreach_set(img.ravel())
    image.update()
    image.pack()
    m=mat(name,(1.,1.,1.),rough)
    n=m.node_tree
    tex=n.nodes.new("ShaderNodeTexImage")
    tex.image=image
    n.links.new(tex.outputs["Color"],n.nodes.get("Principled BSDF").inputs["Base Color"])
    return m


def shell(name,verts,faces,uvs,material,rig,bone="head"):
    obj=mesh_obj(name,verts,faces,material,rig,bone)
    data=obj.data.uv_layers.active.data
    for li,loop in enumerate(obj.data.loops):
        data[li].uv=uvs[loop.vertex_index]
    return obj


def cranium(species,rig):
    h,w=88,144
    az = np.linspace(-pi,pi,w+1)
    z = np.linspace(ZMIN,ZMAX,h+1)[:,None]
    x = np.sin(az)*profile(z,1)
    y = -depth(x,z,species,np.cos(az))
    verts = np.stack((x,y,z+0*x),axis=-1).reshape(-1,3).tolist()
    faces = []
    uvs = [(i/w,j/h) for j in range(h+1) for i in range(w+1)]
    for j in range(h):
        for i in range(w):
            a=j*(w+1)+i
            faces.append((a,a+1,a+w+2,a+w+1))
    for j,sign in ((0,-1),(h,1)):
        b=len(verts)
        verts.append((0,float((profile(z[j,0],3)-profile(z[j,0],2))*.5),float(z[j,0]+sign*.001)))
        uvs.append((.5,j/h))
        for i in range(w):
            ix=j*(w+1)+i
            f=(ix,ix+1,b)
            faces.append(f if sign>0 else f[::-1])
    coat=paint_mat(species+" brushed facial fur",paint(species))
    shell(species+" sculpted head",verts,faces,uvs,coat,rig)


def eye_tint(species):
    # Separate 20 cm square UV window over each real convex cornea.
    q=(np.arange(384)+.5)/384
    x=(q-.5)*.2
    z=(q[:,None]-.5)*.2
    radius=.042 if species in ("Bear","Panda","Otter") else (.040 if species in ("Fox","Bat","Cat") else .036)
    t=np.arctan2(z,x)
    r=np.hypot(x,z)/radius
    signet={"Cat":"9BC454","Lion":"B46821","Tiger":"E48C2F","Leopard":"B7A43A","Wolf":"D39139","Fox":"70CD61","Bat":"E08650","Bear":"AD632B","Panda":"B98542","Otter":"9E5524"}[species]
    hue=colour(signet)
    ray=(.93+.19*np.cos(71*t+3*r)+.14*np.cos(133*t-7*r)+.1*np.cos(41*t+19*r))
    limbus=np.clip((.98-r)*7.,.055,1.)
    glint=1.25-.58*np.clip(z/radius,-1.,1.)
    iris=hue*(ray*glint*limbus)[...,None]
    sclera=colour("F1D197" if species!="Cat" else "E8E6C6")*np.clip(1.0-z[...,None]*8.,.64,1.06)
    base=mix(sclera,iris,(1.02-r)*55.)
    width=.0095 if species=="Cat" else .0225 if species in ("Wolf","Fox","Bat","Bear","Otter","Panda") else .018
    pupil=np.hypot(x/width,z/.024)
    base=mix(base,colour("160F18"),(1.-pupil)*12.)
    base=mix(base,colour("FFFCEF"),(1.-np.hypot(x+.010,z-.012)/.0063)*6.)
    base=mix(base,colour("FFF4CF"),(1.-np.hypot(x-.016,z+.009)/.0025)*3.)
    return np.clip(base,0,1)


def eye(species,side,rig,materials):
    def lens(dx,dz):
        x=side*(EYE+.074*dx)
        z=HEIGHT+SLOPE*dx*.074+dz*(.041 if dz>0 else .034)*(1.-.25*dx*dx)
        edge=depth(x,z,species)+.005
        dome=.296-(abs(x)-EYE)*.52+.007*dz
        t=max(0.,1.-dx*dx-dz*dz)
        return (x,-float(edge+(dome-edge)*t),z)
    n,m=44,11
    verts=[lens(0.,0.)]
    faces=[]
    for row in range(1,m+1):
        d=row/m
        for i in range(n):
            a=tau*i/n
            verts.append(lens(d*cos(a),d*sin(a)))
            v=1+(row-1)*n+i
            nxt=1+(row-1)*n+(i+1)%n
            f=(0,v,nxt) if row==1 else (v-n,v,nxt,nxt-n)
            faces.append(f if side>0 else f[::-1])
    uvs=[(.5+(p[0]-side*EYE)/.20,.5+(p[2]-HEIGHT)/.20) for p in verts]
    shell(species+" inner optics "+str(side),verts,faces,uvs,materials["lens"],rig)
    for above in (-1,1):
        line=[]
        for i in range(29):
            a=pi*i/28
            p=Vector(lens(cos(a),above*sin(a)))
            p.y-=.002
            line.append(tuple(p))
        curve_mesh(species+" lash "+str(above),[line],.0053 if above==1 else .0032,materials["line"],rig,"head")
    brow=[]
    for i in range(21):
        t=i/20
        x=side*(.072+.129*t)
        z=1.562+.022*sin(pi*t)+.006*(1-t)
        brow.append(pt(x,z,species,.003))
    taper(species+" swept brow",brow,.015 if species=="Lion" else .009,
          materials["line"],rig,8,.58)


def taper(name,points,width,material,rig,n=8,fullness=.8,bone="head",flare=.24):
    """Parallel-transported ovoid cross sections form a curling, tapered lock."""
    points=[Vector(v) for v in points]
    vertices=[]
    faces=[]
    guide=Vector((0,-1,0))
    for i,p in enumerate(points):
        t=i/(len(points)-1)
        axis=(points[min(i+1,len(points)-1)]-points[max(0,i-1)]).normalized()
        across=axis.cross(guide)
        if across.length<1e-4:
            across=axis.cross(Vector((1.,0,0)))
        across.normalize()
        guide=across.cross(axis).normalized()
        r=width*(.028+(.972-flare)*sin(pi*t**.81)**.80+flare*(1-t)**.85)
        for j in range(n):
            a=tau*j/n
            off=(across*cos(a)+guide*(fullness*sin(a)))*r
            vertices.append(tuple(p+off))
            if i:
                v=n*i+j
                nxt=n*i+(j+1)%n
                faces.append((v-n,v,nxt,nxt-n))
    end=len(vertices)-n
    faces.extend([tuple(range(n)),tuple(range(end+n-1,end-1,-1))])
    return mesh_obj(name,vertices,faces,material,rig,bone)


def ear(species,side,rig,m):
    pointed = species=="Cat"
    # Head-side cup, shaded bowl and rounded fur rim share the same boundary.
    n=44
    width=.115 if pointed else .109
    height=.151 if pointed else .111
    base=.259 if pointed else .303
    mid=1.700 if pointed else 1.690
    def bowl(r,a):
        v=sin(a)
        k=(.79-.49*v) if pointed else (1.-.04*v)
        x=side*(base+width*r*cos(a)*k+r*v*(.060 if pointed else .028))
        z=mid+height*v*r
        y=-.028-.096*max(0.,r)**1.55+.031*r*cos(a)
        return (x,y,z)
    for ri,(inner,outer,pigment) in enumerate([(.038,.74,m["inside"]),(.74,1.,m["rim"]),(1.,1.04,m["head"])]):
        vertices=[]
        faces=[]
        for j in range(6):
            r=inner+(outer-inner)*j/5
            for i in range(n):
                a=i/n*tau
                p=Vector(bowl(r,a))
                if ri==2:
                    p.y+=.135*(j/5)**2
                    p.z-=.018*max(0,sin(a))*j/5
                vertices.append(tuple(p))
                if j:
                    v=j*n+i; nxt=j*n+(i+1)%n
                    f=(v-n,v,nxt,nxt-n)
                    faces.append(f if side>0 else f[::-1])
        if ri==0:
            centre=len(vertices)
            vertices.append(bowl(0.,0.))
            for k in range(n):
                f=(centre,k,(k+1)%n)
                faces.append(f if side>0 else f[::-1])
        if ri==2:
            faces.append(tuple(range(6*n-1,5*n-1,-1)) if side>0 else tuple(range(5*n,6*n)))
        mesh_obj(species+" pinna "+str(ri),vertices,faces,pigment,rig,"head")
    for j in range(9):
        a=2.48+j*.158
        p=Vector(bowl(.68,a))
        m2=Vector((.036*side,-.020,.014))
        taper(species+" ear fringe",[p,p+m2*.6,p+m2,p+m2*1.25+Vector((0.,-.002,-.004))],.008,
              m["white"] if j%3==0 else m["rim"],rig,5)


def bezier(points,n=15):
    p,q,r,s=[Vector(v) for v in points]
    return [(1.-t)**3*p+3*(1-t)**2*t*q+3*(1-t)*t*t*r+t**3*s for t in (k/n for k in range(n+1))]


def nose(species,rig,m):
    hw=.049 if species=="Cat" else .079
    def bulb(t,v):
        z=1.335+.039*v+.033*(abs(t)**1.6)*(1-v*.48)+.005*math.sin(abs(t)*pi)
        x=t*hw
        gate=max(0.,1.-t*t-v*v)
        return pt(x,z,species,.003+.026*gate**.63+.009*abs(t))
    verts=[bulb(0,0)]
    faces=[]
    n=42
    for j in range(1,10):
        for i in range(n):
            angle=i*tau/n
            v=1+(j-1)*n+i
            nxt=1+(j-1)*n+(i+1)%n
            verts.append(bulb(j/9*cos(angle),j/9*sin(angle)))
            faces.append((0,v,nxt) if j==1 else (v-n,v,nxt,nxt-n))
    mesh_obj(species+" cupped nose",verts,faces,m["nose"],rig,"head")
    for sign in (-1,1):
        groove=[]
        for j in range(15):
            a=j/14
            p=Vector(bulb(sign*(.42+.46*a),-.20+.33*a+.13*sin(a*pi)))
            p.y-=.002
            groove.append(p)
        taper(species+" nostril",groove,.0075,m["line"],rig,8,.86,flare=.4)
        smile=[]
        for j in range(30):
            t=j/29
            x=sign*(.120 if species=="Cat" else .148)*t
            z=1.266-.018*sin(pi*t)+.029*t**3
            smile.append(pt(x,z,species,.003))
        taper(species+" smile",smile,.0053,m["line"],rig,7,1.,flare=.88)
        for k in range(4):
            xx=.092+.007*k
            zz=1.328-.014*k
            for j in range(3):
                x=sign*(xx+.012*j)
                z=zz+.0026*j
                uv(species+" follicle",pt(x,z,species,.002),(.0036,.0031,.0036),
                   m["line"],rig,"head",8,6)
            p=Vector(pt(sign*xx,zz,species,.002))
            arc=bezier([p,p+Vector((sign*.068,-.046,.012)),
                p+Vector((sign*.167,-.061,.049-.016*k)),
                p+Vector((sign*(.269-.012*k),-.045,.040-.027*k))],13)
            taper(species+" whisker",arc,.00145,m["whisker"],rig,5,.92,flare=.97)
    line=[pt(0,1.308-.043*j/12,species,.004) for j in range(13)]
    curve_mesh(species+" philtrum",[line],.004,m["line"],rig,"head")


def face(name,cfg,rig,m,fur_kind):
    m["line"]=mat(name+" mahogany lash",(.041,.013,.008) if name=="Lion" else (.024,.010,.008),.76)
    m["inside"]=mat(name+" ear soft velvet",(.159,.052,.043) if name!="Cat" else (.49,.20,.15),.83)
    m["rim"]=mat(name+" ear rim fur",cfg["light"],.81)
    m["lens"]=paint_mat(name+" painted cornea",eye_tint(name),.19)
    cranium(name,rig)
    nose(name,rig,m)
    for s in (-1,1):
        eye(name,s,rig,m)
        ear(name,s,rig,m)
        for i in range(8):
            a=i/7
            start=Vector((s*(.218+.037*sin(a*pi)),-.098,1.504-.189*a))
            arc=bezier([start,start+Vector((s*.045,-.013,-.024)),
                        start+Vector((s*.073,-.012,-.046)),
                        start+Vector((s*(.092-.027*a),.007,-.053-.041*a))],7)
            taper(name+" cheek fringes",arc,.030,m["white" if i>4 else ("light" if i%2 else "head")],rig,7,1.28)


def mane(name,rig,m):
    """Part the forelock, then return two overlapping, oppositely curling layers."""
    uv("Lion mantle",(0,.14,1.468),(.429,.280,.437),m["mane_dark"],rig,"head",40,24)
    locks = [
        # Each control point specifies absolute (right, depth, height).
        [(.0,-.225,1.629),(.054,-.248,1.850),(.21,-.202,1.742),(.301,-.171,1.619)],
        [(.023,-.187,1.684),(.056,-.206,1.855),(.185,-.067,1.879),(.260,-.022,1.83)],
        [(.007,-.122,1.684),(.0,-.217,1.905),(.182,.046,1.916),(.270,.127,1.811)],
        [(.05,-.151,1.706),(.176,-.281,1.834),(.269,-.11,1.546),(.407,-.145,1.585)],
        [(.13,-.173,1.710),(.313,-.209,1.69),(.228,-.189,1.495),(.425,-.122,1.500)],
        [(.194,-.134,1.66),(.274,-.186,1.552),(.392,-.163,1.570),(.445,-.117,1.379)],
        [(.248,-.109,1.578),(.299,-.207,1.508),(.437,-.167,1.477),(.370,-.144,1.335)],
        [(.256,-.107,1.533),(.285,-.204,1.440),(.488,-.18,1.412),(.377,-.138,1.234)],
        [(.293,-.064,1.500),(.478,-.100,1.396),(.384,-.116,1.306),(.476,-.080,1.220)],
        [(.275,-.102,1.450),(.341,-.189,1.323),(.439,-.137,1.294),(.305,-.156,1.115)],
        [(.263,-.096,1.386),(.27,-.21,1.268),(.373,-.186,1.209),(.252,-.167,1.065)],
        [(.180,-.086,1.394),(.242,-.196,1.252),(.298,-.22,1.222),(.15,-.195,1.034)],
        [(.123,-.093,1.355),(.220,-.226,1.243),(.247,-.236,1.140),(.066,-.216,1.002)],
        [(.132,-.147,1.253),(.202,-.250,1.124),(.079,-.266,1.092),(.026,-.229,.984)],
        [(.040,-.157,1.234),(.107,-.242,1.155),(.021,-.235,1.083),(.005,-.218,.979)]
    ]
    rng=random.Random(44201)
    for side in (-1,1):
        for k,row in enumerate(locks):
            influence=.018 if k<=4 else .010
            offset=.029 if side==1 and k<=4 else -.003
            curve=[(side*x,y+(rng.random()-.5)*influence,z+offset+.009*sin(5*k+side)) for x,y,z in row]
            path=bezier(curve,18)
            r=.072 if k>2 else .065
            dye="mane_light" if k in (0,3,5,8,13) else "mane"
            taper("Lion curling lock",path,r,m[dye],rig,10,.91,flare=.52)
            if k>=4:
                secondary=[(p.x*1.06,p.y+.107,p.z-.035) for p in path]
                taper("Lion back curl",secondary,.083,m["mane_dark" if k%2 else "mane"],rig,8)
            for i in range(2):
                raised=[]
                for j,p in enumerate(path):
                    t=j/(len(path)-1)
                    wave=sin(pi*t**.81)**.8
                    tangent=(path[min(j+1,len(path)-1)]-path[max(0,j-1)]).normalized()
                    normal=tangent.cross(Vector((0.,-1.,0.))).normalized()
                    normal*=(-.30+.48*i+.059*cos(t*pi*2))*r*(.5+.5*wave)
                    raised.append(p+normal+Vector((0.,-r*(.45*(1.-t)+.50*wave),.0)))
                taper("Lion ribbon",raised[::2],.0075 if i==0 else .0039,
                      m["mane_light" if dye=="mane" and i else ("mane" if not i else "mane_highlight")],
                      rig,5,.77,flare=.45)


def paw(name,m,rig,wrist,elbow,label):
    """Sculpt the digits into the palm. Tailored cuffs end at the heel of the hand."""
    direction=Vector(wrist)-Vector(elbow)
    direction.normalize()
    left=label=="L"
    support=left and name in ("Cat","Leopard")
    gesture=not left and name=="Tiger"
    centre=Vector(wrist)
    arm="arm.fore."+label
    bone="hand."+label
    # Rounded sleeve ending and actual opening aligned with the forearm.
    w=direction.cross(Vector((0.,0.,1.)))
    if w.length<.4: w=direction.cross(Vector((0.,-1.,0.)))
    w.normalize()
    v=direction.cross(w).normalized()
    n=26
    for spec,material in [
        ([(-.10,.099),(-.072,.109),(-.062,.108),(-.046,.109),(-.040,.102)],m["jacket"]),
        ([(-.054,.096),(-.035,.100),(-.016,.100),(-.007,.094),(-.010,.087)],m["shirt"])]:
        verts=[];faces=[]
        for j,(d,r) in enumerate(spec):
            for i in range(n):
                a=tau*i/n
                verts.append(tuple(centre+d*direction+(w*cos(a)+v*sin(a))*r))
                if j:
                    b=j*n+i;c=j*n+(i+1)%n
                    faces.append((b-n,c-n,c,b))
        mesh_obj(name+" turned cuff",verts,faces,material,rig,arm)
    for offset in (-.071,-.099):
        pos=centre+direction*offset+Vector((-.091 if left else .091,-.04,.021))
        uv(name+" sleeve button",pos,(.011,.007,.011),m["trim"],rig,arm,12,8)
    rows,cols=30,72
    verts=[]
    faces=[]
    hair=m["head"] if name!="Cat" else m["light"]
    base=centre+Vector((0,-.046,0))
    if support: base+=Vector((.020,.030,.007))
    # The first and last sections tuck into the paw at either end.
    for j in range(rows+1):
        a=pi*(-.499+.998*j/rows)
        t=sin(a)
        radius=max(.0,cos(a))**.60
        for i in range(cols):
            b=tau*i/cols
            s=sin(b)
            x=.122*radius*s*(.95+.08*t)
            grooves=sum(exp(-((x-c)/.008)**2) for c in [-.058,0,.058])
            q=min(1.,max(0.,(t-.04)*1.24))**1.6
            y=-.136*t+.019*grooves*q+.010*s*s*q
            z=cos(b)*.066*radius*(1.-.17*t)-.012*max(0,t)
            z-=.015*max(0.,cos(b))*grooves*q
            if support:
                z,y=z*.84-y*.30,.88*y+.34*z
            elif not gesture:
                z=max(z,-.060+(z+.060)*.24)
            verts.append(tuple(base+Vector((x,y,z))))
            if j:
                b0=j*cols+i
                b1=j*cols+(i+1)%cols
                faces.append((b0-cols,b0,b1,b1-cols))
    faces.append(tuple(range(cols)))
    faces.append(tuple(range((rows+1)*cols-1,rows*cols-1,-1)))
    mesh_obj(name+" sculpted paw "+label,verts,faces,hair,rig,bone)
    if name in ("Tiger","Leopard","Cat"):
        for i in range(3):
            loc=base+Vector(((i-1)*.047,.015,.055-.011*abs(i-1)))
            if name=="Leopard":
                uv("Leopard paw accent",loc,(.012,.018,.006),m["stripe"],rig,bone,12,8)
            else:
                points=bezier([(loc.x-.030,loc.y+.021,loc.z-.018),loc,
                    (loc.x-.002,loc.y-.027,loc.z+.016),(loc.x+.025,loc.y-.057,loc.z-.024)],9)
                taper("Paw fur stripe",points,.007,m["stripe"],rig,5,.89,bone)
