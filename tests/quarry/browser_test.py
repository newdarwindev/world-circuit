#!/usr/bin/env python3
"""Offline real-keyboard checks for the optional G05 quarry dialog."""
import argparse
import asyncio
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
from datetime import datetime, timezone
from playwright.async_api import async_playwright

ROOT=Path(__file__).resolve().parents[2]
DEFAULT_APP=Path(__file__).with_name('harness.html')
CHROME=os.environ.get('CHROMIUM') or shutil.which('google-chrome') or shutil.which('chromium')

def stamp(): return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')

async def fit_window(context,page,width=1200,height=920):
    session=await context.new_cdp_session(page)
    win=await session.send('Browser.getWindowForTarget');bounds=win['bounds']
    await session.send('Browser.setWindowBounds',{'windowId':win['windowId'],'bounds':{'width':max(width,bounds['width']),'height':height+170}})
    await page.wait_for_timeout(140)
    after=(await session.send('Browser.getWindowForTarget'))['bounds']
    await session.detach()
    return {'before':bounds,'after':after,'content':[width,height]}

async def open_quarry(page):
    await page.locator('#help').click()
    await page.get_by_role('button',name='Open Quarry / Orchard challenge').click()
    await page.locator('#quarry-dialog').wait_for(state='visible')

async def choose_world_tie(page):
    await page.keyboard.press('v')
    await page.locator('#quarry-votes button[data-choice="orchard"]').click()
    await page.keyboard.press('v')
    await page.locator('#quarry-votes button[data-choice="quarry"]').click()
    await page.wait_for_function("document.querySelector('#quarry-start') && !document.querySelector('#quarry-start').hidden",timeout=12000)
    assert 'ORCHARD' in (await page.locator('#quarry-status').inner_text()).upper()

async def press_route(page,dirs,delay=270):
    for direction in dirs:
        await page.keyboard.press({-9:'ArrowUp',-1:'ArrowLeft',1:'ArrowRight',9:'ArrowDown'}[direction])
        await page.wait_for_timeout(delay)

