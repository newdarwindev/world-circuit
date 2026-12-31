"""Check replay across a guest cancellation, custom recipe, sibling retry and a bad film."""
from common import *
from journey import frog
from film import watch_saved

def check(cli,page,report):
    page.locator('#controls').click()
    page.locator('#speed').select_option('4')
    page.locator('#apply-settings').click()
    f=enter(page,'portal-arcade')
    def hit(name):
        f.get_by_role("button",name=name,exact=True).click()
    hit('Camera Tag · guest mode')
    hit('Open Camera Tag')
    guest=wait(page,lambda s:s['callerFrozen'] and s['frameReady'] and s['activeMode']=='camera-tag')
    page.locator('#leave').click()
    back=wait(page,lambda s:s['activeMode']=='portal-arcade' and not s['callerFrozen'])
    assert back['resultCount']==0 and back['guestEffects']==0
    assert guest['activeRunId'] and not back['activeRunId']
    report['guest_cancel']=dict(run=guest['activeRunId'],effects=back['guestEffects'],results=back['resultCount'])
    field=f.locator('#prompt')
    # Check the custom recipe, including the Enter path, without persisting any prompt text.
    field.fill('Frog jumps over paper comet validation-token-271')
    field.press('Enter')
    expect(f.locator('#name')).to_have_text('Frogfall')
    for n in ('Call a vote →','A · Admit','Count now','Play cabinet'):
        hit(n)
    frog(f)
    one=wait(page,lambda s:s['resultCount']==1)
    assert len(one['clips'])==1,one['clipIssue']
    hit('Retry')
    frog(f)
    two=wait(page,lambda s:s['resultCount']==2)
    assert not two['clipIssue'] and len(two['clips'])==2,two['clipIssue']
    a,b=two['history']
    assert a['runId']!=b['runId'] and a['entryId']==b['entryId']
    assert a['score']==b['score']==[1,0] and two['badges']==['portal-arcade']
    report['wins']=two['history']
    leave(page,'portal-arcade')
    page.reload()
    films=page.evaluate("""()=>Object.keys(localStorage).filter(k=>k.startsWith('ndwc.film.v1.'))
        .map(k=>localStorage.getItem(k))""")
    assert len(films)==2 and all('validation-token' not in v for v in films)
    newest=max((json.loads(x) for x in films),key=lambda x:x['setup']['ordinal'])
    assert newest['setup']['ordinal']==2
    assert any(x['action'].get('choice','').startswith('cabinet-0-') for x in newest['inputs'])
    assert any(x['action'].get('choice')=='return-home' for x in newest['inputs'])
    report['recipe_names_only']=True
    report['replayed']=watch_saved(page,b['runId'],cli.out)
    # Corrupt only the optional cache in a disposable test profile.
    page.evaluate("""id=>{const key=Object.keys(localStorage).find(k=>k.startsWith('ndwc.film.v1.')&&k.endsWith(id))
        const clip=JSON.parse(localStorage[key]);clip.inputs[0].tick+=1;localStorage[key]=JSON.stringify(clip)}""",b['resultId'])
    page.reload()
    state=snap(page)
    assert state['clips']==[a['resultId']] and state['history']==two['history']
    report['bad_clip_discarded']=True
    report['bad_clip_score_retained']=True

if __name__=='__main__':
    cli=inputs()
    with session(cli,'parent_replay') as (page,report):
        check(cli,page,report)
