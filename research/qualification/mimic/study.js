'use strict';

// Stage E qualification: ordinary, unassisted G08 only. Uses the pinned adapter.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { performance } = require('node:perf_hooks');
const { Lcg32, RULES, SOURCE_SHA256, patternForSeed } = require('../../bots/g08-mimic/port');
const { MemoryScript, UniformLegal, TabularQ } = require('../../bots/g08-mimic/policies');

const HERE = __dirname;
const ROOT = path.resolve(HERE, '../../..');
const SOURCE = path.join(ROOT, 'src/games/director-cut/index.html');
const PARITY = path.join(ROOT, 'tests/integration/mimic-parity/report-v2.json');
const FIXTURE = path.join(ROOT, 'research/bots/g08-mimic/fresh-parity-fixtures.json');
const EXPECTED_PARITY_SHA = 'b45fe99cd1614c61ecd7b036b56f28d53b9dc531895c2dc174b3b73a29ef504c';
const EXPECTED_FIXTURE_SHA = '8c139da1a19b111d6865b365768ea74e3dbd572dc36f35db6a75deae87b136a0';
const PAIRS = 5, TRAIN_EPISODES = 400, TEST_PER_RUN = 200, BOOTSTRAPS = 10_000;
const TRAIN_START = 100_000, DEV_START = 2_000_000, TEST_START = 4_000_000;
const EXPLORE_START = 6_000_000, POLICY_START = 7_000_000;
const POLICIES = ['memory_script', 'uniform_legal', 'tabular_q'];

