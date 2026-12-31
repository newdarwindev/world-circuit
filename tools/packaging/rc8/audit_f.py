"""Private post-commit reconciliation independent of the assembly code."""
from pathlib import Path
import hashlib,json,subprocess,zipfile,os,csv
os.umask(0o077)
root=Path("releases")
kit=root/"F-RC8"
project=Path("committed")
work=Path("private/dec31")
def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""):h.update(chunk)
    return h.hexdigest()
def git(*args):
    return subprocess.check_output(["git","-C","committed",*args],text=True).strip()
def get(path):
    return json.loads(path.read_text())
rev=git("rev-parse","rc8-stage-f^{}")
manifest=get(kit/"Manifest.json")
assert manifest['revision']==rev=='6ec8af02e577531b366bf9adae99d5c40380f906'
assert sha(kit/"Source.zip")=="7a7b4f8baaebd25de8ee3a4b8a60a09e505714c42c5bb02988c5c3676171f018"
assert sha(root/"World-Circuit-RC6.zip")=="1c2cf7e00a26219bb982fbcdc0809c2e0c93e29b50388f2df9315452407a04f0"
assert sha(kit/'bridge/World-Circuit.html')==sha(root/'E-RC6/World-Circuit.html')
files={p.relative_to(kit).as_posix():sha(p) for p in kit.rglob('*') if p.is_file() and p.name!=".DS_Store"}
assert len(files)==676
with zipfile.ZipFile(root/"World-Circuit-RC8.zip") as z:
    entries=z.infolist()
    assert len(entries)==len(files)
    names=set()
    for info in entries:
        name=Path(info.filename).relative_to("World-Circuit-RC8").as_posix()
        assert name not in names
        names.add(name)
        with z.open(info) as f:
            h=hashlib.sha256()
            for piece in iter(lambda:f.read(1024*1024),b''):h.update(piece)
            assert h.hexdigest()==files[name]
        assert bool(info.external_attr >> 16 & 0o100)==bool((kit/name).stat().st_mode&0o100)
    assert names==set(files)
with zipfile.ZipFile(kit/"Source.zip") as z:
    names={n for n in z.namelist() if not n.endswith('/')}
    assert z.comment.decode()==rev and names==set(git('ls-tree','-r','--name-only',rev).splitlines())
    assert all(hashlib.sha256(z.read(n)).hexdigest()==manifest["source"][n][1] for n in names)
assert sha(root/'World-Circuit-Studio-RC8.mp4')=="b11dcd9cefa0c963c906de2ffcd9b448cff7844aca6a0e3128f030c672614cbf"
media={}
for name in ('Masters','Workshop'):
    p=root/f'World-Circuit-Studio-RC{7 if name=="Masters" else 8}-{name}.zip'
    with zipfile.ZipFile(p) as z:
        assert not z.testzip()
        media[name]=dict(sha256=sha(p),files=len(z.infolist()))
emails={}
for f in sorted((work/'reports').glob('*.json')):
    r=get(f)
    assert all(r['checks'][k] for k in ('sent','body','thread','cid','bytesMatched'))
    emails[f.stem]=dict(message=r['id'],thread=r['thread_id'],images=r['checks']['images'],status="SENT",human_receipt="UNKNOWN")
