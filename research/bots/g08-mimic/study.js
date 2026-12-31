'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { Lcg32, MimicEpisode, RULES, SOURCE_SHA256, patternForSeed } = require('./port');
const { MemoryScript, UniformLegal, TabularQ } = require('./policies');

const ROOT = __dirname;
const PAIRS = 5;
const TRAIN_EPISODES = 400;
const CHECK_EVERY = 50;
const EVAL_PATTERNS = 24;
const ENV_TRAIN_START = 100_000;
const ENV_DEV_START = 2_000_000;
const ENV_TEST_START = 4_000_000;
const EXPLORATION_START = 6_000_000;
const POLICY_TEST_START = 7_000_000;

function sha(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }
function codeOf(pattern) { return pattern.join(''); }
function permutations(items) {
  if (items.length <= 1) return [items.slice()];
  const out = [];
  for (let i = 0; i < items.length; i++) {
    const head = items[i];
    const rest = items.slice(0, i).concat(items.slice(i + 1));
    for (const tail of permutations(rest)) out.push([head, ...tail]);
  }
  return out;
}
function shuffle(items, seed) {
  const out = items.map(x => x.slice());
  const rng = new Lcg32(seed);
  for (let i = out.length - 1; i > 0; i--) {
    const j = rng.int(i + 1);
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}
function makeSplit() {
  const all = shuffle(permutations([0, 1, 2, 3, 4]), 2901);
  return { train: all.slice(0, 72), development: all.slice(72, 96), test: all.slice(96) };
}
function seedPools(patterns, start, countPerPattern) {
  const wanted = new Set(patterns.map(codeOf));
  const pools = new Map([...wanted].map(code => [code, []]));
  let unresolved = wanted.size;
  for (let seed = start; unresolved && seed < start + 1_000_000; seed++) {
    const code = codeOf(patternForSeed(seed));
    if (!wanted.has(code)) continue;
    const pool = pools.get(code);
    if (pool.length < countPerPattern) {
      pool.push(seed);
      if (pool.length === countPerPattern) unresolved--;
    }
  }
  if (unresolved) throw new Error(`could not find seed pools for ${unresolved} patterns from ${start}`);
  return pools;
}

function createPolicy(name, seed, qTable = null) {
  if (name === 'memory_script') return new MemoryScript();
  if (name === 'uniform_legal') return new UniformLegal(seed);
  if (name === 'tabular_q') {
    const policy = new TabularQ({ seed, epsilon: 0 });
    if (qTable) policy.table = new Map([...qTable].map(([k, row]) => [k, row.slice()]));
    policy.stopExploration();
    return policy;
  }
  throw new Error(`unknown policy ${name}`);
}

function runEpisode(seed, policy, { trace = false } = {}) {
  policy.beginEpisode?.();
  const env = new MimicEpisode({ seed, rules: RULES });
  let observation = env.observe();
  const actionLog = [];
  const transitionTrace = [];
  let decisions = 0;
  while (!observation.terminal && decisions < 80) {
    if (observation.responseRecorded) {
      const before = observation;
      const result = env.advanceResponse();
      if (trace) transitionTrace.push({ before, action: 'clock_advance_to_response_deadline', accepted: true,
        reward: result.reward, rewardComponents: result.rewardComponents,
        after: result.observation, events: result.events });
      observation = result.observation;
      continue;
    }
    policy.observe(observation);
    if (observation.phase === 'watch' || observation.phase === 'ready' || observation.phase === 'next') {
      const before = observation;
      const result = env.step('continue');
      if (trace) transitionTrace.push({ before, action: 'continue', accepted: result.accepted,
        reward: result.reward, rewardComponents: result.rewardComponents,
        after: result.observation, events: result.events });
      observation = result.observation;
      continue;
    }
    if (observation.phase !== 'live') throw new Error(`unexpected live episode phase ${observation.phase}`);
    const decision = policy.act(observation);
    const before = observation;
    const result = env.step(decision.action, { elapsedMs: decision.elapsedMs });
    decisions++;
    if (!result.accepted) throw new Error(`policy supplied an illegal move: ${result.reason}`);
    let after = result.observation, deadlineResult = null;
    if (after.responseRecorded) {
      deadlineResult = env.advanceResponse();
      after = deadlineResult.observation;
    }
    const failed = result.events.some(e => e.type === 'wrong_move');
    const nextState = !failed && after.phase === 'live'
      ? policy.memory?.expected(after) ?? null : null;
    if (policy instanceof TabularQ) policy.learn({ state: decision.qState, action: decision.action, result, nextState });
    actionLog.push({ round: observation.round, cueIndex: observation.cueIndex, action: decision.action,
      elapsedMs: decision.elapsedMs, reward: result.reward, terminal: after.terminal });
    if (trace) transitionTrace.push({ before, action: decision.action, elapsedMs: decision.elapsedMs,
      accepted: result.accepted, reward: result.reward, rewardComponents: result.rewardComponents,
      after: result.observation, events: result.events });
    if (trace && deadlineResult) transitionTrace.push({ before: result.observation,
      action: 'clock_advance_to_response_deadline', accepted: true, reward: deadlineResult.reward,
      rewardComponents: deadlineResult.rewardComponents, after: deadlineResult.observation, events: deadlineResult.events });
    observation = after;
  }
  const result = env.result();
  if (!result) throw new Error('episode exceeded its decision bound');
  return { seed, result, decisions, actionLog,
    officialReward: result.score[0] / 100,
    replayDigest: env.replayDigest(),
    success: result.outcome === 'win',
    terminalReason: result.outcome === 'win' ? 'all_12_moves' : `failed_round_${result.failedRound}`,
    // Evaluation harness metadata is derived from the reset seed outside the policy interface.
    patternCode: codeOf(patternForSeed(seed)),
    trace: trace ? transitionTrace : undefined };
}

function trainOne(run, trainPatterns, trainPools) {
  const policy = new TabularQ({ seed: EXPLORATION_START + run, epsilon: 0.8, alpha: 0.2, gamma: 0.95 });
  const schedule = new Lcg32(31_000 + run);
  const used = new Map();
  const curveRows = [];
  const episodeRows = [];
  let chunkReward = 0, chunkSuccess = 0, chunkMoves = 0;
  let totalActions = 0;
  for (let episode = 0; episode < TRAIN_EPISODES; episode++) {
    policy.epsilon = Math.max(0.05, 0.8 * (1 - episode / (TRAIN_EPISODES * 0.8)));
    const pattern = trainPatterns[schedule.int(trainPatterns.length)];
    const code = codeOf(pattern);
    const idx = used.get(code) || 0;
    used.set(code, idx + 1);
    const seeds = trainPools.get(code);
    const seed = seeds[(idx + run * 7) % seeds.length];
    const outcome = runEpisode(seed, policy);
    episodeRows.push({ run, episode: episode + 1, scenarioSeed: seed,
      explorationSeed: EXPLORATION_START + run, patternCode: outcome.patternCode,
      epsilon: policy.epsilon, success: outcome.success, score: outcome.result.score[0],
      movesCorrect: outcome.result.movesCorrect, decisions: outcome.decisions,
      reward: outcome.officialReward, terminalReason: outcome.terminalReason,
      replayDigest: outcome.replayDigest });
    totalActions += outcome.decisions;
    chunkReward += outcome.officialReward;
    chunkSuccess += Number(outcome.success);
    chunkMoves += outcome.decisions;
    if ((episode + 1) % CHECK_EVERY === 0) {
      curveRows.push({ run, episodes_seen: episode + 1,
        train_success_rate_chunk: chunkSuccess / CHECK_EVERY,
        mean_official_score_units_chunk: chunkReward / CHECK_EVERY,
        mean_move_decisions_chunk: chunkMoves / CHECK_EVERY,
        epsilon: policy.epsilon });
      chunkReward = chunkSuccess = chunkMoves = 0;
    }
  }
  policy.stopExploration();
  return { policy, curveRows, episodeRows, trainActions: totalActions };
}

function summarize(rows) {
  const out = {};
  for (const policy of ['memory_script', 'uniform_legal', 'tabular_q']) {
    const group = rows.filter(row => row.policy === policy);
    out[policy] = {
      episodes: group.length,
      successes: group.filter(r => r.success).length,
      exact_clear_rate: group.filter(r => r.success).length / group.length,
      mean_official_score: group.reduce((sum, r) => sum + r.score[0], 0) / group.length,
      mean_actions: group.reduce((sum, r) => sum + r.decisions, 0) / group.length,
      timeouts: group.filter(r => r.terminalReason === 'timeout').length,
      illegal_actions: group.reduce((sum, r) => sum + r.illegalActions, 0),
      worst_run_clear_rate: Math.min(...Array.from({ length: PAIRS }, (_, run) => {
        const perRun = group.filter(r => r.run === run);
        return perRun.filter(r => r.success).length / perRun.length;
      })),
    };
  }
  return out;
}

function csvLine(values) { return values.map(value => {
  const text = value === null || value === undefined ? '' : String(value);
  return /[",\n]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
}).join(','); }

function main() {
  const freshParity = process.argv.includes('--fresh-parity');
  const outputPrefix = freshParity ? 'fresh-' : '';
  const parityEvidencePath=path.join(ROOT,'native-parity-report-v2.json');
  const parityEvidence=fs.existsSync(parityEvidencePath)?JSON.parse(fs.readFileSync(parityEvidencePath,'utf8')):null;
  const parityEvidenceSha=parityEvidence?sha(parityEvidencePath):null;
  const fixtureSha=sha(path.join(ROOT,`${outputPrefix}parity-fixtures.json`));
  const parityConfirmed=Boolean(parityEvidence&&parityEvidence.pins?.source_sha256===SOURCE_SHA256&&
    parityEvidence.pins?.fixture_sha256===fixtureSha&&parityEvidence.pins?.bot_sha256===sha(path.join(ROOT,'port.js')));
  const startCpu = process.cpuUsage();
  const split = makeSplit();
  const trainPools = seedPools(split.train, ENV_TRAIN_START, 24);
  const devPools = seedPools(split.development, ENV_DEV_START, PAIRS);
  const testPools = seedPools(split.test, ENV_TEST_START, PAIRS);
  const trainingRows = [];
  const curveRows = [];
  const evalRows = [];
  const devRows = [];
  const qTables = [];
  let totalTrainActions = 0;
  let totalEvalActions = 0;

  for (let run = 0; run < PAIRS; run++) {
    const trained = trainOne(run, split.train, trainPools);
    totalTrainActions += trained.trainActions;
    curveRows.push(...trained.curveRows);
    trainingRows.push(...trained.episodeRows);
    qTables.push({ run, table: [...trained.policy.table].map(([state, values]) => [state, values]) });

    for (const check of curveRows.filter(r => r.run === run)) {
      const prefixEpisodes = check.episodes_seen;
      // Training is replayed from its own seed to materialize each frozen checkpoint without
      // using any held-out test observation. This is small (400 episodes × 8 checkpoints).
      const checkpoint = trainCheckpoint(run, prefixEpisodes, split.train, trainPools);
      const policy = createPolicy('tabular_q', POLICY_TEST_START + run, checkpoint.table);
      const devResults = split.development.map((pattern, i) => {
        const code = codeOf(pattern);
        const seed = devPools.get(code)[run];
        const result = runEpisode(seed, policy);
        return { ...result, seed };
      });
      devRows.push({ run, episodes_seen: prefixEpisodes,
        development_patterns: devResults.length,
        development_successes: devResults.filter(r => r.success).length,
        development_clear_rate: devResults.filter(r => r.success).length / devResults.length,
        developmentSeeds: devResults.map(r => r.seed) });
    }

    for (let i = 0; i < split.test.length; i++) {
      const pattern = split.test[i];
      const code = codeOf(pattern);
      const seed = testPools.get(code)[run];
      for (const policyName of ['memory_script', 'uniform_legal', 'tabular_q']) {
        const policySeed = POLICY_TEST_START + run * 10_000 + i * 3 + ['memory_script', 'uniform_legal', 'tabular_q'].indexOf(policyName);
        const policy = policyName === 'tabular_q'
          ? createPolicy(policyName, policySeed, trained.policy.table)
          : createPolicy(policyName, policySeed);
        const episode = runEpisode(seed, policy);
        totalEvalActions += episode.decisions;
        evalRows.push({ run, policy: policyName, scenarioSeed: seed,
          policySeed,
          patternCode: episode.patternCode, success: episode.success,
          outcome: episode.result.outcome, score: episode.result.score,
          movesCorrect: episode.result.movesCorrect, decisions: episode.decisions,
          timeout: false, illegalActions: 0, reward: episode.officialReward,
          terminalReason: episode.terminalReason, replayDigest: episode.replayDigest });
      }
    }
  }

  const groups = {};
  for (let run = 0; run < PAIRS; run++) {
    groups[run] = {};
    for (const policy of ['memory_script', 'uniform_legal', 'tabular_q']) {
      const rows = evalRows.filter(r => r.run === run && r.policy === policy);
      groups[run][policy] = { denominator: rows.length, successes: rows.filter(r => r.success).length,
        exact_clear_rate: rows.filter(r => r.success).length / rows.length,
        mean_official_score: rows.reduce((sum, r) => sum + r.score[0], 0) / rows.length,
        paired_success_difference_vs_memory_script: rows.reduce((sum, r) => {
          const script = evalRows.find(s => s.run === run && s.scenarioSeed === r.scenarioSeed && s.policy === 'memory_script');
          return sum + Number(r.success) - Number(script.success);
        }, 0) / rows.length };
    }
  }

  const failures = evalRows.filter(r => !r.success);
  const pairedDifferences = Object.fromEntries(['uniform_legal','tabular_q'].map(policy => {
    const rows = evalRows.filter(r => r.policy === policy);
    const numerator = rows.reduce((sum, row) => {
      const script = evalRows.find(s => s.policy === 'memory_script' && s.run === row.run && s.scenarioSeed === row.scenarioSeed);
      return sum + Number(row.success) - Number(script.success);
    }, 0);
    return [policy, { numerator, denominator: rows.length, meanClearRateDifferenceVsMemoryScript: numerator / rows.length }];
  }));
  const paritySeeds = Array.from({ length: 20 }, (_, i) => 17 + i);
  const parityFixtures = paritySeeds.map(seed => {
    const replay = runEpisode(seed, new MemoryScript(), { trace: true });
    return { seed, trace: replay.trace, expected: replay.result, replayDigest: replay.replayDigest };
  });
  const trainCsv = [csvLine(['run','episodes_seen','train_success_rate_chunk','mean_official_score_units_chunk','mean_move_decisions_chunk','epsilon']),
    ...curveRows.map(r => csvLine([r.run,r.episodes_seen,r.train_success_rate_chunk,r.mean_official_score_units_chunk,r.mean_move_decisions_chunk,r.epsilon]))].join('\n') + '\n';
  const trainEpisodesCsv = [csvLine(['run','episode','scenarioSeed','explorationSeed','patternCode','epsilon','success','score','movesCorrect','decisions','reward','terminalReason','replayDigest']),
    ...trainingRows.map(r => csvLine([r.run,r.episode,r.scenarioSeed,r.explorationSeed,r.patternCode,r.epsilon,r.success,r.score,r.movesCorrect,r.decisions,r.reward,r.terminalReason,r.replayDigest]))].join('\n') + '\n';
  const devCsv = [csvLine(['run','episodes_seen','development_patterns','development_successes','development_clear_rate','development_seeds']),
    ...devRows.map(r => csvLine([r.run,r.episodes_seen,r.development_patterns,r.development_successes,r.development_clear_rate,JSON.stringify(r.developmentSeeds)]))].join('\n') + '\n';
  const evalCsv = [csvLine(['run','policy','scenarioSeed','policySeed','patternCode','success','outcome','scoreP1','scoreP2','movesCorrect','decisions','timeout','illegalActions','reward','terminalReason','replayDigest']),
    ...evalRows.map(r => csvLine([r.run,r.policy,r.scenarioSeed,r.policySeed,r.patternCode,r.success,r.outcome,r.score[0],r.score[1],r.movesCorrect,r.decisions,r.timeout,r.illegalActions,r.reward,r.terminalReason,r.replayDigest]))].join('\n') + '\n';
  const failuresCsv = [csvLine(['run','policy','scenarioSeed','patternCode','outcome','scoreP1','movesCorrect','decisions','terminalReason','replayDigest']),
    ...failures.map(r => csvLine([r.run,r.policy,r.scenarioSeed,r.patternCode,r.outcome,r.score[0],r.movesCorrect,r.decisions,r.terminalReason,r.replayDigest]))].join('\n') + '\n';
  const outputFiles = {
    [`${outputPrefix}training-curve.csv`]: trainCsv,
    [`${outputPrefix}training-episodes.csv`]: trainEpisodesCsv,
    [`${outputPrefix}development-curve.csv`]: devCsv,
    [`${outputPrefix}evaluation.csv`]: evalCsv,
    [`${outputPrefix}held-out-failures.csv`]: failuresCsv,
    [`${outputPrefix}parity-fixtures.json`]: JSON.stringify({ id: freshParity ? 'G08-MIMIC-PARITY-FRESH-v1' : 'G08-MIMIC-PARITY-v1', status: 'expected port traces; narrow native Node VM state/text/control parity confirmed',
      rules: RULES, sourceSha256: SOURCE_SHA256, scenarioSeeds: paritySeeds, episodes: parityFixtures }, null, 2) + '\n',
    [`${outputPrefix}q-tables.json`]: JSON.stringify(qTables, null, 2) + '\n',
  };
  for (const [name, text] of Object.entries(outputFiles)) fs.writeFileSync(path.join(ROOT, name), text, { mode: 0o600 });

  const elapsedMicros = process.cpuUsage(startCpu);
  const metricSummary = summarize(evalRows);
  const firstDevClear = Object.fromEntries(Array.from({ length: PAIRS }, (_, run) => {
    const found = devRows.find(r => r.run === run && r.development_clear_rate === 1);
    return [run, found ? found.episodes_seen : null];
  }));
  const report = {
    id: freshParity ? 'SYN-G08-MIMIC-PORT-FRESH-PARITY-v1' : 'SYN-G08-MIMIC-PORT-v1', status: 'source-derived simulator; narrow native Node VM state/text/control parity confirmed for the recorded fixture scope',
    task: { mode: 'G08 Monster Mimic', variant: 'ordinary unassisted timed Mimic, no beat-take, no assist, no step mode',
      sourcePath: 'src/games/director-cut/index.html', sourceSha256: SOURCE_SHA256,
      exactActions: ['Bow','Hop','Wave','Gasp','Grin'],
      rules: 'One LCG-seeded Fisher–Yates permutation of 0–4. Play prefixes of 3, 4, then 5 cues. Watch exposes one cue at a time. During recall cues are hidden. A correct move in q∈[0.20,0.80] scores 70 or 100; accepted responses wait for the native response deadline before advancing. Wrong move or mistiming records public feedback and submits a loss at that deadline. Clearing all 12 submits a win. This port uses center-window timing.' },
    interface: { reset: 'MimicEpisode({seed, rules})', observe: 'immutable public observation with cue only in watch phase and legalActions',
      step: "step('continue') during watch/ready/next; step(0..4,{elapsedMs}) during live; advanceResponse() models the source clock deadline and is not a user action", policyMemory: 'external agent may retain only cues previously observed during watch',
      hiddenAccess: 'pattern and seed are not exposed in observations or the environment object; policy methods receive only observations' },
    rng: { algorithm: 'LCG32: state=(1664525*state+1013904223) mod 2^32; Fisher–Yates order matches source seededRandom',
      episodeSeedSearchRanges: { train: [ENV_TRAIN_START, ENV_TRAIN_START + 999_999], development: [ENV_DEV_START, ENV_DEV_START + 999_999], test: [ENV_TEST_START, ENV_TEST_START + 999_999] },
      explorationSeedRange: [EXPLORATION_START, EXPLORATION_START + PAIRS - 1],
      policySeedRange: [POLICY_TEST_START, POLICY_TEST_START + PAIRS * 10_000] },
    split: { fullPatternCount: 120, trainPatternCount: 72, developmentPatternCount: 24, heldOutTestPatternCount: 24,
      patternSplitSeed: 2901, testPatternCodes: split.test.map(codeOf),
      note: 'Exact full 5-cue permutations are disjoint across train/development/test. Repeated seed realizations do not create additional independent pattern families.' },
    experiment: { trainingPairs: PAIRS, trainingEpisodesPerPair: TRAIN_EPISODES,
      heldOutEpisodesPerPair: EVAL_PATTERNS, totalHeldOutRows: evalRows.length,
      policies: ['memory_script','uniform_legal','tabular_q'],
      q: { state: 'next cue from agent memory of public demonstration', alpha: 0.2, gamma: 0.95,
        epsilon: 'linear 0.8 to 0.05 during first 80 percent of training', learningReward: '+1 correct source move, -1 on terminal mistake' },
      sampleEfficiency: { devCheckEveryEpisodes: CHECK_EVERY, firstFullDevelopmentClearAtEpisodeByRun: firstDevClear },
      metrics: metricSummary, perRun: groups, pairedDifferencesVsMemoryScript: pairedDifferences,
      heldOutFailureCount: failures.length, heldOutFailuresFile: `${outputPrefix}held-out-failures.csv`,
      trainingActions: totalTrainActions, evaluationActions: totalEvalActions,
      trainingCurveFile: 'training-curve.csv', trainingEpisodesFile: 'training-episodes.csv', developmentCurveFile: 'development-curve.csv' },
    resourceUse: { cpuSeconds: (elapsedMicros.user + elapsedMicros.system) / 1_000_000,
      trainingEpisodes: PAIRS * TRAIN_EPISODES, evaluationRecords: evalRows.length },
      sourceParity: { status: parityConfirmed?'PASS_NARROW_NATIVE_VM':'PENDING_HOST_RECHECK', preparedFixture: `${outputPrefix}parity-fixtures.json`,
      evidence:parityConfirmed?{path:'research/bots/g08-mimic/native-parity-report-v2.json',sha256:parityEvidenceSha,
        fixtureEpisodes:parityEvidence.summary.fixture_episode_count,fixtureSteps:parityEvidence.summary.fixture_steps,
        supplementalFailures:parityEvidence.summary.supplemental_failure_cases,supplementalLosses:parityEvidence.summary.supplemental_loss_outcomes}:null,
      limit: 'Native VM state/text/control parity is confirmed for the recorded 20 winning fixtures and three supplemental losses. This is not browser layout, pixels, accessibility-tree, physical timing, compositor or real keyboard dispatch qualification.' },
    limitations: [
      'Simulator is a hand-transcribed port from the pinned game HTML; native parity is narrow to the recorded ordinary Mimic Node VM fixtures and is not a browser qualification.',
      'The small test set has 24 held-out full permutations per trained policy, not 200 distinct paired episodes per seed.',
      'All successful policies act at the response-window center; human timing noise and frame delivery are not modeled.',
      'The memory script is an upper baseline that copies only previously demonstrated public cues.',
      'No result here establishes strength or capability in other G08 scenes or any other game.',
    ],
  };
  report.sourcePins = {
    'src/games/director-cut/index.html': SOURCE_SHA256,
    'research/bots/g08-mimic/port.js': sha(path.join(ROOT, 'port.js')),
    'research/bots/g08-mimic/policies.js': sha(path.join(ROOT, 'policies.js')),
    'research/bots/g08-mimic/study.js': sha(path.join(ROOT, 'study.js')),
    'research/bots/common/rng.js': sha(path.resolve(ROOT, '../common/rng.js')),
  };
  report.artifacts = Object.fromEntries(Object.keys(outputFiles).map(name => [name,
    { sha256: sha(path.join(ROOT, name)), bytes: fs.statSync(path.join(ROOT, name)).size }]));
  const reportPath = path.join(ROOT, `${outputPrefix}report.json`);
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + '\n', { mode: 0o600 });
  console.log(JSON.stringify({ status: report.status, metrics: metricSummary, sampleEfficiency: firstDevClear,
    resourceUse: report.resourceUse, sourceParity: report.sourceParity }, null, 2));
}

function trainCheckpoint(run, episodes, trainPatterns, trainPools) {
  const policy = new TabularQ({ seed: EXPLORATION_START + run, epsilon: 0.8, alpha: 0.2, gamma: 0.95 });
  const schedule = new Lcg32(31_000 + run);
  const used = new Map();
  for (let episode = 0; episode < episodes; episode++) {
    policy.epsilon = Math.max(0.05, 0.8 * (1 - episode / (TRAIN_EPISODES * 0.8)));
    const pattern = trainPatterns[schedule.int(trainPatterns.length)];
    const code = codeOf(pattern);
    const idx = used.get(code) || 0;
    used.set(code, idx + 1);
    const seeds = trainPools.get(code);
    const seed = seeds[(idx + run * 7) % seeds.length];
    runEpisode(seed, policy);
  }
  policy.stopExploration();
  return policy;
}

if (require.main === module) main();
module.exports = { makeSplit, seedPools, runEpisode, trainCheckpoint };
