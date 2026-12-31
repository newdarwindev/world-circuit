'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { Lcg32 } = require('../common/rng');
const { LastLightEpisode, SOURCE_SHA256, NATIVE, FRAME_DT, RULES } = require('./port');
const { VisibleCueScript, UniformLegal, TabularQ } = require('./policies');

const ROOT = __dirname;
const PAIRS = 5;
const TRAIN_EPISODES = 400;
const CHECK_EVERY = 50;
const Q_SEED_START = 6_000_000;
const POLICY_SEED_START = 7_000_000;

function sha(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }
function shuffled(values, seed) {
  const items = values.slice(), rng = new Lcg32(seed);
  for (let i = items.length - 1; i > 0; i--) { const j = rng.int(i + 1); [items[i], items[j]] = [items[j], items[i]]; }
  return items;
}
function splitOrders() {
  const orderIds = shuffled([0, 1, 2, 3, 4, 5], 2901);
  return { train: orderIds.slice(0, 4), development: orderIds.slice(4, 5), test: orderIds.slice(5) };
}
function promptsForOrder(orderId, count) {
  const prompts = [];
  const neutral = ['a','three','the','soft','warm','quiet','small','steady','golden','blue','green','one','two','please','gently','now','again','bright','nice','little'];
  for (const a of neutral) for (const b of neutral) for (const c of neutral) {
    if (prompts.length >= count) break;
    const prompt = `Light lanterns ${a} ${b} ${c}`;
    const q = NATIVE.parse(prompt);
    if (q.id === 1 && q.seed % NATIVE.orders.length === orderId && !q.slow && q.seconds === 20) prompts.push(prompt);
  }
  if (prompts.length !== count) throw new Error(`could not generate ${count} prompts for order ${orderId}`);
  return prompts;
}
function stateCode(obs) {
  const match = /Next lamp ([1-3]|complete)/.exec(obs.state.visibleStatus);
  if (!match) throw new Error(`missing visible next-lamp cue: ${obs.state.visibleStatus}`);
  return match[1] === 'complete' ? null : Number(match[1]);
}
function runEpisode(prompt, policy, { learn = false, capture = false } = {}) {
  const env = new LastLightEpisode({ prompt, rules: RULES });
  let observation = env.observe(), frames = 0, actions = 0, visibleCueReads = 0;
  let shapedReturn = 0;
  const actionLog = [];
  while (!observation.terminal && frames < 1200) {
    const before = observation;
    const action = policy.act(before);
    if (action !== 'wait') visibleCueReads++;
    const result = env.step(action);
    if (!result.accepted) throw new Error(`invalid policy action ${action}`);
    if (action !== 'wait') actions++;
    if (learn && policy instanceof TabularQ) shapedReturn += policy.learn(before, action, result, result.observation);
    actionLog.push({ frame: frames, action, reward: result.reward,
      score: result.observation.state.score, terminal: result.terminal });
    observation = result.observation;
    frames++;
  }
  const terminal = env.result();
  if (!terminal) throw new Error('Last Light episode did not terminate at its source timeout');
  const q = NATIVE.parse(prompt);
  return { prompt, seed: q.seed, orderIndex: q.seed % NATIVE.orders.length,
    order: NATIVE.orders[q.seed % NATIVE.orders.length], success: terminal.outcome === 'win',
    result: terminal, frames, actions, visibleCueReads, shapedReturn,
    replayDigest: env.replayDigest(), actionLog: capture ? actionLog : undefined };
}

