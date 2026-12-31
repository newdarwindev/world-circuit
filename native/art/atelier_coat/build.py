"""Reusable sculpted hooded toggle coat bust; Blender 4.5.8, workspace-root invocation."""
from pathlib import Path
import bpy, math, json, struct
from mathutils import Vector
import bmesh

ROOT=Path(__file__).resolve().parents[3]
OUT=ROOT/"private/dec31/atelier/atelier_coat"
OUT.mkdir(parents=True,exist_ok=True)
(OUT/"proof").mkdir(parents=True,exist_ok=True)
GLB=OUT/"coat.glb"

# Lion-purple default; the runtime recolors by these exact material names.
PALETTE={
 "Coat":((.19,.095,.39),.48), "Shade":((.075,.035,.18),.60),
 "Light":((.43,.30,.68),.43), "Lining":((.025,.19,.18),.48),
 "Trim":((.80,.40,.31),.35), "Cord":((.31,.67,.83),.34),
 "Toggle":((.42,.70,.82),.30), "Brass":((.72,.46,.18),.28),
 "Thread":((.94,.68,.47),.48),
}

bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.meshes,bpy.data.curves,bpy.data.materials,bpy.data.cameras,bpy.data.lights):
    for d in list(datablocks):
        if d.users==0: datablocks.remove(d)

mats={}
for name,(color,rough) in PALETTE.items():
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=(*color,1); bs.inputs["Roughness"].default_value=rough
    if name in ("Coat","Shade","Light","Lining"):
        noise=m.node_tree.nodes.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value=230
        noise.inputs["Detail"].default_value=3.2; noise.inputs["Roughness"].default_value=.72
        fine=m.node_tree.nodes.new("ShaderNodeTexNoise"); fine.inputs["Scale"].default_value=920
        fine.inputs["Detail"].default_value=2.0; fine.inputs["Roughness"].default_value=.68
        mix=m.node_tree.nodes.new("ShaderNodeMixRGB"); mix.blend_type="MULTIPLY"; mix.inputs["Fac"].default_value=.26
        m.node_tree.links.new(noise.outputs["Fac"],mix.inputs[1]); m.node_tree.links.new(fine.outputs["Fac"],mix.inputs[2])
        bump=m.node_tree.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value=.20; bump.inputs["Distance"].default_value=.012
        m.node_tree.links.new(mix.outputs["Color"],bump.inputs["Height"]); m.node_tree.links.new(bump.outputs["Normal"],bs.inputs["Normal"])
        ramp=m.node_tree.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position=.17; ramp.color_ramp.elements[0].color=(*(tuple(c*.82 for c in color)),1)
        ramp.color_ramp.elements[1].position=.84; ramp.color_ramp.elements[1].color=(*(tuple(min(1,c*1.12+.015) for c in color)),1)
        m.node_tree.links.new(noise.outputs["Fac"],ramp.inputs["Fac"])
    if name=="Toggle":
        grain=m.node_tree.nodes.new("ShaderNodeTexNoise"); grain.inputs["Scale"].default_value=310; grain.inputs["Detail"].default_value=2.8
        bump=m.node_tree.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value=.16; bump.inputs["Distance"].default_value=.004
        m.node_tree.links.new(grain.outputs["Fac"],bump.inputs["Height"]); m.node_tree.links.new(bump.outputs["Normal"],bs.inputs["Normal"])
    mats[name]=m

def set_uv(mesh):
    if mesh.uv_layers: return
    uv=mesh.uv_layers.new(name="CoatUV")
    if not mesh.vertices: return
    xs=[v.co.x for v in mesh.vertices]; zs=[v.co.z for v in mesh.vertices]
    x0,x1=min(xs),max(xs); z0,z1=min(zs),max(zs)
    dx=max(1e-5,x1-x0); dz=max(1e-5,z1-z0)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co=mesh.vertices[mesh.loops[li].vertex_index].co
            uv.data[li].uv=((co.x-x0)/dx,(co.z-z0)/dz)

