"""Build the private RC8 handoff from a clean committed Git worktree."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import zipfile

import assemble as kit


def git(*args):
    return subprocess.check_output(["git","-C",str(kit.ROOT),*args],text=True).strip()


def source_inventory(source_zip):
    indexed = {}
    with zipfile.ZipFile(source_zip) as src:
        for item in src.infolist():
            if item.is_dir():
                continue
            key = item.filename
            kit.require(key not in indexed and ".." not in Path(key).parts and not key.startswith("/"), key)
            sha = hashlib.sha256(src.read(item)).hexdigest()
            kit.require(kit.digest(kit.ROOT/key)==sha, "worktree differs from commit " + key)
            indexed[key] = [item.file_size, sha]
    kit.require(set(git("ls-files","-z").split("\0")[:-1]) == set(indexed), "source file inventory")
    return indexed


def export(out, revision, reuse):
    runner = kit.NATIVE/"tools/assemble.py"
    subprocess.run([sys.executable,"-B",str(runner),"--reuse",str(reuse),"--out",str(out)],check=True)
    kit.duplicate(kit.NATIVE/"handoff",out)
    path = out/"Source.zip"
    git("archive","--format=zip","-o",str(path),revision)
    indexed = source_inventory(path)
    refs = json.loads((kit.ROOT/"Release/Manifest.json").read_bytes())["references"]
    kept = {"reference/rc1/AniAgents-World-Circuit-8.html":refs["R1"],
            "reference/rc1/World-Circuit-C1.html":refs["C1"],
            "reference/rc1/World-Circuit.html":refs["RC1"],
            "Release/World-Circuit.html":kit.GAME_SHA}
    for key,sha in kept.items():
        kit.require(indexed[key][1]==sha,key)
    diff = git("diff","--name-status","--no-renames",kit.PIN,revision)
    with (out/"CHANGES.csv").open("w",encoding="utf-8",newline="") as stream:
        writer = csv.writer(stream,lineterminator="\n")
        writer.writerow(["status","path","bytes","sha256"])
        for record in diff.splitlines():
            state, name = record.split("\t")
            kit.require(name.startswith("native/") or name == "README.md" or name.startswith("docs/checkpoints/F"),
                        "Unexpected non-studio change " + name)
            writer.writerow([state,name,*indexed.get(name,[0,""])])
    index = dict(schema="world-circuit-kit/1",stage="F",version=kit.VERSION,revision=revision,parent=kit.PIN,
                 date=git("show","-s","--format=%cI",revision),preserved=kept,source=indexed,files=kit.listing(out))
    kit.write_json(out/"Manifest.json",index)
    (out/"SHA256SUMS").write_text("".join(value[1]+"  "+name+"\n" for name,value in kit.listing(out).items()))
    print("Source",revision,len(indexed),"files. Manifest",kit.digest(out/"Manifest.json"),flush=True)


if __name__=="__main__":
    os.umask(0o077)
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--reuse",type=Path,required=True)
    parser.add_argument("--zip",type=Path)
    params=parser.parse_args()
    root=params.out.resolve()
    kit.require(not root.exists() and kit.ROOT not in root.parents,"Use a new output outside the worktree")
    kit.require(not git("status","--porcelain"),"Use a clean release worktree")
    rev=git("rev-parse","HEAD")
    kit.require(git("merge-base",rev,kit.PIN)==kit.PIN and rev!=kit.PIN,"Wrong source lineage")
    export(root,rev,params.reuse)
    subprocess.run([sys.executable,"-B",str(root/"verify.py")],check=True)
    if params.zip:
        kit.archive(root,params.zip,"World-Circuit-RC8/")
        print("Desktop ZIP",kit.digest(params.zip))
