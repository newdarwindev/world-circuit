'use strict';
// An isolated route study. The game APIs receive only bounded native actions.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {createHash} = require('node:crypto');
const {performance} = require('node:perf_hooks');
const H = require('../../bots/circuit/harness');
const {LastLightEpisode} = require('../../bots/g01-last-light/port');
const {splitOrders,promptsForOrder} = require('../../bots/g01-last-light/study');
const {WorldAnarchyEpisode} = require('../../bots/g05-world-anarchy/port');
const {WindowballEpisode} = require('../../bots/g06-windowball/port');
const {MimicEpisode,patternForSeed} = require('../../bots/g08-mimic/port');
const {makeSplit,seedPools} = require('../../bots/g08-mimic/study');
const plan = require('./plan.json');
const sha = x => createHash('sha256').update(x).digest('hex');
const fileSha = f => sha(fs.readFileSync(path.resolve(__dirname,f)));
const digest = x => sha(JSON.stringify(x));
const heldOut = makeSplit().test;
const pool = seedPools(heldOut,9600000,1);
const prompts = promptsForOrder(splitOrders().test[0],45).slice(37);
const ballHosts = [4,6,7];
const venues = {4:'cinder',6:'fold',7:'echo'};
const idOf = i => 'G0'+(i+1);
function makeEnv(index,trial) {
  const seed = plan.seeds[trial];
  assert.ok(Number.isSafeInteger(seed));
  if (index===0) return new LastLightEpisode({prompt:prompts[trial]});
  if (index===4) return new WorldAnarchyEpisode({seed:43+trial,assist:false});
  if (index===5) return new WindowballEpisode({seed,route:'side-rally',cpu:true,venueId:venues[ballHosts[trial%3]]});
  if (index===7) {
    const pattern = heldOut[trial*3];
    const reset = pool.get(pattern.join(''))[0];
    assert.deepEqual(patternForSeed(reset),pattern);
    return new MimicEpisode({seed:reset});
  }
  return H.createEpisode(H.MODES[index],seed,'test-fresh');
}

function allowed(index,obs,choice) {
  const action = choice.action;
  if(index===5 && typeof action==='object' && action) {
    const keys = Object.keys(action);
    return keys.length===3 && ['p0','focus','power0'].every(k=>obs.actionMask[k]?.includes(action[k]));
  }
  if(index===4 && action && typeof action==='object'){
    return obs.actionMask.includes(action.type) &&
      ['control','tick'].includes(action.type) &&
      [undefined,'jump','dash','bridge'].includes(action.key) &&
      Object.keys(action).every(k=>['type','key','input'].includes(k)) &&
      Object.entries(action.input||{}).every(([k,v])=>['left','right','jump','dash'].includes(k)&&typeof v==='boolean');
  }
  if(index===7&&obs.phase==='live'){
    return obs.cue===null && Number.isFinite(choice.elapsedMs) && choice.elapsedMs>=0 &&
      choice.elapsedMs<=obs.responseDurationMs && obs.legalActions.includes(action);
  }
  const mask = index===7?obs.legalActions:H.normalizeActionMask(obs);
  return mask.includes(action);
}
function scoped(index,obs) {
  // No reset seed or future sequence belongs to the acting policy.
  if(index===7) {
    assert.ok(!('pattern' in obs)&&!('seed' in obs));
    if(obs.phase!=='watch') assert.equal(obs.cue,null);
  }
  if(!obs.state||!('seed' in obs.state))return obs;
  const {seed,...state}=obs.state;
  return Object.freeze({...obs,state:Object.freeze(state)});
}
function summary(obs) {
  const state=obs.state || obs;
  return {phase:state.phase||state.mode, score:state.score??state.points??0,
    role:state.role, goals:state.gates, step:state.step, view:state.view,
    volley:state.venue, room:state.roomIndex, level:state.level, correct:state.movesCorrect};
}
class ResourceLimit {
  constructor(){this.started=performance.now();this.steps=0;}
  advance(){
    if (++this.steps >plan.limits.maxTransitions)throw Error('Transition budget exceeded');
    if(this.steps%1024===0){
      assert.ok(process.memoryUsage.rss()<=plan.limits.peakRSSBytes,'RSS budget exceeded');
      assert.ok((performance.now()-this.started)<1000*plan.limits.wallSeconds,'Runtime limit exceeded');
    }
  }
}