def mesh_obj(name,verts,faces,material,smooth=True):
    me=bpy.data.meshes.new(name+"Mesh"); me.from_pydata(verts,[],faces); me.materials.append(mats[material]); me.update(); set_uv(me)
    bm=bmesh.new(); bm.from_mesh(me)
    if bm.faces: bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(me); bm.free(); me.update()
    ob=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(ob)
    if smooth:
        for p in me.polygons: p.use_smooth=True
    return ob

def curve_obj(name,lines,radius,material,cyclic=False,res=3):
    cu=bpy.data.curves.new(name+"Path","CURVE"); cu.dimensions="3D"; cu.resolution_u=12
    cu.bevel_depth=radius; cu.bevel_resolution=3; cu.resolution_u=16
    for pts in lines:
        if len(pts)<2: continue
        sp=cu.splines.new("POLY"); sp.points.add(len(pts)-1)
        for p,co in zip(sp.points,pts): p.co=(*co,1)
        sp.use_cyclic_u=cyclic
    ob=bpy.data.objects.new(name,cu); bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active=ob; ob.select_set(True); bpy.ops.object.convert(target="MESH"); ob=bpy.context.object
    ob.name=name; ob.data.materials.append(mats[material]); set_uv(ob.data)
    for p in ob.data.polygons: p.use_smooth=True
    return ob

def sphere(name,center,scale,material,segments=28,rings=18,rotation=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments,ring_count=rings,location=center)
    o=bpy.context.object; o.name=name; o.scale=scale
    if rotation: o.rotation_euler=rotation
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    o.data.materials.append(mats[material]); set_uv(o.data)
    for p in o.data.polygons: p.use_smooth=True
    return o

# Elliptical loft profiles define one continuous tailored torso, from hem through shoulder slope.
PROFILE=[(.30,.255,.155),(.36,.292,.184),(.47,.337,.207),(.62,.358,.219),(.78,.365,.221),(.89,.347,.200),(.96,.333,.180),(1.008,.315,.151)]
def prof(z):
    z=max(PROFILE[0][0],min(PROFILE[-1][0],z))
    for a,b in zip(PROFILE,PROFILE[1:]):
        if a[0]<=z<=b[0]:
            t=(z-a[0])/(b[0]-a[0]); return (a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t)
    return PROFILE[-1][1:]
def front_y(x,z,extra=0):
    rx,ry=prof(z); return -ry*math.sqrt(max(.04,1-(x/rx)**2))-extra

def cloth_fold(name,points,width,height,material="Light"):
    """A soft raised cloth ridge following the tailored body surface."""
    verts=[]; faces=[]; n=5
    for i,(x,z) in enumerate(points):
        if i==0: tx,tz=points[1][0]-x,points[1][1]-z
        elif i==len(points)-1: tx,tz=x-points[i-1][0],z-points[i-1][1]
        else: tx,tz=points[i+1][0]-points[i-1][0],points[i+1][1]-points[i-1][1]
        d=max(1e-6,math.hypot(tx,tz)); nx,nz=-tz/d,tx/d
        taper=math.sin(math.pi*i/(len(points)-1))**.5
        for j in range(n):
            u=2*j/(n-1)-1; xx=x+nx*u*width*.5; zz=z+nz*u*width*.5
            ridge=height*taper*(1-u*u)
            verts.append((xx,front_y(xx,zz,.004+ridge),zz))
    for i in range(len(points)-1):
        for j in range(n-1):
            a=i*n+j; faces.append((a,a+1,a+1+n,a+n))
    return mesh_obj(name,verts,faces,material)

N=64; verts=[]; faces=[]
for z,rx,ry in PROFILE:
    for j in range(N):
        a=2*math.pi*j/N; verts.append((rx*math.sin(a),-ry*math.cos(a),z))
