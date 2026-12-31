"""Rebuild a frozen game in a fresh folder. Check bindings, syntax, and offline unit cases."""
import argparse
import hashlib
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def run(cmd, cwd, data=None):
    result=subprocess.run(cmd,cwd=cwd,input=data,text=True,capture_output=True,
        env={**os.environ,'PYTHONDONTWRITEBYTECODE':'1','NO_COLOR':'1'})
    if result.returncode:
        raise AssertionError((cmd, result.stdout[-1500:], result.stderr[-1500:]))
    return result.stdout


class Audit(HTMLParser):
    def __init__(self, source):
        super().__init__(convert_charrefs=False)
        self.scripts=[]
        self.ids=set()
        self.in_script=False
        self.frames=[]
        self.feed(source)
        self.close()

    def handle_starttag(self, tag, attrs):
        attrs=dict(attrs)
        identifier=attrs.get('id')
        if identifier:
            assert identifier not in self.ids,("duplicate element id",identifier)
            self.ids.add(identifier)
        for key in ('src','href','action','poster'):
            value=attrs.get(key)
            if value:
                assert value.startswith(('#','data:')),('unexpected URL',tag,key,value[:64])
        if tag=='script':
            assert not attrs.get('src')
            self.in_script=True
            self.scripts.append('')
        if tag=='iframe':
            self.frames.append(attrs.get('sandbox'))

    def handle_data(self, data):
        if self.in_script:
            self.scripts[-1]+=data

    def handle_endtag(self, tag):
        if tag=='script':
            self.in_script=False


def check_outputs(root, build, expected):
    report=json.loads((build/'build.json').read_text())
    assert report==expected,'Different regenerated manifest'
    main=build/'World-Circuit.html'
    assert digest(main)==expected['sha256']
    assert main.stat().st_size==expected['bytes']
    output={'main':digest(main),'independent':{},'scripts':0}
    assert len(expected['standalone'])==8
    assert set(expected['standalone'])=={r['mode_id'] for r in expected['games']}
    for mode,sha in {'hub':expected['sha256'],**expected['standalone']}.items():
        path=main if mode=='hub' else build/'Games'/(mode+'.html')
        assert digest(path)==sha
        text=path.read_text()
        page=Audit(text)
        assert page.scripts,mode
        for script in page.scripts:
            run(['node','--check'],root,script)
            output['scripts']+=1
        if mode=='hub':
            assert page.frames==['allow-scripts']
            assert 'WCRevision=' in text and 'wcSnapshot' in text
        else:
            assert not page.frames
            assert 'WCGame.raf(' in text and ('WCGame.observe(' in text or 'WCGame?.observe' in text),mode
            assert '/* WC_' not in text and '/*C1_LAUNCH*/' not in text
            output['independent'][mode]=digest(path)
    return output