function runStop(index,trial,kind,budget,env=makeEnv(index,trial),playback=null) {
  const policySeed = H.hashSeed(plan.seeds[trial],H.MODES[index]+':'+kind+':e');
  const policy = playback?null:H.makePolicy(H.MODES[index],kind,policySeed);
  policy?.beginEpisode?.();
  const proof=createHash('sha256'), tape=[], trace=[], transfers=[];
  let obs = scoped(index,env.observe()), reward=0, cost=0, elapsed=0, times=0, observedIllegal=0;
  const table = policy?.table && digest([...policy.table]);
  const startDigest=digest(obs);
  const ballId=index===5?obs.state.ball.id:null;
  let venue=index===5?obs.state.venue:null;
  proof.update(startDigest);
  while(!obs.terminal && tape.length<plan.episodeBounds[index]){
    budget.advance();
    const t=performance.now();
    const choice=playback ? playback[tape.length] : H.actionFor(policy,obs);
    cost+=performance.now()-t;
    if(!choice||!allowed(index,obs,choice)){
      observedIllegal++;
      throw Error('Illegal action '+idOf(index)+' '+kind+' step '+tape.length+' '+JSON.stringify(choice)+' '+JSON.stringify(obs.actionMask||obs.legalActions));
    }
    const step = H.doStep(env,obs,choice);
    assert.ok(step.accepted&&Number.isFinite(step.reward),idOf(index)+' rejected action');
    tape.push(choice);
    reward+=step.reward;
    let next=scoped(index,step.observation);
    if(index===7 && next.responseRecorded){
      assert.deepEqual(next.legalActions,[]);
      proof.update(JSON.stringify(next));
      budget.advance();
      const clock=env.advanceResponse();
      next=scoped(index,clock.observation);
      elapsed+=obs.responseDurationMs;
      times++;
    }
    if(index===5){
      assert.equal(ballId,next.state.ball.id);
      for(const e of step.events.filter(e=>e.type==='crossed')){
        assert.equal(e.ballId,ballId);
        assert.equal(e.from,venue);
        assert.notEqual(e.from,e.to);
        assert.equal(e.to,next.state.venue);
        assert.ok(!e.cancelled && e.tick> (transfers.at(-1)?.tick||0));
        transfers.push({tick:e.tick,from:e.from,to:e.to,ballId,gate:e.gate});
        venue=e.to;
      }
      assert.equal(next.state.venue,venue);
      assert.equal(transfers.length,next.state.transfers.length);
    }
    if(tape.length<=2||next.terminal||(index===7&&typeof choice.action==='number')||
      (trace.length<8&&step.events.some(e=>['gate','crossed','heart_lost','tag','room_started'].includes(e.type)))){
      trace.push({at:tape.length,action:choice.action,observed:summary(next),delta:step.reward});
    }
    proof.update(JSON.stringify([choice,next,step.events,step.reward]));
    obs=next;
  }
  if(playback)assert.equal(playback.length,tape.length,'extra or missing replay decisions');
  if(table)assert.equal(table,digest([...policy.table]),'frozen estimates changed');
  const result=H.resultOfSafe(env,obs);
  const outcome=obs.terminal?result.outcome:'cap';
  const terminal=obs.terminalResult||{};
  const facts={mode:idOf(index),policy:kind,trial,policySeed,rules:obs.rulesVersion,
    outcome,win:outcome==='win',terminal:obs.terminal,reason:terminal.reason||null,
    score:result?.score??null,reward,decisions:tape.length,illegal:observedIllegal,
    startDigest,actionDigest:digest(tape),nativeDigest:env.replayDigest?.()??null,
    observationDigest:proof.digest('hex'),transfers,trace};
  if(index===7)Object.assign(facts,{moves:times,clockMs:elapsed});
  if(index===3)Object.assign(facts,{qualified:terminal.qualified,gates:terminal.gates,tags:terminal.tags});
  return {facts,tape,cost,table};
}