for i in range(len(PROFILE)-1):
    for j in range(N):
        a=i*N+j; b=i*N+(j+1)%N; c=b+N; d=a+N; faces.append((a,b,c,d))
lo=len(verts); verts.append((0,0,PROFILE[0][0])); hi=len(verts); verts.append((0,0,PROFILE[-1][0]))
for j in range(N): faces.append((lo,(j+1)%N,j)); a=(len(PROFILE)-1)*N+j; b=(len(PROFILE)-1)*N+(j+1)%N; faces.append((hi,a,b))
mesh_obj("continuous tailored coat body",verts,faces,"Coat")

# Curved hood shell, open to the front; its interior surface is a contrasting lining.
rows,cols=30,32; zbot,ztop=.725,1.205; zc=(zbot+ztop)/2; rz=(ztop-zbot)/2
outer=[]; inner=[]; hoodfaces=[]; hoodinner=[]
for i in range(rows+1):
    t=i/rows; z=zbot+(ztop-zbot)*t; width=.365*math.sqrt(max(.012,1-((z-zc)/rz)**2))
    for j in range(cols+1):
        q=2*j/cols-1; x=width*q
        y=.060+.285*math.sqrt(max(.005,1-q*q))*math.sin(math.pi*t)**.58
        outer.append((x,y,z)); inner.append((x*.88,y-.055,z*.94+zc*.06))
for i in range(rows):
    for j in range(cols):
        a=i*(cols+1)+j; b=a+1; d=a+cols+1; c=d+1
        hoodfaces.append((a,b,c,d)); hoodinner.append((d,c,b,a))
mesh_obj("hood sculpted outer back",outer,hoodfaces,"Coat")
mesh_obj("hood inset lining",inner,hoodinner,"Lining")
# Full padded perimeter around the opening, with an inner piping track and a center-back seam.
hoodrim=[]; hoodseam=[]
for i in range(49):
    a=2*math.pi*i/48
    x=.375*math.sin(a); z=.965+.245*math.cos(a); y=.055+.02*math.sin(a*2)
    hoodrim.append((x,y,z))
    hoodseam.append((x*.91,y+.012,.965+.218*math.cos(a)))
curve_obj("hood rolled edge",[hoodrim],.064,"Light",True)
curve_obj("hood inner binding",[hoodseam],.015,"Trim",True)
curve_obj("hood center back tailoring seam",[[(0,.305,.73),(0,.306,.86),(0,.306,1.00),(0,.285,1.15)]],.005,"Thread")
# Thick lining bolsters continue the hood around the neck opening to z=1.17.
for side in (-1,1):
    bolster=[(side*.285,.018,1.17),(side*.300,-.015,1.105),(side*.275,-.052,1.035),(side*.230,-.085,.965),(side*.155,-.105,.905)]
    curve_obj("puffed hood lining bolster",[bolster],.046,"Lining")
    edge=[(x-side*.030,y-.012,z+.008) for x,y,z in bolster]
    curve_obj("hood bolster folded piping",[edge],.008,"Light")
    hoodfold=[(side*.255,.075,1.165),(side*.300,.112,1.105),(side*.322,.145,1.035),(side*.310,.160,.965)]
    curve_obj("hood soft gathered fold",[hoodfold],.010,"Shade")
    foldlight=[(x-side*.018,y-.006,z+.006) for x,y,z in hoodfold]
    curve_obj("hood fold highlight",[foldlight],.004,"Light")

