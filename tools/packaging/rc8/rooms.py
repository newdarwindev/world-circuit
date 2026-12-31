"""Private comparisons of the release room geometry."""
import importlib.util, sys, json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("hermitage", ROOT/"native/art/interiors/build.py")
art=importlib.util.module_from_spec(spec)
spec.loader.exec_module(art)
tag,*artists=sys.argv[sys.argv.index("--")+1:]
art.WORK=ROOT/"private/dec31/rc8"/tag
art.OUT=art.WORK/"project"/"sets"
art.OUT.mkdir(parents=True,exist_ok=True)
info=[]
for who in artists:
    art.create_room(who,art.ROOMS[who])
    data=art.export_room(who,art.ROOMS[who])
    info.append(data)
    print(who,data["triangles_pre_export"],flush=True)
(art.WORK/"stats.json").write_text(json.dumps(info,indent=2))
