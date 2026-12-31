"""Size actual engine receipts for the private offline guide and original-thread reports."""
from pathlib import Path
import json,hashlib,os,shutil,subprocess
os.umask(0o077)
B=Path("private/dec31")
D=B/"rc8/p19-B"
T=B/"rc8/p19-R"
X=B/"pilots/pilot19/strix/qualification"
A=B/"atelier"
S=B/"proofs/film1/frames"
K=Path("native/handoff/Images")
G=Path("evidence/f2")
K.mkdir(exist_ok=True,parents=True)
G.mkdir(exist_ok=True,parents=True)
index={}
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def include(name,src,w=1100,email=False):
    if isinstance(src,int):
        row=json.loads((S/"cut.json").read_text())["shots"][src]
        src=S/("%05d.jpg"%(row['first']+row['count']//2))
    dest=K/(name+".jpg")
    # Preserve full frames and their proportions. No compositing or annotation.
    if w==0:
        shutil.copyfile(src,dest)
    else:
        subprocess.run(["magick",str(src),"-resize",str(w)+"x>","-quality","91","-strip",str(dest)],check=True)
    origin=str(src.relative_to(B))
    index[name]={"image":dest.name,"sha256":sha(dest),"capture":origin,"capture_sha256":sha(src)}
    if email:
        msg=G/(name+".png")
        subprocess.run(["magick",str(src),"-resize","856x>","-strip",str(msg)],check=True)
        assert msg.stat().st_size<2000000
        print(name,msg.stat().st_size)
for name,source,width,mail in [
    ("cover",D/"switching/desk-portrait.png",1536,True),("circuit",D/"map/place-2.png",1100,True),
    ("win",D/"passport/result.png",1248,True),("restored",D/"passport/reopened.png",1100,False),
    ("live",D/"tracking/active.png",1248,True),("loss",D/"tracking/terminal.png",1100,False),
    ("visitors",X/"rounds/guests/two-guests.png",1100,True),("desk",D/"switching/room.png",1120,False),
    ("relay",X/"render/relay/room.png",1100,False),("director",T/"direction/program-inset.png",1200,False),
    ("orbital",X/"render/scouting/cat-back.png",900,False),("character",X/"render/gallery/fox-body.png",1160,True),
    ("owl",T/"portrait/owl-081.png",1280,True),("lowlight",T/"confidence/restored.png",1060,True),
    ("take",T/"survey/cat-cinema.png",1040,False),("table",D/"phones/otter-game.png",940,False),
    ("strportrait",X/"render/portrait/fox-081.png",1240,True),("frog3d",T/"portrait/frog-081.png",1280,True),
    ("blender",A/"director/final-checks/proof-output/proofs/final-owl-frame-048.png",780,False)]:
    include(name,source,width,mail)
for name in sorted((T/"turntable").glob("*.jpg")):
    key=name.stem
    include(key+"-angles",name,0)
    include(key+"-room",T/"standard"/(key+"-room.png"),864)
    outfit=T/"portrait"/(key+"-081.png")
    if outfit.exists():include(key+"-portrait",outfit,864)
assert len([k for k in index if k.endswith('-portrait')])==12
(K/"index.json").write_text(json.dumps(index,indent=2)+"\n")