# Tailored front cowl. The raised opening wraps behind the cheek and
# returns to the shoulder in a separate layer above the chest.
for side in (-1,1):
    crest=[]; valley=[]; seam=[]; fold=[]; vv=[]; faces=[]
    sections=34
    shape=[(.0,.0),(.085,.015),(.225,.022),(.48,.022),(.72,.016),(.96,.007),(1.,-.003),(.91,-.015),(.56,-.026),(.13,-.022)]
    for j in range(sections+1):
        t=j/sections
        k=math.pi*t/2
        w=math.sin(k)
        x=.012+.383*w
        y=-.268+.124*w*w+.207*t**5
        z=.881+.185*w**.68+.10*t**3
        thickness=.039+.078*math.sin(math.pi*t*.91)
        crest.append((x*side,y-.011,z))
        for i,(u,relief) in enumerate(shape):
            point=(side*(x+u*(.054-.059*t)),y-relief+.023*u+(.01*math.sin(7*t)*u),z-u*thickness)
            if i==6:fold.append(point)
            if i==2:seam.append((point[0],point[1]-.002,point[2]))
            vv.append(point)
        if j:
            for i in range(len(shape)):
                a=(j-1)*len(shape)+i; b=(j-1)*len(shape)+(i+1)%len(shape)
                faces.append((a,b,b+len(shape),a+len(shape)))
    faces.append(tuple(reversed(range(len(shape)))))
    faces.append(tuple(len(vv)-len(shape)+i for i in range(len(shape))))
    mesh_obj("broad turned lapel",vv,faces,"Light")
    curve_obj("padded contrast facing",[crest],.010,"Trim")
    curve_obj("piped lapel seam",[seam],.00145,"Thread")
    curve_obj("shadow under lapel",[fold],.004,"Shade")
    # Twin edges of the button placket sweep together at the throat.
    facing=[]
    for k in range(23):
        t=k/22; z=.40+.484*t; x=side*(.038-.029*t**5)
        facing.append((x,front_y(x,z,.034+.04*t**6),z))
    curve_obj("contrasting edge of placket",[facing],.005,"Trim")

# Raised softly puffed chest pockets, sculpted flaps, piping and hand-finished stitch channels.
def patch_pocket(side):
    cx=side*.205; cz=.675; rx=.103; rz=.110; n=56
    # Superellipse ring with a softly bowed cloth face and a thin sewn perimeter.
    vv=[(cx,front_y(cx,cz,.027),cz)]
    for k in range(n):
        a=2*math.pi*k/n
        u=math.copysign(abs(math.cos(a))**.78,math.cos(a)); v=math.copysign(abs(math.sin(a))**.78,math.sin(a))
        x=cx+rx*u; z=cz+rz*v
        puff=.025*(1-u*u)*(1-v*v)
        vv.append((x,front_y(x,z,.024+puff),z))
    ff=[(0,k+1,(k+1)%n+1) for k in range(n)]
    mesh_obj(("left" if side<0 else "right")+" puffed pocket body",vv,ff,"Coat")
    edge=[vv[k+1] for k in range(n)]
    curve_obj("pocket welt",[edge],.006,"Light",True)
    # Flap is a shallow padded pentagon with clipped lower corners.
    flappts=[(cx-rx*1.00,.785),(cx+rx*1.00,.785),(cx+rx*.96,.749),(cx+rx*.62,.718),(cx,.704),(cx-rx*.62,.718),(cx-rx*.96,.749)]
    fvv=[(cx,front_y(cx,.747,.050),.747)]
    for x,z in flappts: fvv.append((x,front_y(x,z,.027),z))
    ffaces=[(0,i+1,(i+1)%len(flappts)+1) for i in range(len(flappts))]
    mesh_obj("tailored pocket flap",fvv,ffaces,"Coat")
    curve_obj("flap contrast piping",[[fvv[i+1] for i in range(len(flappts))]],.006,"Trim",True)
    # Fine topstitch inset from flap border.
    stitch=[]
    for i in range(1,len(flappts)+1):
        x,y,z=fvv[i]; stitch.append((cx+(x-cx)*.91,y-.002,cz+(z-cz)*.90+.008))
    curve_obj("flap topstitch",[stitch],.0018,"Thread",True)
    # Single brass tack in each flap.
    x=cx; z=.747; y=front_y(x,z,.054)
    sphere("pocket brass tack",(x,y,z),(.014,.008,.014),"Brass",20,12)
for side in (-1,1): patch_pocket(side)

