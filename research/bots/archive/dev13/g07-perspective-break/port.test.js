'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),crypto=require('node:crypto'),fs=require('node:fs');
const {SOURCE_PATH,SOURCE_SHA256,NATIVE,PerspectiveEpisode}=require('./port');
const {CooperativeRouteScript,TabularQ}=require('./policies');
const hash=x=>crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex');

test('source digest pins native fixed-point camera and cooperative route rules',()=>{
 const source=fs.readFileSync(SOURCE_PATH,'utf8');assert.equal(crypto.createHash('sha256').update(source).digest('hex'),SOURCE_SHA256);
 const api=NATIVE.create({window:{WCGame:{seed:106,event:()=>{}}}});
 assert.equal(api.rooms.length,5);assert.equal(typeof api.tick,'function');assert.equal(typeof api.act,'function');
});
test('script clears the source route across five rooms and one terminal result',()=>{
 for(const seed of [106,107]){const env=new PerspectiveEpisode({seed}),policy=new CooperativeRouteScript();let obs=env.observe(),n=0;
  while(!obs.terminal&&n<2000){obs=env.step(policy.act(obs)).observation;n++}
  assert.equal(obs.terminalResult.outcome,'win');assert.equal(obs.terminalResult.roomsCleared,5);assert.equal(env.finishCount,1);
 }
});
test('invalid route actions leave the public state unchanged',()=>{
 const e=new PerspectiveEpisode(),before=e.observe();const bad=e.step('traveller_forward');
 assert.equal(bad.accepted,false);assert.deepEqual(bad.observation,before);
});
test('tabular Q uses only public state, returns a legal action, and excludes episode seed',()=>{
 const env=new PerspectiveEpisode({seed:107}),a=new TabularQ({seed:410}),b=new TabularQ({seed:410});
 env.step('start');const obs=env.observe(),changed={...obs,state:{...obs.state,seed:999999}};
 assert.equal(a.state(obs),a.state(changed));
 assert.equal(a.act(obs),b.act(obs));
 assert.ok(obs.actionMask.includes(a.act(obs)));
});
test('20 exported action traces replay every public state hash',()=>{
 const fixture=JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'parity-fixtures.json'),'utf8'));
 assert.equal(fixture.sourceSha256,SOURCE_SHA256);assert.equal(fixture.fixtures.length,20);
 for(const row of fixture.fixtures){const e=new PerspectiveEpisode({seed:row.seed});e.step('start');const hashes=[hash(e.observe().state)];
  for(const action of row.actions){const r=e.step(action);hashes.push(hash(r.observation.state))}
  assert.deepEqual(hashes,row.stateSha256ByTick,row.fixtureId);assert.equal(e.replayDigest(),row.replaySha256,row.fixtureId);
 }
});
