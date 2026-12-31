"""Warm naturalistic S3 Owl portrait variant built from the local raptor factory.

Run with python3 -B native/tools/blender_job.py native/art/naturalist/build.py.
All generated files remain in private/dec31/atelier/naturalist-rc8.
"""
import importlib.util
import json
import hashlib
import struct
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "private/dec31/atelier/naturalist-rc8"
OUT.mkdir(parents=True, exist_ok=True)
SOURCE = ROOT / "native/art/raptors/build.py"
spec = importlib.util.spec_from_file_location("raptor_factory", SOURCE)
factory = importlib.util.module_from_spec(spec)
spec.loader.exec_module(factory)
V, Q = factory.V, factory.Q
sin, cos, pi = factory.sin, factory.cos, factory.pi
TAU = factory.TAU


def set_color(s, name, hex_color):
    mat = s.palette[name]
    rgba = (*factory.rgb(hex_color), 1.0)
    mat.diffuse_color = rgba
    mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = rgba


def natural_palette(s):
    for name, color in {
        "walnut": "76513b", "bark": "38251f", "nutmeg": "a97955",
        "hazel": "c2966d", "wheat": "ead8b7", "almond": "f2e5cf",
        "white": "f5eddf", "chalk": "faf2e5", "cream": "ead8b9",
        "ash": "a49a8b", "shadow": "4b352d", "ink": "201919",
        "indigo": "27383b", "pocket": "293f3d", "silk": "597367",
        "lining": "786b5a", "brocade": "7d6955", "vest": "62513e",
        "tweed": "95816a", "aspen": "d7c8ad", "slate": "736258",
        "russet": "9b5c3c", "warmdown": "dfcba9", "sable": "5d4135",
        "black": "211a18", "onyx": "211918", "coffee": "51372d",
        "down": "eee2cc", "cinnamon": "b9875e", "golden": "e8a22c",
        "rind": "bd7419", "bronze": "b7782d", "gold": "edc15d",
        "stitch": "f1d9a4", "obsidian": "261b17", "bill": "cf851b",
        "honey": "efad2d", "butter": "f2d46d", "amber": "c76b12",
        "pupil": "100d0c", "glint": "fff5df", "pearl": "d0c3a8"
    }.items():
        set_color(s, name, color)


def curved_feather(s, start, control, end, width, tone, bone, normal=V((0, -1, 0)), pattern=()):
    """A bent, closed feather vane following a quadratic centerline."""
    p0, pc, p1 = V(start), V(control), V(end)
    samples = [(0.0, .10), (.16, .55), (.34, .84), (.55, 1.0), (.74, .91), (.91, .56), (1.0, .04)]
    rows = []
    side_hint = V(normal).normalized()
    for t, scale in samples:
        point = p0 * (1.0 - t) ** 2 + pc * (2.0 * t * (1.0 - t)) + p1 * t ** 2
        tangent = (pc - p0) * (2.0 * (1.0 - t)) + (p1 - pc) * (2.0 * t)
        if tangent.length < 1e-5:
            tangent = p1 - p0
        tangent.normalize()
        side = tangent.cross(side_hint)
        if side.length < 1e-5:
            side = tangent.cross(V((0, 0, 1)))
        side.normalize()
        front = side.cross(tangent).normalized()
        row = []
        for across, lift in [(-1.0, 0.0), (-.32, .62), (.38, .54), (1.0, 0.0), (.20, -.34), (-.45, -.25)]:
            row.append(s.vert(point + side * (across * width * scale) + front * (lift * width * scale),
                              bone, (across * .5 + .5, t)))
        rows.append(row)
    def pigment(j, k):
        if pattern and j in (2, 3) and k in (0, 3, 4):
            return pattern[(j + k) % len(pattern)]
        return tone
    s.lattice(rows, pigment)
    ridge_points = []
    for t in (.16, .34, .55, .74, .91):
        ridge_points.append(p0 * (1.0 - t) ** 2 + pc * (2.0 * t * (1.0 - t)) + p1 * t ** 2)
    s.cord(ridge_points, max(.0014, width * .045), tone, bone, sides=4, facing=side_hint)


