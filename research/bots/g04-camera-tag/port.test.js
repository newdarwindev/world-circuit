'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),crypto=require('node:crypto'),fs=require('node:fs');
const {SOURCE_PATH,SOURCE_SHA256,NATIVE,CameraTagEpisode}=require('./port');
const {RouteScript,UniformLegal,TabularQ}=require('./policies');
function stateHash(x){return crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex')}

test('source hash pins native round, tick, path and result helpers',()=>{
 const source=fs.readFileSync(SOURCE_PATH,'utf8');assert.equal(crypto.createHash('sha256').update(source).digest('hex'),SOURCE_SHA256);
 assert.equal(NATIVE.rooms.length,2);assert.equal(NATIVE.createRound('runner',false,0,'standard').time,90);
});
test('start has a 180-tick countdown before the first live simulation tick',()=>{
 const e=new CameraTagEpisode();e.step('start');assert.equal(e.observe().state.phase,'countdown');
 for(let i=0;i<179;i++)e.step('wait');assert.equal(e.observe().state.phase,'countdown');
 e.step('wait');assert.equal(e.observe().state.phase,'live');assert.equal(e.observe().state.elapsed,0);
 e.step('wait');assert.ok(Math.abs(e.observe().state.elapsed-1/60)<1e-7);
});
test('source route script wins on both authored room layouts',()=>{
 for(let roomIndex=0;roomIndex<2;roomIndex++){
  const e=new CameraTagEpisode({roomIndex}),policy=new RouteScript();let obs=e.observe(),steps=0;
  while(!obs.terminal&&steps<6000){obs=e.step(policy.act(obs)).observation;steps++}
  assert.equal(obs.terminal,true);assert.equal(obs.terminalResult.outcome,'win');assert.ok(obs.terminalResult.gates>=2);
  assert.equal(e.finishCount,1);
 }
});
test('full Shutters variant exposes the native gate goal and accepts snap action',()=>{
 const e=new CameraTagEpisode({roomIndex:1,compositionMode:'shutters'});let o=e.observe();
 assert.equal(o.state.composition.version,'shutters-v1');assert.equal(o.state.composition.runnerGateGoal,5);
 assert.equal(o.state.composition.directorCaptureGoal,3);
 e.step('start');for(let i=0;i<180;i++)e.step('wait');o=e.observe();
 assert.ok(o.actionMask.includes('snap_shutter'));
 const before=o.state.composition.mountIndex,r=e.step('snap_shutter');assert.equal(r.accepted,true);
 assert.ok(r.observation.state.composition.snapCount>0);
 assert.notEqual(r.observation.state.composition.mountIndex,before);
});
test('source route policy clears the held-out Shutters goal exactly once',()=>{
 const e=new CameraTagEpisode({roomIndex:1,compositionMode:'shutters'}),p=new RouteScript();let o=e.observe(),n=0;
 while(!o.terminal&&n++<6000)o=e.step(p.act(o)).observation;
 assert.equal(o.terminal,true);assert.equal(o.terminalResult.outcome,'win');
 assert.equal(o.terminalResult.gates,5);assert.equal(e.finishCount,1);
});
test('tabular learner uses only public waypoint features and returns legal actions',()=>{
 const e=new CameraTagEpisode({roomIndex:0}),q=new TabularQ({seed:91,epsilon:.5});let obs=e.observe();
 for(let i=0;i<180;i++){
  const before=obs,action=q.act(before);assert.ok(before.actionMask.includes(action));
  const result=e.step(action);if(result.accepted)q.learn(before,action,result,result.observation);
  obs=result.observation;if(obs.terminal)break;
 }
 assert.ok(q.table.size>0);q.stopExploration();
});
test('uniform policy seed and Q learner are reproducible on the public snapshot',()=>{
 const a=new CameraTagEpisode(),b=new CameraTagEpisode(),pa=new UniformLegal(123),pb=new UniformLegal(123);
 a.step('start');b.step('start');for(let i=0;i<180;i++){a.step('wait');b.step('wait')}
 const qa=new TabularQ({seed:456,epsilon:.5}),qb=new TabularQ({seed:456,epsilon:.5});
 for(let i=0;i<20;i++){
  const oa=a.observe(),ob=b.observe();assert.deepEqual(oa,ob);
  const aa=qa.act(oa),ab=qb.act(ob);assert.equal(aa,ab);
  a.step(aa);b.step(ab);
 }
 const ca=new UniformLegal(123),cb=new UniformLegal(123),obs=a.observe();
 assert.equal(ca.act(obs),cb.act(obs));
});
test('20 exported control traces replay every public state hash',()=>{
 const fixture=JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'parity-fixtures.json'),'utf8'));
 assert.equal(fixture.sourceSha256,SOURCE_SHA256);assert.equal(fixture.fixtures.length,20);
 for(const row of fixture.fixtures){const e=new CameraTagEpisode({roomIndex:row.roomIndex});e.step('start');const hashes=[stateHash(e.observe().state)];
  for(const action of row.actions){const r=e.step(action);hashes.push(stateHash(r.observation.state))}
  assert.deepEqual(hashes,row.stateSha256ByTick,row.fixtureId);assert.equal(e.replayDigest(),row.replaySha256,row.fixtureId);
 }
});
