'use strict';

const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { setTimeout: delay } = require('node:timers/promises');
const bridgeApi = require('../../bridge/bridge.cjs');

const root = path.resolve(__dirname, '../../..');
const bridge = path.join(root, 'native/bridge/bridge.cjs');
const html = path.join(root, 'native/bridge/World-Circuit.html');
const expectedHash = '7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e';
const modes = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];
const rootTemp = fs.mkdtempSync(path.join(__dirname, 'run-'));

function unitChecks() {
  assert.equal(crypto.createHash('sha256').update(fs.readFileSync(html)).digest('hex'), expectedHash);
  assert.equal(bridgeApi.parseSave('{').code, 'malformed-save');
  assert.equal(bridgeApi.parseSave(JSON.stringify({ version: 2, storage: {} })).code, 'unsupported-or-partial-save');
  const partial = bridgeApi.parseSave(JSON.stringify({ version: 1, storage: {
    'ndwc.c1.visits.v1': '["windowball"]', 'other-app.token': 'discard', 'ndwc.controls.v1': 17,
  } }));
  assert.equal(partial.ok, true); assert.equal(partial.code, 'partial-save-recovered');
  assert.deepEqual(partial.storage, { 'ndwc.c1.visits.v1': '["windowball"]' });

  const disk = {
    'ndwc.c1.reset.v2': JSON.stringify({v:2,epoch:'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',base:{v:1,revision:1,badges:['camera-tag'],cosmetics:[],commits:[],history:[]}}),
    'ndwc.c1.patch.v2.first': '{"badge":"camera-tag"}',
    'ndwc.film.v1.epoch.result-first': '{"film":1}',
    'ndwc.c1.visits.v1': '["camera-tag"]',
    'ndwc.controls.v1': '{"layout":"wide"}',
  };
  const local = {
    'ndwc.c1.reset.v2': JSON.stringify({v:2,epoch:'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',base:{v:1,revision:0,badges:[],cosmetics:[],commits:[],history:[]}}),
    'ndwc.c1.patch.v2.second': '{"badge":"windowball"}',
    'ndwc.film.v1.epoch.result-second': '{"film":2}',
    'ndwc.c1.visits.v1': '["windowball"]',
    'ndwc.controls.v1': '{"layout":"compact"}',
  };
  const merged = bridgeApi.mergeStorage(disk, local, false);
  assert.equal(merged['ndwc.c1.reset.v2'], disk['ndwc.c1.reset.v2'], 'stale tab cannot restore an older badge epoch');
  assert.equal(merged['ndwc.controls.v1'], local['ndwc.controls.v1'], 'latest local control preference can save');
  assert.deepEqual(JSON.parse(merged['ndwc.c1.visits.v1']), ['camera-tag','windowball']);
  assert.ok(merged['ndwc.c1.patch.v2.first'] && merged['ndwc.c1.patch.v2.second'], 'badge patches merge by key');
  assert.ok(merged['ndwc.film.v1.epoch.result-first'] && merged['ndwc.film.v1.epoch.result-second']);
  assert.equal(bridgeApi.mergeStorage(disk, local, true)['ndwc.c1.reset.v2'], local['ndwc.c1.reset.v2'], 'explicit reset can advance the epoch');
  assert.equal(bridgeApi.resetConflict(local['ndwc.c1.reset.v2'], disk['ndwc.c1.reset.v2']), true,
    'a page that observed an earlier generation must report a reset conflict');
  assert.equal(bridgeApi.resetConflict(disk['ndwc.c1.reset.v2'], disk['ndwc.c1.reset.v2']), false);
  assert.equal(bridgeApi.staleLockDecision('{', 14_999, false), 'wait');
  assert.equal(bridgeApi.staleLockDecision('{', 15_000, false), 'remove');

  const terminal = bridgeApi.safeTerminal({ type:'ndwc:attempt', action:'finish', mode_id:'windowball',
    runId:'private-run-id', result:{ outcome:'win', score:[5,3], assisted:false }, summary:{ rally:6, bankShot:true } });
  assert.deepEqual(terminal, { status:'complete', mode:'windowball', outcome:'win', score:[5,3], assisted:false,
    summary:{ rally:6, bankShot:true } });
  assert.equal(JSON.stringify(terminal).includes('private-run-id'), false, 'private identifiers never leave the game API adapter');
  assert.equal(bridgeApi.safeTerminal({ type:'ndwc:finish', mode_id:'windowball', outcome:'win', score:[5, NaN] }), null);
  assert.equal(bridgeApi.safeTerminal({ type:'ndwc:finish', mode_id:'external-app', outcome:'win', score:[1,0] }), null);
  const round=bridgeApi.safeRound({status:'complete',mode:'windowball',outcome:'win',score:[5,3],assisted:false,runId:'private-run-id'});
  assert.deepEqual(round,{status:'complete',mode:'windowball',outcome:'win',score:[5,3],assisted:false});
  assert.equal(JSON.stringify(round).includes('private-run-id'),false);
}

