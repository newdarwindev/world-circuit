#!/usr/bin/python3 -B
"""Offline Playwright run of the five G07 paths using ordinary keyboard input."""
import argparse, asyncio, json, pathlib
from playwright.async_api import async_playwright

async def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--app',default=str(pathlib.Path(__file__).parents[2]/'src/games/perspective-break/index.html')); ap.add_argument('--out',default=str(pathlib.Path(__file__).with_name('five_paths.json'))); args=ap.parse_args()
    app=pathlib.Path(args.app).resolve()
    async with async_playwright() as p:
        browser=await p.chromium.launch(headless=True, executable_path='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
        context=await browser.new_context(viewport={'width':1440,'height':1000},device_scale_factor=1)
        await context.set_offline(True)
        page=await context.new_page(); errors=[]; page.on('pageerror',lambda e:errors.append(str(e)))
        await page.add_init_script("""window.__lastWCView=null;window.__bridgeResults=[];window.WCBridge={begin:()=>window.__bridgeResults.push({type:'begin'}),finish:r=>window.__bridgeResults.push({type:'finish',result:r}),abandon:()=>window.__bridgeResults.push({type:'abandon'})};window.WCGame={seed:109,now:()=>performance.now(),raf:f=>requestAnimationFrame(f),observe:f=>{window.__observeGame=f;window.__lastWCView=f();}};setInterval(()=>{if(window.__observeGame)window.__lastWCView=window.__observeGame();},25);""")
        await page.goto(app.as_uri()); await page.wait_for_timeout(500);
        if not await page.get_by_role('button',name='Start two players').count(): print('startup_fail', errors, (await page.locator('#modal').inner_text())); raise RuntimeError('start control missing')
        await page.get_by_role('button',name='Start two players').click(); await page.keyboard.press('h'); await page.keyboard.press('h')
        routes=[[2],[1,3],[4,6,0],[6,0,4],[7,1,3,5]]
        evidence=[]
        async def snap(): return await page.evaluate('window.__lastWCView')
        for level,views in enumerate(routes,1):
            for edge,target in enumerate(views):
                state=await snap(); lens=state['roles'].index('Lens'); traveller=1-lens
                retry_checked=False
                if level==2 and edge==0:
                    await page.keyboard.press('r'); await page.wait_for_timeout(100); state=await snap(); assert state['level']==2 and state['roles']==['Traveller','Lens'] and state['checkpoint']==0,state; retry_checked=True
                while state['view']!=target:
                    delta=(target-state['view'])%8; key=('d' if lens==0 else 'ArrowRight') if delta<=4 else ('a' if lens==0 else 'ArrowLeft')
                    if delta>4:key=('a' if lens==0 else 'ArrowLeft')
                    await page.keyboard.press(key); await page.wait_for_timeout(40); state=await snap()
                primary='w' if lens==0 else 'ArrowUp'; await page.keyboard.down(primary); await page.wait_for_timeout(650); state=await snap()
                assert state['bridgeTicks']>0 and state['lockTicks']==30, f'no locked bridge L{level} edge{edge}: {state}'
                assert abs(state['projectedEdges'][0])<=8 and abs(state['projectedEdges'][1])<=4,state
                lock_delta=state['projectedEdges']; lock_ticks=state['lockTicks']; bridge_remaining=state['bridgeTicks']
                await page.keyboard.up(primary)
                move='d' if traveller==0 else 'ArrowRight'
                recovered=False
                for j in range(4):
                    await page.keyboard.press(move); await page.wait_for_timeout(80)
                    if level==1 and edge==0 and j==0:
                        lens_key='d' if lens==0 else 'ArrowRight'; reset_key='a' if lens==0 else 'ArrowLeft'
                        await page.keyboard.press(lens_key); await page.wait_for_timeout(40); interim=await snap(); assert interim['graceTicks']>0 and interim['roles']==state['roles'],interim
                        await page.keyboard.press(reset_key); await page.wait_for_timeout(40); recovered=True
                state=await snap()
                if level==1 and edge==0: assert recovered and state['graceTicks']==0,state

                evidence.append({'room':level,'edge':edge+1,'target_view':target,'projected_edges':lock_delta,'lock_ticks':lock_ticks,'bridge_ticks_remaining':bridge_remaining,'roles':state['roles'],'checkpoint':state['checkpoint'],'bridge_seen':True,'recovery_checked':bool(level==1 and edge==0),'retry_checked':retry_checked,'step':state['travellerStep'],'phase':state['phase']})
            state=await snap()
            if level<5:
                await page.get_by_role('button',name='Next room').click()
                await page.wait_for_timeout(150)
            else:
                assert state['phase']=='win',state
                results=await page.evaluate('window.__bridgeResults'); assert len([r for r in results if r['type']=='finish'])==1,results
                assert state['assisted'] is True,state
        assert len(evidence)==13
        assert not errors,errors
        report={'result':'PASS','rooms':5,'edges':len(evidence),'evidence':evidence,'final':await snap(),'page_errors':errors,'bridge_results':await page.evaluate('window.__bridgeResults')}
        pathlib.Path(args.out).write_text(json.dumps(report,indent=2)+'\n'); print(json.dumps(report,indent=2))
        await context.close(); await browser.close()
asyncio.run(main())
