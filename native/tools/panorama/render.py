"""Render each 360 room with an isolated Godot world and rendering process."""
import argparse
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys
import tempfile

from check import BASE, SHELLS, PROJECT, ACTORS, poses, require, verify_file


def render(engine, out):
    from PIL import Image
    import numpy as np
    out.mkdir(parents=True, exist_ok=False)
    log = out.parent / (out.name + "-render.log")
    signature, captures = None, []
    with log.open("xb") as trace:
        for actor in ACTORS:
            with tempfile.TemporaryDirectory(dir=out) as name:
                folder=Path(name)
                cmd=[str(engine.resolve()),"--path",str(PROJECT),"--resolution","490x338",
                     "-s",str(Path(__file__).with_name("capture.gd").resolve()),"--","--rooms",str(SHELLS),
                     "--actors",actor,"--out",str(folder)]
                run = subprocess.run(cmd, cwd=BASE.parent, stdout=subprocess.PIPE,
                                     stderr=subprocess.STDOUT, timeout=180)
                trace.write(run.stdout)
                trace.flush()
                require(run.returncode==0 and b"ERROR:" not in run.stdout and b"SKY_DONE 1 []" in run.stdout,
                        actor + " render failed. See " + str(log))
                meta=json.loads((folder/"camera.json").read_bytes())
                row=poses(meta,[actor])[0]
                del meta["captures"]
                if signature is None:
                    signature=meta
                require(signature==meta,"mixed camera settings, adapter or engine")
                verify_file(SHELLS/(actor+".glb"),row["shell"])
                for suffix in ("png","jpg"):
                    current=folder/(actor+"."+suffix)
                    verify_file(current,row[suffix])
                    with Image.open(current) as im:
                        require(im.size==(4096,2048) and im.mode=="RGB",actor+" raster")
                        if suffix=="png":
                            a=np.asarray(im)
                            black=int(np.sum(np.max(a,axis=-1)==0))
                            gaps=int(np.sum((a[:,:,0]>200)&(a[:,:,1]<45)&(a[:,:,2]>200)))
                            # The actual lighting can include very dark surfaces.
                            # Reject large missing areas, never paint over them.
                            require(black<4096 and gaps<512,actor+" missing material or exposed world")
                            row["solid_black_pixels"]=black
                            row["magenta_alert_pixels"]=gaps
                    shutil.move(str(current),str(out/current.name))
                captures.append(row)
                print(actor, row["png"],row["solid_black_pixels"],flush=True)
    signature.update(captures=captures,process_scope="one per room")
    (out/"camera.json").write_text(json.dumps(signature,indent=2,sort_keys=True)+"\n")


if __name__=="__main__":
    os.umask(0o077)
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine",required=True,type=Path)
    parser.add_argument("--out",required=True,type=Path)
    options=parser.parse_args()
    render(options.engine,options.out.resolve())
