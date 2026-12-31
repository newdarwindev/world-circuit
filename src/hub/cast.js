/* One scene at a time. The game always has its own playable, low-cost board. */
(() => {
  'use strict';
  const wide=matchMedia('(min-width:1120px) and (min-height:590px)');
  const scenes=[
    ['Portal Arcade','Frog & Cat','Spring gate','wave','delighted'],
    ['Zoo Shift','Kitehare','Parcel depot','present','focused'],
    ['Game Mutation','Orb','Observatory','think','curious'],
    ['Camera Tag','Owl & Lion','Twilight arena','reach','focused'],
    ['Floor Is Lava','Climber','Ember ridge','reach','concerned'],
    ['Windowball','The strikers','Coastal court','celebrate','delighted'],
    ['Perspective Break','Gecko & Frog','Folding bridge','present','curious'],
    ["Director’s Cut",'Director & Ollo','Marquee stage','wave','delighted']
  ];
  const $id=id=>document.getElementById(id);
  const gallery=document.createElement('dialog');
  gallery.id='cast-gallery';gallery.setAttribute('aria-labelledby','gallery-title');
  gallery.innerHTML='<div class="cast-row"><b id="gallery-title">Meet the cast</b>'+
    '<form method="dialog"><button autofocus id="cast-close">Close</button></form></div>'+
    '<div id="cast-home"></div><div class="cast-row" id="cast-select">'+
    '<button id="prev-cast" aria-label="Previous cast">←</button>'+
    '<span id="cast-position"></span><button id="next-cast" aria-label="Next cast">→</button></div>'+
    '<button id="cast-play" class="primary">Play this game</button>';
  document.body.append(gallery);
  const panel=document.createElement('section');
  panel.id='cast-panel';panel.setAttribute('aria-label','Studio preview');
  panel.innerHTML='<div id="cast-image"><canvas role="img" aria-label="Original game cast in a studio set"></canvas>'+
    '<span class="cast-label" id="cast-label"></span></div>'+
    '<div id="cast-script"><small id="cast-set"></small><h2 id="cast-name"></h2>'+
    '<p id="cast-note"></p></div>'+
    '<div class="cast-controls"><label>Detail <select id="cast-quality">'+
    '<option value="far">Low</option><option value="mid" selected>Standard</option><option value="near">High</option></select></label>'+
    '<button id="cast-split" aria-pressed="false">Split view</button>'+
    '<button id="cast-room" aria-pressed="false">Studio room</button></div>'+
    '<p id="cast-readout" hidden></p><p id="cast-status" role="status"></p>';
  $id('cast-home').append(panel);
  const canvas=panel.querySelector('canvas'),counter=$id('cast-readout');
  let poseKey='',lastCounter='';
  function textBoard(label){
    const next=typeof label==='string'?label.slice(0,60):'';
    if(lastCounter===next)return;
    lastCounter=next;
    counter.textContent=next;counter.hidden=!next;
  }
  const rail=document.createElement('aside');
  rail.id='cast-rail';rail.hidden=true;rail.setAttribute('aria-label','Live cast');
  rail.innerHTML='<div class="cast-row"><b>Live cast</b><button id="hide-cast">Hide</button></div>';
  $id('session').append(rail);
  const galleryButton=document.createElement('button');
  galleryButton.id='cast-open';galleryButton.textContent='Meet the cast';
  $id('how').after(galleryButton);
  const action=document.createElement('button');
  action.id='cast-action';action.textContent='Cast';action.setAttribute('aria-pressed','false');
  action.title='Watch the cast react while you play';action.hidden=!wide.matches;
  $id('freeze').before(action);
  const mobile=document.createElement('button');
  mobile.id='paused-cast';mobile.textContent='Meet the cast';
  $id('pause-exit').after(mobile);
  let studio=null, index=5, visit=null, split=false, office=false, previousShot=null;
  let serial=0, latest=null, pinned=false, paused=false, tickCount=0, pending=false;
  let quality=wide.matches?'mid':'far';
  $id('cast-quality').value=quality;
  const mode=()=>catalog[index];
  const game=()=>'G0'+(index+1);
  const live=()=>!!visit&&pinned&&wide.matches;
  const displayed=()=>gallery.open||!rail.hidden;
  function note(text){$id('cast-status').textContent=text}
  function paintText(){
    const [title,actors,place]=scenes[index];
    const page=String(index+1).padStart(2,'0');
    $id('cast-position').textContent=page+' / 08';
    $id('cast-play').textContent='Play '+title+' →';
    $id('cast-name').textContent=actors;
    $id('cast-set').textContent=office?'Studio · rehearsal':place;
    $id('cast-label').textContent=title;
    $id('cast-note').textContent=venueCards[mode().mode_id][live()?1:0];
    $id('cast-split').setAttribute('aria-pressed',String(split));
    $id('cast-room').setAttribute('aria-pressed',String(office));
    canvas.setAttribute('aria-label',actors+' · '+(office?'studio':place)+(split?' · split view':''));
  }
  function view(){
    return {width:Math.max(1,canvas.width|0),height:Math.max(1,canvas.height|0),split,reduced};
  }
  function request(){
    if(visit&&channel?.ready&&channel.visit===visit)
      sendFrame({type:'wc:scene',show:displayed()&&!document.hidden,view:view()});
  }
  function deactivate(){
    studio?.setVisible(false);
    request();
  }
  function refresh(){
    paintText();
    if(!displayed()||document.hidden){deactivate();return}
    const [,actors,,pose,emotion]=scenes[index];
    const roster=WCScene.presentation(previousShot||WCScene.make({game:game(),frame:1,
      seed:106,tick:0,view:view()}));
    const options={...roster,game:game(),detail:quality,room:office?'studio':'game',
      split,framing:split?'close':'medium',seed:visit?.seed??106,visible:true,
      pose:previousShot?.pose||pose,emotion:previousShot?.emotion||emotion,
      reducedMotion:reduced,paused:paused&&!!visit};
    try{
      if(!studio)studio=WCStudio.mount(canvas,options);
      else studio.set(options);
      if(!studio)throw new Error('Scene unavailable');
      const pin=++serial;
      requestAnimationFrame(()=>{
        if(pin!==serial||!displayed()||!studio)return;
        request();
        note((studio.stats().renderer==='webgl1'?'3D':'2D')+' · '+(visit?(paused?'Paused':'Live'):'Preview'));
      });
    }catch{
      studio?.destroy();studio=null;
      note('Preview unavailable. You can still play the full game.');
    }
  }
  function invalidate(){
    previousShot=null;latest=null;tickCount=0;poseKey='';textBoard('');
  }
  function side(){
    const show=live();
    rail.hidden=!show;
    $id('session').classList.toggle('with-cast',show);
    action.hidden=!wide.matches;
    action.setAttribute('aria-pressed',String(show));
    if(gallery.open)return;
    if(show)rail.append(panel);
    if(!show){$id('cast-home').append(panel);deactivate();return}
    refresh();
  }
  function returnToGame(){
    if(!visit||gallery.open)return;
    if(!paused&&!channel?.clip)player.focus({preventScroll:true});
    else if(!paused)$id('freeze').focus({preventScroll:true});
  }
  function showGallery(inGame){
    if(gallery.open)return;
    $id('cast-home').append(panel);
    $id('gallery-title').textContent=inGame?'Cast · game paused':'Meet the cast';
    $id('cast-play').hidden=inGame;
    $id('cast-select').hidden=inGame;
    gallery.showModal();
    refresh();
  }
  function rotate(n){
    index=(index+n+8)%8;
    invalidate();
    refresh();
  }
  gallery.onclose=()=>{
    if(!visit)invalidate();
    side();
    if(pending){
      pending=false;
      enter(mode(),galleryButton);
    }
  };
  $id('prev-cast').onclick=()=>rotate(-1);
  $id('next-cast').onclick=()=>rotate(1);
  $id('cast-play').onclick=()=>{if(!visit){pending=true;gallery.close()}};
  galleryButton.onclick=()=>showGallery(false);
  mobile.onclick=()=>showGallery(true);
  $id('cast-quality').onchange=e=>{quality=e.target.value;refresh();returnToGame()};
  $id('cast-split').onclick=()=>{split=!split;refresh();returnToGame()};
  $id('cast-room').onclick=()=>{office=!office;refresh();returnToGame()};
  action.onclick=()=>{pinned=!pinned;side();returnToGame()};
  $id('hide-cast').onclick=()=>{pinned=false;side();returnToGame()};
  wide.addEventListener('change',side);
  document.addEventListener('visibilitychange',()=>{if(document.hidden)deactivate();else refresh()});
  canvas.addEventListener('webglcontextlost',()=>note('Simplified view · game continues'));
  canvas.addEventListener('webglcontextrestored',()=>refresh());
  addEventListener('pagehide',e=>{if(!e.persisted){studio?.destroy();studio=null}});
  window.WCCast=Object.freeze({
    enter(m,v){
      if(gallery.open)gallery.close();
      visit=v;index=catalog.indexOf(m);paused=false;invalidate();
      side();
    },
    ready:request,
    pause(frozen){
      paused=frozen;
      if(!displayed()||!studio)return;
      if(paused)studio.pause();else studio.resume();
      request();
    },
    frame(shot){
      if(!visit||!displayed()||!studio||shot?.game!==game()||shot.v!==1||shot.frame!==visit.frame||
          shot.seed!==visit.seed||!Number.isSafeInteger(shot.tick)||shot.tick<0||
          !Array.isArray(shot.views)||shot.views.length!==(split?2:1))return;
      const state=WCScene.presentation(shot);
      if(!state)return;
      tickCount++;latest=shot;
      const prior=previousShot;
      previousShot=shot;
      textBoard(shot.readout);
      if(prior?.actor!==shot.actor&&game()==='G08'){
        $id('cast-name').textContent=shot.actor==='beetle'?'Beetle & Cat':scenes[index][1];
      }
      const next=[state.actor,state.pose,state.emotion,state.direction,state.playPoint].join('|');
      if(next!==poseKey){studio.set(state);poseKey=next}
      if(shot.terminal?.outcome!==prior?.terminal?.outcome)
        note(shot.terminal?{win:'Victory',loss:'Try again',draw:'Draw'}[shot.terminal.outcome]:'Live');
    },
    leave(){
      if(gallery.open)gallery.close();
      visit=null;paused=false;invalidate();side();
    },
    stats:()=>({game:game(),visible:displayed(),live:live(),paused,split,office,quality,
      received:tickCount,render:studio?.stats()||null,scene:latest&&JSON.parse(JSON.stringify(latest))})
  });
})();
