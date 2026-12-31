/* Eight stops in one circuit. This view never writes progression or controls a ball. */
(() => {
  'use strict';
  const cards=[
    ['Canopy','A cabinet recipe travels here. A Spring kicks the ball up, a Turn twists its path, a Sponge catches it briefly and a Blink widens both windows.'],
    ['Desk','The conveyor adds speed as the ball enters. Cover the far post early.'],
    ['Mirror','The arriving ball turns a quarter circle. Read the new direction before aiming your return.'],
    ['Lantern','The shutter closes at the start of each two-second beat. A closed shutter deflects the ball and cancels the goal.'],
    ['Cinder','The cooling shelf clears heat on arrival. Watch the spin as you set up the next hit.'],
    ['Aperture','Both windows are clear. Get a touch, then send the ball through a window to arm a goal.'],
    ['Fold','The bridge shuts for the final third of each two-second beat. A closed bridge cancels the goal.'],
    ['Echo','The hoop counts arrivals in the middle third of each two-second beat. Miss it and you’ll need another crossing.']
  ];
  const line=$('badge-line');
  const modal=document.createElement('dialog');
  modal.id='circuit-map';
  modal.setAttribute('aria-labelledby','map-title');
  modal.innerHTML='<div class="map-top"><b id="map-position"></b>'+
    '<span id="map-count"></span><form method="dialog"><button autofocus id="map-close">Close</button></form></div>'+
    '<figure class="map-poster" aria-hidden="true"></figure>'+
    '<div class="map-page"><div class="map-top"><h2 id="map-title"></h2><strong id="map-star"></strong></div>'+
    '<p id="map-description"></p><p id="map-last"></p><button class="primary" id="map-play"></button>'+
    '<section class="map-court"><b>Windowball · World Circuit</b><h3 id="map-court"></h3>'+
    '<p id="map-rule"></p><p id="map-neighbors"></p><button id="map-serve"></button></section></div>'+
    '<nav aria-label="Choose a venue" id="map-stations"></nav>'+
    '<div class="map-bottom"><button id="map-prev" aria-label="Previous venue">←</button>'+
    '<button id="map-next-open">Find a missing badge</button><button id="map-next" aria-label="Next venue">→</button></div>';
  document.body.append(modal);
  const opener=document.createElement('button');
  opener.id='map-open';opener.textContent='Circuit map';
  opener.setAttribute('aria-haspopup','dialog');
  line.prepend(opener);
  const slots=[],outside=[];
  let index=0,invoker=opener;
  function setStatus(snap){
    for(const [i,m] of catalog.entries()){
      const won=snap.badges.includes(m.mode_id),here=index===i;
      for(const badge of [slots[i],outside[i]]){
        badge.classList.toggle('bright',won);
        badge.setAttribute('aria-label',m.title+(won?' · earned':' · to earn'));
      }
      slots[i].setAttribute('aria-current',here?'page':'false');
    }
    const count=catalog.filter(m=>snap.badges.includes(m.mode_id)).length;
    $('map-count').textContent=count+' / 8 badges';
    $('map-next-open').textContent=count===8?'See the frame':'Find a missing badge';
    opener.title=count===8?'Circuit frame unlocked':count+' of 8 badges. Choose a game or a court.';
    const m=catalog[index],won=snap.badges.includes(m.mode_id);
    $('map-star').textContent=won?'★ Earned':'☆ To earn';
    const result=snap.history.slice().reverse().find(r=>r.modeId===m.mode_id);
    $('map-last').textContent=result?
      ['Last match',{win:'Won',loss:'Lost',draw:'Draw'}[result.outcome],resultCaption(result),result.assisted?'Assisted':''].filter(Boolean).join(' · '):
      won?'This badge is in your collection.':'Win without assists to light this badge.';
  }
  function draw(i){
    index=(i+catalog.length)%catalog.length;
    const m=catalog[index],id=m.mode_id;
    const stop=cards[index];
    modal.style.setProperty('--tone',$(id).style.getPropertyValue('--tone'));
    $('map-position').textContent='0'+(index+1)+' / 08 · '+(m.world==='All'?'All worlds':m.world);
    modal.querySelector('.map-poster').innerHTML=WCVenues.art(id);
    $('map-title').textContent=m.title;
    $('map-description').textContent=venueCards[id][1];
    $('map-court').textContent=stop[0];
    $('map-rule').textContent=stop[1];
    $('map-neighbors').textContent='Next windows · '+cards[(index+1)%8][0]+' or '+cards[(index+2)%8][0];
    $('map-play').textContent=id==='windowball'?'Play Classic':'Play '+m.title;
    $('map-serve').textContent='Serve at '+stop[0]+' →';
    setStatus(ledger.snapshot());
    modal.scrollTop=0;
  }
  function open(i,source){
    if(current||modal.open)return;
    invoker=source;draw(i);modal.showModal();
  }
  function firstGap(start){
    const snap=ledger.snapshot();
    for(let i=0;i<8;i++){
      const n=(start+i)%8;
      if(!snap.badges.includes(catalog[n].mode_id))return n;
    }
    return -1;
  }
  function go(court){
    const item=court?lookup('windowball'):catalog[index];
    modal.close();
    enter(item,invoker,court?{challenge:true,venue:courtStops[index]}:{});
  }
  for(const [i,m] of catalog.entries()){
    const medal=$('medal-'+m.mode_id);
    const pick=document.createElement('button');
    pick.type='button';pick.className='mark map-stop';
    pick.id='map-to-'+m.mode_id;
    pick.style.setProperty('--tone',$(m.mode_id).style.getPropertyValue('--tone'));
    pick.title=m.title;
    drawCircuitMark(pick,m.mode_id);
    pick.onclick=()=>draw(i);
    $('map-stations').append(pick);
    slots.push(pick);
    const direct=pick.cloneNode(true);
    direct.id=medal.id;
    direct.className='mark map-stop';
    direct.type='button';
    direct.setAttribute('aria-haspopup','dialog');
    direct.onclick=()=>open(i,direct);
    medal.replaceWith(direct);
    outside.push(direct);
  }
  opener.onclick=()=>open(Math.max(0,firstGap(0)),opener);
  $('map-play').onclick=()=>go(false);
  $('map-serve').onclick=()=>go(true);
  $('map-prev').onclick=()=>draw(index-1);
  $('map-next').onclick=()=>draw(index+1);
  $('map-next-open').onclick=()=>{
    const next=firstGap(index+1);
    if(next>=0){draw(next);return}
    modal.close();$('hero').scrollIntoView({block:'start'});
  };
  modal.addEventListener('keydown',e=>{
    if(e.altKey||e.ctrlKey||e.metaKey||!['ArrowLeft','ArrowRight'].includes(e.key))return;
    e.preventDefault();draw(index+(e.key==='ArrowLeft'?-1:1));slots[index].focus({preventScroll:true});
  });
  ledger.subscribe(s=>setStatus(s));
  setStatus(ledger.snapshot());
})();
