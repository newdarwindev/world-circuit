"""Assemble a private, local review. Source media stays out of the Git package."""
import argparse
import hashlib
import json
import os
import random
import shutil
import zipfile
from pathlib import Path
from ratings import validate_key

HERE=Path(__file__).resolve().parent
PAYLOAD="080684491ab36c6399910ed2342e2b24f934c0ee5d2411bd1632cfc113bcf2f4"


def need(condition,message):
    if not condition:
        raise ValueError(message)


def write(path,obj):
    path.write_text(json.dumps(obj,ensure_ascii=False,indent=2)+"\n")


def read(path):
    return json.loads(path.read_text())


def digest(path):
    h=hashlib.sha256()
    with path.open("rb") as s:
        for block in iter(lambda:s.read(1048576),b""):
            h.update(block)
    return h.hexdigest()


def copy(source,destination,pin=None):
    need(source.is_file() and not source.is_symlink() and not destination.exists(),str(source))
    if pin:
        need(digest(source)==pin,"Source verification "+str(source))
    destination.parent.mkdir(exist_ok=True,parents=True)
    shutil.copyfile(source,destination)
    if pin:
        need(digest(destination)==pin,"Copied media "+str(destination))


def render_page(path,destination,config):
    page=path.read_text()
    need(page.count("__SESSION__")==1,"template configuration")
    destination.write_text(page.replace("__SESSION__",json.dumps(config,ensure_ascii=True).replace("<","\\u003c")))


def stamp(root):
    files=[p for p in sorted(root.rglob("*")) if p.is_file() and p!=root/"SHA256SUMS"]
    (root/"SHA256SUMS").write_text("".join(digest(p)+"  "+p.relative_to(root).as_posix()+"\n" for p in files))


def package(directory,target):
    with zipfile.ZipFile(target,"x",compression=zipfile.ZIP_DEFLATED) as z:
        for p in sorted(directory.rglob("*")):
            if p.is_file():
                name=directory.name+"/"+p.relative_to(directory).as_posix()
                info=zipfile.ZipInfo(name,(2026,12,31,15,0,0))
                info.create_system=3
                info.external_attr=0o100600<<16
                info.compress_type=zipfile.ZIP_STORED if p.suffix in (".mp4",".jpg",".png") else zipfile.ZIP_DEFLATED
                with p.open("rb") as src,z.open(info,"w") as dst:
                    shutil.copyfileobj(src,dst,1048576)
    with zipfile.ZipFile(target) as z:
        need(z.testzip() is None,"ZIP integrity")


def prepare(kit,work,destination,reference,seed):
    manifest=read(kit/"Manifest.json")
    need(manifest["version"]=="RC8" and manifest["stage"]=="F", "Wrong release")
    need(digest(kit/"Evidence/Payload.sha256")==PAYLOAD, "Unexpected project payload")
    REV=manifest["revision"]
    refs={r["actor"]:r for r in read(kit/"project/reels/sources.json")}
    clips={kind:{r["artist"]:r for r in read(work/kind/"reports.json")} for kind in ("room","portrait")}
    names=sorted(refs)
    need(len(names)==15 and sorted(clips["room"])==names and set(clips["portrait"])==
         {k for k,v in refs.items() if v["identity_sha256"]!=v["r1_sha256"]},"Wrong scope")
    destination.mkdir(parents=True)
    rng=random.Random(seed)
    assignments={}
    codes=rng.sample(range(100000,999999),30)
    for i,session in enumerate(("A","B")):
        order=names.copy()
        rng.shuffle(order)
        if i:
            while any(a==b["artist"] for a,b in zip(order,assignments["A"])):
                rng.shuffle(order)
        jobs=[]
        folder=destination/("Session-"+session)
        folder.mkdir()
        for j,actor in enumerate(order):
            code="T"+str(codes[15*i+j])
            pin=clips["room"][actor]["sha256"]
            jobs.append(dict(code=code,artist=actor,sha256=pin))
            copy(work/"room-final"/actor/"000.jpg",folder/"media"/(code+"-poster.jpg"))
            copy(work/"room"/(actor+".mp4"),folder/"media"/(code+".mp4"),pin)
            copy(kit/"project/plates"/(actor+".jpg"),folder/"media"/(code+".jpg"),refs[actor]["r1_sha256"])
        assignments[session]=jobs
        config=dict(session=session,revision=REV,codes=[item["code"] for item in jobs])
        render_page(HERE/"screening.html",folder/"Review.html",config)
        for file in ("bold.ttf","regular.ttf","OFL.txt"):
            copy(kit/"project/fonts"/file,folder/"type"/file)
        (folder/"Readme.txt").write_text("World Circuit · Private screening\nExtract the complete folder. Open Review.html offline. Keep drafts and scores private. Export the final JSON for the owner.\n")
        stamp(folder)
    key={"schema":"studio-blind-key/1","revision":REV,"assignments":assignments}
    validate_key(key)
    write(destination/"key.json",key)
    for filename in ("ratings.py","test_ratings.py","README.md"):
        copy(HERE/filename,destination/filename)
    for kind in ("room","portrait"):
        copy(work/(kind+"-final")/"captures.json",destination/"Evidence"/(kind+"-frames.json"))
        copy(work/kind/"reports.json",destination/"Evidence"/(kind+"-media.json"))
        for who,record in clips[kind].items():
            sub="assets/variants/cast" if kind=="portrait" and who in ("owl","frog") else "cast"
            need(digest(kit/"project"/sub/(who+".glb"))==record["rig_sha256"],who+" rig mismatch")
    room_codes={r["artist"]:r["code"] for r in assignments["A"]}
    choices=[]
    for actor in names:
        profile=actor in clips["portrait"]
        entry={"name":actor,"room":room_codes[actor],"hasPortrait":profile,"hasReference":bool(reference and profile)}
        if profile:
            copy(work/"portrait-final"/actor/"000.jpg",destination/"Portraits"/(actor+"-poster.jpg"))
            copy(work/"portrait"/(actor+".mp4"),destination/"Portraits"/(actor+".mp4"),clips["portrait"][actor]["sha256"])
            if reference:
                copy(reference/(actor.capitalize()+".png"),destination/"Owner-art"/(actor+".png"),refs[actor]["identity_sha256"])
        copy(kit/"Images"/(actor+"-angles.jpg"),destination/"Geometry"/(actor+".jpg"))
        choices.append(entry)
    render_page(HERE/"owner.html",destination/"Owner.html",dict(revision=REV,choices=choices))
    write(destination/"Evidence"/"review.json",dict(revision=REV,seed=seed,frames=5184,clips=27,room=15,
            portrait=12,owner_reference_included=bool(reference),human_scores="UNKNOWN",identity_approval="UNKNOWN"))
    stamp(destination)
    print("Ready for independent human review",destination.name)


if __name__=="__main__":
    os.umask(0o077)
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit",type=Path,required=True)
    parser.add_argument("--work",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--owner-art",type=Path)
    parser.add_argument("--seed",default=202612311521,type=int)
    parser.add_argument("--zip",type=Path)
    args=parser.parse_args()
    prepare(args.kit,args.work,args.out,args.owner_art,args.seed)
    if args.zip:
        package(args.out,args.zip)
        print(digest(args.zip),args.zip.name)
