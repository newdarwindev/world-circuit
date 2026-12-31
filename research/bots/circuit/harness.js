'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { Lcg32 } = require('../common/rng');
const root = path.resolve(__dirname, '..');
const MODES = ['g01-last-light','g02-signal-jam','g03-parcel-pinball','g04-camera-tag',
  'g05-world-anarchy','g06-windowball','g07-perspective-break','g08-mimic'];
const THREE_STOP = ['g04-camera-tag','g06-windowball','g07-perspective-break'];
const { LastLightEpisode } = require('../g01-last-light/port');
const LastStudy = require('../g01-last-light/study');
const { VisibleCueScript: G01Script, UniformLegal: G01Random, TabularQ: G01Q } = require('../g01-last-light/policies');
const { SignalJamEpisode } = require('../g02-signal-jam/port');
const { VisibleMemoryScript: G02Script, UniformLegal: G02Random, TabularQ: G02Q } = require('../g02-signal-jam/policies');
const { ParcelEpisode } = require('../g03-parcel-pinball/port');
const { VisibleHintScript: G03Script, UniformLegal: G03Random, TabularQ: G03Q } = require('../g03-parcel-pinball/policies');
const { CameraTagEpisode } = require('../g04-camera-tag/port');
const { RouteScript: G04Script, UniformLegal: G04Random, TabularQ: G04Q } = require('../g04-camera-tag/policies');
const { WorldAnarchyEpisode } = require('../g05-world-anarchy/port');
const { EdgeJumpScript: G05Script, UniformLegal: G05Random, TabularQ: G05Q } = require('../g05-world-anarchy/policies');
const { WindowballEpisode } = require('../g06-windowball/port');
const { TrackBallScript: G06Script, UniformLegal: G06Random, TabularQ: G06Q } = require('../g06-windowball/policies');
const { PerspectiveEpisode } = require('../g07-perspective-break/port');
const { CooperativeRouteScript: G07Script, UniformLegal: G07Random, TabularQ: G07Q } = require('../g07-perspective-break/policies');
const { MimicEpisode } = require('../g08-mimic/port');
const { MemoryScript: G08Script, UniformLegal: G08Random, TabularQ: G08Q } = require('../g08-mimic/policies');

