"""Package the registered lossless 360 plates separately from the runtime."""
import argparse
import os
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from check import ACTORS, TEST, SKIES, audit, require
import assemble

def pack(folder, output):
    audit(folder)
    prefix = "World-Circuit-Studio-RC7-Masters/"
    with TemporaryDirectory() as temp:
        root = Path(temp)
        for actor in ACTORS:
            shutil.copyfile(folder/(actor+".png"),root/(actor+".png"))
        shutil.copyfile(SKIES/"camera.json",root/"camera.json")
        shutil.copyfile(TEST/"report.json",root/"checks.json")
        (root/"README.md").write_text(
            "# World Circuit Studio · Room plates\n\n"
            "Private review. Fifteen 4096 × 2048 lossless RGB panoramas. View with a "
            "2:1 equirectangular viewer. Forward lies at the center facing −Z. "
            "Look right for +X and up for +Y. Rotate only at the documented eye. "
            "A moving camera requires the geometry in the source archive.\n\n"
            "The private source checkout includes the Blender scripts, shell meshes, "
            "Godot capture and independent marker checks. From that checkout, run "
            "`python3 -B native/tools/panorama/check.py --masters /path/to/this/folder`. "
            "The layers outside the original R1 framing remain proposals pending owner review. "
            "These plates contain no characters, desks, moving props or live displays.\n",
            encoding="utf-8")
        files = assemble.listing(root)
        (root/"SHA256SUMS").write_text("".join(info[1]+"  "+key+"\n" for key,info in files.items()))
        assemble.archive(root,output,prefix)
        with ZipFile(output) as z:
            require(z.testzip() is None,"master archive CRC")
            require(len(z.namelist())==len(files)+1,"master inventory")
            for name in assemble.paths(root):
                require(z.read(prefix+name.name)==name.read_bytes(),name.name)
    print(output.name,output.stat().st_size,assemble.digest(output))

if __name__=="__main__":
    os.umask(0o077)
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("masters",type=Path)
    parser.add_argument("destination",type=Path)
    args=parser.parse_args()
    pack(args.masters,args.destination)
