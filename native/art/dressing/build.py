"""World Circuit. A shared shelf of original desk pieces and copper fittings.

Run through the bounded Blender wrapper. Horizontal plane XY, up Z, metres.
"""
import bpy
from pathlib import Path
from math import tau, sin, cos, pi, sqrt
from mathutils import Vector as V, Quaternion as Q
import hashlib
import json
import random
import sys

SOURCE = Path(__file__).resolve().parent
BASE = SOURCE.parents[2]
sys.path.insert(0, str(SOURCE.parent / "raptors"))
from build import Silversmith, path, Z, Y, X, FRONT, blend

TARGET = BASE / "native/project/assets/stationery.glb"
PRIVATE = BASE / "private/dec31/atelier/dressing"
PRIVATE.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def craft():
    s = Silversmith("Studio")
    for name, color, rough, metal in [
        ("antique brass","b37534",.33,.78),
        ("gold leaf","ffcd73",.25,.68),
        ("amber gold","f3a34b",.25,.78),
        ("new ivory","f4dfb2",.40,0.0),
        ("prussian porcelain","102745",.21,.13),
        ("green glaze","173f38",.21,.12),
        ("earl grey","4c1f13",.13,.22),
        ("umber leather","623129",.60,.0),
        ("ink leather","25243c",.55,.0),
        ("mulberry leather","572136",.52,.0),
        ("honey paper","e0a760",.70,.0),
        ("deckled page","eac190",.88,.0),
        ("ribbon silk","a42f35",.40,.0),
        ("olive leaf","51753f",.65,.0),
        ("pale leaf","9fbd68",.76,.0),
        ("dark leaf","1b4633",.67,.0),
        ("orchid","9c4993",.54,.0),
        ("lilac","e496bc",.53,.0)
    ]:
        s.color(name, color, rough, metal)
    return s

