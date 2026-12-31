"""Two real terminals, one badge and both films after storage event lag and reload."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from together import *

async def win(p):
    f=await menu(p)
    for n in range(4):
        if n>=2:await step(f,'Right →')
        await step(f,'Hop')
        if n<3:await asyncio.sleep(.50)
    await expect(f.locator('#headline')).to_have_text('Cleared!')
    await p.wait_for_function("()=>wcSnapshot().durableWrites===1")
    s=await take(p)
    assert s['resultCount']==1 and s['badges']==['portal-arcade']
    item=s['results'][-1]
    assert item['outcome']=='win' and item['score']==[1,0] and not item['assisted']
    await p.locator('#leave').click()
    return item

async def replay(p,item,path):
    details=p.locator('#circuit-record')
    if not await details.evaluate('el=>el.open'):
        await details.locator('summary').click()
    before=await take(p)
    watch=p.locator('button.watch[data-run="'+item['runId']+'"]')
    await expect(watch).to_be_visible()
    await watch.click()
    await p.wait_for_function("id=>{const r=wcSnapshot().replay;return r&&r.runId===id&&r.status!=='playing'}",
                              arg=item['runId'],timeout=12000)
    await p.screenshot(path=path)
    after=await take(p)
    for k in ('journal','badges','profileRevision','durableWrites','history','cosmetics','resultCount'):
        assert before[k]==after[k],k
    r=after['replay']
    assert r['status']=='matched' and r['checks']>=2,r
    await p.locator('#leave').click()
    await expect(watch).to_be_focused()
    return r

async def check(browser,args,report,lag):
    box=await browser.new_context(offline=True,viewport={'width':1350,'height':940},reduced_motion='reduce')
    def observe(page):
        page.on('pageerror',lambda e:report['errors'].append(str(e)[:170]))
        page.on('console',lambda m:report['console_errors'].append(m.text[:170]) if m.type=='error' else None)
    box.on('page',observe)
    box.on('request',lambda r:report.update(requests=report['requests']+1) if r.url.startswith(('http:','https:')) else None)
    pages=[await box.new_page(),await box.new_page()]
    name='lag' if lag else 'concurrent'
    case={'name':name,'films':[],'rounds':[]}
    report['cases'].append(case)
    try:
        case['bounds']=await same(pages,fit)
        if lag:
            # Withhold notifications to B on this document only. The actual
            # native localStorage object, two players and their writes stay real.
            await pages[1].add_init_script("""(()=>{
              window.deferredUpdates=0;
              addEventListener('storage',e=>{
                if(e.key?.startsWith('ndwc.')){
                  ++window.deferredUpdates;
                  e.stopImmediatePropagation();
                }
              },{capture:true});
            })()""")
        await same(pages,lambda p:p.goto(args.app.resolve().as_uri()))
        if lag:
            a=await win(pages[0])
            await pages[1].wait_for_function('()=>window.deferredUpdates>0')
            cached=await take(pages[1])
            case.update(before_b=cached['profileRevision'],held=await pages[1].evaluate('deferredUpdates'))
            assert not cached['journal'] and case['held']>0
            b=await win(pages[1])
            assert a['runId']!=b['runId']
            case['rounds'].append({'terminals':[a,b]})
        else:
            await pair(pages,1,case)
        await same(pages,lambda p:p.reload())
        after=await same(pages,take)
        assert all(s['badges']==['portal-arcade'] and s['profileRevision']==2 and s['resultCount']==0 for s in after)
        assert len(after[0]['journal'])==2 and after[0]['journal']==after[1]['journal']
        case['stored']=after[0]['journal']
        case['watch_buttons']=await same(pages,lambda p:p.locator('button.watch').count())
        assert {x['resultId'] for x in case['stored']}=={x['resultId'] for x in after[0]['history']}
        for n,item in enumerate(after[0]['history']):
            case['films'].append(await replay(pages[n],item,args.out/(name+'-'+str(n)+'.png')))
        assert case['watch_buttons']==[2,2]
    finally:
        (args.out/'dual_film.json').write_text(json.dumps(report,indent=2)+'\n')
        await box.close()

async def exercise_film(args,r):
    async with async_playwright() as pw:
        browser=await pw.chromium.launch(executable_path=CHROME,headless=True)
        r['browser']=browser.version
        try:
            for lag in [False,True]:
                await check(browser,args,r,lag)
        finally:
            await browser.close()

if __name__=='__main__':
    os.umask(0o077)
    cli=argparse.ArgumentParser()
    cli.add_argument('app',type=Path)
    cli.add_argument('out',type=Path)
    args=cli.parse_args()
    args.out.mkdir(parents=True)
    report=dict(started=now(),app_sha256=digest(args.app),status='INCOMPLETE',cases=[],errors=[],
      console_errors=[],requests=0,scope='Two ordinary victories in both contexts. First with concurrent clicks. Second with storage notifications to B deliberately withheld before reload. Neither scores nor stored rows injected.')
    try:
        asyncio.run(exercise_film(args,report))
        assert not any(report[k] for k in ('errors','console_errors','requests'))
        assert digest(args.app)==report['app_sha256']
        report['status']='PASS'
        print('PASS',report['app_sha256'],[x['watch_buttons'] for x in report['cases']])
    except Exception as fault:
        report['failure']=str(fault)[:400]
        raise
    finally:
        report['ended']=now()
        (args.out/'dual_film.json').write_text(json.dumps(report,indent=2)+'\n')
