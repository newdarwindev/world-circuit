/* A pure adapter for play on the same screen. No device metadata enters the game. */
(function(root){
  'use strict';
  const arrows=['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'];
  const map={
    'camera-tag':[['KeyA','KeyD','KeyW','KeyS','Space'],['KeyJ','KeyL',null,null,'KeyK','KeyF']],
    'perspective-break':[['KeyA','KeyD','KeyW','KeyS','KeyW','KeyS'],[...arrows,'ArrowUp','ArrowDown']],
    'windowball':[['KeyQ','KeyE','KeyW','KeyS','KeyD'],['Comma','Period','ArrowUp','ArrowDown','ArrowLeft']],
    'world-anarchy':[[...arrows,'Space','KeyX','KeyE','Digit1','Digit2']],
    'portal-arcade':[[...arrows,'Space','KeyX','KeyZ','KeyU']],
    'game-mutation':[[...arrows,'Space','KeyA','KeyB']],
    'director-cut':[['Digit5','Digit6',null,null,'Digit1','Digit2','Digit3','Digit4']],
    'zoo-shift':[[...arrows,'Space','ShiftLeft','Digit1','Digit2','Digit3']],
    'zoo-raid':[['KeyA','KeyS','KeyQ','KeyW','KeyF'],['KeyJ','KeyK','KeyU','KeyI','KeyL']],
    'zoo-signal':[[...arrows,'Space'],[null,null,null,null,'Space']],
    'zoo-duel':[['Digit3','Digit4','Digit1','Digit2','Space','ShiftLeft'],
      ['KeyA','KeyS','KeyQ','KeyW','KeyL','KeyO']]
  };
  map['director-partner']=[null,map['director-cut'][0]];
  function frame(mode,pads,held=new Map()){
    const next=new Map(), signals=[];
    for(let seat=0;seat<2;seat++){
      const p=pads[seat],keys=map[mode]?.[seat];
      if(!keys||!p||p.connected===false)continue;
      const bit=i=>!!p.buttons?.[i]?.pressed;
      const x=p.axes?.[0]||0,y=p.axes?.[1]||0;
      const pressed=[bit(14)||x<-.45,bit(15)||x>.45,bit(12)||y<-.45,bit(13)||y>.45,bit(0),bit(1),bit(2),bit(3),bit(5)];
      keys.forEach((code,i)=>{if(code&&pressed[i])next.set(seat+'-'+code,{seat,code})});
    }
    held.forEach((data,k)=>{if(!next.has(k))signals.push({...data,down:false})});
    next.forEach((data,k)=>{if(!held.has(k))signals.push({...data,down:true})});
    return {held:next,signals};
  }
  // Join on a real gameplay input or Menu. An unused pad never blocks the game.
  // Seat numbers are stable even while a disconnected slot is empty.
  function session(joined=[]){
    const seats=new Set(joined);
    let menu=false, interlock=false;
    return (mode,pads,focused,paused)=>{
      const keys=frame(mode,pads);
      const next=[0,1].filter(i=>map[mode]?.[i]&&pads[i]?.connected!==false&&pads[i]?.buttons?.[9]?.pressed);
      const toggle=focused&&!!next.length&&!menu;
      menu=!!next.length;
      if(focused&&!paused){
        for(const n of next)seats.add(n);
        for(const e of keys.signals)seats.add(e.seat);
      }
      const missing=[...seats].filter(i=>!pads[i]||pads[i].connected===false).sort();
      if(missing.length)interlock=true;
      const wait=interlock&&!missing.length&&keys.signals.some(e=>seats.has(e.seat));
      if(!missing.length&&!wait)interlock=false;
      return {joined:[...seats].sort(),missing,wait,toggle};
    };
  }
  if(typeof module==='object'&&module.exports)module.exports={frame,session};
  else root.WCPads=Object.freeze({frame,session});
})(globalThis);