def finish(s, name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(s.v, [], s.f)
    lookup = {}
    for tone, material in s.palette.items():
        identifier = s.paint[tone]
        if identifier in s.m:
            lookup[identifier] = len(mesh.materials)
            mesh.materials.append(material)
    for i, face in enumerate(mesh.polygons):
        face.material_index = lookup[s.m[i]]
        face.use_smooth = len(face.vertices) < 5
    assert not mesh.validate()
    mesh.update()
    uv = mesh.uv_layers.new(name="Patina")
    for loop in mesh.loops:
        uv.data[loop.index].uv = s.uvs[loop.vertex_index]
    body = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(body)


def rim(s, x, y, z, r, tube, mat, sides=40):
    pts = [(x+r*cos(k*tau/sides), y+r*sin(k*tau/sides), z) for k in range(sides)]
    s.cord(pts, tube, mat, sides=5, closed=True, facing=Z)


def mug(tone, name):
    s = craft()
    # Porcelain turned in one closed strip, including the lip and inner wall.
    profile = [(.028,.012),(.039,.011),(.041,.015),(.034,.020),(.032,.025),
               (.043,.028),(.054,.035),(.068,.053),(.079,.081),(.085,.120),
               (.087,.131),(.086,.134),(.082,.135),(.081,.130),(.078,.114),(.051,.052),(.02,.043)]
    s.loft([(0,0,z,r,r) for r,z in profile],tone,sides=56)
    for z,r,t in ((.015,.041,.002),(.026,.035,.0018),(.088,.081,.0009),
                  (.117,.085,.0012),(.126,.086,.0008),(.134,.086,.0022)):
        rim(s,0,0,z,r,t,"gold leaf")
    s.loft([(0,0,.093,.074,.074),(0,0,.117,.079,.079)],"earl grey",sides=48)

    # Loop handle and an inlaid filigree arc running around the vessel.
    arc = path([(.082,0,.105),(.153,0,.148),(.136,0,.088)],14)
    arc += path([(.136,0,.088),(.121,0,.048),(.067,0,.056)],14)[1:]
    s.cord(arc,[.008-.003*sin(k*pi/(len(arc)-1)) for k in range(len(arc))],"gold leaf",sides=10)
    for k in range(15):
        a = k*tau/15.
        out = V((sin(a),-cos(a),0))
        cross = V((cos(a),sin(a),0))
        p = out*.084+Z*.102
        for direction in [-1,1]:
            s.plume(p+cross*.001, p+cross*(.012*direction)+Z*.009+out*.002,
                    .0039,"gold leaf",normal=out,curve=.0005,fine=True)
        s.ellipsoid(p-Z*.004+out*.001,(.0026,.0026,.0026),"amber gold",seg=7,lat=4)
    # Fluted saucer.
    s.loft([(0,0,.001,.057,.057),(0,0,.004,.097,.097),(0,0,.012,.121,.121),
            (0,0,.018,.125,.125),(0,0,.021,.124,.124),(0,0,.018,.105,.105),
            (0,0,.011,.083,.083),(0,0,.009,.053,.053)],tone,sides=56)
    for r,z in [(.124,.021),(.101,.017),(.084,.011)]:
        rim(s,0,0,z,r,.0016 if r>.1 else .00085,"gold leaf")
    finish(s,name)


def box(s, pt, half, mat, rotation, bevel=.0025):
    x,y,z=half
    p=V(pt)
    rows=[]
    for height, inset in [(-z,bevel),(-z+bevel,0),(z-bevel,0),(z,bevel)]:
        row=[]
        for a,b,axis in [(1,1,0),(-1,1,1),(-1,-1,2),(1,-1,3)]:

            for j in range(5):
                theta = (axis+j/4)*pi/2
                px = a*(x-.007)+(.007-inset)*cos(theta)
                py = b*(y-.007)+(.007-inset)*sin(theta)
                row.append(s.vert(p+rotation@V((px,py,height)),uv=(px*4,py*4)))
        rows.append(row)
    s.lattice(rows,mat)
    s.face(rows[0][::-1],mat)
    s.face(rows[-1],mat)


def books():
    s=craft()
    for i in range(2):
        rot=Q(Z, -.07 if not i else .073)
        c=V((.006*i,-.005*i,.032+i*.064))
        cover="mulberry leather" if i==0 else "ink leather"
        x=.208-i*.032
        y=.143-i*.023
        def at(a,b,z):
            return c+rot@V((a,b,z))
        for h in [-.028,.028]:
            box(s,at(0,0,h),(x,y,.004),cover,rot,.0015)
        box(s,c,(x-.008,y-.006,.024),"deckled page",rot)
        box(s,at(0,-y+.006,0),(x,.009,.029),cover,rot,.003)
        for k in range(9):
            z=-.020+k*.005
            s.cord([at(x-.007,-y+.022,z),at(x-.007,y-.016,z)],.00046,
                   "honey paper",sides=4,facing=X)
        for sign in [-1,1]:
            for dist in (.014,.044):
                p=at((x-dist)*sign,-y+.003,0)
                box(s,p,(.006,.009,.030),cover,rot,.001)
                for edge in [-.0042,.0042]:
                    a=(x-dist)*sign+edge
                    s.cord([at(a,-y-.006,-.028),at(a,-y-.006,.028)],.0015,"amber gold",sides=5)
            for delta in (.011,.015):
                b=y-delta
                s.cord([at(-x+delta,b*sign,.0321),at(x-delta,b*sign,.0321)],.00074,"gold leaf",facing=Z,sides=5)

                s.cord([at((x-delta)*sign,-b,.0321),at((x-delta)*sign,b,.0321)],.00074,"gold leaf",facing=Z,sides=5)
            for m in range(3):
                q=.049+.012*m
                for side in [-1,1]:
                    s.plume(at(q*sign,-y-.004,-.005),
                            at((q+.009)*sign,-y-.004,.007*side),
                            .0028,"gold leaf",normal=FRONT,curve=.001,fine=True)
        for q in [-.017,.017]:
            s.cord([at(-x+.061,-y-.004,q),at(x-.061,-y-.004,q)],.00095,"amber gold",sides=5)
        for r in [.032,.037]:
            rim(s,c.x,c.y,c.z+.033,r,.0012,"gold leaf",sides=28)
        for j in range(12):
            a=tau*j/12
            s.plume(at(.008*cos(a),.008*sin(a),.032),at(.029*cos(a),.029*sin(a),.032),
                    .0048,"amber gold",normal=Z,curve=.001,fine=True)
    finish(s,"Folios")


def sprig():
    s=craft()
    rng=random.Random(59)
    s.loft([(0,0,.002,.068,.068),(0,0,.015,.073,.073),(0,0,.103,.088,.088),
            (0,0,.111,.094,.094),(0,0,.120,.096,.096)],"green glaze",sides=29)
    for z,r in [(0.013,.074),(.106,.09),(.119,.096)]:
        rim(s,0,0,z,r,.0028,"gold leaf",sides=24)
    for i in range(12):
        a=i*tau/12+.34
        d=V((cos(a),sin(a),0))
        h=rng.uniform(.166,.272)
        side=V((sin(a),-cos(a),.12))
        end=d*rng.uniform(.097,.159)+Z*h
        s.cord([Z*.103,end*.61+Z*.067,end],.0027,"olive leaf",sides=5)

        for j in range(3):
            p=blend(Z*.12,end,.36+.27*j)
            q=p+side*((-1)**j*.049)+d*.034+Z*.009
            s.plume(p,q,.024,["olive leaf","pale leaf","dark leaf"][j],normal=Z,curve=.010)
        for j in range(6):
            u=tau*j/6
            s.plume(end,end+V((cos(u)*.025,sin(u)*.025,.019)),
                    .012, "orchid" if i%3 else "lilac",normal=Z,curve=.005,fine=True)
        s.ellipsoid(end+Z*.008,(.009,.009,.009),"honey paper",seg=8,lat=6)
    finish(s,"Orchids")


def pen():
    s=craft()
    s.cord([(-.149,0,.012),(-.114,0,.012),(-.066,0,.012),(.072,0,.012),(.143,0,.012)],
           [.0015,.009,.010,.012,.011],"ink leather",sides=16)
    for x,r in [(-.116,.009),(-.078,.010),(-.070,.010),(.041,.013),(.048,.013),(.136,.012)]:
        s.cord([(x,0,.012),(x+.003,0,.012)],r,"gold leaf",sides=18)
    s.cord([(.064,0,.026),(.128,0,.026),(.135,0,.021)],.0028,"gold leaf",sides=8)
    s.cord([(-.150,0,.012),(-.131,0,.012)],[.001,.006],"gold leaf",sides=11)
    finish(s,"Pen")


def main():
    mug("prussian porcelain","Tea")
    mug("new ivory","China")
    books()
    sprig()
    pen()
    bpy.ops.wm.save_as_mainfile(filepath=str(PRIVATE / "stationery.blend"))
    bpy.ops.export_scene.gltf(filepath=str(TARGET), export_format="GLB", export_animations=False,
                              export_cameras=False, export_lights=False, export_yup=True)
    data=TARGET.read_bytes()
    gltf=json.loads(data[20:20+int.from_bytes(data[12:16],"little")])
    assert not any(tag in gltf for tag in ("cameras","animations","images","skins"))
    inventory={}
    for n in gltf["nodes"]:
        name=n["name"]
        primitives=gltf["meshes"][n["mesh"]]["primitives"]
        inventory[name]={"surfaces":len(primitives),"triangles":sum(
            gltf["accessors"][p["indices"]]["count"] // 3 for p in primitives)}
    stats={"sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data),"models":inventory}
    print("WC_ART",stats)
    (SOURCE/"inventory.json").write_text(json.dumps(stats,indent=2)+"\n")


if __name__=="__main__":
    main()