function startBridge(saveDir) {
  const child = spawn(process.execPath, [bridge], { cwd:path.dirname(bridge),
    env:{ ...process.env, WC_SAVE_DIR:saveDir }, stdio:['pipe','pipe','pipe'] });
  let buffer = Buffer.alloc(0), lastStatus = null, stderr = '';
  const statuses = [];
  const waiters = [];
  child.stderr.setEncoding('utf8'); child.stderr.on('data', chunk => { stderr += chunk; });
  child.stdout.on('data', chunk => {
    buffer = Buffer.concat([buffer, chunk]);
    while (buffer.length >= 5) {
      const length = buffer.readUInt32LE(0);
      if (length < 1 || length > 1_500_000) throw new Error(`invalid record size ${length}`);
      if (buffer.length < length + 4) return;
      const tag = String.fromCharCode(buffer[4]);
      const data = buffer.subarray(5, length + 4);
      buffer = buffer.subarray(length + 4);
      if (tag === 'S') {
        lastStatus = JSON.parse(data.toString('utf8')); statuses.push(lastStatus);
        for (let i=waiters.length-1;i>=0;i--) if (waiters[i].check(lastStatus)) {
          const waiter=waiters.splice(i,1)[0]; clearTimeout(waiter.timer); waiter.resolve(lastStatus);
        }
      } else if (tag === 'J') {
        assert.equal(data[0],0xff); assert.equal(data[1],0xd8);
        assert.equal(data[data.length-2],0xff); assert.equal(data[data.length-1],0xd9);
      } else throw new Error(`unexpected record tag ${tag}`);
    }
  });
  return { child, statuses, get lastStatus(){return lastStatus;}, get stderr(){return stderr;}, get buffer(){return buffer;},
    send(command){ child.stdin.write(`${JSON.stringify(command)}\n`); },
    wait(check,label){
      if(check(lastStatus)) return Promise.resolve(lastStatus);
      return new Promise((resolve,reject)=>{
        const waiter={check,resolve,timer:setTimeout(()=>{const i=waiters.indexOf(waiter);if(i>=0)waiters.splice(i,1);reject(new Error(`timeout ${label}: ${JSON.stringify(lastStatus)} history=${JSON.stringify(statuses.slice(-8))} ${stderr}`));},10000)};
        waiters.push(waiter);
      });
    },
    async close(){
      const exited=new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(new Error(`close timeout status=${JSON.stringify(lastStatus)} stderr=${stderr}`)),30000);
        child.once('exit',(code,signal)=>{clearTimeout(timer);if(code===0&&!signal)resolve();else reject(new Error(`exit ${code}/${signal}: ${stderr}`));});});
      this.send({op:'close'}); await exited; assert.equal(buffer.length,0,'framed output ends cleanly');
    },
  };
}

const statusFor = predicate => predicate;
const badgeBase = { v:1, revision:4, badges:['camera-tag'], cosmetics:[], commits:[], history:[] };
const resetMarker = { v:2, epoch:'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', base:badgeBase };
const patchSeed = {
  'ndwc.c1.reset.v2': JSON.stringify(resetMarker),
  'ndwc.c1.patch.v2.fixture-one': JSON.stringify({ v:1, fixture:'earned camera-tag badge retained across merge' }),
};

async function waitReady(bridgeInstance, mode) {
  return bridgeInstance.wait(s => s?.mode === mode && s.ready, `route ${mode}`);
}