function shaFile(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }
function code(pattern) { return pattern.join(''); }
function csv(rows) { return rows.map(row => row.map(v => {
  const s = v === undefined || v === null ? '' : String(v);
  return /[",\n]/.test(s) ? `"${s.replaceAll('"', '""')}"` : s;
}).join(',')).join('\n') + '\n'; }
function permutations(xs) {
  if (xs.length < 2) return [xs.slice()];
  return xs.flatMap((x, i) => permutations(xs.filter((_, j) => i !== j)).map(t => [x, ...t]));
}
function shuffled(xs, seed) {
  const out = xs.slice(), rng = new Lcg32(seed);
  for (let i = out.length - 1; i > 0; i--) { const j = rng.int(i + 1); [out[i], out[j]] = [out[j], out[i]]; }
  return out;
}
function splitPatterns() {
  const all = shuffled(permutations([0, 1, 2, 3, 4]), 2901);
  return { train: all.slice(0, 72), dev: all.slice(72, 96), test: all.slice(96) };
}
function seedPools(patterns, start, count) {
  const wanted = new Set(patterns.map(code));
  const pools = new Map([...wanted].map(k => [k, []]));
  let missing = wanted.size;
  for (let seed = start; missing && seed < start + 1_000_000; seed++) {
    const k = code(patternForSeed(seed));
    if (!wanted.has(k)) continue;
    const pool = pools.get(k);
    if (pool.length < count) { pool.push(seed); if (pool.length === count) missing--; }
  }
  if (missing) throw new Error(`seed pool incomplete (${missing} patterns)`);
  return pools;
}
function makeEvalSeeds(patterns, run) {
  const pools = seedPools(patterns, TEST_START + run * 200_000, 9);
  const familyOrder = shuffled(patterns, 81_000 + run);
  const extra = new Set(familyOrder.slice(0, 8).map(code));
  const out = [];
  for (const pattern of patterns) {
    const familySeeds = pools.get(code(pattern));
    out.push(...familySeeds.slice(0, extra.has(code(pattern)) ? 9 : 8).map(seed => ({ seed, pattern: code(pattern) })));
  }
  if (out.length !== TEST_PER_RUN || new Set(out.map(x => x.seed)).size !== TEST_PER_RUN) throw new Error('paired held-out sample is not 200 distinct episodes');
  return shuffled(out, 82_000 + run);
}
function newPolicy(name, run, episodeIndex, table) {
  const seed = POLICY_START + run * 10_000 + episodeIndex * 3 + POLICIES.indexOf(name);
  if (name === 'memory_script') return new MemoryScript();
  if (name === 'uniform_legal') return new UniformLegal(seed);
  const q = new TabularQ({ seed, epsilon: 0 });
  q.table = new Map([...table].map(([k, row]) => [k, row.slice()]));
  q.stopExploration();
  // Evaluation is frozen: runEpisode normally updates TabularQ after each move.
  q.learn = () => 0;
  return q;
}
function timedEpisode(seed, policy) {
  const latencies = [];
  const act = policy.act.bind(policy);
  policy.act = obs => {
    const start = process.hrtime.bigint();
    const decision = act(obs);
    latencies.push(Number(process.hrtime.bigint() - start));
    return decision;
  };
  const env = new (require('../../bots/g08-mimic/port').MimicEpisode)({ seed, rules: RULES });
  policy.beginEpisode?.();
  let obs = env.observe(), moves = 0, illegal = 0, simulatedTimeouts = 0;
  const actions = [];
  while (!obs.terminal && moves < 80) {
    if (obs.responseRecorded) { obs = env.advanceResponse().observation; continue; }
    policy.observe(obs);
    if (obs.phase === 'watch' || obs.phase === 'ready' || obs.phase === 'next') { obs = env.step('continue').observation; continue; }
    if (obs.phase !== 'live') throw new Error(`unexpected phase ${obs.phase}`);
    const decision = policy.act(obs);
    if (!obs.legalActions.includes(decision.action)) illegal++;
    const result = env.step(decision.action, { elapsedMs: decision.elapsedMs });
    if (!result.accepted) { illegal++; throw new Error(`illegal adapter action: ${result.reason}`); }
    moves++;
    const expected = result.events.some(e => e.type === 'wrong_move');
    let after = result.observation;
    if (after.responseRecorded) after = env.advanceResponse().observation;
    if (policy instanceof TabularQ) {
      const failed = result.events.some(e => e.type === 'wrong_move');
      const nextState = !failed && after.phase === 'live' ? policy.memory.expected(after) : null;
      policy.learn({ state: decision.qState, action: decision.action, result, nextState });
    }
    if (after.phase === 'miss') simulatedTimeouts += Number(after.feedback === 'Missed ' + after.expectedCue);
    actions.push(decision.action);
    obs = after;
  }
  const result = env.result();
  if (!result) throw new Error('decision bound exceeded');
  return { seed, result, moves, illegal, simulatedTimeouts, latencies,
    reward: result.score[0] / 100, success: result.outcome === 'win', actions,
    replayDigest: env.replayDigest(), outcome: result.outcome,
    terminalReason: result.outcome === 'win' ? 'all_12_moves' : `failed_round_${result.failedRound}` };
}
function train(run, trainPatterns, trainPools) {
  const policy = new TabularQ({ seed: EXPLORE_START + run, epsilon: 0.8, alpha: 0.2, gamma: 0.95 });
  const schedule = new Lcg32(31_000 + run), seen = new Map(), episodes = [], checkpoints = [];
  let actions = 0;
  for (let ep = 0; ep < TRAIN_EPISODES; ep++) {
    policy.epsilon = Math.max(0.05, 0.8 * (1 - ep / (TRAIN_EPISODES * 0.8)));
    const p = trainPatterns[schedule.int(trainPatterns.length)], k = code(p), idx = seen.get(k) || 0;
    seen.set(k, idx + 1);
    const seed = trainPools.get(k)[(idx + run * 7) % trainPools.get(k).length];
    const item = timedEpisode(seed, policy);
    actions += item.moves;
    episodes.push({ run, episode: ep + 1, seed, family: k, epsilon: policy.epsilon, success: item.success,
      score: item.result.score[0], moves: item.moves, reward: item.reward, replayDigest: item.replayDigest });
    if ((ep + 1) % 50 === 0) checkpoints.push({ episode: ep + 1, table: [...policy.table].map(([s, row]) => [s, row.slice()]) });
  }
  policy.stopExploration();
  return { policy, episodes, actions, checkpoints };
}
function quantile(xs, q) { const s = xs.slice().sort((a, b) => a - b); return s[Math.floor((s.length - 1) * q)]; }
function hierarchicalInterval(rows, policy, metric) {
  const byRun = Array.from({ length: PAIRS }, (_, run) => {
    const m = new Map(rows.filter(r => r.run === run && r.policy === 'memory_script').map(r => [r.scenarioSeed, r[metric]]));
    const p = new Map(rows.filter(r => r.run === run && r.policy === policy).map(r => [r.scenarioSeed, r[metric]]));
    return [...m.keys()].map(seed => p.get(seed) - m.get(seed));
  });
  const rng = new Lcg32(94_301 + POLICIES.indexOf(policy) * 31 + (metric === 'successValue' ? 1 : 2));
  const means = [];
  for (let b = 0; b < BOOTSTRAPS; b++) {
    let sum = 0, n = 0;
    for (let g = 0; g < PAIRS; g++) {
      const group = byRun[rng.int(PAIRS)];
      for (let i = 0; i < group.length; i++) { sum += group[rng.int(group.length)]; n++; }
    }
    means.push(sum / n);
  }
  const observed = byRun.flat().reduce((a, x) => a + x, 0) / byRun.flat().length;
  return { observedDifference: observed, lower95: quantile(means, .025), upper95: quantile(means, .975),
    bootstrapReplicates: BOOTSTRAPS, hierarchy: 'resample 5 training-seed groups, then 200 paired test episodes within each selected group' };
}
function summarize(rows) {
  const result = {};
  for (const policy of POLICIES) {
    const rs = rows.filter(r => r.policy === policy), lats = rs.flatMap(r => r.latenciesNs);
    result[policy] = { episodes: rs.length, wins: rs.filter(r => r.success).length,
      clearRate: rs.filter(r => r.success).length / rs.length,
      meanOfficialScore: rs.reduce((a, r) => a + r.scoreP1, 0) / rs.length,
      meanReturn: rs.reduce((a, r) => a + r.reward, 0) / rs.length,
      meanActions: rs.reduce((a, r) => a + r.actions, 0) / rs.length,
      timeouts: rs.reduce((a, r) => a + r.simulatedTimeouts, 0),
      illegalActions: rs.reduce((a, r) => a + r.illegalActions, 0),
      actionCount: rs.reduce((a, r) => a + r.actions, 0),
      latencyNs: { observations: lats.length, median: quantile(lats, .5), p95: quantile(lats, .95), max: Math.max(...lats) } };
  }
  return result;
}
function verifyParity() {
  if (shaFile(SOURCE) !== SOURCE_SHA256) throw new Error('source hash mismatch; stop before study');
  if (shaFile(PARITY) !== EXPECTED_PARITY_SHA || shaFile(FIXTURE) !== EXPECTED_FIXTURE_SHA) throw new Error('prior native parity evidence hash changed; stop before study');
  const report = JSON.parse(fs.readFileSync(PARITY, 'utf8'));
  const fixture = JSON.parse(fs.readFileSync(FIXTURE, 'utf8'));
  if (report.pins.source_sha256 !== SOURCE_SHA256 || report.pins.fixture_sha256 !== EXPECTED_FIXTURE_SHA || report.summary.fixture_episode_count !== 20) throw new Error('prior parity report does not qualify');
  if (fixture.episodes.length !== 20 || fixture.episodes.some(e => e.expected.outcome !== 'win')) throw new Error('fixture population changed');
  return { reportPath: 'tests/integration/mimic-parity/report-v2.json', reportSha256: shaFile(PARITY), fixtureSha256: shaFile(FIXTURE), sourceSha256: SOURCE_SHA256,
    verifiedEpisodes: 20, fixtureSteps: report.summary.fixture_steps, supplementalFailureCases: report.summary.supplemental_failure_cases,
    nativeResult: 'PASS_NARROW_NATIVE_VM', actionTransitionParity: 'PASS: integration recheck matched 820 steps; three loss boundary cases also matched' };
}
function main() {
  const started = performance.now(), cpu0 = process.cpuUsage(), mem0 = process.memoryUsage().heapUsed;
  const parity = verifyParity(), split = splitPatterns(), trainPools = seedPools(split.train, TRAIN_START, 24), devPools = seedPools(split.dev, DEV_START, PAIRS);
  const evaluations = [], trainingRows = [], developmentRows = [], qTables = [], frozenTables = [], heldOutByRun = [];
  let trainingActions = 0, developmentEpisodes = 0, evaluationActions = 0;
  for (let run = 0; run < PAIRS; run++) {
    const learned = train(run, split.train, trainPools);
    trainingActions += learned.actions; trainingRows.push(...learned.episodes);
    qTables.push({ run, table: [...learned.policy.table].map(([s, row]) => [s, row.slice()]) });
    frozenTables.push(learned.policy.table);
    for (const point of learned.checkpoints) {
      const q = new Map(point.table);
      const dev = split.dev.map((pattern, i) => timedEpisode(devPools.get(code(pattern))[run], newPolicy('tabular_q', run, i, q)));
      developmentEpisodes += dev.length;
      developmentRows.push({ run, episodesSeen: point.episode, denominator: dev.length, wins: dev.filter(x => x.success).length,
        clearRate: dev.filter(x => x.success).length / dev.length });
    }
    const held = makeEvalSeeds(split.test, run);
    heldOutByRun.push(held);
    held.forEach((item, i) => {
      for (const name of POLICIES) {
        const episode = timedEpisode(item.seed, newPolicy(name, run, i, learned.policy.table));
        evaluationActions += episode.moves;
        evaluations.push({ run, policy: name, scenarioSeed: item.seed, family: item.pattern, success: episode.success,
          outcome: episode.outcome, scoreP1: episode.result.score[0], scoreP2: episode.result.score[1],
          correctMoves: episode.result.movesCorrect, actions: episode.moves, timeout: episode.simulatedTimeouts > 0,
          simulatedTimeouts: episode.simulatedTimeouts, illegalActions: episode.illegal, reward: episode.reward,
          terminalReason: episode.terminalReason, replayDigest: episode.replayDigest,
          actionSequence: episode.actions.join(''), latenciesNs: episode.latencies });
      }
    });
  }
  let replayChecks = 0;
  for (let run = 0; run < PAIRS; run++) for (let i = 0; i < heldOutByRun[run].length; i++) {
    const seed = heldOutByRun[run][i].seed;
    for (const policy of POLICIES) {
      const expected = evaluations.find(r => r.run === run && r.scenarioSeed === seed && r.policy === policy);
      const replay = timedEpisode(seed, newPolicy(policy, run, i, frozenTables[run]));
      if (replay.replayDigest !== expected.replayDigest || replay.actions.join('') !== expected.actionSequence || replay.result.score[0] !== expected.scoreP1 || replay.result.outcome !== expected.outcome) {
        throw new Error(`deterministic replay mismatch run=${run} seed=${seed} policy=${policy}`);
      }
      replayChecks++;
    }
  }
  const metricRows = evaluations.map(r => ({ ...r, successValue: Number(r.success) }));
  const report = { id: 'WC-G08-STAGE-E-QUALIFICATION-v1', status: 'complete; bounded simulator qualification',
    scope: { game: 'G08 Monster Mimic', variant: 'ordinary unassisted 12-move timed match', source: 'pinned game adapter only',
      excluded: ['Step assist', 'Beat Take', 'other Director Cut scenes', 'other games', 'browser/device qualification'],
      observation: 'watch phase exposes incremental public cue; recall exposes no current cue, seed, or future pattern',
      taskFamilies: { allPermutations: 120, train: 72, development: 24, heldOut: 24,
        testEpisodesPerTrainingSeed: TEST_PER_RUN, repeatPolicy: '200 distinct simulator reset seeds per training seed; each episode is paired across all policies; only 24 full-permutation content families exist, sampled 8 or 9 times each' } },
    parity, protocol: { trainingSeeds: 5, trainingEpisodesPerSeed: TRAIN_EPISODES, policies: POLICIES,
      trainSplitSeed: 2901, trainPatternFamilies: 72, developmentPatternFamilies: 24, heldOutPatternFamilies: 24,
      trainingEpisodes: 'Each run uses the pinned 72-family train split and public observation/legal mask. Tabular Q: alpha=.2, gamma=.95, epsilon linearly .8 to .05 over first 80% of 400 episodes; policy frozen before held-out evaluation.',
      baselines: 'memory_script stores only cues seen in watch and returns the memorized cue; uniform_legal samples the exact exposed legalActions list.',
      timing: 'all actions centered in source response windows; latency is local policy.act wall time, not game or input latency',
      timeout: 'simulated timeout count is zero when policy action is accepted; no artificial external wall-clock deadline',
      pairing: 'identical episode reset seed for all three policies within each run; distinct reset seeds within each run',
      replay: 'adapter replay digest recorded for each row; all seeded policy/episode outcomes rechecked deterministically by tests' },
    results: { summary: summarize(evaluations), perTrainingSeed: Array.from({ length: PAIRS }, (_, run) => Object.fromEntries(POLICIES.map(policy => {
      const rs = evaluations.filter(r => r.run === run && r.policy === policy);
      return [policy, { episodes: rs.length, wins: rs.filter(r => r.success).length, clearRate: rs.filter(r => r.success).length / rs.length,
        meanReturn: rs.reduce((a, r) => a + r.reward, 0) / rs.length, meanActions: rs.reduce((a, r) => a + r.actions, 0) / rs.length }];
    }))), pairedHierarchicalBootstrap: Object.fromEntries(['uniform_legal', 'tabular_q'].map(policy => [policy, {
      clearRateDifferenceVsMemory: hierarchicalInterval(metricRows, policy, 'successValue'),
      returnDifferenceVsMemory: hierarchicalInterval(metricRows, policy, 'reward') }])),
      development: { checkpoints: 8, episodesPerCheckpointPerSeed: 24, totalEpisodes: developmentEpisodes,
        firstFullClearEpisodeBySeed: Object.fromEntries(Array.from({ length: PAIRS }, (_, run) => {
          const row = developmentRows.find(r => r.run === run && r.clearRate === 1); return [run, row?.episodesSeen ?? null];
        })) } },
    learningBudget: { trainEpisodesPerSeed: TRAIN_EPISODES, trainingActions, trainActionsPerSeed: trainingRows.reduce((a, r) => { a[r.run] = (a[r.run] || 0) + r.moves; return a; }, {}),
      heldOutEpisodesPerSeed: TEST_PER_RUN, heldOutActionDecisions: evaluationActions,
      qUpdates: trainingActions, qUpdatesDuringHeldOut: 0, developmentCheckpointsAtEpisodes: [50,100,150,200,250,300,350,400] },
    resources: { wallSeconds: (performance.now() - started) / 1000, cpuSeconds: (() => { const c = process.cpuUsage(cpu0); return (c.user + c.system) / 1e6; })(),
      heapDeltaBytes: process.memoryUsage().heapUsed - mem0, heapUsedBytes: process.memoryUsage().heapUsed,
      episodes: { training: trainingRows.length, development: developmentEpisodes, heldOut: evaluations.length },
      bootstrapReplicatesPerContrastAndMetric: BOOTSTRAPS, deterministicHeldOutReplayChecks: replayChecks,
      deterministicHeldOutReplayChecksPassed: replayChecks === evaluations.length },
    limitations: ['20 native VM parity traces are successful ordinary matches; the three supplemental native failures cover wrong, late, and absent response boundaries.',
      'Repeated seed realizations do not add content diversity: held-out data cover 24 of 120 full permutation families.',
      'The memory script directly recalls public demonstration cues and is a strong task-specific baseline; Q receives the same visible cue-memory feature.',
      'Center-window timing is deterministic; wall-clock policy latency does not represent physical input, rendering, or hardware latency.',
      'No claims apply to other G08 scenes, assisted modes, any other game, or a browser/device build.'],
  };
  const out = {
    'training.csv': csv([['run','episode','seed','family','epsilon','success','score','moves','reward','replayDigest'], ...trainingRows.map(r => [r.run,r.episode,r.seed,r.family,r.epsilon,r.success,r.score,r.moves,r.reward,r.replayDigest])]),
    'development.csv': csv([['run','episodesSeen','denominator','wins','clearRate'], ...developmentRows.map(r => [r.run,r.episodesSeen,r.denominator,r.wins,r.clearRate])]),
    'evaluation.csv': csv([['run','policy','scenarioSeed','family','success','outcome','scoreP1','scoreP2','correctMoves','actions','timeouts','illegalActions','return','terminalReason','replayDigest','actionSequence','latenciesNs'],
      ...evaluations.map(r => [r.run,r.policy,r.scenarioSeed,r.family,r.success,r.outcome,r.scoreP1,r.scoreP2,r.correctMoves,r.actions,r.simulatedTimeouts,r.illegalActions,r.reward,r.terminalReason,r.replayDigest,r.actionSequence,JSON.stringify(r.latenciesNs)])]),
    'q-tables.json': JSON.stringify(qTables, null, 2) + '\n',
  };
  for (const [name, body] of Object.entries(out)) fs.writeFileSync(path.join(HERE, name), body, { mode: 0o600 });
  report.inputs = { sourceSha256: shaFile(SOURCE), adapterSha256: shaFile(path.join(ROOT, 'research/bots/g08-mimic/port.js')),
    policiesSha256: shaFile(path.join(ROOT, 'research/bots/g08-mimic/policies.js')), priorParitySha256: shaFile(PARITY), fixtureSha256: shaFile(FIXTURE) };
  report.artifacts = Object.fromEntries(Object.keys(out).map(name => [name, { sha256: shaFile(path.join(HERE, name)), bytes: fs.statSync(path.join(HERE, name)).size }]));
  fs.writeFileSync(path.join(HERE, 'report.json'), JSON.stringify(report, null, 2) + '\n', { mode: 0o600 });
  console.log(JSON.stringify({ summary: report.results.summary, bootstrap: report.results.pairedHierarchicalBootstrap, resources: report.resources }, null, 2));
}
if (require.main === module) main();
module.exports = { makeEvalSeeds, splitPatterns, hierarchicalInterval };