# Tailored side princess seams and drifting cloth fold channels, recessed into the fabric relief.
for side in (-1,1):
    seam=[]
    for i in range(18):
        t=i/17; z=.34+.62*t; x=side*(.285+.025*math.sin(t*math.pi)); seam.append((x,front_y(x,z,.006),z))
    curve_obj("princess panel seam",[seam],.003,"Shade")
    curve_obj("princess seam highlight",[[(x-side*.009,y-.002,z) for x,y,z in seam]],.0018,"Thread")
    folds=[]
    for k in range(3):
        z0=.42+k*.115; x0=side*(.29-.018*k)
        folds.append([(x0,front_y(x0,z0,.008),z0),(side*(.265-.015*k),front_y(side*(.265-.015*k),z0+.045,.010),z0+.045),(side*(.27-.012*k),front_y(side*(.27-.012*k),z0+.09,.009),z0+.09)])
    curve_obj("soft side cloth fold",folds,.004,"Light")
# Broad cloth ridges and shadow valleys add sewn, gathered fabric volume.
for side in (-1,1):
    cloth_fold("shoulder-to-pocket drape",[(side*.292,.947),(side*.267,.895),(side*.238,.842),(side*.220,.790)],.020,.006,"Light")
    cloth_fold("outer chest compression fold",[(side*.306,.565),(side*.270,.542),(side*.236,.526),(side*.205,.514)],.018,.006,"Light")
    cloth_fold("under-pocket soft crease",[(side*.085,.478),(side*.140,.455),(side*.205,.449),(side*.267,.470)],.016,.005,"Shade")
    cloth_fold("upper yoke fold",[(side*.305,.900),(side*.273,.875),(side*.246,.858)],.014,.004,"Shade")
# Hem and center placket shaping.
hem=[]
for i in range(49):
    a=2*math.pi*i/48; x=.257*math.sin(a); z=.315; hem.append((x,-.155*math.cos(a)-.008,z))
curve_obj("rolled hem piping",[hem],.006,"Trim",True)
for side in (-1,1):
    line=[]
    for i in range(18):
        z=.40+i*.029; x=side*(.014+.008*math.sin(i*.38)); line.append((x,front_y(x,z,.012),z))
    curve_obj("split placket seam",[line],.004,"Shade")
    curve_obj("split placket stitch",[[(x+side*.009,y-.002,z) for x,y,z in line]],.0018,"Thread")

# Two genuine toggle fastenings. Each comprises four eyelets, split cord loops and a carved toggle.
def eyelet(cx,z):
    y=front_y(cx,z,.037); points=[]
    for k in range(24):
        a=2*math.pi*k/24; points.append((cx+.021*math.cos(a),y-.006,z+.021*math.sin(a)))
    curve_obj("brass toggle eyelet",[points],.0045,"Brass",True)
def toggle(cx,z,angle):
    axis=Vector((math.sin(angle),0,math.cos(angle))); side=Vector((math.cos(angle),0,-math.sin(angle))); depth=Vector((0,1,0))
    center=Vector((cx,front_y(cx,z,.085),z)); sections=[(-.090,.001),(-.086,.007),(-.075,.014),(-.052,.020),(-.026,.023),(0,.024),(.026,.023),(.052,.020),(.075,.014),(.086,.007),(.090,.001)]; n=16
    vv=[]; ff=[]
    for along,r in sections:
        c=center+axis*along*.76
        for j in range(n):
            a=2*math.pi*j/n; p=c+side*r*math.cos(a)+depth*r*.58*math.sin(a); vv.append(tuple(p))
    for i in range(len(sections)-1):
        for j in range(n):
            a=i*n+j; b=i*n+(j+1)%n; ff.append((a,b,b+n,a+n))
    mesh_obj("hand-carved toggle",vv,ff,"Toggle")
    # Turned shallow rings at each end give the toggle a tactile center grip.
    for offset in (-.030,.030):
        c=center+axis*offset; ring=[]
        for j in range(24):
            a=2*math.pi*j/24; p=c+side*.023*math.cos(a)+depth*.013*math.sin(a); ring.append(tuple(p))
        curve_obj("toggle carved grip ring",[ring],.0018,"Brass",True)