async function integrationChecks() {
  const serialDir=path.join(rootTemp,'serial'); fs.mkdirSync(serialDir,{mode:0o700});
  fs.writeFileSync(path.join(serialDir,'.wc-save.json'),JSON.stringify({version:1,storage:patchSeed}),{mode:0o600});
  let app=startBridge(serialDir);
  try {
    await waitReady(app,'hub');
    assert.equal(app.lastStatus.badges.count,'1 / 8 badges','seeded earned badge is visible');
    assert.ok(app.lastStatus.round && app.lastStatus.save && app.lastStatus.focusId !== undefined,'additive status fields are present');
    app.send({op:'open',mode:'camera-tag'});
    const opened=await waitReady(app,'camera-tag');
    assert.equal(opened.focusId,'player','game frame receives focus after opening its hub button');
    const readyRound=await app.wait(s=>s.round?.status==='ready','round status ready');
    assert.equal(readyRound.round.mode,'camera-tag');
    app.send({op:'key',key:'ArrowLeft',down:true});app.send({op:'key',key:'ArrowLeft',down:false});
    app.send({op:'pause',value:true});
    await app.wait(s=>s.paused&&s.round?.status==='paused','paused status');
    app.send({op:'hub'});
    const returned=await waitReady(app,'hub');
    assert.ok(returned.focusId,'hub restores a keyboard focus target');
    for (const route of modes) {
      app.send({op:'open',mode:route});
      await app.wait(s=>s?.mode===route&&s.ready&&s.lastCommand===`open:${route}`,`open ${route}`);
      app.send({op:'hub'});
      await app.wait(s=>s?.mode==='hub'&&s.ready&&s.lastCommand==='hub',`return from ${route}`);
    }
    await app.close();
  } finally { if(app.child.exitCode===null){app.child.kill('SIGTERM');} }

  const parallelA=startBridge(serialDir), parallelB=startBridge(serialDir);
  try {
    await Promise.all([waitReady(parallelA,'hub'),waitReady(parallelB,'hub')]);
    assert.equal(parallelA.lastStatus.badges.count,'1 / 8 badges');
    assert.equal(parallelB.lastStatus.badges.count,'1 / 8 badges');
    parallelA.send({op:'open',mode:'portal-arcade'});
    await waitReady(parallelA,'portal-arcade');
    parallelB.send({op:'open',mode:'zoo-shift'});
    await waitReady(parallelB,'zoo-shift');
    await Promise.all([parallelA.close(),parallelB.close()]);
  } finally {
    for (const item of [parallelA,parallelB]) if(item.child.exitCode===null)item.child.kill('SIGTERM');
  }

  const savePath=path.join(serialDir,'.wc-save.json');
  let saved=JSON.parse(fs.readFileSync(savePath,'utf8')).storage;
  assert.ok(saved['ndwc.c1.patch.v2.fixture-one'],'parallel close retains the existing badge patch row');
  assert.equal(JSON.parse(saved['ndwc.c1.reset.v2']).base.badges[0],'camera-tag','badge epoch and base survive concurrent instances');
  const visits=JSON.parse(saved['ndwc.c1.visits.v1']);
  assert.ok(visits.includes('portal-arcade')&&visits.includes('zoo-shift'),'parallel visit arrays merge without dropping either instance');

  const restart=startBridge(serialDir);
  try {
    const status=await waitReady(restart,'hub');
    assert.ok(['loaded','saved'].includes(status.save.state),'saved game state is restored after a fresh browser restart');
    assert.equal(status.badges.count,'1 / 8 badges');
    await restart.close();
  } finally { if(restart.child.exitCode===null)restart.child.kill('SIGTERM'); }

  const corruptDir=path.join(rootTemp,'corrupt');fs.mkdirSync(corruptDir,{mode:0o700});
  const corruptPath=path.join(corruptDir,'.wc-save.json');const corruptBytes=Buffer.from('{truncated');
  fs.writeFileSync(corruptPath,corruptBytes,{mode:0o600});
  const corrupt=startBridge(corruptDir);
  try {
    const status=await waitReady(corrupt,'hub');
    assert.equal(status.save.state,'load-failed');assert.equal(status.save.issue,'malformed-save');
    await corrupt.close();
    assert.equal(corrupt.statuses.at(-1).save.state,'failed');assert.equal(corrupt.statuses.at(-1).save.issue,'malformed-save');
  } finally { if(corrupt.child.exitCode===null)corrupt.child.kill('SIGTERM'); }
  assert.deepEqual(fs.readFileSync(corruptPath),corruptBytes,'malformed save is preserved without destructive overwrite');

  const staleLockDir=path.join(rootTemp,'stale-lock');fs.mkdirSync(staleLockDir,{mode:0o700});
  const staleLockPath=path.join(staleLockDir,'.wc-save.json.lock');
  fs.writeFileSync(staleLockPath,'{interrupted lock creation',{mode:0o600});
  const staleTime=new Date(Date.now()-30_000);fs.utimesSync(staleLockPath,staleTime,staleTime);
  const lockRecovery=startBridge(staleLockDir);
  try {
    const status=await waitReady(lockRecovery,'hub');
    assert.ok(['new','saved'].includes(status.save.state));
    await lockRecovery.wait(s=>s.save.state==='saved','save after stale lock recovery');
    await lockRecovery.close();
  } finally { if(lockRecovery.child.exitCode===null)lockRecovery.child.kill('SIGTERM'); }
  assert.equal(fs.existsSync(staleLockPath),false,'an aged partial lock is removed after a safe save');

  const conflictDir=path.join(rootTemp,'reset-conflict');fs.mkdirSync(conflictDir,{mode:0o700});
  const markerA={v:2,epoch:'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',base:{v:1,revision:0,badges:[],cosmetics:[],commits:[],history:[]}};
  const markerB={v:2,epoch:'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',base:{v:1,revision:0,badges:[],cosmetics:[],commits:[],history:[]}};
  const conflictSave=path.join(conflictDir,'.wc-save.json');
  fs.writeFileSync(conflictSave,JSON.stringify({version:1,storage:{'ndwc.c1.reset.v2':JSON.stringify(markerA)}}),{mode:0o600});
  const stale=startBridge(conflictDir);
  try {
    await waitReady(stale,'hub');
    fs.writeFileSync(conflictSave,JSON.stringify({version:1,storage:{'ndwc.c1.reset.v2':JSON.stringify(markerB)}}),{mode:0o600});
    await stale.close();
    assert.equal(stale.statuses.at(-1).save.state,'conflict','stale generation requires a restart');
    assert.equal(stale.statuses.at(-1).save.issue,'reset-conflict');
  } finally { if(stale.child.exitCode===null)stale.child.kill('SIGTERM'); }
  assert.equal(JSON.parse(JSON.parse(fs.readFileSync(conflictSave,'utf8')).storage['ndwc.c1.reset.v2']).epoch,markerB.epoch,
    'stale close does not overwrite the first committed reset');

  const changedDir=path.join(rootTemp,'same-count-change');fs.mkdirSync(changedDir,{mode:0o700});
  const changed=startBridge(changedDir);
  try {
    await waitReady(changed,'hub');
    const initialRevision=changed.lastStatus.storageRevision;
    changed.send({op:'open',mode:'portal-arcade'});
    const first=await changed.wait(s=>s.mode==='portal-arcade'&&s.ready&&s.storageRevision>initialRevision,'first content write');
    changed.send({op:'hub'});await changed.wait(s=>s.mode==='hub'&&s.lastCommand==='hub','hub after first content write');
    changed.send({op:'open',mode:'zoo-shift'});
    const second=await changed.wait(s=>s.mode==='zoo-shift'&&s.ready&&s.storageRevision>first.storageRevision,'same-count content write');
    assert.equal(second.storageCount,first.storageCount,'approved storage content changed without changing localStorage key count');
    const savedStatus=await changed.wait(s=>s.save.state==='saved'&&s.storageRevision===second.storageRevision,'same-count checkpoint');
    assert.equal(savedStatus.storageCount,first.storageCount);
    const visits=JSON.parse(JSON.parse(fs.readFileSync(path.join(changedDir,'.wc-save.json'),'utf8')).storage['ndwc.c1.visits.v1']);
    assert.ok(visits.includes('portal-arcade')&&visits.includes('zoo-shift'),'same-count approved content reached the save file before close');
    await changed.close();
  } finally { if(changed.child.exitCode===null)changed.child.kill('SIGTERM'); }

  const partialDir=path.join(rootTemp,'partial');fs.mkdirSync(partialDir,{mode:0o700});
  fs.writeFileSync(path.join(partialDir,'.wc-save.json'),JSON.stringify({version:1,storage:{...patchSeed,'other.private':'no','ndwc.controls.v1':false}}),{mode:0o600});
  const partial=startBridge(partialDir);
  try {
    const status=await waitReady(partial,'hub');
    assert.ok(['recovered','saved'].includes(status.save.state));assert.equal(status.save.issue,'partial-save-recovered');
    await partial.close();
  } finally { if(partial.child.exitCode===null)partial.child.kill('SIGTERM'); }
  saved=JSON.parse(fs.readFileSync(path.join(partialDir,'.wc-save.json'),'utf8')).storage;
  assert.ok(saved['ndwc.c1.patch.v2.fixture-one']);assert.equal(saved['other.private'],undefined);
  assert.ok((fs.statSync(path.join(partialDir,'.wc-save.json')).mode&0o777)<=0o600);
}

(async()=>{
  process.umask(0o077);
  unitChecks();
  await integrationChecks();
  console.log(JSON.stringify({ok:true,tests:['save parser and merge','approved terminal message sanitizer','focus restore','save restart','parallel instance merge','malformed save preservation','partial save recovery','same-count storage checkpoint','stale reset conflict','stale lock recovery']}));
})().catch(error=>{console.error(error);process.exitCode=1;}).finally(()=>fs.rmSync(rootTemp,{recursive:true,force:true}));
