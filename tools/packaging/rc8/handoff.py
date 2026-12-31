"""Copy only stage F game evidence with portable paths into the handoff."""
import json,sys,re,hashlib,os,shutil,csv,subprocess
from pathlib import Path
os.umask(0o077)
assert (Path.cwd()/"native/tools").is_dir()
sys.path.insert(0,'native/tools')
from check_outputs import validate_output
D=Path("private/dec31")
A=D/"atelier"
Q=D/"rc8"
R=Path("native/handoff")
V=R/"Evidence"
P=D/"pilots/pilot19"
DIG="ad11fd66a254e02ec5d31a791dc8ae64d5422a6a345ca35f54dfce7973aec705"
PAY="080684491ab36c6399910ed2342e2b24f934c0ee5d2411bd1632cfc113bcf2f4"

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def write(path,data):
    path.parent.mkdir(parents=True,exist_ok=True)
    text=data if isinstance(data,str) else json.dumps(data,indent=2,ensure_ascii=False)+"\n"
    assert not any(q in text for q in ["/Users/","/home/","/private/var/","file:///"]),path
    path.write_text(text)

def include(file,path):
    text=file.read_text()
    if file.suffix==".json": json.loads(text)
    write(V/path,text)
    assert digest(file)==digest(V/path),file

def table(path,columns,rows):
    with path.open("w",encoding="utf-8",newline="") as stream:
        w=csv.writer(stream,lineterminator="\n")
        w.writerow(columns)
        w.writerows(rows)

def collect():
    assert digest(P/"SHA256SUMS")==PAY
    include(P/"SHA256SUMS","Payload.sha256")
    rows=[]
    for suffix,lane,count in [("h","Headless",12),("r","Rendered",13),("b","Rounds",10)]:
        origin=Q/("p19-"+suffix.upper())
        index=json.loads((origin/"outputs.json").read_text())
        assert index["passed"] and index["project_sha256"]==DIG and len(index["results"])==count
        include(origin/"outputs.json",f"Lion/{lane}/outputs.json")
        for name,info in index["results"].items():
            assert not info["problems"] and info["exit"]==0
            sources=[p for p in (origin/name).glob("*.json") if not p.name.startswith('truncated.')]
            if not sources:
                assert name in ('desk','desk-render')
            for path in sources:
                data=json.loads(path.read_text())
                assert not validate_output(name,data),name
                assert info["outputs"][path.name]==digest(path)
                include(path,f"Lion/{lane}/{name}/{path.name}")
            target="outputs.json" if not sources else f"{name}/{sources[0].name}"
            rows.append(["Lion",lane,name,"PASS",len([v for v in info["outputs"] if v.endswith(('.png','.jpg'))]),f"Evidence/Lion/{lane}/{target}"])
    for group in ("render","rounds"):
        origin=P/"strix/qualification"/group
        index=json.loads((origin/"outputs.json").read_text())
        assert index["passed"] and index["project_sha256"]==DIG
        include(origin/"outputs.json","Strix/"+group+"-outputs.json")
        for job,info in index["results"].items():
            file,=list((origin/job).glob("*.json"))
            data=json.loads(file.read_text())
            assert not validate_output(job,data),job
            log=(file.parent/"engine.log").read_text()
            assert "ERROR:" not in log and "SCRIPT ERROR:" not in log
            assert digest(file)==info["outputs"][file.name]
            include(file,"Strix/"+job+".json")
            rows.append(["Strix",group,job,"PASS",len(list(file.parent.glob("*.png"))),"Evidence/Strix/"+job+".json"])
    for n in "abc":
        src=Q/("probe19-"+n)
        assert json.loads((src/"outputs.json").read_text())["project_sha256"]==DIG
        include(src/"confidence/confidence.json","Recovery/Repeat-"+n+".json")
    include(Q/"pilot18-R/confidence/confidence.json","Recovery/Prior-failure.json")
    include(P/"strix/game-check.log","Strix/pipe.txt")
    include(Q/"gestures.json","Art/gestures.json")
    include(Q/"casement-final.json","Art/windows.json")
    include(A/"workshop-rc8/manifest.json","Blender/workshop.json")
    series=[
        (Q/"verified-cast.json","Art/cast.json"),
        (Q/"verified-regalia.json","Art/regalia.json"),
        (Q/"motion-evidence.json","Art/motion.json"),
        (A/"fitting/baseline/grip.json","Art/grip-before.json"),
        (A/"panorama/qa/report.json","Art/panorama.json"),
        (A/"director/final-checks/summary.json","Blender/summary.json"),
        (A/"director/final-checks/blender-proof-verification.json","Blender/proof.json"),
        (A/"director/final-checks/exchange-verification.json","Blender/exchange.json"),
        ]
    for file,path in series: include(file,path)
    for key in ("browser","perf"):
        text=(Q/"bridge-f"/(key+".log")).read_text()
        write(V/"Bridge"/(key+".json"),json.loads(text[text.index('{'):]))
    include(Q/"bridge-f/journal.log","Bridge/journal.txt")
    table(V/"Native-runs.csv",["host","group","job","outcome","generated_images","record"],rows)
    print(len(rows),"groups recorded")

def times(pilot,station,folder):
    src=D/"pilots"/pilot/station/folder
    label="RC7-default" if pilot=="pilot16" else "Default"
    dest=V/"Timing"/label/station.capitalize()
    dest.mkdir(parents=True,exist_ok=True)
    listing={}
    for p in sorted(src.glob("*.csv"))+[src/"manifest.json"]:
        assert all(s not in p.read_text() for s in ("/Users/","/home/"))
        shutil.copyfile(p,dest/p.name)
        listing[p.name]=digest(p)
    assert len(listing)==6
    sums=src/"raw.sha256"
    if sums.exists():
        for row in sums.read_text().splitlines():
            sha,name=row.split("  ",1)
            if name in listing: assert sha==listing[name],name
    write(dest/"measurements.sha256","".join(f"{v}  {k}\n" for k,v in listing.items()))
    result=subprocess.run([sys.executable,"-B","native/tests/frame_times/analyze.py",str(dest)],capture_output=True,text=True)
    if result.returncode: raise RuntimeError(result.stdout[-500:]+result.stderr[-500:])
    print(station,label,result.stdout.splitlines()[1])
    return json.loads((dest/"analysis.json").read_text())["cases"]

if __name__=="__main__":
    if 'collect' in sys.argv:collect()
    if 'prior' in sys.argv:
        for key in ('lion','strix'):times('pilot16',key,'isolated')
    if 'final' in sys.argv:
        for key in ('lion','strix'): times('pilot19',key,'isolated')
