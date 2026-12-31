"""Verify this local release and rebuild it in a temporary directory. No browser is required."""
from pathlib import Path, PurePosixPath
import csv
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import zipfile


def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def members(archive):
    seen=set()
    for obj in archive.infolist():
        name=obj.filename
        assert name not in seen and name==str(PurePosixPath(name)),name
        assert not name.startswith('/') and '..' not in PurePosixPath(name).parts
        assert '\\' not in name and not obj.is_dir() and obj.file_size<=64000000
        assert (obj.external_attr>>16)&0o170000==0o100000
        seen.add(name)
        yield name


def verify(root):
    if not __debug__:
        raise ValueError('Run without Python optimization to enable checks.')
    os.umask(0o077)
    sums={}
    for line in (root/'SHA256SUMS').read_text().splitlines():
        digest,path=line.split('  ',1)
        assert path not in sums,path
        sums[path]=digest
    actual={p.relative_to(root).as_posix():sha(p) for p in root.rglob('*')
        if p.is_file() and p.name!='.DS_Store' and p.relative_to(root).as_posix()!='SHA256SUMS'}
    assert actual==sums,sorted(set(actual.items())^set(sums.items()))[:8]
    m=json.loads((root/'Manifest.json').read_text())
    assert m['sealed']=={k:v for k,v in sums.items() if k!='Manifest.json'}
    assert m['app_sha256']==sums['World-Circuit.html']
    assert m['rollback']['sha256']==sums['Rollback.html']
    reference='84c2c8f484b22ed9ca7b69353cb25a7209f7fccb0bda46e7bff742865bdb871d'
    assert m['references']['R1']==reference
    lanes=list(csv.DictReader((root/'WORK-REGISTER.csv').read_text().splitlines()))
    assert [r['id'] for r in lanes]==['G%02d'%i for i in range(1,9)]+['S%02d'%i for i in range(1,11)]
    assert all(r['build']==m['app_sha256'] and r['state'] in ('READY','UNKNOWN','BLOCKED') for r in lanes)
    files={}
    with tempfile.TemporaryDirectory(prefix='world-circuit-') as folder:
        destination=Path(folder)
        with zipfile.ZipFile(root/'Source.zip') as archive:
            for name in members(archive):
                payload=archive.read(name)
                files[name]=hashlib.sha256(payload).hexdigest()
                file=destination/name
                file.parent.mkdir(exist_ok=True,parents=True)
                file.write_bytes(payload)
        assert m['source']==files
        assert sha(destination/'reference/rc1/AniAgents-World-Circuit-8.html')==reference
        assert sha(destination/'reference/rc1/World-Circuit.html')==m['references']['RC1']
        assert sha(destination/'reference/rc1/World-Circuit-C1.html')==m['references']['C1']
        assert sha(destination/'tools/release_verify.py')==sums['verify.py']
        changes=list(csv.DictReader((root/'CHANGES.csv').read_text().splitlines()))
        assert {row['path'] for row in changes if row['current']}==set(files)
        assert all(files.get(row['path'],'')==row['current'] for row in changes)
        subprocess.run([sys.executable,'-B','tools/source_gate.py',str(root)],cwd=destination,check=True)
        if m['stage']>='E':
            subprocess.run([sys.executable,'-B','tools/research_lab.py',str(root/'Circuit-Lab.html'),'--check'],
                           cwd=destination,check=True)
            subprocess.run(['node','--max-old-space-size=384','research/qualification/circuit/tapes.cjs','--check'],
                           cwd=destination,check=True)
            lab=json.loads((root/'Evidence/lab/lab.json').read_text())
            assert lab['status']=='PASS' and lab['viewer_sha256']==sums['Circuit-Lab.html']
            assert lab['app_sha256']==m['app_sha256']
    print('Verified',m['revision'],len(sums),'release files,',len(files),'source entries,',
        len(lanes),'work packages, rollback',m['rollback']['label'])


if __name__=='__main__':
    verify(Path(__file__).resolve().parent)
