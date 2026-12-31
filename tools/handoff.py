"""Assemble a private offline checkpoint from a frozen build and reviewed local evidence."""
from pathlib import Path
import argparse
import csv
import hashlib
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

from release_verify import sha,verify

ROOT=Path(__file__).resolve().parents[1]
REF=ROOT/'reference/rc1'
META={
    'R1':('AniAgents-World-Circuit-8.html','84c2c8f484b22ed9ca7b69353cb25a7209f7fccb0bda46e7bff742865bdb871d'),
    'C1':('World-Circuit-C1.html','af05261fd5fdda51f3793c9df575d03e2bb854c53a525a098c6ea422b039d8b7'),
    'RC1':('World-Circuit.html','bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec')}
IDs=['G%02d'%i for i in range(1,9)]+['S%02d'%i for i in range(1,11)]


def write_json(dest,obj):
    dest.write_text(json.dumps(obj,indent=2,sort_keys=True,ensure_ascii=False,allow_nan=False)+'\n')


def read(file):
    return json.loads(file.read_text())


def table(path,rows):
    with path.open('x',newline='') as f:
        out=csv.DictWriter(f,fieldnames=list(rows[0]))
        out.writeheader()
        out.writerows(rows)


def inside(folder,name):
    file=(folder/name).resolve()
    assert file.is_relative_to(folder.resolve()) and file.exists(),name
    assert not (folder/name).is_symlink()
    return file


def files(path):
    return [path] if path.is_file() else sorted(p for p in path.rglob('*') if p.is_file() and
        not any(s.startswith('.') or s=='__pycache__' for s in p.relative_to(path).parts))


def copy(file,path):
    path.parent.mkdir(exist_ok=True,parents=True)
    if path.exists():
        assert file.read_bytes()==path.read_bytes(),file
    else:
        shutil.copyfile(file,path)


def hashes(root):
    return {f.relative_to(root).as_posix():sha(f) for f in files(root)}