def natural_head(s):
    """A disk is a shallow cup of radial plumage, continuous into the crown."""
    import random
    rng = random.Random(419)
    v = rng.uniform
    for label, tone in (("peacock", "204747"), ("lichen","49655d"),
                        ("mallow","f9e6c3"), ("cork","ca9465"),
                        ("cinereous","29302d"), ("barley","e4b984")):
        s.color(label, tone)
    s.base = "Neck"
    s.ellipsoid((0,-.047,1.194),(.28,.203,.195),"hazel",seg=28,lat=18)
    for band in range(4):
        for i in range(28):
            a=TAU*(i+.42*(band%2))/28
            nx,ny=sin(a),-cos(a)
            near=abs(nx)
            shade=rng.choice(["down","barley","wheat","almond","nutmeg"])
            s.plume((nx*.205,ny*.185-.06,1.26+band*.028),
                    (nx*.286,ny*.211-.065,1.035+.054*band+.147*near),
                    .035,shade,normal=(nx,ny,0),tip=.045,curve=.013,fine=True)
    s.base = "Head"
    s.ellipsoid((0,-.040,1.47),(.347,.311,.277),"cork",seg=48,lat=29)
    pale=["mallow","wheat","almond","warmdown","cream"]
    # Layered bark and blue-green contour plumes on the sides and back.
    for band in range(6):
        for j in range(48):
            a=TAU*(j+v(-.22,.22)+.4*(band%2))/48
            x,y=sin(a),-cos(a)
            if y<-.72 and band in (2,3,4):continue
            h=1.203+.071*band+.022*abs(x)+v(-.026,.02)
            width=.38-.047*(band/5.)**3
            shade=rng.choice(["peacock","lichen","peacock","nutmeg"] if (band+j//3)%3==0
                             else ["barley","cork","warmdown","mallow","hazel"])
            end=(x*width,y*width*.87-.064,h)
            start=(x*(width-.074),y*(width-.084)*.84-.04,min(1.716,h+.144))
            s.plume(start,end,v(.021,.037),shade,normal=(x,y,-.11),tip=.038,fine=True,curve=.018)
    # Warm heart-shaped base in the orbital plane. Upper rings shade the
    # brow, lower vanes follow the cheeks out and down to the little chin.
    for side, suffix in [(-1, "L"),(1, "R")]:
        s.ellipsoid((side*.136,-.282,1.461),(.185,.087,.164),"barley","Head",40,24)
        s.ellipsoid((side*.115,-.320,1.443),(.181,.065,.151),"warmdown","Head",40,24)
        s.ellipsoid((side*.127,-.349,1.469),(.145,.041,.125),"cream","Head",40,22)
        for band in reversed(range(5)):
            for i in range(45):
                a=(i+v(-.22,.22)+.43*(band%2))*TAU/45
                u,w=cos(a),sin(a)
                if u<-.57 and band>1 and w>-.52:continue
                x0,z0=.144+.072*u,1.49+.052*w
                x1=.144+(.096+.022*band)*u
                x1=max(-.014,x1-(.036+.006*band)*max(0.,-w))
                z1=1.493+(.090+.018*band)*w
                z1-=.030*max(0.,-w)*max(0.,-u)+.012*band*max(0.,u)
                z1+=v(-.011,.011)
                y0=-.402+.004*band
                y1=-.406+.010*band+.032*max(0.,u)**2+.005*v(-1.,1.)
                shade=rng.choice(pale)
                if band==4:shade=rng.choice(["barley","hazel","warmdown","cork"])
                if w>.58 and u>0 and band>1:shade=rng.choice(["cork","hazel","sable"])
                s.plume((x0*side,y0,z0),(x1*side,y1,z1),v(.010,.018),shade,"Head",
                        normal=(side*u*.21,-1.,w*.12),curve=.006,tip=.032,fine=True)
        # Guard hairs, temple fans and low cheek ruffles extend beyond the skull.
        for row in range(4):
            for i in range(20):
                u=i/19
                x=.249+.059*u+.013*row
                z=1.629-.326*u+v(-.026,.014)
                shade=rng.choice(["peacock","lichen","cinereous","sable"] if (row+i//4)%3==0
                                 else ["warmdown","barley","cork","hazel"])
                s.plume((side*(x-.084),-.299+.037*row,z+.075),
                        (side*(x+.031),-.202+.042*row,z-.058),
                        v(.013,.024),shade,"Head",normal=(side*.63,-1,0),tip=.035,curve=.017,fine=True)
        # Low, swept pyramids. The long primaries fan like a brush rather
        # than extending the skin of the skull into two upright horns.
        for band in range(4):
            for i in range(9):
                u=(i+v(-.28,.27))/9.
                p0=(side*(.112+.066*u),-.23-.028*band,1.596+.072*u)
                pc=(side*(.222+.036*u),-.237-.029*band,1.727+.073*u)
                tip=(side*(.323+.112*u+v(-.013,.013)),-.172-.035*band,
                     1.64+.139*u+.014*band+v(-.028,.012))
                shade=rng.choice([["barley","mallow","cork"],["cinereous","peacock","lichen"],
                                  ["cinereous","peacock","bark"],["lichen","peacock","mallow"]][band])
                curved_feather(s,p0,pc,tip,v(.014,.024),shade,"Head")
    # Crown rows descend in a V to the base of the beak. A short central
    # part conceals the meeting point of the two orbit discs.
    for j in range(6):
        for i in range(19):
            x=((i-9)+.47*(j%2))*.023
            side=1 if x>=0 else -1
            h=1.475+.039*j+abs(x)*.67
            if h>1.703:continue
            depth=-.416+max(0,h-1.52)*.46+.21*abs(x)
            shade=rng.choice(pale if j==0 else ["warmdown","barley","hazel"])
            if (i+2*j)%4 in (1,2) and j>0:shade=rng.choice(["peacock","lichen"])
            s.plume((x*1.14,depth+.079,min(1.733-.80*x*x,h+.074)),(x*.93,depth-.009,h-.025+v(-.013,.011)),
                    v(.014,.019),shade,"Head",normal=(.08*side,-1,.45),curve=.017,tip=.04,fine=True)
    for j in range(5):
        for i in range(28):
            x=(i-13.5+v(-.4,.4))*.0194
            z=1.185+.038*j+.259*abs(x)+v(-.016,.016)
            d=-.34-.011*j+abs(x)*.17
            shade=rng.choice(pale)
            if j<=1 and (i//3+j*2)%5==0:shade=rng.choice(["lichen","nutmeg","peacock"])
            s.plume((x*1.15,d+.031,z+.098),(x*.93,d-.014,z-.027),
                    v(.012,.024),shade,"Head",normal=(x,-1,-.35),tip=.042,curve=.012,fine=True)

def natural_eyes(s):
    """Inset amber corneas with genuine eye pivots and separate lid joints."""
    for side, suffix in [(-1,"L"),(1,"R")]:
        x = side*.144
        z = 1.491
        eye, lid, brow = "Eye."+suffix, "Lid."+suffix, "Brow."+suffix
        s.ellipsoid((x,-.393,z),(.085,.023,.065),"sable","Head",38,20)
        s.ellipsoid((x,-.401,z),(.077,.024,.053),"almond","Head",36,20)
        # A dark limbal ring persists, even as gaze moves.
        s.ellipsoid((x,-.428,z),(.058,.011,.056),"coffee",eye,48,22)
        rings=[]
        for radius,zoff in [(.19,.446),(.46,.443),(.58,.44),(.78,.437),(.88,.435),(.964,.433)]:
            ring=[]
            for k in range(64):
                t=k/64*TAU
                ring.append(s.vert((x+.056*radius*cos(t),-zoff,z+.053*radius*sin(t)),eye,(k/64,radius)))
            rings.append(ring)
        def amber(j,k):
            if j==0:return "coffee"
            if j==4:return "rind"
            return ("rind","honey","amber","golden","butter","honey","golden")[(k*7+k//4+j*2)%7]
        s.lattice(rings,amber,True)
        s.ellipsoid((x,-.449,z+.006),(.034,.012,.036),"pupil",eye,36,20)
        s.ellipsoid((x+.011,-.461,z+.022),(.006,.002,.006),"glint",eye,16,9)
        s.ellipsoid((x-.016,-.46,z-.003),(.002,.001,.002),"glint",eye,12,7)
        s.ellipsoid((x,-.424,z),(.084,.009,.063),"barley",lid,24,14)
        # The arch is highest on the outside. A hairline lower lid lifts
        # toward the temple. The two rings mask the round edge of the globe.
        for upper in (False,True):
            rows=[]
            edge=[]
            for k in range(33):
                t=k/32
                u=-1+2*t
                curve=sin(pi*t)**.70
                lift=.012*u+.056*curve if upper else .012*u-.041*curve-.005
                px=x+side*u*.08
                edge.append((px,-.459+.023*u*u,z+lift))
                row=[]
                for i in range(6):
                    blend=i/5
                    b=1. if upper else -1.
                    row.append(s.vert((px+side*blend*.025*u,-.456+.023*u*u+.058*blend**2,
                                       z+lift+b*blend*(.038 if upper else .048)), "Head",
                                      (2+t,1-blend)))
                rows.append(row)
            s.lattice(rows,lambda j,k:("cork" if k==0 else "barley" if k==1 else "mallow"),
                      flip=(side>0)==upper,wrap=False)
            s.cord(edge,[(.004+.005*sin(pi*j/32)) if upper else .003 for j in range(33)],
                   "black" if upper else "coffee","Head",7)
        for i in range(5):
            s.plume((side*.18,-.454,1.535-i*.004),(side*(.253-.004*i),-.404,1.542-.007*i),
                    .009,"ink","Head",normal=(side*.28,-1,.03),curve=.009,tip=.02,fine=True)
        for j in range(13):
            u=j/12
            s.plume((side*.058,-.399,1.547+.009*u),
                    (side*(.196+.076*u),-.41+.055*u,1.559+.070*u),
                    .012,("hazel","cork","nutmeg","warmdown","almond")[j%5],brow,
                    normal=(side*.27,-1,.15),curve=.017,tip=.034,fine=True)
        # A dark rim curls around the base of each nostril.
        s.cord([(side*.010,-.438,1.366),(side*.047,-.423,1.384),
                (side*.076,-.413,1.405),(side*.094,-.403,1.424)],
               [.005,.005,.003,.001],"coffee","Head",6)
    s.loft([(0,-.364,1.463,.024,.029),(0,-.397,1.433,.042,.051),
            (0,-.423,1.402,.051,.061),(0,-.444,1.365,.029,.046),
            (0,-.455,1.327,.005,.006)],"bill","Bill",sides=28)
    s.loft([(0,-.411,1.442,.016,.016),(0,-.455,1.410,.032,.032),
            (0,-.471,1.381,.023,.020),(0,-.468,1.344,.009,.009),
            (0,-.459,1.329,.002,.003)],"honey","Bill",sides=22)
    for side in [-1.,1.]:
        s.ellipsoid((side*.026,-.475,1.414),(.004,.002,.008),"coffee","Bill",12,8)


def inspect(path):
    data = path.read_bytes()
    if data[:4] != b"glTF":
        raise RuntimeError("not a binary glTF")
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    joints = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
    tris = sum(doc["accessors"][primitive["indices"]]["count"] // 3
               for mesh in doc["meshes"] for primitive in mesh["primitives"])
    animation = doc["animations"][0]
    duration = max(doc["accessors"][sampler["input"]]["max"][0]
                   for sampler in animation["samplers"])
    reference_path = ROOT / "native/project/assets/variants/cast/owl.glb"
    ref = reference_path.read_bytes()
    ref_doc = json.loads(ref[20:20 + struct.unpack_from("<I", ref, 12)[0]])
    ref_joints = [ref_doc["nodes"][i]["name"] for i in ref_doc["skins"][0]["joints"]]
    if joints != ref_joints:
        raise RuntimeError("joint list differs from authorized Owl variant")
    if animation["name"] != "Take" or abs(duration - 8.0) > 1e-5:
        raise RuntimeError("Take must be 8 seconds")
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data), "triangles": tris,
            "joints": len(joints), "joint_names_match_reference": joints == ref_joints,
            "animation": animation["name"], "seconds": duration,
            "reference_sha256": hashlib.sha256(ref).hexdigest()}


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = factory.Silversmith("owl")
    factory.stock(s)
    natural_palette(s)
    factory.skeleton(s, True)
    factory.tailoring(s, True)
    factory.wings(s, True)
    natural_head(s)
    natural_eyes(s)
    model, rig = s.realize()
    factory.animate(rig, True)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    model.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "owl-naturalist.blend"))
    glb = OUT / "owl-naturalist.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True,
        export_animations=True, export_animation_mode="SCENE", export_frame_range=True,
        export_force_sampling=True, export_yup=True, export_apply=False, export_materials="EXPORT",
        export_image_format="AUTO", export_cameras=False, export_lights=False)
    report = inspect(glb)
    (OUT / "build-report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("OWL_NATURALIST", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