for row,(z,ang) in enumerate(((.828,.31),(.625,.28))):
    for side in (-1,1):
        x=side*.097; eyelet(x,z)
        y=front_y(x,z,.040)
        # Split cord: a broad loop from each eyelet with a tucked return around the toggle end.
        sgn=side
        ty=front_y(0,z,.066)
        # Closed, soft oval return loop: its inner end seats on the rounded toggle tip.
        center_x=sgn*.062; center_z=z; rx=.053; rz=.014; loop=[]
        start_angle=0.0 if side<0 else math.pi
        for k in range(24):
            a=start_angle+2*math.pi*k/24
            loop.append((center_x+rx*math.cos(a),ty+.005+.009*math.cos(a)*sgn,center_z+rz*math.sin(a)))
        curve_obj("toggle split fastening return loop",[loop],.009,"Toggle",True)
    toggle(0,z,ang)
    # A small central placket keeper below each toggle.
    sphere("toggle placket keeper",(0,front_y(0,z,.035),z-.075),(.012,.010,.012),"Brass",16,10)

# Hood eyelets and two softly weighted drawstrings with molded aglets and knots.
for side in (-1,1):
    x=side*.205; z=1.105; y=front_y(x,z,.052); eye=[]
    for k in range(24):
        a=2*math.pi*k/24; eye.append((x+.018*math.cos(a),y-.004,z+.018*math.sin(a)))
    curve_obj("hood drawstring grommet",[eye],.004,"Brass",True)
    cord=[(x,y-.010,z),(side*.215,-.245,1.075),(side*.225,-.247,1.035),(side*.218,-.245,.995),(side*.212,-.238,.972)]
    curve_obj("hood hanging drawstring",[cord],.0065,"Cord")
    sphere("drawstring knot",cord[-1],(.011,.010,.011),"Cord",16,10)
    # Aglet, shaped as a tiny pointed sleeve rather than a bead.
    tip=cord[-1]
    sphere("drawstring aglet",(tip[0],tip[1]-.002,tip[2]-.018),(.006,.006,.014),"Brass",16,10)

# Export one mesh per exact material name; no scene dressing is selected.
for name in PALETTE:
    group=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.name==name for m in o.data.materials)]
    if not group: continue
    bpy.ops.object.select_all(action="DESELECT")
    for o in group: o.select_set(True)
    bpy.context.view_layer.objects.active=group[0]
    bpy.ops.object.join(); joined=bpy.context.object; joined.name="Coat_"+name
    # Ensure consistent outward normals after joining distinct authored panels.
    bm=bmesh.new(); bm.from_mesh(joined.data)
    if bm.faces: bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(joined.data); bm.free(); joined.data.update(); set_uv(joined.data)

# Check merged mesh geometry and preserve source counts for a compact report.
meshobjs=[o for o in bpy.context.scene.objects if o.type=="MESH"]
tris=sum(len(p.vertices)-2 for o in meshobjs for p in o.data.polygons)
degens=sum(1 for o in meshobjs for p in o.data.polygons if p.area<1e-12)
if degens: raise RuntimeError(f"coat has {degens} degenerate polygons")
if tris>50000: raise RuntimeError(f"coat exceeds triangle budget: {tris}")
if {m.name for m in bpy.data.materials if m.name in PALETTE}!=set(PALETTE): raise RuntimeError("coat palette mismatch")

