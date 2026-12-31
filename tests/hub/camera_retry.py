"""Real Camera Tag retries via the child menu. No packet injection, no clock override."""
import re

from common import *
from film import watch_saved


def trial(page,report,cli):
    report['scope']='Standard solo, standalone route. Two 45-second Window Sprints with no Runner moves. Real setup and Play again.'
    page.locator('#controls').click()
    page.locator('#speed').select_option('4')
    page.locator('#apply-settings').click()
    frame=enter(page,'camera-tag')
    expect(frame.locator('#difficulty')).to_have_value('standard')
    frame.locator('button[data-value="guest"]').click()
    expect(frame.locator('#clock')).to_have_text("0:45")
    attempts=[]
    for count,opener in enumerate(['#start','#retry'],1):
        frame.locator(opener).click()
        expect(frame.locator('#live')).to_be_visible()
        a=wait(page,lambda s:s['activeRunId'] and s['route']=='standalone')
        identity=a['activeRunId']
        if attempts:
            last=attempts[-1]['runId']
            assert last.rsplit('-',1)[0]==identity.rsplit('-',1)[0]
            assert int(last.rsplit('-',1)[1])<int(identity.rsplit('-',1)[1])
            assert a['entryId']==attempts[0]['entryId']
        expect(frame.locator('#clock')).to_have_text('0:44',timeout=12000)
        expect(frame.locator('#winner')).to_be_visible(timeout=70000)
        expect(frame.locator('#winner')).to_have_text('Owl wins!')
        recap=frame.locator('#result').inner_text()
        assert '0 gates' in recap and 'Timeout route missed' in recap,recap
        visible=[int(x) for x in re.findall(r'(?:Lion|Owl) (-?\d+) /',recap)]
        s=wait(page,lambda x:x['resultCount']==count)
        row=s['history'][-1]
        counts=re.search(r'(\d+) gates, (\d+) laps, (\d+) tags and (\d+) escapes',recap)
        assert counts,recap
        gates,laps,tags,escapes=map(int,counts.groups())
        expected=[10*gates+20*laps-5*tags+2*escapes,10*tags]
        assert tags>0 and row['score']==visible==expected and row['outcome']=='loss',(row,recap,expected)
        assert not row['qualifying'] and not row['assisted'] and row['tick']>=2700
        assert row['runId']==identity and row['resultId']=='result-'+identity
        assert row['entryId']==a['entryId'] and not s['activeRunId']
        assert s['badges']==[] and s['profileRevision']==s['durableWrites']==count
        attempts.append(row)
        assert s['history']==attempts and row['resultId'] in s['clips'],s['clipIssue']
        report['modes'].append({'mode':'camera-tag','visible':recap,'terminal':row})
        page.screenshot(path=cli.out/('attempt-%d.png'%count))
        emit(cli.out/'camera_retry.json',report)
    leave(page,'camera-tag')
    page.reload()
    assert snap(page)['history']==attempts
    report['replay']=watch_saved(page,attempts[-1]['runId'],cli.out,timeout=70)


if __name__=='__main__':
    args=inputs()
    with session(args,'camera_retry') as (page,report):trial(page,report,args)
