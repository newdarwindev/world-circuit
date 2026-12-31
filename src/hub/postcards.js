/* The same approved door ID owns its art, guide, launch and record. */
const courtStops=Object.freeze(['canopy','desk','mirror','lantern','cinder','aperture','fold','echo']);
const venueCards=Object.freeze({
  'portal-arcade':['Vote for a pocket game, jump inside, then build a room with what you win.',
    'Admit Frogfall, then hop twice and move right before each of your next two hops. Pick a different toy to change the room. Camera Tag opens inside this cabinet.'],
  'zoo-shift':['Pass parcels, ping a teammate and beat the rival desk to the finish.',
    'Choose an activity. Look for the lit desk and hand off on the way to the destination. Check the parcel label before passing. Two seats can share one keyboard.'],
  'game-mutation':['Clear the course. Vote to change one rule. Adapt and do it again.',
    'Try a practice round before you commit. Read the rule and the next goal together. Undo a bad change to try a different approach.'],
  'camera-tag':['Duck behind desks as Lion or keep the runner in Owl’s viewfinder.',
    'Lion moves with WASD and dashes with Space. Owl pans with J and L. Break the line of sight before the ring fills. Look for the gold gates, then the flag.'],
  'world-anarchy':['Leap across four lava rooms and vote on the next hazard.',
    'Move right. Jump from the leading edge of each shelf and watch for the next landing. Save a bridge for a wide gap. Reach the flag to secure your checkpoint.'],
  'windowball':['Bounce through three classic courts or follow one ball through eight venues.',
    'For Classic, use W and S on the left and the arrow keys on the right. Defend your goal. In World Circuit cross a window before scoring. First to three wins.'],
  'perspective-break':['Line up the view. Hold a bridge steady while your partner crosses.',
    'Play together. The Lens rotates the scene to line up a path. Hold the alignment while the Traveller crosses. Watch for a change of roles in the next room.'],
  'director-cut':['Call the cues for a film or learn a creature’s steps in Monster Mimic.',
    'Hit each gesture when the needle reaches its target. In Monster Mimic, let the creature finish before you echo the sequence.']
});

function decorateVenues(){
  const block=$('venues');
  const guide=document.createElement('dialog');
  guide.id='playbook';
  guide.setAttribute('aria-labelledby','book-title');
  document.body.append(guide);
  const playbookNav=document.createElement('div');
  playbookNav.className='illustrated-actions';
  $('featured').before(playbookNav);
  playbookNav.append($('featured'));
  const how=document.createElement('button');
  how.id='how';
  how.textContent='How to play';
  playbookNav.append(how);
  how.onclick=()=>{
    guide.innerHTML='<form method="dialog"><button autofocus>Close</button></form>'+
      '<h2 id="book-title">A first lap</h2><p>Start anywhere. Win without an assist to light a badge. Collect all eight to unlock your circuit frame. Switch games with Back to hub after the result.</p>'+
      '<p>Playing together? Try Perspective Break with a partner, or try a two-player match in Camera Tag or Windowball. Choose Controls before entering.</p>';
    for(const m of catalog){
      const entry=document.createElement('details');
      const title=document.createElement('summary');
      title.textContent=m.title;
      const text=document.createElement('p');
      text.textContent=venueCards[m.mode_id][1];
      entry.append(title,text);
      guide.append(entry);
    }
    guide.showModal();
  };
  guide.addEventListener('close',()=>how.focus({preventScroll:true}));
  const progress=document.createElement('div');
  progress.id='badge-line';
  progress.innerHTML='<div class="medals" aria-label="Circuit badges"></div>'+
    '<button id="show-record" type="button">Match history ↘</button>';
  $('hero').after(progress);
  $('show-record').onclick=()=>{
    $('circuit-record').open=true;
    $('circuit-record').querySelector('summary').focus();
    $('circuit-record').scrollIntoView({block:'center'});
  };
  for(const [i,m] of catalog.entries()){
    const tile=$(m.mode_id);
    const line=tile.firstElementChild;
    line.className='card-title';
    const image=document.createElement('figure');
    image.className='postcard';
    image.setAttribute('aria-hidden','true');
    // WCVenues is an offline map of authored SVG strings keyed by a pinned catalog.
    image.innerHTML=WCVenues.art(m.mode_id);
    const stop=document.createElement('span');
    stop.textContent='0'+(i+1)+'  /  '+courtStops[i];
    image.append(stop);
    tile.prepend(image);
    tile.querySelector('p').textContent=venueCards[m.mode_id][0];
    const tip=document.createElement('p');
    tip.textContent=venueCards[m.mode_id][1];
    tile.querySelector('details').append(tip);
    const medal=document.createElement('span');
    medal.className='mark';
    medal.id='medal-'+m.mode_id;
    medal.style.setProperty('--tone',tile.style.getPropertyValue('--tone'));
    medal.title=m.title;
    medal.setAttribute('role','img');
    drawCircuitMark(medal,m.mode_id);
    progress.firstElementChild.append(medal);
  }
  const tail=$('stamps').nextElementSibling;
  tail.textContent='Finish a match, reach a rally of five and score a bank shot to light these stamps. Court stamps and circuit badges are separate.';
  $('hero').querySelector('.copy p').textContent='Earn eight badges across three worlds. Start anywhere, or go straight to the court.';
  block.querySelectorAll('details').forEach(d=>{
    d.ontoggle=()=>{if(d.open)for(const peer of block.querySelectorAll('details[open]'))if(d!==peer)peer.open=false};
  });
}
function syncBadges(snap){
  for(const item of catalog){
    const m=$('medal-'+item.mode_id);
    if(!m)continue;
    const earned=snap.badges.includes(item.mode_id);
    m.classList.toggle('bright',earned);
    m.setAttribute('aria-label',item.title+(earned?' · earned':' · to earn'));
  }
  $('hero').classList.toggle('framed',snap.cosmetics.includes('circuit-frame'));
  const latest=snap.history.at(-1);
  if($('show-record'))$('show-record').textContent=latest?'Results & replays ↘':'Match history ↘';
}
decorateVenues();
syncBadges(ledger.snapshot());
