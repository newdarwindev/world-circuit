"""Grade observed pointer, focus, keyboard and emulated touch outcomes. Preserve controls."""
import argparse
import hashlib
import json
import os
from pathlib import Path


def review(raw,app):
    data=json.loads(raw.read_text())
    digest=hashlib.sha256(app.read_bytes()).hexdigest()
    assert data['appSha256']==data['appSha256After']==digest and data['unchangedApp']
    result={'app_sha256':digest,'raw_sha256':hashlib.sha256(raw.read_bytes()).hexdigest(),
            'raw':raw.name,'status':'INCOMPLETE','matched':[],'failed':[],'diagnostics':[]}
    def check(label,passed):
        result['matched' if passed else 'failed'].append(label)
    for case in data['cases']:
        k=case['kind']
        r=case['result']
        size='x'.join(map(str,r.get('size',[])))
        if k=='desktop-pointer':
            for name,obs in r['modes'].items():
                label='pointer '+size+' '+name
                events=obs['events']['inner']
                delivered=any(ev.get('type')=='click' and '#'+ev.get('target','')==obs['control'] for ev in events)
                changed=obs['after']!=obs['before'] and ('Launch' if name=='game-mutation' else 'Pause') in obs['after']
                if r['window']=='fitted':
                    check(label,delivered and changed and not r['pageErrors'] and not r['externalRequests'])
                else:
                    result['diagnostics'].append(dict(test=label,window=r['window'],bounds=r['nativeBounds'],
                        delivered=delivered,changed=changed,childEvents=len(events),before=obs['before'],after=obs['after']))
        elif k=='keyboard':
            check('keyboard '+size, r['keyboardChangedState'] and r['hubFocusRestored'] and r['startAfter']=='Launch')
        elif k=='small-touch':
            check('touch '+size, r['rightChangedState'] and r['hostReturn'] and r['startLabel']=='Launch'
                  and len(r['childPointerEvents'])>0)
        elif k=='touch-rotation-resize':
            check('rotation '+str(r['from'])+' to '+str(r['to']),
                  r['startObserved'] and r['pauseObserved'] and r['actualViewportAfter']==r['to']
                  and r['clockDuringPlay']!=r['clockBeforeResize'])
        elif k=='modal-focus-original':
            assert r['scriptSha256'] is None
            for obs in r['games']:
                check('modal '+obs['mode'], all(obs[x] for x in
                      ('opened','initialFocusInside','closedWithEscape','focusReturnedToOpener')) and
                      not obs['focusEscapedDialog'] and not obs['hostControlReachedWhileOpen'])
    check('coverage',len(set(result['matched']+result['failed']))==16 and len(result['diagnostics'])==4)
    result['status']='FAIL' if result['failed'] else 'PASS'
    result['scope']='The four unfitted headless surfaces are negative controls. Fitted native bounds use unchanged CSS sizes. Mobile is emulated.'
    return result

if __name__=='__main__':
    if not __debug__:raise RuntimeError('Enable assertions')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('raw',type=Path)
    parser.add_argument('app',type=Path)
    parser.add_argument('summary',type=Path)
    args=parser.parse_args()
    os.umask(0o077)
    r=review(args.raw,args.app)
    with args.summary.open('x') as out:json.dump(r,out,ensure_ascii=False,indent=2);out.write('\n')
    print(r['status'],len(r['matched']),'observations',r['failed'])
    if r['failed']:raise SystemExit(1)
