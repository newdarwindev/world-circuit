"""Optional audit of the separately preserved owner kit. Reads the archive without extraction."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sha = lambda b: hashlib.sha256(b).hexdigest()


def inspect(file):
    inputs = json.loads((ROOT/'reference/inputs.json').read_text())
    assert file.stat().st_size == inputs['kit']['bytes']
    assert sha(file.read_bytes()) == inputs['kit']['sha256']
    ref = ROOT/'reference/rc1'
    app = sha((ref/'World-Circuit.html').read_bytes())
    pins = {f.name:sha(f.read_bytes()) for f in ref.glob('*.html')}
    assert app=='bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec'
    assert pins['World-Circuit-C1.html']=='af05261fd5fdda51f3793c9df575d03e2bb854c53a525a098c6ea422b039d8b7'
    assert pins['AniAgents-World-Circuit-8.html']=='84c2c8f484b22ed9ca7b69353cb25a7209f7fccb0bda46e7bff742865bdb871d'
    with ZipFile(file) as z:
        names=z.namelist()
        assert len(names)==len(set(names))==599 and z.testzip() is None
        index='SOURCE-SHA256SUMS'
        index_sha=sha(z.read(index))
        assert index_sha=='3fbfafd5c3561a2d800652b5185da11bc2f66ef533133d4ecf11e05900256e4d'
        files={}
        for item in z.read(index).decode().splitlines():
            digest,name=item.split('  ',1)
            assert name not in files and sha(z.read(name))==digest,name
            files[name]=digest
        assert set(names)==set(files)|{index}
        assert all(pin in files.values() for pin in pins.values())
        assert (ref/'WORK-REGISTER.csv').read_bytes()==z.read('WORK-REGISTER.csv')
        lanes=list(csv.DictReader((ref/'WORK-REGISTER.csv').read_text().splitlines()))
        assert [row['id'] for row in lanes]==['G%02d'%i for i in range(1,9)]+['S%02d'%i for i in range(1,11)]
        d='work/validation/b17/'
        def read(name):
            obj=json.loads(z.read(d+name))
            assert obj['app_sha256']==app
            return obj
        initial,repeat=read('suite.json'),read('recheck-timed.json')
        assert initial['status']=='INCOMPLETE' and repeat['status']=='PASS'
        assert len(initial['cases'])==31 and len(repeat['cases'])==2
        pending={r['name'] for r in initial['cases'] if r['status']!='PASS'}
        assert pending=={r['name'] for r in repeat['cases']}=={'tour','camera-gate'}
        cases={}
        for batch in [initial,repeat]:
            for c in batch['cases']:
                if c['status']!='PASS':continue
                assert c['exit_code']==0 and c['name'] not in cases
                key=d+c['artifact']
                assert files[key]==c['sha256'],key
                result=json.loads(z.read(key))
                assert app in [result.get(k) for k in
                    ('app_sha256','appSha256','source_sha256','app_sha256_before')],key
                if 'status' in result:assert result['status']=='PASS'
                cases[c['name']]=c['sha256']
        assert len(cases)==31
        unit=read('units.json')
        assert unit['status']=='PASS' and len(unit['checks'])==30
        assert all(r['status']=='PASS' and r['exit_code']==0 for r in unit['checks'])
        circuit=read('standard-tour.json')
        assert circuit['status']=='PASS' and len(circuit['reloaded_rows'])==8
        assert len(set(circuit['reloaded_badges']))==8 and 'circuit-frame' in circuit['cosmetics']
        assert all(r['outcome']=='win' and not r['assisted'] for r in circuit['runs'])
        assert len({r['modeId'] for r in circuit['runs']})==8 and all('Won' in x for x in circuit['reloaded_rows'])
        return dict(status='PASS',scope='Historical RC1 bytes and saved reports only. No new browser or device result.',
            archive=inputs['kit'],source_index_sha256=index_sha,stages=pins,work_packages=len(lanes),
            browser_first_pass=29,first_pass_incomplete=sorted(pending),browser_after_repeat=len(cases),
            case_hashes=cases,source_groups=[r['name'] for r in unit['checks']],
            persisted=circuit['reloaded_badges'],cosmetics=circuit['cosmetics'])


if __name__=='__main__':
    os.umask(0o077)
    if not __debug__:raise RuntimeError('Enable assertions.')
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('archive',type=Path)
    cli.add_argument('out',type=Path)
    args=cli.parse_args()
    data=inspect(args.archive)
    args.out.parent.mkdir(parents=True,exist_ok=True)
    with args.out.open('x') as f:json.dump(data,f,indent=2,sort_keys=True);f.write('\n')
    print('RC1 records checked',data['archive']['entries'],data['browser_after_repeat'],len(data['source_groups']))