function cloneTable(table) { return new Map([...table].map(([state, values]) => [state, values.slice()])); }
function train(run, trainPromptPools) {
  const q = new TabularQ({ seed: Q_SEED_START + run, epsilon: 0.8, alpha: 0.2, gamma: 0.9 });
  const schedule = new Lcg32(31_000 + run);
  const used = new Map(), episodeRows = [], curve = [], snapshots = [];
  let reward = 0, clears = 0, frames = 0;
  for (let episode = 0; episode < TRAIN_EPISODES; episode++) {
    q.epsilon = Math.max(0.05, 0.8 * (1 - episode / (TRAIN_EPISODES * 0.8)));
    const orderId = trainPromptPools.orderIds[schedule.int(trainPromptPools.orderIds.length)];
    const prompts = trainPromptPools.byOrder.get(orderId);
    const index = used.get(orderId) || 0;
    used.set(orderId, index + 1);
    const prompt = prompts[(index + run) % prompts.length];
    const outcome = runEpisode(prompt, q, { learn: true });
    episodeRows.push({ run, episode: episode + 1, episodeSeed: outcome.seed,
      qSeed: Q_SEED_START + run, prompt, orderIndex: outcome.orderIndex,
      epsilon: q.epsilon, clear: outcome.success, score: outcome.result.score[0],
      frames: outcome.frames, shapedReturn: outcome.shapedReturn, replayDigest: outcome.replayDigest });
    reward += outcome.result.score[0]; clears += Number(outcome.success); frames += outcome.frames;
    if ((episode + 1) % CHECK_EVERY === 0) {
      curve.push({ run, episodesSeen: episode + 1, trainClearRate: clears / CHECK_EVERY,
        meanSourceScore: reward / CHECK_EVERY, meanFrames: frames / CHECK_EVERY, epsilon: q.epsilon });
      snapshots.push({ checkpoint: curve[curve.length - 1], table: cloneTable(q.table) });
      reward = clears = frames = 0;
    }
  }
  q.stopExploration();
  return { q, episodeRows, curve, snapshots };
}

function parityFixtures() {
  const fixtures = [];
  for (let id = 0; id < 20; id++) {
    const orderId = id % NATIVE.orders.length;
    const prompt = promptsForOrder(orderId, 1)[0];
    const order = NATIVE.orders[orderId].split('');
    const wrong = order[0] === '1' ? '2' : '1';
    const actions = id % 4 === 1 ? [wrong, ...order] : id % 4 === 2 ? ['wait','wait','wait',...order] : order;
    const env = new LastLightEpisode({ prompt, rules: RULES });
    const transitions = [];
    for (const action of actions) {
      const before = env.observe();
      const result = env.step(action);
      transitions.push({ before, action, accepted: result.accepted, after: result.observation,
        reward: result.reward, rewardComponents: result.rewardComponents, events: result.events });
      if (result.terminal) break;
    }
    fixtures.push({ fixtureId: `g01-trace-${String(id + 1).padStart(2,'0')}`,
      prompt, promptSeed: NATIVE.parse(prompt).seed, orderIndex: orderId, transitions,
      terminalResult: env.result() });
  }
  return fixtures;
}

