"""Write a local, read-only showcase of a verified build. No server is used."""
import hashlib
import json
from pathlib import Path
import os
import re
import sys
ROOT = Path(__file__).resolve().parents[1]


def prepare(build, out, label):
    os.umask(0o077)
    assert re.fullmatch(r'[a-zA-Z0-9 .-]{3,46}', label)
    blob = (build/'World-Circuit.html').read_bytes()
    digest = hashlib.sha256(blob).hexdigest()
    assert digest == json.loads((build/'build.json').read_text())['sha256']
    out.mkdir(exist_ok=True, parents=True)
    def save(name, contents):
        scratch=out/(name+'.new')
        scratch.write_bytes(contents)
        scratch.replace(out/name)
    save('World-Circuit-Viewer.html', (ROOT/'src/presentation/showroom.html').read_bytes())
    args=json.dumps([label,blob.decode(),digest],ensure_ascii=True,separators=(',',':'))
    save('game-'+digest+'.js', ('wcDeliver(...'+args+');\n').encode())
    save('current.js', ('wcCandidate('+json.dumps(label)+',"'+digest+'");\n').encode())
    return digest


if __name__=='__main__':
    print(prepare(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3]))