def source_snapshot(root,build,config,dest):
    for p in files(build/'source'):
        copy(p,root/p.relative_to(build/'source'))
    for name in ('README.md','tools/browser_slot.py','tools/source_gate.py',
                 'tools/release_verify.py','reference/inputs.json','reference/seed.json',
                 'reference/design','reference/rc1/WORK-REGISTER.csv',
                 'reference/rc1/RC1-INTERFACE.md','tests/hub/lava-standard-input-v1.json',
                 *('reference/rc1/'+item[0] for item in META.values()),*config.get('extra_source',[])):
        for p in files(inside(ROOT,name)):
            copy(p,root/p.relative_to(ROOT))
    documents=inside(ROOT,config.get('abi_notes','src/core/runtime'))
    for name in ('SPEC.md','types.d.ts','plugin.d.ts'):
        copy(inside(documents,name),root/'src/core/runtime'/name)
    for folder in config['tests']:
        sub=inside(ROOT,'tests/'+folder)
        for p in files(sub):
            if p.suffix in ('.py','.js','.mjs','.cjs','.ts','.html','.sh') and not set(
                p.relative_to(sub).parts[:-1])&{'results','evidence','screenshots'}:
                copy(p,root/p.relative_to(ROOT))
    for p in files(ROOT/'docs/contracts'):
        copy(p,root/p.relative_to(ROOT))
    # Keep the precise harness used for evidence that predates later stage tests.
    for key,hash_value in config.get('harness_pins',{}).items():
        target=inside(root,key)
        assert key.startswith(('tests/','tools/')) and key!='tools/build.py'
        saved=inside(ROOT/'private/snapshots'/config['build'],key)
        assert sha(saved)==hash_value,key
        target.write_bytes(saved.read_bytes())
    listing=hashes(root)
    assert not any('private/' in n or 'mail/' in n or '__pycache__' in n for n in listing)
    with zipfile.ZipFile(dest/'Source.zip','w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as out:
        for name in sorted(listing):
            info=zipfile.ZipInfo(name,date_time=tuple(config['date'])+(0,0,0))
            info.create_system=3
            info.external_attr=0o100644<<16
            info.compress_type=zipfile.ZIP_DEFLATED
            out.writestr(info,(root/name).read_bytes(),compresslevel=9)
    return listing


def evidence(dest,config,manifest):
    catalog=[]
    for key,options in config['evidence'].items():
        origin=options['path']
        assert origin.split('/')[0] in ('tests','evidence','research')
        assert key.replace('-','').isalnum()
        folder=inside(ROOT,origin)
        assert not any(item['id']==key for item in catalog)
        target=dest/'Evidence'/key
        count=0
        for file in files(folder):
            if file.suffix not in ('.json','.jsonl','.csv','.png','.md','.txt','.webp','.jpg'):
                continue
            name=file.name if file==folder else file.relative_to(folder)
            copy(file,target/name)
            count+=1
        assert count>0,key
        state=options['outcome']
        assert state in ('PASS','FAIL','INCOMPLETE','MEASURED','MIXED','BASELINE','SIMULATION'),key
        record=options.get('report',folder.name if folder.is_file() else None)
        if record:
            summary=inside(target,record)
            if summary.suffix=='.json':
                report=read(summary)
                if options.get('current'):
                    actual=(report.get('app_sha256') or report.get('appSha256') or report.get('main'))
                    assert actual==manifest['sha256'],(key,actual)
                if state=='PASS':
                    assert report.get('status')=='PASS' and not report.get('failure'),key
                    assert not any(report.get(k) for k in ('requests','http_requests','network_requests',
                        'errors','console_errors','page_errors')),key
        catalog.append({'id':key,'evidence':'Evidence/'+key+('/'+str(record) if record else '/'),
                        'outcome':state,'scope':options['scope'],'files':count})
    table(dest/'TESTS.csv',catalog)
    return catalog


def changed(dest,previous,listing):
    changes=[]
    for path in sorted(set(previous)|set(listing)):
        before,after=previous.get(path,''),listing.get(path,'')
        op='unchanged' if before==after else 'added' if not before else 'deleted' if not after else 'changed'
        changes.append(dict(path=path,status=op,previous=before,current=after))
    table(dest/'CHANGES.csv',changes)


def register(dest,config,source,manifest):
    packages=list(csv.DictReader((REF/'WORK-REGISTER.csv').read_text().splitlines()))
    assert [p['id'] for p in packages]==IDs and set(config['lanes'])==set(IDs)
    rows=[]
    for i,prior in enumerate(packages):
        key=prior['id']
        state,ownership,proof,blocker=config['lanes'][key]
        assert state in ('READY','UNKNOWN','BLOCKED') and ownership and proof and blocker
        if key.startswith('G'):
            game=manifest['games'][i]
            path='src/games/'+game['mode_id']+'/'
            revision=game['source_sha256']
        else:
            path=ownership
            parts=sorted((k,v) for k,v in source.items() if any(k.startswith(p) for p in path.split('|')))
            revision=hashlib.sha256(json.dumps(parts,separators=(',',':')).encode()).hexdigest() if parts else 'UNKNOWN'
        rows.append(dict(id=key,package=prior['package'],state=state,boundary=path,
            revision=revision,build=manifest['sha256'],evidence=proof,remaining=blocker))
    table(dest/'WORK-REGISTER.csv',rows)


def guide(dest,config,manifest):
    esc=html.escape
    scenes=[]
    for path,heading,instruction in config['guide']:
        assert inside(dest,path).suffix in ('.png','.webp','.jpg')
        scenes.append(f'''<article><a href="{esc(path)}"><img src="{esc(path)}" alt="{esc(heading)}"></a>
        <section><h2>{esc(heading)}</h2><p>{esc(instruction)}</p></section></article>''')
    games=[]
    for g in manifest['games']:
        names=' • '.join(a if type(a)==str else a['title'] for a in g['subgames'])
        games.append(f'''<li><a href="Games/{g['mode_id']}.html">{esc(g["title"])}</a>
        <p>{esc(config['hints'][g['mode_id']])}</p><small>{esc(names)}</small></li>''')
    lab='<a href="Circuit-Lab.html">Explore the bot trials</a>' if manifest['stage']>='E' else ''
    doc=f'''<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>World Circuit · {manifest['revision']} playtest</title>
<style>
*{{box-sizing:border-box}}body{{background:#0b1121;color:#f8f5ed;font:17px/1.5 system-ui,sans-serif;margin:0}}
main{{max-width:1120px;margin:auto;padding:clamp(15px,4vw,52px)}}nav{{display:flex;gap:14px;align-items:center;flex-wrap:wrap}}
h1{{font-size:clamp(40px,8vw,84px);line-height:1;letter-spacing:-.065em;margin:.45em 0}}
h2{{line-height:1.2;margin:0 0 .45em;font-size:22px}}p{{margin:.4em 0 .75em}}header{{margin-bottom:28px}}
header p{{max-width:72ch;color:#d4deee}}strong,small{{font:700 .82em/1.55 ui-monospace,monospace;letter-spacing:.04em;color:#8bf5d9}}
a{{color:#ffdf82;font-weight:680;text-underline-offset:.17em}}a:focus-visible{{outline:4px solid #f7cf70}}
nav a:first-child{{background:#ffdf82;color:#121928;padding:12px 22px;border-radius:12px;text-decoration:none}}
article,li{{border:1px solid #324261;border-radius:18px;overflow:hidden;background:#14213b;break-inside:avoid}}
article img{{display:block;width:100%;height:auto;max-height:360px;object-fit:contain;background:#070d19}}
section,li{{padding:20px}}.grid,ul{{display:grid;gap:20px;grid-template-columns:repeat(auto-fit,minmax(min(410px,100%),1fr));list-style:none;padding:0;margin:1em 0 2em}}
li p{{font-size:16px}}small{{color:#b0c2dc}}footer{{font-size:.85em;overflow-wrap:anywhere}}
@media print{{body,article,li{{background:#fff;color:#111}}small,strong,a,header p{{color:#062d47}}main{{padding:0}}.grid,ul{{grid-template-columns:1fr 1fr}}}}
</style><main><header><strong>ANIAGENTS &nbsp; / &nbsp; {manifest['revision']} &nbsp; / &nbsp; PRIVATE PLAYTEST</strong>
<h1>World Circuit</h1><p>{esc(config['lead'])}</p>
<nav><a href="World-Circuit.html">Play offline →</a>{lab}<a href="NOTES.md">Release notes</a><a href="Rollback.html">Open previous build</a></nav></header>
<div class="grid">{''.join(scenes)}</div>
<h2>Eight independent games</h2><p>Use the hub for saved results, return trips and replays. These links open individual games for local practice.</p>
<ul>{''.join(games)}</ul><footer>Open the files directly in a local browser. Double-check the session-only warning before closing a tab.
The screenshots show scripted browser play. Human play and physical controllers require a separate check.
<p>Build SHA-256 &nbsp; {manifest['sha256']}</p></footer></main></html>'''
    (dest/'PLAYTEST.html').write_text(doc+'\n')


def complete(dest,src,recipe):
    config=read(recipe)
    build=inside(ROOT/'dist',config['build'])
    m=read(build/'build.json')
    assert m['stage']==config['stage']
    assert m['sha256']==config['sha256']==sha(build/'World-Circuit.html')
    for name,pin in META.values():
        assert sha(REF/name)==pin,name
    for item in ('World-Circuit.html','build.json'):
        copy(build/item,dest/item)
    for path in files(build/'Games'):
        copy(path,dest/'Games'/path.name)
    copy(ROOT/'tools/release_verify.py',dest/'verify.py')
    copy(recipe.with_suffix('.md'),dest/'NOTES.md')
    previous=read(ROOT/'reference/seed.json')
    rollback='RC1'
    base=REF/'World-Circuit.html'
    if config.get('previous'):
        before=inside(ROOT/'releases',config['previous'])
        prior=read(before/'Manifest.json')
        previous=prior['source']
        rollback=prior['revision']
        base=before/'World-Circuit.html'
        assert sha(base)==prior['app_sha256']
        assert prior['stage']<m['stage']
    copy(base,dest/'Rollback.html')
    listing=source_snapshot(src,build,config,dest)
    if m['stage']>='E':
        subprocess.run([sys.executable,'-B','tools/research_lab.py',str((dest/'Circuit-Lab.html').resolve())],
                       cwd=src,check=True)
        assert sha(dest/'Circuit-Lab.html')==config['viewer_sha256']
        assert any(r.get('report')=='lab.json' and r.get('outcome')=='PASS'
                   and read(inside(ROOT,r['path'])/'lab.json')['viewer_sha256']==config['viewer_sha256']
                   for r in config['evidence'].values())
    table_rows=evidence(dest,config,m)
    register(dest,config,listing,m)
    changed(dest,previous,listing)
    guide(dest,config,m)
    data={'product':m['product'],'stage':m['stage'],'revision':m['revision'],
          'app_sha256':m['sha256'],'source':listing,'status':config['status'],
          'references':{k:v[1] for k,v in META.items()},'rollback':{'label':rollback,'sha256':sha(base)},
          'sealed':hashes(dest),'tests':table_rows,'date':'%04d-%02d-%02d'%tuple(config['date'])}
    write_json(dest/'Manifest.json',data)
    (dest/'SHA256SUMS').write_text(''.join(v+'  '+k+'\n' for k,v in sorted(hashes(dest).items())))
    verify(dest)
    return m['stage']+'-'+m['revision']


def main():
    os.umask(0o077)
    if not __debug__:
        raise ValueError("Run without optimization")
    cli=argparse.ArgumentParser()
    cli.add_argument('recipe',type=Path)
    cli.add_argument('--check',action='store_true')
    args=cli.parse_args()
    directory=ROOT/'releases'
    directory.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.inspect-',dir=directory) as scratch:
        dest=Path(scratch)/'handoff'
        dest.mkdir()
        name=complete(dest,Path(scratch)/'source',args.recipe.resolve())
        if args.check:
            print('Review build only',name)
            return
        target=directory/name
        if target.exists():
            raise FileExistsError("Checkpoint already exists")
        dest.rename(target)
        print(target,sha(target/'Manifest.json'))


if __name__=='__main__':
    main()
