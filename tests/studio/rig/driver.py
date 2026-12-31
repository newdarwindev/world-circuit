#!/usr/bin/env python3
"""Offline browser qualification for WCRig plus a scratch studio.js integration."""
from __future__ import annotations
import argparse, json, os, sys, hashlib
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[3]
RIG=ROOT/'src/studio/rig.js'
STUDIO=ROOT/'src/studio/studio.js'
sys.path.insert(0,str(ROOT/'tests'/'hub'))
from common import CHROME, fit
PALETTE={
 'fox':{'coat':[.91,.39,.20,1],'cream':[1,.83,.62,1],'dark':[.25,.14,.13,1],'accent':[.96,.68,.24,1],'eye':[.09,.12,.17,1]},
 'owl':{'coat':[.55,.36,.27,1],'cream':[.93,.78,.57,1],'dark':[.19,.13,.16,1],'accent':[.83,.50,.18,1],'eye':[.10,.17,.20,1]},
 'beetle':{'coat':[.17,.50,.45,1],'cream':[.52,.79,.68,1],'dark':[.10,.24,.25,1],'accent':[.91,.62,.26,1],'eye':[.08,.14,.18,1]},
 'otter':{'coat':[.48,.32,.25,1],'cream':[.89,.71,.52,1],'dark':[.19,.13,.12,1],'accent':[.34,.67,.64,1],'eye':[.08,.12,.15,1]},
 'cat':{'coat':[.72,.64,.57,1],'cream':[.98,.85,.72,1],'dark':[.24,.21,.23,1],'accent':[.77,.43,.49,1],'eye':[.08,.14,.16,1]},
 'lion':{'coat':[.83,.48,.20,1],'cream':[1,.82,.51,1],'dark':[.25,.13,.11,1],'accent':[.94,.70,.28,1],'eye':[.10,.15,.17,1]},
 'frog':{'coat':[.24,.76,.59,1],'cream':[.76,.94,.77,1],'dark':[.12,.31,.29,1],'accent':[1,.78,.31,1],'eye':[.08,.19,.22,1]},
 'courier':{'coat':[.61,.37,.22,1],'cream':[.94,.75,.49,1],'dark':[.20,.18,.22,1],'accent':[.18,.67,.62,1],'eye':[.08,.15,.19,1]},
 'orb':{'coat':[.49,.34,.76,1],'cream':[.82,.84,1,1],'dark':[.12,.14,.27,1],'accent':[.28,.89,.89,1],'eye':[.08,.14,.25,1]},
 'gecko':{'coat':[.31,.70,.45,1],'cream':[.82,.86,.52,1],'dark':[.15,.32,.22,1],'accent':[.96,.72,.29,1],'eye':[.08,.16,.15,1]},
 'climber':{'coat':[.43,.65,.42,1],'cream':[.87,.83,.62,1],'dark':[.18,.25,.26,1],'accent':[1,.55,.23,1],'eye':[.07,.15,.16,1]},
 'striker':{'coat':[.16,.58,.85,1],'cream':[.83,.94,1,1],'dark':[.08,.20,.35,1],'accent':[1,.78,.22,1],'eye':[.06,.14,.22,1]},
 'striker2':{'coat':[.94,.38,.38,1],'cream':[1,.87,.78,1],'dark':[.30,.12,.15,1],'accent':[.98,.77,.28,1],'eye':[.10,.14,.20,1]},
 'director':{'coat':[.30,.46,.77,1],'cream':[.90,.82,.66,1],'dark':[.15,.15,.28,1],'accent':[.98,.68,.32,1],'eye':[.08,.16,.24,1]},
 'ollo':{'coat':[.37,.80,.69,1],'cream':[.90,.96,.81,1],'dark':[.10,.23,.29,1],'accent':[.97,.50,.43,1],'eye':[.08,.14,.20,1]}}

def args():
 p=argparse.ArgumentParser();p.add_argument('--out',type=Path,required=True);return p.parse_args()

