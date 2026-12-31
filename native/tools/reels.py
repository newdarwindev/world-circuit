"""Rebuild film derivatives from the owner-held 15-actor recovery set."""
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    os.umask(0o077)
    base=Path(__file__).resolve().parents[1]
    ref=Path(sys.argv[1]).resolve()
    frame_dir=Path(sys.argv[2]).resolve()
    archive=base/'project/reels'
    archive.mkdir(parents=True,exist_ok=True)
    rows=list(csv.DictReader((ref/'comparison.csv').open()))
    assert len(rows)==45
    records=[]
    with tempfile.TemporaryDirectory() as work:
        codec=Path(work)/'encoder'
        flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','theoraenc','ogg'],text=True))
        subprocess.run(['cc','-O2',str(base/'tools/silent_reel.c'),*flags,'-o',str(codec)],check=True)
        for row in rows:
            file=(ref/row['filename']).resolve()
            animal=row['animal']
            assert re.fullmatch('[a-z]+',animal)
            assert file.is_relative_to(ref) and sha(file)==row['sha256']
            if row['variant']!='temporal':
                continue
            manifest=(ref/row['manifest']).resolve()
            assert manifest.is_relative_to(ref)
            detail=json.loads(manifest.read_text())
            png=frame_dir/(animal.title()+'.png')
            frame=frame_dir/(animal.title()+'.jpg')
            assert sha(frame)==detail['composition_keyframe_sha256']
            assert sha(png if png.is_file() else frame)==detail['identity_sha256']
            dest=archive/(animal+'.ogv')
            if not dest.is_file():
                tmp=dest.with_suffix('.tmp')
                with tmp.open('wb') as out, subprocess.Popen(
                        ['ffmpeg','-v','error','-threads','2','-i',str(file),'-an','-pix_fmt','yuv420p',
                         '-threads','1','-f','rawvideo','-'],stdout=subprocess.PIPE) as ff:
                    subprocess.run([str(codec)],stdin=ff.stdout,stdout=out,check=True)
                    assert ff.wait()==0
                tmp.replace(dest)
            desc=json.loads(subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries',
                'stream=codec_type,codec_name,r_frame_rate,nb_read_frames,width,height,duration','-of','json',str(dest)]))['streams']
            assert len(desc)==1 and desc[0]['codec_name']=='theora' and float(desc[0]['duration'])==8,desc
            assert desc[0]['width']==1280 and desc[0]['height']==720 and desc[0]['r_frame_rate']=='24/1' and int(desc[0]['nb_read_frames'])==192,desc
            records.append(dict(actor=animal,sha256=sha(dest),source_sha256=row['sha256'],file=dest.name,
                identity=detail['identity_status'],identity_sha256=detail['identity_sha256'],
                r1_sha256=detail['composition_keyframe_sha256'],fps=24,frames=192,silent=True))
            print('Verified',animal,flush=True)
    assert len(records)==len({r['actor'] for r in records})==15
    (archive/'sources.json').write_text(json.dumps(records,indent=2)+'\n')
if __name__=='__main__':
    main()
