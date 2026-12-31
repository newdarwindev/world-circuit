"""A natural cabinet win and deterministic re-simulation from the saved input stream."""
from common import *

def win(page):
    f=enter(page,'portal-arcade')
    def hit(name):
        f.get_by_role('button',name=name,exact=True).click()
    for choice in ["Call a vote →","A · Admit","Count now","Play cabinet"]:hit(choice)
    wait(page,lambda x:x['activeRunId'])
    for right in [False,False,True,True]:
        if right:hit("Right →")
        hit("Hop")
        page.wait_for_timeout(450)
    expect(f.locator('#headline')).to_have_text("Cleared!")
    state=wait(page,lambda x:x['resultCount']==1)
    row=state['results'][0]
    assert row['outcome']=='win' and row['score']==[1,0] and state['badges']==['portal-arcade']
    assert state['durableWrites']==1 and len(state['clips'])==1,(state['clipIssue'],row)
    leave(page,'portal-arcade')
    return row

def watch_saved(page,run,output,timeout=35,require_match=True):
    before=snap(page)
    listbox=page.locator("#circuit-record")
    if not listbox.evaluate("el=>el.open"):listbox.locator("summary").click()
    button=page.locator(f'button.watch[data-run="{run}"]')
    expect(button).to_be_visible()
    button.click()
    wait(page,lambda x:x['replay'] and x['frameReady'])
    page.screenshot(path=output/"replay.png")
    after=wait(page,lambda x:x['replay']['status']!='playing',timeout)
    print("Replay observation",after['replay'],flush=True)
    for key in ['history','profileRevision','badges','cosmetics','resultCount','court','durableWrites']:
        assert before[key]==after[key],(key,before[key],after[key])
    if require_match:assert after['replay']['status']=='matched' and after['replay']['checks']>=2
    page.locator("#leave").click()
    expect(button).to_be_focused()
    return after['replay']

if __name__=='__main__':
    cli=inputs()
    with session(cli,'film') as (page,r):
        row=r['recorded']=win(page)
        page.reload()
        state=snap(page)
        assert state['resultCount']==0 and state['history'][0]['runId']==row['runId']
        r['replayed']=watch_saved(page,row['runId'],cli.out)
