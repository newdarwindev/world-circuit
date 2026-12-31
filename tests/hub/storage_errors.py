"""Browser-local fault fixtures. No outcome injections or synthetic clocks."""
from common import *
from migration import win

# Scope these faults to the isolated test profile only. Never modify an application file.
FAULTS={
    'truncated':"""const store=Storage.prototype.setItem;
      Storage.prototype.setItem=function(k,v){
        return store.call(this,k,k.startsWith('ndwc.c1.patch.')?v.substr(0,18):v)}""",
    'quota':"""const store=Storage.prototype.setItem;
      Storage.prototype.setItem=function(k,v){
        if(k.startsWith('ndwc.c1.patch.'))throw new DOMException('Capacity','QuotaExceededError');
        return store.call(this,k,v)}""",
    'silent':"""const store=Storage.prototype.setItem;
      Storage.prototype.setItem=function(k,v){
        if(k.startsWith('ndwc.c1.patch.'))return;
        return store.call(this,k,v)}""",
}

def degraded(cli,page,report):
    report['scope']='Local failure injection on storage only, real play and visible session warning.'
    report['cases']=[]
    for name,case in FAULTS.items():
        child_page=page.context.new_page()
        child_page.add_init_script("if(window===parent){"+case+"}")
        fit(child_page,cli.width,cli.height)
        child_page.goto(cli.app.resolve().as_uri())
        assert not snap(child_page)['badges']
        first,_=win(child_page)
        state=snap(child_page)
        assert state['persistence']=='session-only' and state['persistenceError']
        assert state['durableWrites']==0 and state['profileWrites']==1 and state['resultCount']==1
        expect(child_page.locator('#profile-warning')).to_be_visible()
        warning=child_page.locator('#profile-warning').inner_text()
        assert 'Session only' in warning
        child_page.screenshot(path=cli.out/(name+'.png'))
        second,_=win(child_page)
        state=snap(child_page)
        assert state['badges']==['portal-arcade'] and len(state['history'])==2
        assert first['runId']!=second['runId'] and state['durableWrites']==0
        child_page.reload()
        refreshed=snap(child_page)
        assert not refreshed['history'] and not refreshed['badges']
        report['cases'].append(dict(fault=name,wins=state['history'],warning=warning,
          durable=state['durableWrites'],history_after_reload=refreshed['history']))
        child_page.close()
    page.reload()
    assert not snap(page)['badges']
    report['after_faults'],_=win(page)
    page.reload()
    restore=snap(page)
    assert len(restore['history'])==1 and restore['badges']==['portal-arcade']
    report['recovered_from_fresh_page']=True

if __name__=='__main__':
    cli=inputs()
    with session(cli,'storage_errors') as (page,report):
        degraded(cli,page,report)
