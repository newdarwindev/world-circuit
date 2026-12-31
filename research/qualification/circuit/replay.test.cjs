'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {createHash} = require('node:crypto');
const {openTapes,label,replay}=require('./tapes.cjs');
const {plan,makeEnv,ResourceLimit,summarize,allowed}=require('./evaluate.cjs');
const study = require('./panorama.json');
const tapes = openTapes();
const sha = bytes => createHash('sha256').update(bytes).digest('hex');

test('panorama pins adapters, policies and the plan',()=>{
  assert.equal(study.id,plan.id);
  for(const [file,digest] of Object.entries(study.pins)) {
    assert.equal(sha(fs.readFileSync(path.join(__dirname,file))),digest,file);
  }
});
test('all recorded decisions match compact digests and every route has a shared public start',()=>{
  const labels=new Set(), starts=new Map();
  for(const route of study.routes)for(const stop of route.stages) {
    const key=label(stop), reset=route.trial+'/'+stop.mode;
    assert.ok(!labels.has(key));
    labels.add(key);
    assert.equal(tapes[key].length,stop.decisions);
    assert.equal(sha(JSON.stringify(tapes[key])),stop.actionDigest);
    if(starts.has(reset)) assert.equal(starts.get(reset),stop.startDigest);
    starts.set(reset,stop.startDigest);
  }
  assert.equal(starts.size,8*plan.seeds.length);
  assert.equal(labels.size,Object.keys(tapes).length);
  assert.deepEqual(summarize(study.routes),study.summary);
});
test('replay checks the terminal facts as well as each recorded decision',()=>{
  const stop=study.routes[0].stages.find(s=>s.mode==='G08');
  const input=tapes[label(stop)];
  const budget=new ResourceLimit();
  replay(7,stop,input,budget);
  assert.throws(()=>replay(7,stop,input.slice(1),budget),/count differs/);
  assert.throws(()=>replay(7,stop,[{action:'bad'},...input.slice(1)],budget),/input digest/);
  assert.throws(()=>replay(7,{...stop,reward:stop.reward+1},input,budget),/result differs/);
});
test('unknown controls, nonboolean movement flags and leaked recall cues are rejected',()=>{
  assert.equal(allowed(5,makeEnv(5,0).observe(),{action:{p0:5,focus:0,power0:0,debug:true}}),false);
  assert.equal(allowed(4,makeEnv(4,0).observe(),{action:{type:'tick',input:{left:'yes'}}}),false);
  const obs={phase:'live',cue:null,responseDurationMs:500,legalActions:[1,2]};
  const choice={action:1,elapsedMs:250};
  assert.ok(allowed(7,obs,choice));
  assert.ok(!allowed(7,{...obs,cue:1},choice));
  assert.ok(!allowed(7,obs,{...choice,elapsedMs:501}));
  assert.ok(!allowed(7,obs,{...choice,action:4}));
});
test('transition cap aborts instead of emitting a win',()=>{
  const budget=new ResourceLimit();
  budget.steps=plan.limits.maxTransitions;
  assert.throws(()=>budget.advance(),/budget exceeded/);
});
