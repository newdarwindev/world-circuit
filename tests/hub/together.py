"""Two simultaneously active game pages, overlapping final hops and real stored patches."""
import argparse
import asyncio
import hashlib
import json
import os
from pathlib import Path
from datetime import datetime,timezone
from playwright.async_api import async_playwright,expect

CHROME=os.environ.get('CHROMIUM','/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
digest=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
now=lambda:datetime.now(timezone.utc).isoformat(timespec='milliseconds')

async def same(pages,fn):
    return await asyncio.gather(*(fn(p) for p in pages))

async def take(page):
    return await page.evaluate('wcSnapshot()')

async def menu(page):
    await page.locator('#portal-arcade button').first.click()
    frame=await (await page.locator('#player').element_handle()).content_frame()
    for name in ('Call a vote →','A · Admit','Count now','Play cabinet'):
        await frame.get_by_role('button',name=name,exact=True).click()
    await page.wait_for_function('()=>wcSnapshot().activeRunId!==null')
    return frame

async def step(f,name):
    await f.get_by_role('button',name=name,exact=True).click()

async def fit(p):
    session=await p.context.new_cdp_session(p)
    win=await session.send('Browser.getWindowForTarget')
    await session.send('Browser.setWindowBounds',{'windowId':win['windowId'],
        'bounds':{'width':1350,'height':1110}})
    await p.wait_for_timeout(150)
    result=await session.send('Browser.getWindowForTarget')
    await session.detach()
    assert result['bounds']['height']>=1080
    return result['bounds']['height']

async def pair(pages,round_no,report):
    frames=await same(pages,menu)
    before=await same(pages,take)
    active=[s['activeRunId'] for s in before]
    assert all(active) and active[0]!=active[1]
    assert all(s['profileRevision']==2*(round_no-1) and not s['paused'] for s in before)
    for n in range(4):
        if n>=2:await same(frames,lambda f:step(f,'Right →'))
        await same(frames,lambda f:step(f,'Hop'))
        if n<3:await asyncio.sleep(.50)
    await same(frames,lambda f:expect(f.locator('#headline')).to_have_text('Cleared!'))
    await same(pages,lambda p:p.wait_for_function('r=>wcSnapshot().profileRevision===2*r',
        arg=round_no,timeout=9500))
    after=await same(pages,take)
    earned=after[0]['earned']
    assert all(s['badges']==['portal-arcade'] and s['earned']==earned for s in after)
    assert all(s['durableWrites']==s['resultCount']==round_no for s in after)
    assert after[0]['history']==after[1]['history']
    row=after[0]['history'][-2:]
    assert {r['runId'] for r in row}==set(active)
    assert all(r['outcome']=='win' and r['score']==[1,0] and r['qualifying'] for r in row)
    assert len({r['resultId'] for r in after[0]['history']})==2*round_no
    report['rounds'].append(dict(active=active,terminals=row,gap_ms=abs(row[1]['completedAt']-row[0]['completedAt']),
        badge=after[0]['badges'],earned=earned,revision=after[0]['profileRevision']))
    await same(pages,lambda p:p.locator('#leave').click())

async def exercise(app,report):
    async with async_playwright() as pw:
        browser=await pw.chromium.launch(executable_path=CHROME,headless=True)
        report['browser']=browser.version
        box=await browser.new_context(offline=True,viewport={'width':1350,'height':940},reduced_motion='reduce')
        def observe(page):
            page.on('pageerror',lambda e:report['errors'].append(str(e)[:170]))
            page.on('console',lambda m:report['console_errors'].append(m.text[:170]) if m.type=='error' else None)
        box.on('page',observe)
        box.on('request',lambda r:report.update(requests=report['requests']+1) if r.url.startswith(('http:','https:')) else None)
        pages=[await box.new_page(),await box.new_page()]
        try:
            report['height']=await same(pages,fit)
            await same(pages,lambda p:p.goto(app.resolve().as_uri()))
            for n in (1,2,3):await pair(pages,n,report)
            await same(pages,lambda p:p.reload())
            after=await same(pages,take)
            assert all(s['badges']==['portal-arcade'] and s['profileRevision']==6 and s['resultCount']==0 for s in after)
            assert len(after[0]['journal'])==6 and after[0]['journal']==after[1]['journal']
            report['after_reload']=after[0]['journal']
            assert not any(report[k] for k in ('errors','console_errors','requests'))
            assert digest(app)==report['app_sha256']
        finally:
            await box.close()
            await browser.close()

if __name__=='__main__':
    os.umask(0o077)
    cli=argparse.ArgumentParser()
    cli.add_argument('app',type=Path)
    cli.add_argument('out',type=Path)
    args=cli.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    file=args.out/'together.json'
    if file.exists():raise FileExistsError(file)
    report=dict(started=now(),app_sha256=digest(args.app),status='INCOMPLETE',rounds=[],errors=[],
        console_errors=[],requests=0,scope='Concurrent ordinary clicks in two pages of one offline context. The gaps compare terminal timestamps on one local clock. No write ordering is assumed.')
    try:
        asyncio.run(exercise(args.app,report))
        report['status']='PASS'
        print('PASS',[(r['gap_ms'],r['revision']) for r in report['rounds']])
    except Exception as fault:
        report['failure']=str(fault)[:196]
        raise
    finally:
        report['ended']=now()
        file.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