def verify(root,build,tests=True):
    expected=json.loads((build/'build.json').read_text())
    for key,sha in expected['sources'].items():
        assert digest(root/key)==sha,key
    for mode in expected['games']:
        selected=mode['mode_id'] in expected['live_modes']
        game_root=build/'source' if not selected and (build/'source').is_dir() else root
        path=game_root/'src'/'games'/mode['mode_id']/'index.html'
        assert digest(path)==mode['source_sha256'],mode['mode_id']
    with tempfile.TemporaryDirectory(prefix='wc-verify-') as scratch:
        dest=Path(scratch)/'rebuilt'
        run([sys.executable,'-B','tools/build.py','--stage',expected['stage'],'--standalone',
             '--modes',','.join(expected['live_modes']),'--out',str(dest)],root)
        observed=check_outputs(root,dest,expected)
        files=sorted(x.relative_to(dest) for x in dest.rglob('*') if x.is_file())
        for path in files:
            assert (build/path).read_bytes()==(dest/path).read_bytes(),path
        observed['reproduced']=[str(x) for x in files]
    if tests:
        paths=[]
        for sub in ('contracts','save','hub','runtime'):
            paths.extend(sorted(str(p.relative_to(root)) for p in (root/'tests'/sub).glob('*.test.js')))
        if expected['stage']>='B':
            paths.extend(sorted(str(p.relative_to(root)) for p in (root/'tests/stages').glob('*.test.js')))
            paths.extend(['tests/conformance/stage_b_review.test.js','tests/game-mutation/ballot.test.cjs',
                          'tests/integration/ballot-scale/ballot-scale.test.cjs'])
            if 'camera-tag' in expected['live_modes']:
                paths.append('tests/camera-tag/compose/test.js')
            if 'windowball' in expected['live_modes']:
                paths.append('tests/windowball/transfer_pairs.mjs')
            if 'director-cut' in expected['live_modes'] and (root/'tests/director-cut/game.cjs').exists():
                run(['node','tests/director-cut/game.cjs'],root)
                observed['director_synthetic']='PASS'
        if expected['stage']>='C':
            paths.extend(str(p.relative_to(root)) for p in sorted((root/'tests/scene').glob('*.test.js')))
        if expected['stage']>='D':
            paths.extend(str(p.relative_to(root)) for d in ('rules','quarry','tour')
                         for p in sorted((root/'tests'/d).glob('*.test.js')))
            paths.extend(['tests/windowball/trail/trail.test.mjs','tests/quarry/reducer.test.cjs'])
        if expected['stage']>='E':
            for pattern in ('bots/g*/*.test.js','bots/common/*.test.js','bots/circuit/*.test.js',
                            'qualification/mimic/test.js','qualification/circuit/*.test.cjs'):
                group=sorted((root/'research').glob(pattern))
                assert group,pattern
                paths.extend(str(p.relative_to(root)) for p in group)
            for cmd in (['node','tests/integration/mimic-parity/run-v2.cjs','--check'],
                        ['node','research/bots/check-active-evidence.js'],
                        [sys.executable,'-B','tests/qualification/e-audit/check.py'],
                        [sys.executable,'-B','tests/qualification/e-audit/paired.py','--check'],
                        [sys.executable,'-B','tests/qualification/e-audit/check.py','--self-test'],
                        [sys.executable,'-B','tests/qualification/e-audit/paired.py','--self-test']):
                run(cmd,root)
            observed['research']='PASS · pins, ledger reconciliation, native VM parity and negative probes'
        assert paths,'Missing unit tests'
        output=run(['node','--test','--test-concurrency=2','--test-reporter=tap',*paths],root)
        results={k:int(v) for k,v in re.findall(r'^# (tests|pass|fail|skipped|todo|cancelled) (\d+)',output,re.M)}
        assert results['pass']==results['tests']>0,results
        observed['unit']={'files':paths,'counts':results,'cases':re.findall(r'^ok \d+ - (.+)$',output,re.M)}
    return {'status':'PASS','app_sha256':expected['sha256'],'stage':expected['stage'],
            'node':run(['node','--version'],root).strip(),'python':sys.version.split()[0],**observed}


def main():
    if not __debug__:
        raise ValueError("Run Python without optimization so assertions execute.")
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('build',type=Path)
    cli.add_argument('--source',type=Path)
    cli.add_argument('--output',type=Path)
    cli.add_argument('--rebuild-only',action='store_true')
    args=cli.parse_args()
    report=verify(args.source.resolve() if args.source else ROOT,args.build.resolve(),not args.rebuild_only)
    if args.output:
        args.output.parent.mkdir(exist_ok=True,parents=True)
        with args.output.open('x') as f:
            json.dump(report,f,ensure_ascii=False,indent=2)
            f.write('\n')
    print('PASS',report['main'],len(report['reproduced']),'files rebuilt,',report['scripts'],'scripts checked,',
          report.get('unit',{}).get('counts',{}))


if __name__=='__main__':
    main()
