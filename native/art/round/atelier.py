"""Round cast. Painted convex eyes and a single, continuous nose-to-poll skin."""
from pathlib import Path
import bpy,math,runpy
from math import pi,sin,cos,tau
from mathutils import Vector


def pig(label,color,rough=.75,*args):
    m=bpy.data.materials.new(label)
    m.use_nodes=True
    m.diffuse_color=(*color[:3],1.)
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=m.diffuse_color
    p.inputs["Roughness"].default_value=rough
    return m


def solid(label,vs,faces,dye,rig,bone="Head"):
    mesh=bpy.data.meshes.new(label)
    mesh.from_pydata(vs,[],faces)
    mesh.update()
    obj=bpy.data.objects.new(label,mesh)
    bpy.context.collection.objects.link(obj)
    usemat(obj,dye)
    layer=mesh.uv_layers.new(name="UVMap")
    for i,loop in enumerate(mesh.loops):
        p=mesh.vertices[loop.vertex_index].co
        layer.data[i].uv=(p.x+.5,p.z-1.0)
    weight(obj,bone.title())
    return obj


def lines(label,paths,radius,dye,rig,bone,*args):
    obj=bpy.data.curves.new(label,"CURVE")
    obj.dimensions="3D"
    obj.bevel_depth=radius
    obj.bevel_resolution=1
    for ps in paths:
        spl=obj.splines.new("POLY")
        spl.points.add(len(ps)-1)
        for a,b in zip(spl.points,ps): a.co=(*b,1.)
    o=bpy.data.objects.new(label,obj)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active=o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    usemat(o,dye)
    weight(o,bone.title())


lib=runpy.run_path(str(Path(__file__).resolve().parents[1]/"felines"/"portrait.py"),
    init_globals=dict(mesh_obj=solid,mat=pig,curve_mesh=lines))
taper,pt,bezier=lib["taper"],lib["pt"],lib["bezier"]


def mouth(kind,m):
    mouth=pig(kind+" lip",(.027,.008,.010),.77)
    n=30
    def lip(t,high):
        x=t*(.126 if kind=="Bear" else .148)
        base=1.278+.034*abs(t)**2+.016*math.exp(-t*t*22)
        if kind=="Bear": base=1.292+.037*abs(t)**2+.010*math.exp(-t*t*22)
        arc=.014 if kind=="Panda" else (.067 if kind=="Otter" else .066)
        if not high:
            base-=arc*(1.-abs(t)**2.2)
        return pt(x,base,kind,.003+.007*(1.-t*t))
    vs=[];fs=[]
    for i in range(n+1):
        t=i/n*1.984-.992
        a=Vector(lip(t,0));b=Vector(lip(t,1))
        for j in range(7):
            w=j/6
            q=a.lerp(b,w)
            vs.append(pt(q.x,q.z,kind,.003+.007*(1.-t*t)))
            if i*j:
                k=i*7+j
                fs.append((k-8,k-1,k,k-7))
    solid("Smile",vs,fs,mouth,None)
    for upper in (0,1):
        taper("Soft lip",[lip(i/18-1,upper) for i in range(37)],.006,mouth,None,7,.82)
    if kind!="Panda":
        rose=pig(kind+" rose tongue",(.58,.105,.092),.42)
        vs=[];fs=[]
        for i in range(19):
            t=i/18*1.15-.575
            _,_,low=lip(t,0)
            for j in range(5):
                z=low+.004+.018*(.39+.61*cos(t*pi/.60/2))*j/4
                vs.append(pt(t*(.126 if kind=="Bear" else .148),z,kind,.014))
                if i*j:
                    k=i*5+j
                    fs.append((k-6,k-1,k,k-5))
        solid("Inner smile",vs,fs,rose,None)
    lines("Lip split",[[pt(0,1.291+.045*k/10,kind,.011) for k in range(11)]],.0037,mouth,None,"Head")