async def main():
    ap=argparse.ArgumentParser();ap.add_argument('--app',default=str(DEFAULT_APP));ap.add_argument('--output',default=str(Path(__file__).with_name('browser-evidence.json')));args=ap.parse_args()
    app=Path(args.app).resolve();out=Path(args.output).resolve();out.parent.mkdir(parents=True,exist_ok=True)
    source=ROOT/'src/games/world-anarchy/quarry.js';source_digest=sha256(source.read_bytes()).hexdigest()
    report={'started_utc':stamp(),'app_kind':'local quarry fixture, not integrated G05 snapshot','app':app.name,
            'quarry_source_sha256':source_digest,
            'controls':'real Playwright keyboard and pointer input; no game state writes or time acceleration','runs':[],'page_errors':[],'http_requests':[]}
    async with async_playwright() as pw:
        browser=await pw.chromium.launch(headless=True,**({'executable_path':CHROME} if CHROME else {}))
        context=await browser.new_context(viewport={'width':1200,'height':920},offline=True,reduced_motion='reduce')
        page=await context.new_page();report['browser']=browser.version;report['bounds']=await fit_window(context,page)
        page.on('pageerror',lambda e:report['page_errors'].append(str(e)))
        page.on('request',lambda r:report['http_requests'].append(r.url) if r.url.startswith(('http:','https:')) else None)
        await page.goto(app.as_uri(),wait_until='load')
        await page.wait_for_function('window.WCQuarry && window.WCQuarryRules')
        await open_quarry(page);await choose_world_tie(page)
        await page.locator('#quarry-start').click()
        # Preset route follows the deterministic carved path and uses ordinary direction taps.
        route=[1,1,-9,-9,1,1,9,9,9,9,1,1,-9,-9,-9,-9,-1,-1,9,9]
        await press_route(page,route)
        await page.wait_for_function("window.WCQuarry.observe().phase==='win'",timeout=3000)
        win=await page.evaluate('window.WCQuarry.observe()')
        bridge=await page.evaluate('window.__bridgeResults')
        assert win['beacon']==3 and win['phase']=='win',win
        assert len([x for x in bridge if x['type']=='begin'])==1,bridge
        assert len([x for x in bridge if x['type']=='finish' and x['result']['outcome']=='win'])==1,bridge
        shot=out.with_name('quarry-win.png');await page.locator('#quarry-dialog').screenshot(path=str(shot),animations='disabled')
        report['runs'].append({'path':'unassisted ordinary route','result':'win','state':win,'bridge':bridge,'screenshot':shot.name,
                               'world_tie':'seat 1 orchard + seat 0 quarry; visible rotated order selected orchard'})

        # A separate visit uses ordinary movement to a generated lava tile three times.
        page2=await context.new_page();page2.on('pageerror',lambda e:report['page_errors'].append(str(e)))
        page2.on('request',lambda r:report['http_requests'].append(r.url) if r.url.startswith(('http:','https:')) else None)
        await page2.goto(app.as_uri(),wait_until='load');await page2.wait_for_function('window.WCQuarry')
        await open_quarry(page2)
        await page2.wait_for_function("document.querySelector('#quarry-start') && !document.querySelector('#quarry-start').hidden",timeout=12000)
        await page2.locator('#quarry-start').click()
        plan=await page2.evaluate('''() => {
          const q=WCQuarryRules, board=q.selectLayout(107,'quarry'), start=board.start;
          const queue=[start],prev=new Map([[start,null]]);let found=null,from=null,into=null;
          for(let i=0;i<queue.length&&found===null;i++){const at=queue[i];for(const dir of [-9,-1,1,9]){
            const n=at+dir;if(n<0||n>=81||(dir===1&&at%9===8)||(dir===-1&&at%9===0))continue;
            if(board.tiles[n].lava){found=n;from=at;into=dir;break;}
          }
          if(found===null)for(const n of q.neighbors(at))if(board.tiles[n].safe&&!prev.has(n)){prev.set(n,at);queue.push(n)}
          }
          if(found===null)throw Error('seeded quarry has no adjacent reachable lava target');
          const path=[];for(let at=from;prev.get(at)!==null;at=prev.get(at))path.push(at);
          path.reverse();let last=start;const dirs=path.map(at=>{const d=at-last;last=at;return d});
          return {dirs,final:found,into,from};
        }''')
        start_state=await page2.evaluate('window.WCQuarry.observe()')
        lives=[]
        paths=[]
        for expected in [2,1,0]:
            await press_route(page2,plan['dirs'])
            path_state=await page2.evaluate('window.WCQuarry.observe()')
            await page2.keyboard.press({-1:'ArrowLeft',1:'ArrowRight',-9:'ArrowUp',9:'ArrowDown'}[plan['into']])
            await page2.wait_for_timeout(260)
            fall_state=await page2.evaluate('window.WCQuarry.observe()')
            paths.append({'safe_path_state':path_state,'fall_state':fall_state})
            if fall_state['hearts']!=expected and fall_state['phase']!='loss':
                raise AssertionError(f'ordinary route did not fall into lava: plan={plan}, observed={fall_state}')
            lives.append(fall_state)
            if expected>0: await page2.wait_for_timeout(2150)
        await page2.wait_for_function("window.WCQuarry.observe().phase==='loss'",timeout=1000)
        await page2.locator('#quarry-retry').click()
        await page2.wait_for_function("window.WCQuarry.observe().phase==='worldVote'")
        retry=await page2.evaluate('window.WCQuarry.observe()')
        bridge2=await page2.evaluate('window.__bridgeResults')
        assert retry['hearts']==3 and retry['beacon']==0,retry
        assert [s['hearts'] for s in lives]==[2,1,0],lives
        assert len([x for x in bridge2 if x['type']=='finish' and x['result']['outcome']=='loss'])==1,bridge2
        shot=out.with_name('quarry-loss-retry.png');await page2.locator('#quarry-dialog').screenshot(path=str(shot),animations='disabled')
        await page2.wait_for_function("document.querySelector('#quarry-start') && !document.querySelector('#quarry-start').hidden",timeout=12000)
        await page2.locator('#quarry-start').click();await page2.wait_for_timeout(300)
        tick_before_close=(await page2.evaluate('window.WCQuarry.observe()'))['tick']
        await page2.keyboard.press('Escape')
        await page2.wait_for_function("!document.querySelector('#quarry-dialog').open")
        await page2.wait_for_timeout(300)
        tick_after_close=(await page2.evaluate('window.WCQuarry.observe()'))['tick']
        bridge2=await page2.evaluate('window.__bridgeResults')
        assert tick_before_close==tick_after_close,(tick_before_close,tick_after_close)
        assert len([x for x in bridge2 if x['type']=='abandon'])==1,bridge2
        report['runs'].append({'path':'three ordinary falls, terminal loss, retry reset','result':'loss then retry','lives':lives,
                               'retry':retry,'bridge':bridge2,'screenshot':shot.name,'planner':'pure seeded layout used only to choose visible keyboard directions',
                               'fall_path':paths,'retry_then_escape':{'tick_before_close':tick_before_close,'tick_after_close':tick_after_close,'abandon_recorded':True}})
        assert not report['page_errors'],report['page_errors'];assert not report['http_requests'],report['http_requests']
        assert sha256(source.read_bytes()).hexdigest()==source_digest,'source changed during browser run'
        report['ended_utc']=stamp();report['status']='PASS'
        out.write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
        await context.close();await browser.close()
    print(json.dumps(report,indent=2,ensure_ascii=False))

if __name__=='__main__': asyncio.run(main())