const POLICY_KIND = Object.freeze({ scripted: 'scripted', random: 'random', learned: 'learned' });
function hashSeed(seed, slot) {
  let h = seed >>> 0;
  for (const c of slot) h = (Math.imul(h ^ c.charCodeAt(0), 16777619) + 2166136261) >>> 0;
  return h >>> 0;
}
function readTable(slot) {
  const file = path.join(root, slot, 'q-tables.json');
  let rows;
  if (fs.existsSync(file)) rows=JSON.parse(fs.readFileSync(file,'utf8'));
  else {
    const reportFile=path.join(root,slot,'report.json');
    if(!fs.existsSync(reportFile))throw new Error(`missing learned table artifact for ${slot}`);
    rows=JSON.parse(fs.readFileSync(reportFile,'utf8')).learnedTables;
  }
  const runs = Array.isArray(rows) ? rows : [rows];
  const tables = runs.map(row => row?.table).filter(Array.isArray);
  if (!tables.length) throw new Error(`invalid learned table artifact for ${slot}`);
  return aggregateTables(tables);
}
function aggregateTables(tables) {
  const sums=new Map(),counts=new Map();
  for(const table of tables)for(const [key,values] of table){
    if(!Array.isArray(values)||!values.every(Number.isFinite))throw new Error(`invalid Q row for ${key}`);
    if(!sums.has(key)){sums.set(key,Array(values.length).fill(0));counts.set(key,Array(values.length).fill(0));}
    const row=sums.get(key),seen=counts.get(key);if(row.length!==values.length)throw new Error(`inconsistent action count for ${key}`);
    values.forEach((value,i)=>{row[i]+=value;seen[i]++});
  }
  return new Map([...sums].map(([key,row])=>[key,row.map((value,i)=>value/counts.get(key)[i])]));
}
function instantiate(Klass, seed, slot, kind) {
  if (kind === 'scripted') return new Klass.scripted();
  if (kind === 'random') return new Klass.random(seed);
  const q = new Klass.learned({ seed, epsilon: 0 });
  q.table = readTable(slot);
  q.stopExploration?.();
  // Evaluation must never create a new table row. Training classes normally
  // allocate unseen states on access, which changes the table even at epsilon 0.
  const width = q.table.values().next().value?.length;
  if (!width) throw new Error('Empty learned table for ' + slot);
  for (const scores of q.table.values()) {
    if (scores.length !== width) throw new Error('Mixed action widths for ' + slot);
    Object.freeze(scores);
  }
  const zero = Object.freeze(Array(width).fill(0));
  const readOnly = () => { throw new Error('Circuit evaluation is read-only'); };
  for (const method of ['set', 'clear', 'delete']) {
    Object.defineProperty(q.table, method, {value:readOnly});
  }
  Object.freeze(q.table);
  const row = key => q.table.get(key) ?? zero;
  if (typeof q.row === 'function') q.row = row;
  if (typeof q._row === 'function') q._row = row;
  return q;
}
function makePolicy(slot, kind, seed) {
  const map = {
    'g01-last-light': { scripted:G01Script, random:G01Random, learned:G01Q },
    'g02-signal-jam': { scripted:G02Script, random:G02Random, learned:G02Q },
    'g03-parcel-pinball': { scripted:G03Script, random:G03Random, learned:G03Q },
    'g04-camera-tag': { scripted:G04Script, random:G04Random, learned:G04Q },
    'g05-world-anarchy': { scripted:G05Script, random:G05Random, learned:G05Q },
    'g06-windowball': { scripted:G06Script, random:G06Random, learned:G06Q },
    'g07-perspective-break': { scripted:G07Script, random:G07Random, learned:G07Q },
    'g08-mimic': { scripted:G08Script, random:G08Random, learned:G08Q },
  };
  return instantiate(map[slot], seed, slot, kind);
}
function createEpisode(slot, circuitSeed, split = 'test') {
  const seed = hashSeed(circuitSeed, slot);
  switch (slot) {
    case 'g01-last-light': {
      const orderId = LastStudy.splitOrders().test[0];
      const promptIndex=split==='test-fresh'?5+(seed%20):0;
      return new LastLightEpisode({ prompt: LastStudy.promptsForOrder(orderId, promptIndex+1)[promptIndex] });
    }
    case 'g02-signal-jam': return new SignalJamEpisode({ seed:104 });
    case 'g03-parcel-pinball': return new ParcelEpisode({ seed:1729, ruleTuple:[3,1,30] });
    case 'g04-camera-tag': return new CameraTagEpisode({ roomIndex: split.startsWith('test') ? 1 : 0, level:'standard' });
    case 'g05-world-anarchy': return new WorldAnarchyEpisode({ seed:18+(seed%5), assist:false });
    case 'g06-windowball': {
      const venueIds = split.startsWith('test') ? ['cinder','aperture','fold','echo'] : ['canopy','desk','mirror','lantern'];
      return new WindowballEpisode({ seed, route:'side-rally', venueId:venueIds[seed%venueIds.length], cpu:true });
    }
    case 'g07-perspective-break': return new PerspectiveEpisode({ seed:split.startsWith('test') ? 107 : 106 });
    case 'g08-mimic': return new MimicEpisode({ seed:1_500_000+(seed%200_000) });
    default: throw new Error(`unknown game slot ${slot}`);
  }
}
function normalizeActionMask(obs) {
  if (Array.isArray(obs.actionMask)) return obs.actionMask;
  if (obs.modeId === 'G06') {
    if (obs.actionMask.actionTypes.includes('start')) return ['start'];
    const result=[];
    for (const p0 of obs.actionMask.p0) for (const power0 of obs.actionMask.power0)
      for (const focus of obs.actionMask.focus) result.push({p0,power0,focus});
    return result;
  }
  throw new Error(`unsupported legal action mask for ${obs.modeId}`);
}
function actionFor(policy, obs) {
  policy.observe?.(obs);
  if (obs.modeId === 'G08' && ['watch','ready','next'].includes(obs.phase)) return {action:'continue'};
  const value = policy.act(obs);
  return value && typeof value === 'object' && Object.hasOwn(value,'action') ? value : { action:value };
}
function doStep(env, obs, choice) {
  if (obs.modeId !== 'G06') return env.step(choice.action, { elapsedMs:choice.elapsedMs });
  if (choice.action === 'start') return env.step('start');
  if (choice.action && typeof choice.action === 'object') return env.step(choice.action);
  const [focusPart, focusValue] = String(choice.action).split('_');
  if (focusPart === 'focus') return env.step({ p0:0, focus:Number(focusValue) });
  const parts=String(choice.action).split('_');
  const power=parts[2]==='power';
  return env.step({p0:Number(parts[1]),power0:power,focus:obs.state.focus});
}
function resultOf(env, obs) {
  if (obs.terminalResult) return obs.terminalResult;
  if (typeof env.result === 'function') return env.result();
  if (obs.outcome) return { outcome:obs.outcome, score:[obs.score,0] };
  throw new Error(`terminal result missing for ${obs.modeId}`);
}
function runStage(slot, circuitSeed, kind, split='test') {
  const policySeed=hashSeed(circuitSeed,`${slot}:${kind}:policy`), env=createEpisode(slot,circuitSeed,split);
  const policy=makePolicy(slot,kind,policySeed);
  let obs=env.observe(), decisions=0, nativeReward=0, rejected=0;
  const caps={'g01-last-light':1200,'g02-signal-jam':3000,'g03-parcel-pinball':2000,'g04-camera-tag':6000,
    'g05-world-anarchy':10000,'g06-windowball':1801,'g07-perspective-break':15000,'g08-mimic':100};
  while (!obs.terminal && decisions < caps[slot]) {
    const choice=actionFor(policy,obs), result=doStep(env,obs,choice);
    if (!result.accepted) { rejected++; break; }
    nativeReward += Number(result.reward)||0;
    obs=result.observation; decisions++;
    if(obs.modeId==='G08'&&obs.responseRecorded)obs=env.advanceResponse().observation;
  }
  const terminal=Boolean(obs.terminal), outcome=terminal?resultOf(env,obs).outcome:'cap';
  if (rejected) throw new Error(`${slot}/${kind} produced rejected action (${rejected})`);
  return {slot,policy:kind,circuitSeed,policySeed,seed:hashSeed(circuitSeed,slot),terminal,
    success:outcome==='win',outcome,decisions,nativeReward,score:resultOfSafe(env,obs),digest:env.replayDigest?.()||null};
}
function resultOfSafe(env,obs) {
  if (!obs.terminal) return null;
  const r=resultOf(env,obs);
  return {outcome:r.outcome,score:r.score??null,scoreValue:r.scoreValue??null,roomsCleared:r.roomsCleared??null};
}
function runCircuit(circuitSeed,kind,{threeStop=false,split='test'}={}) {
  const slots=threeStop?THREE_STOP:MODES, stages=[];
  for(const slot of slots) stages.push(runStage(slot,circuitSeed,kind,split));
  const complete=stages.length===slots.length&&stages.every(x=>x.terminal&&x.success);
  return {circuitSeed,policy:kind,route:threeStop?'heldout-three-stop':'full-eight-stop',stages,
    successfulStops:stages.filter(x=>x.success).length,totalStops:stages.length,complete,
    normalizedReward:stages.length?stages.filter(x=>x.success).length/stages.length:0};
}
function wilson(successes,n,z=1.96) {
  if (!n) return null;
  const p=successes/n,z2=z*z,den=1+z2/n,center=(p+z2/(2*n))/den;
  const half=(z*Math.sqrt(p*(1-p)/n+z2/(4*n*n)))/den;
  return [Math.max(0,center-half),Math.min(1,center+half)];
}
module.exports={MODES,THREE_STOP,actionFor,doStep,resultOfSafe,makePolicy,createEpisode,runStage,runCircuit,wilson,hashSeed,normalizeActionMask,readTable,aggregateTables};