def build(tag,m):
    kind=tag.title()
    profile=lib["PROFILE"]
    profile[:,1]*={"Bear":1.07,"Otter":.945,"Panda":1.12}[kind]
    profile[1:5,1]*=1.10
    profile[7:,1]*=1.065
    profile[:3,2]+=.012
    lib["cranium"](kind,None)
    ink=pig(kind+" dark lashes",(.074,.029,.020) if tag!="panda" else (.011,.010,.012))
    painter=lib["paint_mat"](kind+" painted cornea",lib["eye_tint"](kind),.21)
    ear=m["patch"] if kind=="Panda" else m["fur"]
    for s in [-1,1]:
        lib["eye"](kind,s,None,{"line":ink,"lens":painter})
        cx=s*(.295 if kind!="Otter" else .297)
        z=1.696 if kind!="Otter" else 1.588
        y=.009 if kind!="Otter" else .041
        r=.115 if kind=="Bear" else (.113 if kind!="Otter" else .061)
        sphere("Rounded outer ear",(cx,y,z),(r,.62*r,r*1.07),ear,"Head",segments=28,rings=16)
        dye=pig(kind+" ear velvet",(.112,.036,.019) if kind!="Panda" else (.025,.018,.022))
        sphere("Ear cup",(cx,y-r*.439,z),(.68*r,.22*r,.76*r),dye,"Head",segments=20,rings=12)
        # Overlapping swept locks break the contour without a regular comb.
        for j in range(56):
            t=j/55
            z=1.57-.31*t+.003*sin(3.03*j)
            radius=float(lib["profile"](z,1))
            angle=.035+.24*cos(j*1.37)
            p=Vector((s*radius*.898,angle*.24-.046,z))
            length=.027+.018*t+.007*cos(j*2.06)
            z2=z-length
            end_r=float(lib["profile"](z2,1))
            end=Vector((s*(end_r+.004+.004*cos(j*4.65)),-.040+.024*sin(1.7*j),z2))
            mid=p.lerp(end,.5)
            ctrl=mid+Vector((s*.021,-.016,.004))
            curve=bezier([p,ctrl,end+Vector((s*.004,-.008,.015)),end],6)
            taper("Cheek fluff",curve,.0021+.0017*sin(t*pi),m["fur2" if j%3==1 else "fur"],None,5,.57)
        if kind=="Bear":
            for j in range(54):
                a=tau*j/54
                direction=Vector((cos(a),0,sin(a)))
                p=Vector((cx,y-.007,1.696))+direction*r*.82
                end=p+direction*(.023+.007*cos(1.6*j))+Vector((.01*s,-.018,.006))
                path=bezier([p,p+direction*.015+Vector((0,-.033,0)),end+Vector((-.009*s,-.008,.0)),end],6)
                taper("Velvet rim hair",path,.0026,m["fur2" if j%5==1 else "fur"],None,5,.67)
    if kind=="Bear":
        for j in range(29):
            a=j/28
            x=-.152+.254*a
            top=1.795-.05*(abs(x)/.152)**1.7
            start=Vector((x,-.084,top-.027))
            tip=Vector((x+.065+.019*sin(j*11),-.038,top+.045+.022*sin(5.*a+.1)+.008*cos(j*1.433)))
            curve=bezier([start,start+Vector((-.007,-.037,.06)),tip+Vector((-.04,-.024,.01)),tip],8)
            taper("Tousled crown",curve,.010+.005*cos(j*2.55),m["fur2" if j%6==1 else "fur"],None,7,.71)
    # Broad, dark, soft-edged nose with recessed nostrils.
    width=.074 if kind=="Bear" else (.080 if kind!="Otter" else .066)
    ink=pig(kind+" nose leather",(.022,.011,.009),.36)
    n=42
    def nose(a,b):
        u=width*a*(1.+b*.20)
        z=1.374+.044*b+.003*a*a
        return pt(u,z,kind,.002+.042*max(0.,1.-a*a-b*b)**.62)
    vs=[nose(0,0)]
    fs=[]
    for j in range(1,12):
        for i in range(n):
            v=(j-1)*n+i+1;w=(j-1)*n+(i+1)%n+1
            vs.append(nose((j/11)*cos(tau*i/n),(j/11)*sin(tau*i/n)))
            fs.append((0,v,w) if j==1 else (v-n,v,w,w-n))
    solid("Nose",vs,fs,ink,None)
    nostril=pig("Nostril",(.004,.001,.001),.68)
    for s in [-1,1]:
        path=[Vector(nose(s*(.29+.55*i/16),-.13+.147*sin(i*pi/16)))+Vector((0,-.001,0)) for i in range(17)]
        taper("Nostril",path,.0089,nostril,None,7,.7)
    mouth(kind,m)
    if kind=="Bear":
        for s in [-1,1]:
            line=[]
            for j in range(57):
                a=tau*j/56
                x=s*(.126+.090*cos(a))
                line.append((x,-.348+.026*cos(a),1.494+.082*sin(a)))
            lines("Bronze wire frame",[line],.0041,m["glass"],None,"Head")
            lines("Bronze temple",[[line[0],(.261*s,-.227,1.498),(.338*s,.019,1.51)]],.0036,m["glass"],None,"Head")
        lines("Spectacle bridge",[[(-.037,-.376,1.492),(0,-.374,1.50),(.037,-.376,1.492)]],.0055,m["glass"],None,"Head")
    if kind=="Otter":
        whisker=pig("Otter whisker",(.74,.56,.37),.65)
        for side in [-1,1]:
            for j in range(7):
                p=Vector(pt(side*(.083+.011*(j%2)),1.334-.009*j,kind,.005))
                path=bezier([p,p+Vector((.064*side,-.022,.036-.009*j)),p+Vector((.139*side,-.037,.062-.016*j)),
                             p+Vector(((.207+.019*cos(j))*side,.006,.044-.018*j))],11)
                taper("River whisker",path,.0016,whisker,None,5,.78,flare=.95)
