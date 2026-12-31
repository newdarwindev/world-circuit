"""First and settled outcomes after native Escape, touch and rotation."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

def sample_zoo(p,cli,r):
    f=enter(p,'zoo-shift')
    r['returns']=[]
    for i in range(4):
        target=f.locator('#cards button[data-mode="'+str(i)+'"]')
        target.focus()
        p.keyboard.press('Enter')
        popup=f.locator('#sheet')
        expect(popup).to_be_visible()
        for key in ('Tab','Tab','Shift+Tab'):
            p.keyboard.press(key)
            assert popup.evaluate('d=>d.contains(document.activeElement)')
        log=popup.evaluate_handle("""d=>{
          const result={changes:[]};
          const start=e=>{if(e.key==='Escape')result.start=performance.now()};
          const seen=e=>result.changes.push({ms:performance.now()-result.start,
            id:e.target.id,mode:e.target.dataset.mode||null});
          addEventListener('keydown',start,{capture:true,once:true});
          addEventListener('focusin',seen,true);
          return {finish(){removeEventListener('focusin',seen,true);return result}};
        }""")
        p.keyboard.press('Escape')
        expect(popup).to_be_hidden()
        quick=target.evaluate("el=>el===document.activeElement")
        f.wait_for_function('n=>document.activeElement?.dataset?.mode===String(n)',arg=i,timeout=1200)
        p.wait_for_timeout(120)
        logrow=log.evaluate('o=>o.finish()')
        log.dispose()
        assert target.evaluate("el=>el===document.activeElement")
        r['returns'].append(dict(mode=i,first_read=quick,focus=logrow))
    p.screenshot(path=cli.out/'returned.png')
    leave(p,'zoo-shift')

def rotate(p,cli,r):
    r['touches']=[]
    for width,height in [(360,640),(320,640)]:
        p.set_viewport_size({'width':width,'height':height})
        p.locator('#windowball button').first.tap()
        wait(p,lambda s:s['frameReady'] and s['activeMode']=='windowball')
        f=child(p)
        start=f.locator('#center')
        expect(start).to_be_visible()
        start.tap()
        expect(start).to_contain_text('Pause')
        expect(f.locator('#time')).not_to_have_text('1:30',timeout=4500)
        for w,h,label in [(height,width,'Resume'),(width,height,'Pause'),(height,width,'Resume')]:
            p.set_viewport_size({'width':w,'height':h})
            size=p.evaluate('[innerWidth,innerHeight]')
            assert size==[w,h]
            trace=start.evaluate_handle("""el=>{
              const result={events:[],labels:[]},t=performance.now();
              const listen=e=>result.events.push({type:e.type,ms:performance.now()-t,
                trusted:e.isTrusted,x:e.clientX,y:e.clientY});
              for(const type of ['pointerdown','pointerup','click'])el.addEventListener(type,listen);
              const changes=new MutationObserver(()=>{
                const value=el.textContent.trim();
                if(value!==result.labels.at(-1)?.value)result.labels.push({ms:performance.now()-t,value});
              });
              changes.observe(el,{childList:true,subtree:true,characterData:true});
              return {finish(){
                changes.disconnect();
                for(const type of ['pointerdown','pointerup','click'])el.removeEventListener(type,listen);
                return result;
              }};
            }""")
            start.tap()
            first=start.inner_text()
            p.wait_for_timeout(340)
            settled=start.inner_text()
            observed=trace.evaluate('o=>o.finish()')
            trace.dispose()
            clock=f.locator('#time')
            current=clock.inner_text()
            row=dict(size=size,first=first,settled=settled,expected=label,clock=current,trace=observed)
            r['touches'].append(row)
            emit(cli.out/'settle.json',r)
            assert [e['type'] for e in observed['events'] if e['trusted']]==['pointerdown','pointerup','click'],row
            assert label in settled,row
            if label=='Resume':
                p.wait_for_timeout(1100)
                assert clock.inner_text()==current
                p.screenshot(path=cli.out/(f'rotated-{w}x{h}.png'))
            else:expect(clock).not_to_have_text(current,timeout=3100)
        leave(p,'windowball')
    assert not snap(p)['journal'] and not snap(p)['badges']

if __name__=='__main__':
    cli=inputs()
    cli.touch=True
    with session(cli,'settle') as (p,r):
        r['scope']='Desktop Chrome with emulated touch and resized CSS dimensions. Browser taps, no physical device.'
        sample_zoo(p,cli,r)
        rotate(p,cli,r)
