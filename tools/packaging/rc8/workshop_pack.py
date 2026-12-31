import os,json,sys,shutil,hashlib,zipfile
from pathlib import Path
os.umask(0o077)
sys.path.insert(0,'native/tools')
from assemble import archive,listing,digest
source=Path('private/dec31/atelier/workshop-rc8')
out=Path("private/dec31/rc8/Workshop")
out.mkdir()
docs=json.loads((source/"manifest.json").read_text())
assert docs['count']==len(docs["reviews"])==17 and docs['all_valid']
cast=json.loads(Path('native/handoff/Evidence/Art/cast.json').read_text())['actors']
for item in docs["reviews"]:
    who=item["actor"]
    assert item["offline_reopen_verified"] and item["source_sha256"]==digest(Path(item["source"]))
    assert item["triangles"]==(cast[who]['levels'][0]['triangles'] if not who.endswith('-s3') else {'owl-s3':111978,'frog-s3':80996}[who])
    assert item["rig_count"]==1 and abs(item["duration_seconds"]-8)<1e-5
    for asset in ('blend','proof'):
        name=Path(item[asset])
        assert not name.is_absolute() and '..' not in name.parts and digest(source/name)==item[asset+"_sha256"]
        (out/name).parent.mkdir(exist_ok=True)
        shutil.copyfile(source/name,out/name)
shutil.copyfile(source/'manifest.json',out/'manifest.json')
shutil.copyfile(source/'manifest.json',Path("native/handoff/Evidence/Blender/workshop.json"))
shutil.copyfile("native/art/workshop/README.md",out/"README.md")
shutil.copyfile("native/docs/CREDITS.md",out/"CREDITS.md")
shutil.copyfile("private/dec31/rc8/workshop-print.jpg",out/"Contact-sheet.jpg")
lines=[record[1]+'  '+key for key,record in listing(out).items()]
(out/"SHA256SUMS").write_text("\n".join(lines)+"\n")
dest=Path("releases/World-Circuit-Studio-RC8-Workshop.zip")
archive(out,dest,"World-Circuit-Workshop/")
with zipfile.ZipFile(dest) as z:
    assert len(z.infolist())==39 and z.testzip() is None
    for path in z.namelist():assert hashlib.sha256(z.read(path)).hexdigest()==digest(out/Path(path).relative_to("World-Circuit-Workshop"))
print('Workshop',dest.stat().st_size,digest(dest))