function csv(rows, columns) {
  const line = values => values.map(v => {
    const s = v === undefined || v === null ? '' : String(v);
    return /[",\n]/.test(s) ? `"${s.replaceAll('"','""')}"` : s;
  }).join(',');
  return [line(columns), ...rows.map(r => line(columns.map(key => r[key])))].join('\n') + '\n';
}

function main() {
  const cpuStart = process.cpuUsage();
  const splits = splitOrders();
  const trainPromptPools = { orderIds: splits.train, byOrder: new Map(splits.train.map(id => [id, promptsForOrder(id, 8)])) };
  const devPrompts = promptsForOrder(splits.development[0], 4);
  const testPrompts = promptsForOrder(splits.test[0], 5);
  const trainRows = [], trainCurve = [], devCurve = [], evalRows = [], qTables = [];
  const firstDevFull = {};

  for (let run = 0; run < PAIRS; run++) {
    const learned = train(run, trainPromptPools);
    trainRows.push(...learned.episodeRows); trainCurve.push(...learned.curve);
    qTables.push({ run, table: [...learned.q.table].map(([state, values]) => [state, values]) });
    for (const { checkpoint, table } of learned.snapshots) {
      const q = new TabularQ({ seed: POLICY_SEED_START + run, epsilon: 0 });
      q.table = cloneTable(table); q.stopExploration();
      const dev = devPrompts.map(prompt => runEpisode(prompt, q));
      const successes = dev.filter(row => row.success).length;
      devCurve.push({ run, episodesSeen: checkpoint.episodesSeen, promptCount: dev.length,
        successes, clearRate: successes / dev.length, prompts: devPrompts });
    }
    if (!devCurve.some(row => row.run === run && row.clearRate === 1)) firstDevFull[run] = null;
    else firstDevFull[run] = devCurve.find(row => row.run === run && row.clearRate === 1).episodesSeen;

    for (let index = 0; index < testPrompts.length; index++) {
      const prompt = testPrompts[index];
      for (const name of ['visible_cue_script','uniform_legal','tabular_q']) {
        const policySeed = POLICY_SEED_START + run * 10_000 + index * 3 + ['visible_cue_script','uniform_legal','tabular_q'].indexOf(name);
        const policy = name === 'visible_cue_script' ? new VisibleCueScript()
          : name === 'uniform_legal' ? new UniformLegal(policySeed)
          : (() => { const p = new TabularQ({ seed: policySeed }); p.table = cloneTable(learned.q.table); p.stopExploration(); return p; })();
        const row = runEpisode(prompt, policy);
        evalRows.push({ run, policy: name, policySeed, episodeSeed: row.seed,
          prompt, orderIndex: row.orderIndex, order: row.order,
          success: row.success, outcome: row.result.outcome, score: row.result.score[0],
          frames: row.frames, actionCount: row.actions, timeout: row.result.outcome === 'loss',
          illegalActions: 0, replayDigest: row.replayDigest });
      }
    }
  }

  const metrics = {};
  const perRun = {};
  for (let run = 0; run < PAIRS; run++) {
    perRun[run] = {};
    for (const policy of ['visible_cue_script','uniform_legal','tabular_q']) {
      const rows = evalRows.filter(r => r.run === run && r.policy === policy);
      perRun[run][policy] = { episodes: rows.length, successes: rows.filter(r => r.success).length,
        clearRate: rows.filter(r => r.success).length / rows.length,
        meanFrames: rows.reduce((n, r) => n + r.frames, 0) / rows.length };
    }
  }
  for (const policy of ['visible_cue_script','uniform_legal','tabular_q']) {
    const rows = evalRows.filter(r => r.policy === policy);
    metrics[policy] = { episodes: rows.length, successes: rows.filter(r => r.success).length,
      exactClearRate: rows.filter(r => r.success).length / rows.length,
      meanScore: rows.reduce((n, r) => n + r.score, 0) / rows.length,
      meanFrames: rows.reduce((n, r) => n + r.frames, 0) / rows.length,
      timeouts: rows.filter(r => r.timeout).length, illegalActions: rows.reduce((n, r) => n + r.illegalActions, 0),
      worstRunClearRate: Math.min(...Array.from({length:PAIRS},(_,run)=>perRun[run][policy].clearRate)) };
  }

  const pairedDiff = Object.fromEntries(['uniform_legal','tabular_q'].map(policy => {
    const rows = evalRows.filter(r => r.policy === policy);
    const differences = rows.map(r => Number(r.success) - Number(evalRows.find(s => s.run === r.run && s.prompt === r.prompt && s.policy === 'visible_cue_script').success));
    return [policy,{numerator:differences.reduce((a,b)=>a+b,0),denominator:differences.length,mean:differences.reduce((a,b)=>a+b,0)/differences.length}];
  }));
  const failures = evalRows.filter(r => !r.success);
  const trainCsv = csv(trainRows, ['run','episode','episodeSeed','qSeed','prompt','orderIndex','epsilon','clear','score','frames','shapedReturn','replayDigest']);
  const curveCsv = csv(trainCurve, ['run','episodesSeen','trainClearRate','meanSourceScore','meanFrames','epsilon']);
  const devCsv = csv(devCurve, ['run','episodesSeen','promptCount','successes','clearRate','prompts']);
  const evalCsv = csv(evalRows, ['run','policy','policySeed','episodeSeed','prompt','orderIndex','order','success','outcome','score','frames','actionCount','timeout','illegalActions','replayDigest']);
  const failureCsv = csv(failures, ['run','policy','policySeed','episodeSeed','prompt','orderIndex','order','outcome','score','frames','actionCount','replayDigest']);
  const fixtures = parityFixtures();
  const outputs = { 'training-episodes.csv':trainCsv, 'training-curve.csv':curveCsv,
    'development-curve.csv':devCsv, 'evaluation.csv':evalCsv, 'held-out-failures.csv':failureCsv,
    'q-tables.json':JSON.stringify(qTables,null,2)+'\n',
    'parity-fixtures.json':JSON.stringify({rules:RULES,sourceSha256:SOURCE_SHA256,fixtures},null,2)+'\n' };
  for (const [name,text] of Object.entries(outputs)) fs.writeFileSync(path.join(ROOT,name),text,{mode:0o600});

  const cpu = process.cpuUsage(cpuStart);
  const report = {
    id:'SYN-G01-LAST-LIGHT-v1', status:'source-derived simulator; source parity pending',
    mode:{modeId:'G01',toy:'Last Light',variant:'regular 20-second practice toy, unassisted',
      sourcePath:'dist/dev13/source/src/games/portal-arcade/index.html',sourceSha256:SOURCE_SHA256,
      sourceRules:'parse text to a bounded deterministic seed; q.id 1 initializes one of six orders; each correct lamp increments points; any wrong lamp resets points to zero; points 3 returns won; timeout is 20 seconds at 60 Hz.'},
    interface:{reset:'LastLightEpisode({prompt,rules})',step:'one native inputGame call, followed by one 60 Hz frame timer update',
      observe:'public goal string and visible status include the full order and next lamp; legal actions wait, 1, 2, 3',
      reward:'native points delta; wrong choice can reduce score to zero',hiddenLeak:'source deliberately displays order; no hidden fields exposed to policies'},
    split:{patternFamilies:6,trainOrderIds:splits.train,developmentOrderIds:splits.development,testOrderIds:splits.test,
      trainPromptCountPerOrder:8,developmentPromptCount:devPrompts.length,testPromptCount:testPrompts.length,
      note:'Only one of six source order families is held out. Prompt variants that map to the same family are not independent game layouts.'},
    experiment:{trainingPairs:PAIRS,trainingEpisodesPerPair:TRAIN_EPISODES,heldOutTestEpisodes:evalRows.length,
      policies:['visible_cue_script','uniform_legal','tabular_q'],
      q:{state:'next lamp parsed from the source-visible status; 3 states × 3 actions',alpha:0.2,gamma:0.9,
        epsilon:'linear 0.8 to 0.05 over first 80 percent of training',shaping:'+1 on positive score delta, -1 on reset-to-zero, 0 otherwise'},
      sampleEfficiency:{developmentCheckEveryEpisodes:CHECK_EVERY,episodesToFirstFullDevelopmentClear:firstDevFull},
      metrics,perRun,pairedClearDifferenceVsVisibleScript:pairedDiff,
      failureCount:failures.length,trainingActionFrames:trainRows.reduce((n,r)=>n+r.frames,0),
      evaluationActionFrames:evalRows.reduce((n,r)=>n+r.frames,0),
      files:{trainingEpisodes:'training-episodes.csv',trainingCurve:'training-curve.csv',developmentCurve:'development-curve.csv',evaluation:'evaluation.csv',failures:'held-out-failures.csv'}},
    resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:PAIRS*TRAIN_EPISODES,evaluationRecords:evalRows.length},
    sourceParity:{status:'PENDING',preparedFixture:'parity-fixtures.json',traceCount:fixtures.length,limit:'Native functions are called from the source segment. Independent parity needs the parent QA comparator to check 20 fixed input traces at every tick.'},
    limitations:['Native inputGame and parser are used directly; this port owns only fixed 60 Hz timer progression and terminal record.',
      'A policy receives the full answer in visibleGoal and a next-lamp cue in visibleStatus. This is the actual current game presentation.',
      'Uniform random actions can retry as fast as one input per 60 Hz frame; no artificial input cooldown is added.',
      'The held-out set contains one of six order families; prompt variants are not independent layouts. Episode seed is parsed from the prompt; no seeded randomness occurs after reset.',
      'Results do not establish performance for the other three toys, full G01 flow, or the full circuit.'],
  };
  report.sourcePins={
    'dist/dev13/source/src/games/portal-arcade/index.html':SOURCE_SHA256,
    'research/bots/g01-last-light/port.js':sha(path.join(ROOT,'port.js')),
    'research/bots/g01-last-light/policies.js':sha(path.join(ROOT,'policies.js')),
    'research/bots/g01-last-light/study.js':sha(path.join(ROOT,'study.js')),
    'research/bots/common/rng.js':sha(path.resolve(ROOT,'../common/rng.js')),
  };
  report.artifacts=Object.fromEntries(Object.keys(outputs).map(name=>[name,{sha256:sha(path.join(ROOT,name)),bytes:fs.statSync(path.join(ROOT,name)).size}]));
  fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
  console.log(JSON.stringify({status:report.status,metrics,firstDevClear:firstDevFull,resources:report.resources,sourceParity:report.sourceParity},null,2));
}

if(require.main===module)main();
module.exports={splitOrders,promptsForOrder,runEpisode};
