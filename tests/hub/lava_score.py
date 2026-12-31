"""Observe the actual scoreboard. Confirm each room's fixed and skill-dependent bonuses."""


def begin(frame):
    # This observer only consumes the visible score text. It never drives the game.
    return frame.evaluate_handle("""()=>{
      const hud=document.getElementById('points'), values=[parseInt(hud.textContent)];
      const observer=new MutationObserver(rows=>{
        for(const row of rows)for(const n of row.addedNodes){
          const v=parseInt(n.textContent);
          if(Number.isInteger(v)&&v!==values.at(-1))values.push(v);
        }
      });
      observer.observe(hud,{childList:true,subtree:true});
      return {values,observer};
    }""")


def grade(frame,handle,index):
    seq=handle.evaluate("h=>{h.observer.disconnect();return h.values}")
    handle.dispose()
    time=frame.locator('#time').inner_text()
    remaining=int(time.split(':')[-1])
    assert 0<remaining<=36 and len(seq)>23,(index,seq,time)
    assert frame.locator('#hp').inner_text()=='♥♥♥'
    assert frame.locator('#stock').inner_text().endswith('×3')
    finish=300+remaining*10+(300 if index==3 else 0)
    deltas=[n-p for n,p in zip(seq[1:],seq)]
    assert deltas[-1]>=finish,(deltas,finish)
    deltas[-1]-=finish
    # Every landing advances exactly one numbered shelf. Each fifth shelf is a checkpoint.
    # A monster or gold bonus can share the landing frame.
    # A collected shard (50) and creature (35) can coincide in midair.
    # 85 can also mean gold (75) and a landing (10) in the third room.
    # Keep both explanations until the four checkpoint boundaries disambiguate.
    states={(0,0,0,0,0)}
    for delta in deltas:
        if delta==0:continue
        next_states=set()
        for shelves,flags,shards,creatures,gold in states:
            for landing in (0,1):
                shelf=shelves+landing
                if shelf>23:continue
                flag=int(landing and shelf%5==0)
                for shard in (0,1):
                    for creature in (0,1):
                        for edge in range(2 if index==2 and shelf%3==1 and shelf%5 else 1):
                            if flag and (shard or creature or edge):continue
                            if delta==10*landing+100*flag+50*shard+35*creature+75*edge:
                                next_states.add((shelf,flags+flag,shards+shard,creatures+creature,gold+edge))
        assert next_states,(index,delta,seq,states)
        states=next_states
    valid={r for r in states if r[:2]==(23,4) and r[2]<=18 and r[3]<=9 and r[4]<=6}
    assert len(valid)==1,(index,valid,seq)
    c=dict(zip(('shelves','flags','shards','creatures','gold'),valid.pop()))
    got=23*10+4*100+50*c['shards']+35*c['creatures']+75*c['gold']+finish
    assert got==seq[-1]-seq[0],(seq,c,got)
    return dict(gate=index+1,start=seq[0],end=seq[-1],seconds=remaining,bonuses=dict(c),
                completion=finish,points=got,observations=seq)


def jumps(frame, finish):
    """Keep each delivered jump's visible HUD position. Passive observations only."""
    return frame.evaluate_handle("""finish=>{
      const rows=[], target=document.getElementById('track');
      const listen=e=>{
        if(e.isTrusted&&e.code==='ArrowUp'&&!e.repeat)
          rows.push([parseFloat(target.style.width)*finish/100,performance.now(),document.getElementById('hp').textContent]);
      };
      addEventListener('keydown',listen,true);
      return {rows,close(){removeEventListener('keydown',listen,true);return rows}};
    }""",finish)


def observations(handle, goals):
    rows=handle.evaluate('h=>h.close()')
    handle.dispose()
    return [dict(aim=round(goal,2),heard=round(x,2),delta=round((x-goal)/5.75,3),
                 offset_ms=round(t-rows[0][1],2),hp=hp) for goal,(x,t,hp) in zip(goals,rows)]
