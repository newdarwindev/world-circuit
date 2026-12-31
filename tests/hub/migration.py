"""Play the sealed game, upgrade in the same clean browser, and check failure recovery."""
from common import *
from journey import portal

RC1="bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec"
LEGACY=ROOT/"reference/rc1/World-Circuit.html"
CURRENT="ndwc.c1.cosmetics.v1"
def win(page,old=False):
    prior=snap(page)
    if old:
        page.locator('#venues article#portal-arcade button').first.click()
        fr=child(page)
    else:
        fr=enter(page,'portal-arcade')
    title=portal(page,fr)
    result=wait(page,lambda x:x['resultCount']==prior['resultCount']+1)
    row=result['results'][-1]
    assert row['outcome']=='win' and row['score']==[1,0] and result['badges']==['portal-arcade']
    leave(page,'portal-arcade')
    return row,title

def journal(page):
    return page.evaluate("(key)=>localStorage.getItem(key)",CURRENT)

def upgrade(cli,page,report):
    assert sha(LEGACY)==RC1
    page.goto(LEGACY.as_uri())
    first,title=win(page,True)
    legacy=journal(page)
    assert legacy
    old=json.loads(legacy)
    assert old['revision']==1 and old['commits']==['result-'+first['runId']]
    report.update(legacy_sha256=RC1,legacy_win=first,visible=title)
    # A staged but uncommitted RC1 key must not overwrite the committed revision.
    page.evaluate("""()=>localStorage.setItem('ndwc.c1.pending.v1','{"v":1,"revision":2,"badges":[')""")
    page.goto(cli.app.resolve().as_uri())
    after=snap(page)
    assert journal(page)==legacy and after['profileRevision']==1 and after['badges']==['portal-arcade'],after
    assert after['history'][0]['runId']==first['runId'] and after['history'][0]['score']==[1,0]
    assert after['resultCount']==0 and after['persistence']=='local'
    second,_=win(page)
    assert first['runId']!=second['runId'] and second['runId'].startswith('r-')
    page.reload()
    truth=snap(page)
    assert truth['profileRevision']==2 and truth['badges']==['portal-arcade']
    assert [x['runId'] for x in truth['history']]==[first['runId'],second['runId']]
    assert journal(page)==legacy
    report.update(migrated=truth['history'],badges=truth['badges'],era=truth['epoch'])
    page.locator('#circuit-record summary').click()
    page.screenshot(path=cli.out/'upgraded.png',full_page=True)
    page.locator('#reset-profile').click()
    page.locator('#cancel-reset').click()
    assert snap(page)['history']==truth['history']
    page.locator('#reset-profile').click()
    page.locator('#confirm-reset').click()
    page.reload()
    gone=snap(page)
    assert gone['epoch']!=truth['epoch'] and not gone['history'] and not gone['badges']
    assert gone['profileRevision']==0 and journal(page)==legacy and sha(LEGACY)==RC1
    report['reset']=dict(revision=gone['profileRevision'],legacy_original=True,epoch_changed=True)
    page.goto(LEGACY.as_uri())
    assert journal(page)==legacy and snap(page)['badges']==['portal-arcade']
    report['rollback_loaded']=True

if __name__=='__main__':
    cli=inputs()
    with session(cli,'migration') as (page,report):
        upgrade(cli,page,report)
