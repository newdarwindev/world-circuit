(() => {
  'use strict';
  const el = id => document.getElementById(id);
  const data = JSON.parse(el('data').textContent);
  const order = ['scripted','learned','random'];
  const names = {scripted:'Scripted',learned:'Learned',random:'Random'};
  const title = text => text.charAt(0).toUpperCase() + text.slice(1);
  const plain = value => String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
  const fmt = n => n.toLocaleString('en-US',{maximumFractionDigits:3});
  const g = i => 'G0'+(i+1);
  const pictures = i => WCVenues.art(data.catalog[i].id);
  const label = i => ['Last Light','Signal Jam','Parcel Pinball','Camera Tag','Floor Is Lava','Windowball','Perspective Break','Monster Mimic'][i];
  const totals = order.map(p=>data.summary.find(r=>r.policy===p));
  let selected=5;
  function announce(text) { el('announce').textContent=text; }
  function stats(rows,unit) {
    return rows.map(({policy,wins,episodes})=>'<div class="stat '+policy+'"><div class="head"><strong>'+
      names[policy]+'</strong><span class="v">'+fmt(wins)+'<small> / '+fmt(episodes)+' '+unit+
      '</small></span></div><div class="track" aria-hidden="true"><i style="width:'+100*wins/episodes+'%"></i></div></div>').join('');
  }
  function art(i,caption,content) {
    return '<div class="picture" aria-hidden="true">'+pictures(i)+'</div><div class="pad"><div class="head"><h3>'+
      plain(label(i))+'</h3><span class="label">'+caption+'</span></div>'+content+'</div>';
  }
  function line(p,text) {
    return '<div class="line '+p+'"><strong>'+names[p]+'</strong><span>'+text+'</span></div>';
  }
  function stop(i) {
    const seed = el('seed').value;
    if(seed==='all') return totals.map(t=>({...t.modes[i],policy:t.policy}));
    return order.map(p=>({...data.routes.find(r=>r.seed===Number(seed)&&r.policy===p).stops[g(i)],policy:p}));
  }
  const advice=[
    'All three strategies cleared these eight prompts. The cue order belongs to one held-out family.',
    'The script and learned player each handled every run on the same Signal Jam layout.',
    'The script cleared all eight runs. Learning did not transfer to the selected P03 card.',
    'The script took all eight games in room 1. Both other strategies missed the win condition.',
    'The hardest stop for the script. Only one of eight new course seeds ended in a win.',
    'A draw earns no win. Choose a route to see where the same ball crossed between venues.',
    'The scripted pair cleared all eight attempts. Every player faced route 107.',
    'The learned player matched the memory script. Open Mimic trial for the larger comparison.'
  ];
  function inspect(){
    const i=selected, all=el('seed').value==='all', rows=stop(i);
    let detail='<p>'+plain(all?advice[i]:data.env[i])+'</p>';
    detail+=rows.map(r=>{
      const score=Array.isArray(r.score)?r.score.join(' · '):r.score;
      const extra=i===5&&r.transfers?'<br><small>'+[r.transfers[0].from,...r.transfers.map(x=>x.to)].map(title).join(' → ')+'</small>':'';
      return line(r.policy,all ?
        '<b>'+r.wins+' W</b> &nbsp; '+r.draws+' D &nbsp; '+(r.trials-r.wins-r.draws)+' L &nbsp; · &nbsp; '+fmt(r.meanNativeReturn)+' avg.' :
        '<b>'+title(r.outcome)+'</b> &nbsp; '+score+'<br><small>'+fmt(r.decisions)+' inputs &nbsp; · &nbsp; '+fmt(r.reward)+' return</small>'+extra);
    }).join('');
    const unit=i===5?'goal difference (left player minus right)':data.games.find(x=>x.game===g(i)&&x.policy==='scripted').rewardUnit;
    detail+='<p class="sub"><small>'+(all?'Win / draw / loss · Mean reward in ':'Game score · Return in ')+plain(unit)+'</small></p>';
    if(!all)detail+='<details><summary>Compare recording hashes</summary>'+
      rows.map(x=>'<p>'+names[x.policy]+' · actions, then observations</p><code>'+x.actionDigest+'</code><code>'+x.observationDigest+'</code>').join('')+'</details>';
    el('detail').innerHTML=art(i,g(i),detail);
    for(const button of el('matrix').querySelectorAll('button'))button.setAttribute('aria-pressed',String(+button.dataset.mode===i));
    return label(i)+'. '+rows.map(x=>names[x.policy]+' '+(all?x.wins+' wins':x.outcome)).join(', ');
  }
  function routes() {
    const seed=el('seed').value;
    const all=seed==='all';
    const current=all?data.routes:data.routes.filter(r=>r.seed===Number(seed));
    const n=current.length;
    const record=order.map(p=>{
      const runs=current.filter(r=>r.policy===p);
      return {policy:p,episodes:runs.length*8,wins:runs.reduce((acc,r)=>acc+r.wins,0)};
    });
    const replayed=current.flatMap(x=>Object.values(x.stops)).filter(x=>x.replayMatched).length;
    const crossings=current.flatMap(x=>x.stops.G06.transfers).length;
    const decisions=current.flatMap(x=>Object.values(x.stops)).reduce((sum,s)=>sum+s.decisions,0);
    const cleared=current.filter(x=>x.wins===8).length;
    el('verdict').textContent=cleared+' of '+n+' runs won all eight stops. '+(all?'Each strategy played the same eight routes.':'All three strategies used seed '+seed+'.');
    el('bars').innerHTML=stats(record,'stops');
    document.querySelector('#routes .tableLabel h3').textContent=all?'Stops won':'Results by stop';
    el('receipt').innerHTML='<span><b>'+replayed+' / '+(n*8)+'</b> replays matched</span><span><b>'+fmt(decisions)+
      '</b> recorded decisions</span><span><b>'+crossings+'</b> ball transfers</span>';
    el('matrix').innerHTML='<div class="row" aria-hidden="true"><span>Game task</span><span>Scripted</span><span>Learned</span><span>Random</span></div>'+
      data.catalog.map((game,i)=>{
        const rows=stop(i);
        const describe=label(i)+'. '+rows.map(x=>names[x.policy]+' '+(all?x.wins+' of '+x.trials:x.outcome)).join(', ');
        const cells=rows.map(x=>{
          const heat=all?x.wins/x.trials:(x.outcome==='win'?1:0);
          return '<span class="pill '+x.policy+'" style="--heat:'+(3+17*heat)+'%">'+(all?x.wins+' / '+x.trials:title(x.outcome))+'</span>';
        }).join('');
        return '<button class="row" data-mode="'+i+'" aria-label="'+describe+'" aria-controls="detail"><span class="game"><span aria-hidden="true">'+
          pictures(i)+'</span>'+label(i)+'</span>'+cells+'</button>';
      }).join('');
    announce(el('verdict').textContent+' '+inspect());
  }
  el('matrix').addEventListener('click',e=>{
    const b=e.target.closest('button[data-mode]');
    if(!b)return;
    selected=Number(b.dataset.mode);
    announce(inspect());
    if(innerWidth<=900)el('detail').scrollIntoView({block:'nearest'});
  });
  function studies(){
    const variant=el('game').value;
    const group=order.map(p=>data.games.find(r=>r.policy===p&&r.variant===variant));
    const learner=group[1], i=Number(learner.game.slice(1))-1;
    const sample=learner.checkpointEfficiency;
    let notes='<h3>Which trials count?</h3><p>'+plain(learner.heldOutCoverage.replaceAll('; ','. '))+'</p>'+
      '<h3>Learning budget</h3><p>'+fmt(learner.trainingBudget.episodes)+' training episodes. '+
      plain(learner.trainingBudget.detail?.replaceAll('; ','. ')||'')+'</p>';
    if(sample)notes+='<details><summary>Checkpoint evidence</summary><code>'+plain(JSON.stringify(sample))+'</code></details>';
    notes+='<h3>Reading this sample</h3><p>Repeated seeds can share the same layout. Different trial counts are shown in each denominator. A short experiment cannot establish a general win rate.</p>';
    const content='<p>'+plain(variant)+' · Mean reward in '+plain(learner.rewardUnit)+'</p>'+
      group.map(r=>line(r.policy,fmt(r.meanActualReward)+' avg. &nbsp; · &nbsp; '+r.draws+' draws &nbsp; · &nbsp; '+r.losses+' losses')).join('');
    el('analysis').innerHTML=stats(group,'wins')+'<div class="grid"><div class="detail card">'+art(i,g(i),content)+'</div><article class="card">'+notes+'</article></div>';
    announce(variant+' results. '+learner.wins+' learned wins in '+learner.episodes+' trials.');
  }
  function recall() {
    const rows=['memory_script','tabular_q','uniform_legal'].map((key,i)=>({...data.mimic[key],policy:order[i]}));
    const content='<p>Average correct moves out of 12 and official points.</p>'+
      rows.map(x=>line(x.policy,'<b>'+fmt(x.meanReturn)+' moves</b> &nbsp; · &nbsp; '+fmt(x.meanOfficialScore)+' points')).join('');
    const notes='<h3>Watch, remember, repeat</h3><p>The creature demonstrates a sequence. The player must remember it after the cues disappear. All answers use the center of the simulated timing window.</p>'+
      '<h3>When did learning succeed?</h3><p>All five Q tables cleared every development pattern at the first check, after 50 training rounds each. Each trained for '+data.training.trainEpisodesPerSeed+
      ' rounds before evaluation. No updates were allowed during the test.</p>'+
      '<h3>How many different patterns?</h3><p>The 1,000 paired tests reuse 24 held-out patterns. Each pattern appears eight or nine times per training run. This covers ordinary, unassisted play.</p>';
    el('mimicReport').innerHTML=stats(rows,'wins')+'<div class="grid"><div class="detail card">'+art(7,'G08',content)+'</div><article class="card">'+notes+'</article></div>'+
      '<aside><b>Keep the memory script.</b> The learned player matched its score and clear rate. Both rely on perfect recall and simulated timing, so human difficulty is still an open question.</aside>';
  }
  for(const seed of data.seeds) el('seed').add(new Option('Seed '+seed,seed));
  for(const task of new Set(data.games.map(r=>r.variant)))el('game').add(new Option(task,task));
  el('seed').addEventListener('change',routes);
  el('game').addEventListener('change',studies);
  for(const tab of document.querySelectorAll('[data-tab]'))tab.addEventListener('click',()=>{
    for(const t of document.querySelectorAll('[data-tab]')){
      t.setAttribute('aria-pressed',String(tab===t)); el(t.dataset.tab).hidden=t!==tab;
    }
    announce(el(tab.dataset.tab).querySelector('h2').textContent);
  });
  el('study-id').textContent=data.study+' · SHA-256';
  el('digest').textContent=data.digest;
  studies();recall();routes();
})();
