#!/usr/bin/env python3
"""Offline stock-Chrome checks for the standalone WCProjector fixture."""
import argparse, hashlib, json, os, sys, traceback
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'tests'/'hub'))
from common import CHROME,fit

def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def now():return datetime.now(timezone.utc).isoformat(timespec='milliseconds')
def main():
    os.umask(0o077)
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,required=True);ap.add_argument('--width',type=int,default=900);ap.add_argument('--height',type=int,default=700);args=ap.parse_args()
    out=args.out.resolve();out.mkdir(parents=True,exist_ok=True)
    fixture=Path(__file__).with_name('fixture.html');source=ROOT/'src/studio/projector.js';result=out/'browser-results.json'
    if result.exists():raise FileExistsError(result)
    report={'started':now(),'status':'INCOMPLETE','fixture_sha256':sha(fixture),'source_sha256':sha(source),'requests':0,'page_errors':[],'console_errors':[]}
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=CHROME,headless=True)
            report['browser']=browser.version
            context=browser.new_context(viewport={'width':args.width,'height':args.height},offline=True,reduced_motion='reduce')
            page=context.new_page();page.set_default_timeout(8000)
            page.on('pageerror',lambda error:report['page_errors'].append(str(error)[:300]))
            page.on('console',lambda msg:report['console_errors'].append(msg.text[:300]) if msg.type=='error' else None)
            context.on('request',lambda req:report.__setitem__('requests',report['requests']+1) if req.url.startswith(('http:','https:')) else None)
            report['geometry']=fit(page,args.width,args.height)
            page.goto(fixture.resolve().as_uri(),wait_until='load')
            expect(page.locator('#results')).not_to_have_text('RUNNING',timeout=8000)
            rendered=page.locator('#results').inner_text();assert rendered.startswith('{') and '"status": "PASS"' in rendered,rendered
            report['fixture_result']=json.loads(rendered)
            assert not report['requests'] and not report['page_errors'] and not report['console_errors'],report
            page.screenshot(path=out/'fixture.png')
            assert sha(fixture)==report['fixture_sha256'] and sha(source)==report['source_sha256']
            report['status']='PASS';context.close();browser.close()
    except BaseException as error:
        report['failure']=str(error)[:600];report['trace']=''.join(traceback.format_tb(error.__traceback__))[-900:]
        try:
            if 'page' in locals():page.screenshot(path=out/'failure.png',timeout=2500)
        except Exception:pass
        report['ended']=now();result.write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2),flush=True);raise
    report['ended']=now();result.write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2),flush=True)
    return 0 if report['status']=='PASS' else 1
if __name__=='__main__':raise SystemExit(main())
