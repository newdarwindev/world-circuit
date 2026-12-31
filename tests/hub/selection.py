"""Identify which browser actions on a select reach the trusted event boundary."""
from common import *

def exercise(page,r):
    r['scope']='Compare the recorded browser change event using two ways of selecting the same visible match type.'
    for key in ('select_option','native'):
        fr=enter(page,'windowball')
        el=fr.locator('#mode')
        events=el.evaluate_handle("""e=>{
            const rows=[];
            for(const name of ['input','change'])
              e.addEventListener(name,event=>rows.push({value:e.value,type:name,trusted:event.isTrusted}));
            return rows;
        }""")
        expect(el).to_have_value('cpu')
        if key=='native':el.press('2')
        else:el.select_option('two')
        expect(el).to_have_value('two')
        rows=events.json_value()
        r['modes'].append(dict(mode='windowball',action=key,events=rows))
        assert any(x['type']=='change' and x['value']=='two' and x['trusted']==(key=='native') for x in rows),rows
        leave(page,'windowball')


if __name__=='__main__':
    args=inputs()
    with session(args,'selection') as (page,report):exercise(page,report)