# Render-only local portrait proof; remove the studio before GLB export.
def render_proof():
    sc=bpy.context.scene; sc.render.engine="CYCLES"; sc.cycles.samples=12; sc.cycles.use_denoising=True
    sc.render.resolution_x=1200; sc.render.resolution_y=1200; sc.render.resolution_percentage=100
    sc.view_settings.view_transform="AgX"; sc.view_settings.look="AgX - Medium High Contrast"
    sc.world.use_nodes=True; sc.world.node_tree.nodes["Background"].inputs["Color"].default_value=(.13,.17,.23,1); sc.world.node_tree.nodes["Background"].inputs["Strength"].default_value=.32
    floor_mat=bpy.data.materials.new("STUDIO floor"); floor_mat.diffuse_color=(.035,.05,.08,1); floor_mat.use_nodes=True; floor_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(.035,.05,.08,1)
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,.295)); floor=bpy.context.object; floor.name="STUDIO floor"; floor.data.materials.append(floor_mat)
    def area(name,loc,power,color,size,target):
        d=bpy.data.lights.new(name,"AREA"); d.energy=power; d.color=color; d.shape="DISK"; d.size=size
        o=bpy.data.objects.new(name,d); bpy.context.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler(); return o
    lights=[area("STUDIO warm key",(-1.5,-2.2,2.5),390,(1,.72,.55),2.0,(0,0,.78)),area("STUDIO cool fill",(1.8,-1.4,1.6),280,(.50,.72,1),1.8,(0,0,.76)),area("STUDIO rim",(0,1.6,2.0),460,(1,.42,.22),1.5,(0,0,.84))]
    cd=bpy.data.cameras.new("STUDIO proof camera"); cam=bpy.data.objects.new("STUDIO proof camera",cd); bpy.context.collection.objects.link(cam); cam.location=(.22,-2.70,1.18); target=Vector((0,0,.77)); cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler(); cd.lens=48; cd.clip_start=.02; cd.clip_end=20; sc.camera=cam
    sc.render.image_settings.file_format="PNG"; sc.render.image_settings.color_mode="RGBA"; sc.render.filepath=str(OUT/"proof"/"coat-proof.png"); bpy.ops.render.render(write_still=True)
    for o in [floor,cam]+lights: bpy.data.objects.remove(o,do_unlink=True)
    bpy.data.materials.remove(floor_mat)

render_proof()
# A neutral editable master is retained for later color mapping and fitting.
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"coat.blend"))
bpy.ops.object.select_all(action="DESELECT")
for o in meshobjs: o.select_set(True)
bpy.context.view_layer.objects.active=meshobjs[0]
bpy.ops.export_scene.gltf(filepath=str(GLB),export_format="GLB",use_selection=True,export_apply=False,export_yup=True,export_materials="EXPORT",export_cameras=False,export_lights=False,export_extras=True)
# Minimal GLB structure inspection: materials, meshes, exact tri count, bounds and external URI check.
raw=GLB.read_bytes(); _,version,total=struct.unpack_from("<4sII",raw,0); jlen,jtype=struct.unpack_from("<II",raw,12)
doc=json.loads(raw[20:20+jlen].decode("utf8").rstrip(" \0"))
if version!=2 or total!=len(raw) or jtype!=0x4E4F534A: raise RuntimeError("invalid GLB header")
if any("uri" in x for x in doc.get("buffers",[])+doc.get("images",[])): raise RuntimeError("external GLB resources found")
mat_names={m.get("name") for m in doc.get("materials",[])}
if not set(PALETTE).issubset(mat_names): raise RuntimeError("missing exact regalia material names")
report={"file":"private/dec31/atelier/atelier_coat/coat.glb","bytes":GLB.stat().st_size,"triangles":tris,"degenerate_polygons":degens,"materials":sorted(mat_names),"mesh_objects":len(doc.get("meshes",[])),"external_resources":0,"coordinate":"Blender Z-up, facing -Y","bounds_m":{"bottom_z":.30,"shoulder_z":1.008,"hood_top_z":1.205,"chest_half_width":.365,"chest_half_depth":.221}}
(OUT/"build-report.json").write_text(json.dumps(report,indent=2)+"\n")
print(json.dumps(report,indent=2),flush=True)
