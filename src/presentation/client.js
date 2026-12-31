/* Optional, passive view. No scene callback owns simulation ticks or game input. */
(() => {
  'use strict';
  const cfg=WCConfig, game=WCGame;
  let active=false, view=null, raf=0, last=-1, frame=null;
  function read(size){
    try{return game.scene(size)}catch{return null}
  }
  function sample(force=false){
    // At most one view per six simulation ticks unless the visible layout changes.
    if(!active||!view||document.hidden||(!force&&game.tick-last<6))return;
    last=game.tick;
    const snapshot=read(view);
    if(!snapshot)return;
    if(parent!==window)parent.postMessage({type:'wc:frame',serial:cfg.serial,
      modeId:cfg.modeId,cast:snapshot},'*');
    else if(frame)frame(snapshot);
  }
  function paint(){
    raf=0;
    if(!active||document.hidden)return;
    sample();
    if(!game.paused)raf=requestAnimationFrame(paint);
  }
  function start(enabled,next){
    if(raf)cancelAnimationFrame(raf);
    raf=0;active=enabled;
    if(!enabled)return;
    if(next)view={width:Math.min(4096,Math.max(1,next.width|0)),
      height:Math.min(4096,Math.max(1,next.height|0)),split:next.split===true,
      reduced:next.reduced===true};
    sample(true);
    if(!document.hidden&&!game.paused)raf=requestAnimationFrame(paint);
  }
  document.addEventListener('visibilitychange',()=>{if(active)start(true)});
  if(parent!==window){
    addEventListener('message',e=>{
      const m=e.data;
      if(e.source!==parent||m?.serial!==cfg.serial)return;
      if(m.type==='wc:scene')start(m.show===true,m.view);
      else if(m.type==='wc:freeze'&&active)start(true);
    });
    return;
  }
  if(!cfg.standalone)return;
  document.addEventListener('DOMContentLoaded',()=>{
    // The optional independent-file preview stays below the game surface.
    const item=document.createElement('details');
    item.id='wc-practice-cast';
    item.setAttribute('data-wc-exclude','');
    item.style.cssText='box-sizing:border-box;max-width:690px;margin:14px auto 32px;padding:12px 16px;border-radius:14px;background:#111a31;color:#fff8df;font:600 15px/1.5 system-ui;text-align:left';
    item.innerHTML='<summary style="cursor:pointer;min-height:40px;line-height:40px;color:#98ffe5">Studio · meet the cast</summary>'+
      '<canvas role="img" aria-label="A view of the cast reacting to this game" style="display:block;width:100%;height:auto;aspect-ratio:16/9;border-radius:9px"></canvas>'+
      '<div style="padding-top:10px" data-caption></div>';
    document.body.append(item);
    const canvas=item.querySelector('canvas'),caption=item.querySelector('[data-caption]');
    const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches;
    let stage=null;
    frame=shot=>{
      if(!stage)return;
      const pose=WCScene.presentation(shot);
      if(pose)stage.set(pose);
      const text=shot.actor+' · '+(shot.readout||shot.pose+' · '+shot.emotion);
      if(caption.textContent!==text)caption.textContent=text;
    };
    item.addEventListener('toggle',()=>{
      if(item.open){
        try{
          if(!stage)stage=WCStudio.mount(canvas,{game:cfg.game,detail:'far',reducedMotion:reduced,seed:cfg.seed});
          stage.setVisible(true);
          start(true,{width:canvas.clientWidth,height:canvas.clientHeight,reduced});
        }catch{
          caption.textContent='Cast preview unavailable. The game above stays playable.';
          start(false);
        }
      }else{start(false);stage?.setVisible(false)}
    });
    addEventListener('pagehide',()=>{start(false);stage?.destroy();stage=null});
  },{once:true});
})();