function playRoute(trial,kind,budget){
  const seed=plan.seeds[trial],host=ballHosts[trial%3];
  const stages=[],visits=[],cost=[];
  function run(index,env=makeEnv(index,trial)){
    const first=runStop(index,trial,kind,budget,env);
    const replay=runStop(index,trial,kind,budget,makeEnv(index,trial),first.tape);
    assert.deepEqual(replay.facts,first.facts,'Replay divergence '+idOf(index)+' trial '+trial);
    stages.push({...first.facts,replayMatched:true,table:first.table});
    cost.push({trial,kind,mode:idOf(index),milliseconds:first.cost,decisions:first.tape.length});
    return first.facts;
  }
  for(const index of [0,1,2,4,6,7]){
    const env=makeEnv(index,trial);
    if(index===0||index===host){
      const guest=index===0?3:5;
      const before=digest(env.observe());
      const stop=run(guest);
      const after=digest(env.observe());
      assert.equal(before,after);
      visits.push({parent:idOf(index),child:idOf(guest),route:guest===3?'portal-guest':'side-rally',
        before,after,outcome:stop.outcome,returned:true,hostAwards:0});
    }
    run(index,env);
  }
  assert.equal(new Set(stages.map(x=>x.mode)).size,8);
  assert.equal(visits.length,2);
  const wins=stages.filter(x=>x.win).length;
  const crossings=stages.find(s=>s.mode==='G06').transfers.length;
  return {facts:{trial,seed,policy:kind,wins,normalizedReward:wins/8,complete:wins===8,
    fullyTraversed:stages.every(s=>s.terminal)&&crossings>0,crossings,visits,stages},cost};
}

function summarize(routes) {
  return plan.policies.map(policy=>{
    const these=routes.filter(r=>r.policy===policy);
    const rows=these.flatMap(r=>r.stages);
    return {policy,episodes:these.length,completed:these.filter(r=>r.complete).length,
      traversed:these.filter(r=>r.fullyTraversed).length,stopsWon:rows.filter(r=>r.win).length,
      meanReward:these.reduce((n,x)=>n+x.normalizedReward,0)/these.length,
      crossings:these.reduce((n,x)=>n+x.crossings,0),
      decisions:rows.reduce((n,x)=>n+x.decisions,0),caps:rows.filter(r=>!r.terminal).length,
      illegal:rows.reduce((n,x)=>n+x.illegal,0),replays:rows.filter(r=>r.replayMatched).length,
      modes:H.MODES.map((_,i)=>{
        const per=rows.filter(x=>x.mode===idOf(i));
        return {mode:idOf(i),wins:per.filter(r=>r.win).length,draws:per.filter(r=>r.outcome==='draw').length,
          trials:per.length,meanNativeReturn:per.reduce((n,x)=>n+x.reward,0)/per.length};
      })
    };
  });
}
function main(){
  process.umask(0o077);
  const budget=new ResourceLimit(), routes=[],costs=[];
  const args=process.argv.slice(2), check=args.includes('--check');
  const file=name=>path.join(__dirname,name);
  const cpu=process.cpuUsage();
  const pins=Object.fromEntries(['plan.json','evaluate.cjs','../../bots/circuit/harness.js',
    ...H.MODES.flatMap(x=>['port.js','policies.js'].map(f=>'../../bots/'+x+'/'+f))].map(f=>[f,fileSha(f)]));
  for(let trial=0;trial<plan.seeds.length;trial++){
    for(const kind of plan.policies){
      const out=playRoute(trial,kind,budget);
      routes.push(out.facts);costs.push(...out.cost);
    }
    console.log('Paired route',trial+1,'of',plan.seeds.length,'including deterministic replay',budget.steps);
  }
  const summary=summarize(routes);
  const study={id:plan.id,mode:'simulation only',pins,transitions:budget.steps,summary,routes};
  const output=JSON.stringify(study,null,2)+'\n';
  const spent=process.cpuUsage(cpu);
  if(check){
    assert.equal(sha(output),fileSha('panorama.json'),'study output changed');
  }else{
    const resources={cpuSeconds:(spent.user+spent.system)/1e6,elapsedSeconds:(performance.now()-budget.started)/1000,
      maxRssKiB:process.resourceUsage().maxRSS,costs};
    fs.writeFileSync(file('panorama.json'),output);
    fs.writeFileSync(file('resources.json'),JSON.stringify(resources,null,2)+'\n');
  }
  console.log(JSON.stringify({digest:sha(output),summary:summary.map(({modes,...m})=>m)}));
}
module.exports={plan,makeEnv,playRoute,runStop,summarize,ResourceLimit,allowed};
if(require.main===module)main();
