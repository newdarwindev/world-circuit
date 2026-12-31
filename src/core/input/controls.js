/* Store game controls only. Free-text fields never supply keystrokes. */
(() => {
  'use strict';
  const g=WCGame, cfg=WCConfig, opts=cfg.bindings||{}, held=new Map(), active=new Map();
  // Drain seat one after all seat-zero edges, before incrementing the simulation tick.
  const second=[];
  let surface=null;
  const activity=()=>cfg.game==='G02'?window.WCZoo?.observe?.().modeId:null;
  function flush(){
    for(const fire of second.splice(0))fire();
    if(cfg.pads&&['G02','G08'].includes(cfg.game)&&g.tick%6===0){
      const mode=cfg.game==='G08'?(g.actingSeat?'second':'first'):activity();
      if(surface!==mode){surface=mode;g.send({type:'wc:pad-mode',mode})}
    }
  }
  function deliver(code,down,el,player,dispatch,key){
    if(player===1)second.push(()=>press(code,down,el,player,true,key));
    else press(code,down,el,player,dispatch,key);
  }
  const allowed=code=>/^(Key[A-Z]|Digit[0-9]|Arrow(Up|Down|Left|Right)|Enter|Escape|Space|Tab|Backspace|Comma|Period|ShiftLeft|ShiftRight)$/.test(code);
  const textTarget=el=>el?.matches?.('input:not([type=checkbox]):not([type=radio]):not([type=range]),textarea,[contenteditable=true]');
  function target(el){
    if(!el||el===document||el===window||el===document.documentElement)return;
    if(el.id&&/^[a-zA-Z][\w-]{0,63}$/.test(el.id))return {kind:'selector',selector:'#'+el.id};
    const path=[];
    for(let n=el;n&&n!==document.documentElement;n=n.parentElement)
      path.unshift(Array.prototype.indexOf.call(n.parentNode.children,n));
    return {kind:'path',path};
  }
  function resolve(t){
    if(!t)return document.body;
    if(t.kind==='selector')return document.getElementById(t.selector.slice(1));
    return t.path.reduce((p,i)=>p?.children[i],document.documentElement);
  }
  function seat(code){
    if(cfg.game==='G08'&&/^Digit[1-6]$/.test(code))return g.actingSeat;
    if(cfg.modeId==='camera-tag')return /^Key[FJKL]$/.test(code)?1:0;
    if(cfg.modeId==='zoo-shift'){
      switch(activity()){
        case 'raid':return /^Key[UIJKL]$/.test(code)?1:0;
        case 'duel':return /^Key[QWASLO]$/.test(code)?1:0;
        case 'signal':return code==='Space'&&window.WCZoo.observe().activity?.view==='map-reader'?1:0;
        default:return 0;
      }
    }
    if(cfg.modeId==='windowball'&&['Comma','Period'].includes(code))return 1;
    return /^(Arrow|Digit[789])/.test(code)&&['perspective-break','windowball'].includes(cfg.modeId)?1:0;
  }
  function keyName(code){
    if(/^Key/.test(code))return code.slice(3).toLowerCase();
    if(/^Digit/.test(code))return code.slice(5);
    return {Space:' ',Comma:',',Period:'.',ShiftLeft:'Shift',ShiftRight:'Shift'}[code]||code;
  }
  const makeKey=(el,a)=>el.dispatchEvent(new KeyboardEvent(a.type,{bubbles:true,cancelable:true,code:a.code,key:a.key}));
  function press(code,down,el,player=seat(code),dispatch=false,key=keyName(code)){
    if(!allowed(code))return;
    const a={type:down?'keydown':'keyup',code,key};
    if(down)held.set(player+'-'+code,{code,player});else held.delete(player+'-'+code);
    g.record(a,target(el),player);
    if(dispatch)makeKey(el,a);
  }
  function keys(e){
    if(!e.isTrusted||g.replay||g.paused||e.metaKey||e.ctrlKey||e.altKey||textTarget(e.target))return;
    if(!allowed(e.code)||e.target.tagName==='SELECT')return;
    const mapped=Object.hasOwn(opts,e.code)&&!e.target.matches('input,select,textarea');
    const code=mapped?opts[e.code]:e.code;
    const player=e.type==='keyup'?([...held.values()].find(x=>x.code===code)?.player??seat(code)):seat(code);
    if(mapped||player===1){e.preventDefault();e.stopImmediatePropagation()}
    if(e.repeat){e.stopImmediatePropagation();return}
    deliver(code,e.type==='keydown',e.target,player,mapped,mapped?keyName(code):e.key);
  }
  for(const key of ['keydown','keyup'])addEventListener(key,keys,true);
  function release(){
    for(const {code,player} of held.values())if(player===0)press(code,false,document.body,player,true);
    releasePointers();
    flush();
    for(const {code,player} of held.values())press(code,false,document.body,player,true);
    held.clear();
  }
  addEventListener('blur',release);

  function change(e){
    if(!e.isTrusted||g.replay)return;
    const el=e.target, id=target(el);
    if(el.tagName==='SELECT')g.record({type:'select',value:el.value},id);
    else if(el.type==='checkbox'||el.type==='radio')g.record({type:'check',checked:el.checked},id);
    else if(el.type==='range')g.record({type:'range',value:Math.round(Number(el.value))},id);
    else if(el.id==='course-number'&&/^\d{1,4}$/.test(el.value))
      g.record({type:'menu',value:Number(el.value)},id);
  }
  addEventListener('change',change,true);
  function touchSeat(el,e){
    if(el.closest('[data-seat="1"]'))return 1;
    switch(cfg.game){
      case 'G04':return el.closest('#directorPad')?1:0;
      case 'G08':return el.closest('#pads')?g.actingSeat:0;
      case 'G06':
        if(el.closest('.pad.right'))return 1;
        if(el.id==='court'&&document.getElementById('mode')?.value==='two'){
          const r=el.getBoundingClientRect();
          return Number(e.clientX>r.left+r.width/2);
        }
        break;
      case 'G07':return el.closest('#p1')?1:0;
    }
    return 0;
  }
  addEventListener('click',e=>{
    if(!e.isTrusted||g.replay)return;
    const el=e.target.closest('button,[role=button],summary,canvas,[data-wc-click]');
    if(!el || el.closest('[data-wc-exclude]') || (cfg.modeId==='portal-arcade'&&el.id==='build'))return;
    // A pointer pad acts on pointerdown/up. Its zero-detail click handler
    // is reserved for keyboard activation and must not also fire in a film.
    if(e.detail&&((cfg.game==='G06'&&el.hasAttribute('data-key'))||
                  (cfg.game==='G05'&&el.hasAttribute('data-pad'))))return;
    if(el.tagName==='CANVAS')point(e,el,'pointerclick',0);
    else if(el.dataset.seat==='1'&&el.tagName==='BUTTON'){
      e.preventDefault();e.stopImmediatePropagation();
      second.push(()=>{
        if(!el.isConnected||el.disabled)return;
        g.record({type:'click'},target(el),1);
        el.click();
      });
    }else g.record({type:'click'},target(el),touchSeat(el,e));
  },true);
  const scale=x=>Math.max(0,Math.min(65535,Math.round(65535*x)));
  function point(e,el,type,pointerId,seatId=touchSeat(el,e)){
    const box=el.getBoundingClientRect();
    if(!box.width||!box.height)return;
    g.record({type,pointerId,button:Math.max(0,e.button),buttons:e.buttons&31,
      x:scale((e.clientX-box.x)/box.width),y:scale((e.clientY-box.y)/box.height)},
      target(el),seatId);
  }
  addEventListener('pointerdown',e=>{
    if(!e.isTrusted||g.replay)return;
    const el=e.target.closest('button,canvas,[id],[data-pad]');
    if(!el || (!el.onpointerdown && el.tagName!=='CANVAS' && !el.hasAttribute('data-pad')))return;
    let id=0;
    const busy=new Set([...active.values()].map(v=>v.id));
    while(busy.has(id))id++;
    if(id>15)return;
    active.set(e.pointerId,{el,id,seatId:touchSeat(el,e)});
    point(e,el,'down',id);
  },true);
  for(const type of ['pointermove','pointerup','pointercancel','lostpointercapture']){
    addEventListener(type,e=>{
      if(!e.isTrusted||g.replay)return;
      const item=active.get(e.pointerId);
      if(!item)return;
      const move=type==='pointermove';
      if(!move)active.delete(e.pointerId);
      point(e,item.el,move?'move':'up',item.id,item.seatId);
    },true);
  }
  function releasePointers(){
    for(const [source,{el,id,seatId}] of active){
      active.delete(source);
      const details={bubbles:true,button:0,buttons:0,pointerId:source};
      g.record({type:'up',pointerId:id,button:0,buttons:0,x:0,y:0},target(el),seatId);
      el.dispatchEvent(new PointerEvent('pointerup',details));
      if(el.hasPointerCapture?.(source))el.releasePointerCapture(source);
      else el.dispatchEvent(new PointerEvent('lostpointercapture',details));
    }
  }
  function play(row){
    const a=row.action,el=resolve(row.target);
    const notify=type=>el.dispatchEvent(new Event(type,{bubbles:true}));
    if(a.type==='keyup'||a.type==='keydown'){makeKey(el||document.body,a);return}
    if(!el)throw new Error('Missing replay target');
    switch(a.type){
      case 'click': el.click();return;
      case 'check': el.checked=a.checked;notify('input');notify('change');return;
      case 'range':case 'select':el.value=String(a.value);notify('input');notify('change');return;
      case 'menu':
        if(el.id!=='course-number')throw Error('Unknown numbered menu');
        el.value=String(a.value).padStart(4,'0');
        notify('input');notify('change');return;
    }
    const rect=el.getBoundingClientRect();
    const info={bubbles:true,cancelable:true,button:a.button,buttons:a.buttons,pointerId:a.pointerId,
      clientX:rect.left+rect.width*(a.x/65535),clientY:rect.top+rect.height*(a.y/65535),
      isPrimary:a.pointerId===0,pointerType:'mouse'};
    el.dispatchEvent(new PointerEvent(a.type==='pointerclick'?'click':'pointer'+a.type,info));
    if(a.type==='up')el.dispatchEvent(new PointerEvent('lostpointercapture',info));
  }
  g.input({play,release,flush,pad(m){
    if((m.seat===0||m.seat===1)&&typeof m.down==='boolean')deliver(m.code,m.down,document.body,m.seat,true);
  }});
})();