def patched_studio(source):
 start=source.index('    function animal(')
 end=source.index('    function drawStudioRoom(',start)
 replacement="""    function animal(type,x,z,s,phase,now,active){
      (root.__rigCalls||(root.__rigCalls=[])).push({type,active,pose:state.pose,emotion:state.emotion});
      root.WCRig.draw({sphere,box,palette:PALETTE,type,x,z,s,phase,now,active,state});
    }
"""
 patched=source[:start]+replacement+source[end:]
 call="animal(order[i]||'owl',x,.48,mid?.90:far?.58:.92,i*1.7,state.split||order[i]===state.actor);"
 fixed="animal(order[i]||'owl',x,.48,mid?.90:far?.58:.92,i*1.7,now,state.split||order[i]===state.actor);"
 if patched.count(call)!=1: raise AssertionError('expected one studio animal call site')
 return patched.replace(call,fixed,1)

def main():
 cli=args();os.umask(0o077);cli.out.mkdir(mode=0o700,parents=True,exist_ok=True)
 report={'status':'INCOMPLETE','rig_sha256':hashlib.sha256(RIG.read_bytes()).hexdigest(),
  'studio_sha256':hashlib.sha256(STUDIO.read_bytes()).hexdigest(),'mid_counts':{},'far_counts':{},
  'near_counts':{},'checks':{},'errors':[],'requests':[]}
 with sync_playwright() as pw:
  browser=pw.chromium.launch(executable_path=CHROME,headless=True)
  ctx=browser.new_context(viewport={'width':1366,'height':900},offline=True,reduced_motion='reduce')
  page=ctx.new_page();page.set_default_timeout(7000)
  page.on('pageerror',lambda e:report['errors'].append(str(e)))
  ctx.on('request',lambda r:report['requests'].append(r.url) if r.url.startswith(('http:','https:')) else None)
  report['browser']=browser.version
  report['geometry']=fit(page,1366,900)
  page.set_content('<!doctype html><meta charset="utf-8"><style>body{margin:0;background:#182239;color:#fff;font:16px system-ui}canvas{width:1000px;height:650px;display:block;margin:20px auto;background:#182239}</style><canvas id="view" width="1000" height="650" aria-label="Procedural studio character gallery"></canvas>')
  page.add_script_tag(content=RIG.read_text())
  page.add_script_tag(content=patched_studio(STUDIO.read_text()))
  result=page.evaluate("""({palette})=>{
    const types=WCStudio.mount?WCRig.types:[], details=['near','mid','far'], counts={};
    for(const detail of details){counts[detail]={};for(const type of types){let n=0;
      const a=WCRig.draw({sphere(){n++},box(){n++},palette,type,x:0,z:0,s:.9,phase:.5,now:2.3,active:true,
        state:{detail,pose:'present',emotion:'delighted',direction:'right',game:'G08'}});
      counts[detail][type]={parts:n,hand:a.hand};}}
    const base={type:'owl',pose:'wave',emotion:'delighted',direction:'right',phase:.4,now:2.5};
    const deterministic=JSON.stringify(WCRig.sample(base))===JSON.stringify(WCRig.sample(base));
    const left=WCRig.sample({...base,direction:'left'}),right=WCRig.sample({...base,direction:'right'});
    const from=WCRig.sample({...base,pose:'idle'}),to=WCRig.sample({...base,pose:'celebrate'});
    const blend0=WCRig.sample({...base,pose:'celebrate',motion:{fromPose:'idle',fromEmotion:'neutral',fromDirection:'up',blend:0}});
    const blend1=WCRig.sample({...base,pose:'celebrate',motion:{fromPose:'idle',fromEmotion:'neutral',fromDirection:'up',blend:1}});
    const blendQuarter=WCRig.sample({...base,pose:'celebrate',motion:{fromPose:'idle',fromEmotion:'neutral',fromDirection:'up',blend:.25}});
    const exactFrom=WCRig.sample({...base,pose:'idle',emotion:'neutral',direction:'up'});
    const exactTo=WCRig.sample({...base,pose:'celebrate'});
    let idle=0,prop=0;const common={sphere(){},box(){},palette,type:'courier',x:0,z:0,s:1,phase:0,now:0,active:true};
    idle=WCRig.draw({...common,state:{detail:'near',pose:'idle',emotion:'neutral',game:'G02'}}).parts;
    prop=WCRig.draw({...common,state:{detail:'near',pose:'present',emotion:'focused',game:'G02'}}).parts;
    const api=window.__galleryApi=WCStudio.mount(document.querySelector('#view'),{game:'G08',actors:['owl','cat','beetle'],actor:'owl',pose:'present',emotion:'focused',detail:'mid',framing:'wide',preserveDrawingBuffer:true});
    function render(actors,pose,emotion,detail,game='G08'){
      api.set({actors,actor:actors[actors.length-1],pose,emotion,detail,game,direction:'right',active:true,
        motion:{fromPose:'idle',fromEmotion:'neutral',fromDirection:'up',blend:.68},manualTime:4.2,paused:true});
      api.update(4.2);}
    return {types,counts,checks:{deterministic,gazeSeparates:left.gaze[0]!==right.gaze[0],
      poseChanges:from.arms[1]!==to.arms[1],blendEndpoints:blend0.arms[1]!==blend1.arms[1],
      blendWeightExact:Math.abs(blendQuarter.arms[1]-(exactFrom.arms[1]+(exactTo.arms[1]-exactFrom.arms[1])*.25))<1e-9,
      handPropAddsParts:prop>idle,handPoint:WCRig.draw({...common,state:{detail:'near',pose:'present',emotion:'focused',game:'G02'}}).hand},apiState:{mounted:!!api}};
  }""",{'palette':PALETTE})
  report.update(result);report['checks']['mid_under_42']=max(x['parts'] for x in result['counts']['mid'].values())<=42
  report['checks']['far_lighter_than_near']=max(x['parts'] for x in result['counts']['far'].values())<max(x['parts'] for x in result['counts']['near'].values())
  for detail in ('near','mid','far'):
   report[detail+'_counts']={kind:value['parts'] for kind,value in result['counts'][detail].items()}
  assert all(report['checks'].values()),report['checks']
  galleries=[['fox','owl','beetle'],['otter','cat','lion'],['frog','courier','orb'],
    ['gecko','climber','striker'],['striker2','director','ollo']]
  for i,actors in enumerate(galleries,1):
   page.evaluate("""x=>{window.__galleryApi.set({actors:x,actor:x[1],pose:'present',emotion:'delighted',
      direction:'right',detail:'mid',game:'G08',manualTime:4.2,paused:true});window.__galleryApi.update(4.2)}""",actors)
   page.wait_for_timeout(100)
   page.screenshot(path=str(cli.out/f'gallery-{i:02d}.png'))
  # Focused gesture plate exercises hand-attached parcel/slate and the wing/ear rigs.
  page.evaluate("""()=>window.__galleryApi.set({actors:['owl','courier','director'],actor:'director',game:'G08',
    pose:'wave',emotion:'curious',direction:'left',detail:'near',manualTime:1.75,paused:true})""")
  page.evaluate('window.__galleryApi.update(1.75)');page.wait_for_timeout(100)
  report['last_render_calls']=page.evaluate('window.__rigCalls.slice(-3)')
  report['checks']['active_actor_selected']=any(x['active'] is True and x['pose']=='wave' for x in report['last_render_calls'])
  page.screenshot(path=str(cli.out/'gesture-near.png'))
  report['checks']['browser_errors_clear']=not report['errors'];report['checks']['offline']=not report['requests']
  report['status']='PASS' if all(report['checks'].values()) else 'FAIL'
  (cli.out/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
  ctx.close();browser.close()
 print(json.dumps(report,indent=2),flush=True)
 if report['status']!='PASS':raise SystemExit(1)

if __name__=='__main__':main()
