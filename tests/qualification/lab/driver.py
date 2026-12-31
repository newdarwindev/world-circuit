"""Compare the offline lab's visible controls and results against source studies."""
import argparse
import hashlib
import json
import os
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[3]
CHROME = os.environ.get('CHROMIUM', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
sha = lambda file: hashlib.sha256(file.read_bytes()).hexdigest()
read = lambda name: json.loads((ROOT / name).read_text())
ORDER = ('scripted', 'learned', 'random')


def inspect(page, out, report, touch):
    side = 'touch' if touch else 'desktop'
    if touch:
        click = lambda selector: page.locator(selector).tap()
    else:
        click = lambda selector: page.locator(selector).click()
    def snap(name):
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'), name
        page.screenshot(path=str(out / (side+'-'+name+'.png')), full_page=True)
    def shown(selector):
        return [' '.join(t.split()) for t in page.locator(selector).all_inner_texts()]
    study = read('research/qualification/circuit/panorama.json')
    mimic = read('research/qualification/mimic/report.json')['results']['summary']
    games = read('research/bots/GAME-ONLY-RESULTS.json')['gamePolicyRows']
    assert page.locator('#matrix button').count() == 8
    stops = {s['policy']: s for s in study['summary']}
    assert shown('#bars .v') == [str(stops[k]['stopsWon'])+' / 64 stops' for k in ORDER]
    assert '0 of 24' in page.inner_text('#verdict')
    assert '450,742' in page.inner_text('#receipt')
    assert '192 / 192' in page.inner_text('#receipt')
    assert '57' in page.inner_text('#receipt')
    assert shown('#matrix .pill') == [
        str(stops[p]['modes'][i]['wins'])+' / 8' for i in range(8) for p in ORDER]
    snap('circuit')
    click('[data-mode="4"]')
    assert 'hardest' in page.inner_text('#detail')
    if not touch:
        page.keyboard.press('Tab')
        assert page.evaluate("document.activeElement.dataset.mode") == '5'
        page.keyboard.press('Enter')
    else:
        click('[data-mode="5"]')
    assert page.inner_text('#detail h3') == 'Windowball'
    for idx, seed in enumerate(dict.fromkeys(r['seed'] for r in study['routes'])):
        page.select_option('#seed', str(seed))
        runs = {r['policy']:r for r in study['routes'] if r['seed']==seed}
        assert str(seed) in page.inner_text('#verdict')
        assert shown('#matrix .pill') == [next(
            s['outcome'].title() for s in runs[p]['stages'] if s['mode']=='G0'+str(i+1))
            for i in range(8) for p in ORDER]
        for p in ORDER:
            s = next(x for x in runs[p]['stages'] if x['mode']=='G06')
            trail = [s['transfers'][0]['from']] + [x['to'] for x in s['transfers']]
            assert ' → '.join(t.title() for t in trail) in page.inner_text('#detail .'+p)
        if not idx:
            snap('crossing')
            click('#detail summary')
            assert len(shown('#detail code')) == 6
    page.select_option('#seed', 'all')
    for i in range(8):
        click('[data-mode="'+str(i)+'"]')
        assert 'G0'+str(i+1) in page.inner_text('#detail .label')
    click('[data-tab="games"]')
    for variant in dict.fromkeys(r['variant'] for r in games):
        page.select_option('#game', variant)
        rows = {x['policy']:x for x in games if x['variant']==variant}
        assert shown('#analysis .v') == [f"{rows[p]['wins']} / {rows[p]['episodes']} wins" for p in ORDER]
        assert variant in page.inner_text('#analysis')
        if variant=='Camera Tag Shutters':
            snap('shutters')
    click('[data-tab="mimic"]')
    assert shown('#mimicReport .v') == [f"{mimic[p]['wins']:,} / 1,000 wins"
        for p in ('memory_script','tabular_q','uniform_legal')]
    snap('mimic')
    click('[data-tab="notes"]')
    assert page.inner_text('#digest') == sha(ROOT/'research/qualification/circuit/panorama.json')
    assert 'Parcel Sprint' in page.inner_text('#notes')
    assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
    assert page.evaluate('localStorage.length+sessionStorage.length') == 0
    assert page.evaluate('new Set(Array.from(document.querySelectorAll("[id]"),e=>e.id)).size===document.querySelectorAll("[id]").length')
    report[side] = dict(viewport=page.viewport_size,checked='192 stop outcomes, 24 venue chains, 27 specialist rows, 3 Mimic rows, aggregate and methods',input='emulated touch' if touch else 'pointer and keyboard')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ['app','viewer','out']:
        parser.add_argument('--'+name, type=Path, required=True)
    args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    report=dict(status='INCOMPLETE', app_sha256=sha(args.app), viewer_sha256=sha(args.viewer), errors=[], requests=0)
    evidence=args.out/'lab.json'
    if evidence.exists():
        raise FileExistsError(evidence)
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=CHROME,headless=True)
            report['browser']=browser.version
            for touch,w,h in [(False,1180,965),(True,360,780)]:
                context=browser.new_context(viewport={'width':w,'height':h},has_touch=touch,offline=True,reduced_motion='reduce')
                page=context.new_page()
                page.set_default_timeout(4000)
                page.on('pageerror',lambda exc:report['errors'].append(str(exc)))
                page.on('console',lambda msg:report['errors'].append(msg.text) if msg.type=='error' else None)
                page.on('request',lambda req:report.update(requests=report['requests']+1) if not req.url.startswith('file:') else None)
                page.goto(args.viewer.resolve().as_uri())
                inspect(page,args.out,report,touch)
                context.close()
            browser.close()
        assert not report['errors'] and not report['requests'],report
        report['status']='PASS'
    finally:
        evidence.write_text(json.dumps(report,indent=2)+'\n')
    print('PASS',report['viewer_sha256'])


if __name__=='__main__':
    main()
