"""Play a natural match with paddle clicks. The driver controls both seats."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

def run(p,r,cli):
    p.locator('#controls').click()
    p.locator('#speed').select_option('4')
    p.locator('#apply-settings').click()
    f=enter(p,'windowball')
    f.locator('#mode').press('2')
    expect(f.locator('#mode')).to_have_value('two')
    f.locator('#center').click()
    expect(f.locator('#cover')).to_be_hidden()
    for name in ['Cat up','Owl up']:
        target=f.get_by_role('button',name=name)
        target.tap() if cli.touch else target.click()
    p.keyboard.down('ArrowUp')
    try:expect(f.locator('#cover')).to_be_visible(timeout=135000)
    finally:p.keyboard.up('ArrowUp')
    state=wait(p,lambda x:x['resultCount']==1)
    item=state['history'][-1]
    assert item['modeId']=='windowball' and item['score'][0]!=item['score'][1]
    shown=f.locator('#scoreline').inner_text()
    assert ' – '.join(map(str,item['score'])) in shown
    film=p.evaluate("id=>clipCache.get(id)",item['resultId'])
    assert film,state['clipIssue']
    emit(cli.out/'windowball-record.json',film)
    r.update(visible=shown,row=item,events=film['inputs'][:22],replay=None)
    p.screenshot(path=cli.out/'played.png')
    leave(p,'windowball')
    p.reload()
    p.locator('#circuit-record summary').click()
    p.locator('.watch').click()
    verdict=wait(p,lambda s:s['replay'] and s['replay']['status']!='playing',timeout=45)
    r['replay']=verdict['replay']
    p.screenshot(path=cli.out/'watched.png')
    assert state['journal']==verdict['journal']
    assert r['replay']['status']=='matched',r['replay']
    assert r['replay']['checks']==len(film['checkpoints'])
    downs=[e for e in film['inputs'] if e['action']['type']=='down']
    assert [e['seat'] for e in downs]==[0,1],downs

if __name__=='__main__':
    cli=inputs()
    with session(cli,'pointer_movie') as (p,r):run(p,r,cli)