assert set(emails)>={'History','StageE','Studio','StageF','StageFStudio'}
tests=work/"rc8/packagedLive"
assert "RESULT true frames 15" in (tests/"arcade.log").read_text()
assert "MAP_DONE 19 []" in (tests/"map.log").read_text()
guide=json.loads((work/"rc8/seal-guide.log").read_text().splitlines()[-1])
assert not guide['errors'] and len(guide['profiles'])==2 and all(x['views']==42 for x in guide['profiles'])
assert (work/'rc8/fsck.txt').stat().st_size==0
timings=list(csv.DictReader((kit/"Evidence/Timing/frames.csv").open()))
assert len(timings)==20 and all(row['strict_outcome']=="FAIL" for row in timings)
t=[r for r in timings if r["run"]=="Default"]
assert "MAP_DONE 18 []" in (work/"rc8/packaged/map.log").read_text()
assert (work/"rc8/packaged/map/map.json").is_file() or any((work/"rc8/packaged/map").glob('*.json'))
assert len(list(csv.DictReader((kit/"CHANGES.csv").open())))==250
u=json.loads((work/"rc8/seal-ui.json").read_text().splitlines()[-1])
assert u["synthetic_only"] and not u["errors"] and u["human"]=="UNKNOWN" and len(u["checks"])==6
assert sha(root/"World-Circuit-RC7.zip")=="37fd0a255695a05485c7d6a1c57386ff6cbb2b992023a179d8c37005affd6aaa"
review=root/"Studio-Review-RC8"
for base in [review,review/"Session-A",review/"Session-B"]:
    for record in (base/'SHA256SUMS').read_text().splitlines():
        sig,name=record.split('  ',1)
        assert sha(base/name)==sig
assert get(review/"key.json")['revision']==rev
print("All archive bytes, bundle, clips and measurements reconciled",flush=True)
audit=dict(schema="wc-private-audit/1",date="2026-12-31",revision=rev,tag="rc8-stage-f",
           package_status="PASS",release_acceptance="BLOCKED",performance="FAIL",
           unknown=["blind identity review","physical mobile","human couch co-op","physical controllers","load at scale"],
           package_entries=len(files),archive_source_files=len(names),changed_files=len(list(csv.DictReader((kit/"CHANGES.csv").open()))),
           runtime_files=len(get(kit/"Runtime.json")['files']),preserved=manifest['preserved'],editorial_artifacts=media,
           source_rebuild="PASS",git_bundle_rebuild="PASS",automated=dict(headless=12,rendered=13,interactive=10,
           rc6_source_tests=319,packaged_map=19,negative_and_output_tests=14,strix_selected_checks=229,screenings=27,frame_probes=2832,failed_panel_probes=0),
           guide=guide,post_draw=dict(samples=sum(int(x["samples"]) for x in t),traces=t),
           mail=emails,distribution="Private only")
(root/"RC8-audit.json").write_text(json.dumps(audit,indent=2)+"\n")
register=[root/"World-Circuit-RC8.zip",kit/"Source.zip",kit/"Manifest.json",kit/"Runtime.json",root/"World-Circuit-RC8.bundle",
          root/"World-Circuit-Studio-RC8.mp4",root/"World-Circuit-Studio-RC8-Workshop.zip",root/"World-Circuit-Studio-RC7-Masters.zip",
          root/"RC8-audit.json"]
pins={p.relative_to(root).as_posix():sha(p) for p in register}
assert pins["World-Circuit-RC8.zip"]=="44fce3559a387ed7585c5185d523cc49a60b4aff9ca9ad091e6f9e0c0184d9a1"
lines=["World Circuit Studio RC8 | Stage F | Private review | 31 December 2026 UTC",
       "Commit "+rev,"Tag rc8-stage-f","Previous rc7-stage-f "+manifest['parent'],
       "1145 source files, 250 changes, 676 packaged files. Runtime rebuild and independent archive audit passed.",
       "The 16.667 ms requirement failed on both desktops. Public release, human acceptance and relay remain open.",
       "The Studio RC8 report "+emails['StageFRefine']['message']+" was sent with three images in the original 3D thread. Receipt remains unknown.",
       "SHA-256"]
receipt=root/"RC8-COMMIT.txt"
receipt.write_text("\n".join(lines+[v+"  "+k for k,v in pins.items()])+"\n")
pins[receipt.name]=sha(receipt)
(root/"RC8-SHA256SUMS").write_text("".join(v+"  "+k+"\n" for k,v in pins.items()))
print('PASS',rev,len(files),len(names),audit["changed_files"],audit['post_draw']['samples'],len(emails))
