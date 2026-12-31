'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { SOURCE_SHA256, NATIVE, WindowballEpisode } = require('./port');

function inputAt(seed, tick) {
  let x = (seed + Math.imul(tick + 1, 0x9e3779b1)) >>> 0;
  x ^= x >>> 16; x = Math.imul(x, 0x7feb352d) >>> 0; x ^= x >>> 15;
  return { p0: [-1, 0, 1][x % 3], p1: [-1, 0, 1][(x >>> 4) % 3], cpu: false,
    power0: x % 37 === 0, power1: x % 41 === 0, focus: (x >>> 8) % 2 };
}
function digest(value) { return crypto.createHash('sha256').update(JSON.stringify(value)).digest('hex'); }

const traces = [];
for (let run = 0; run < 20; run++) {
  const seed = 108 + run, route = run % 2 ? 'standalone' : 'side-rally';
  const episode = new WindowballEpisode({ seed, route, cpu: false });
  episode.step('start');
  const states = [digest(episode.observe().state)], actions = [];
  for (let tick = 0; tick < 300; tick++) {
    const action = inputAt(seed, tick);
    actions.push(action);
    const result = episode.step(action);
    states.push(digest(result.observation.state));
    if (result.terminal) break;
  }
  traces.push({ traceId: `g06-trace-${String(run + 1).padStart(2, '0')}`, seed,
    route, cpu: false, actions, stateSha256ByTick: states,
    terminal: episode.observe().terminalResult, replaySha256: episode.replayDigest() });
}
const fixturePath = path.join(__dirname, 'parity-fixtures.json');
fs.writeFileSync(fixturePath, JSON.stringify({
  id: 'SYN-G06-NATIVE-TRACE-v1', status: 'prepared for independent QA replay',
  sourceSha256: SOURCE_SHA256, tickHz: 60, traces,
}, null, 2) + '\n', { mode: 0o600 });
const hash = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const sourceRelative = path.relative(path.resolve(__dirname, '../../..'), require('./port').SOURCE_PATH);
const report = {
  id: 'SYN-G06-WINDOWBALL-PORT-v1', status: 'native pure-function wrapper; independent QA replay pending',
  mode: { modeId: 'G06', sourcePath: sourceRelative, sourceSha256: SOURCE_SHA256,
    rules: 'windowball@v1;world-circuit-r1', tickHz: 60,
    note: 'Uses source wcRules.initial and wcRules.step directly. No browser, event loop, bridge lifecycle, or game app integration.' },
  interface: { reset: 'WindowballEpisode({seed,route,venueId,cpu,rules})', step: 'step("start") then step({p0,p1,cpu,power0,power1,focus,runId?})',
    observe: 'frozen public native state plus phase action mask', reward: 'score delta for seat 0 minus score delta for seat 1' },
  validation: { fixedTraces: traces.length, tracedTicks: traces.reduce((n, t) => n + t.actions.length, 0),
    exportedStateHashes: traces.reduce((n, t) => n + t.stateSha256ByTick.length, 0),
    tests: ['20 adapter-to-native traces compare every tick', '20 exported state-hash fixtures replay',
      'idle standalone native CPU reaches one timeout result at tick 7,200'] },
  policyComparison: { status: 'NOT RUN', reason: 'This pass establishes a deterministic observation/action port and replay fixture; no G06 policy or learned baseline is claimed.' },
  sourceParity: { status: 'PENDING', fixture: 'parity-fixtures.json',
    limit: 'Fixture states are generated from the extracted native reducer. Parent QA must compare these action/state hashes against the independent QA path.' },
  limitations: ['Tests compare the wrapper to the same extracted pure reducer, not an independent browser run.',
    'The route is the reducer route field; bridge begin/finish ownership and pending host runId wiring are not simulated.',
    'A deterministic CPU paddle is an authored native opponent, not an RL opponent.',
    'No claim is made about general 60 Hz timing, visual rendering, other games, or full-circuit policy quality.'],
  sourcePins: { [sourceRelative]: SOURCE_SHA256,
    'research/bots/g06-windowball/port.js': hash(path.join(__dirname, 'port.js')),
    'research/bots/g06-windowball/port.test.js': hash(path.join(__dirname, 'port.test.js')),
    'research/bots/g06-windowball/make-fixtures.js': hash(__filename) },
  artifacts: { 'parity-fixtures.json': { sha256: hash(fixturePath), bytes: fs.statSync(fixturePath).size } },
};
fs.writeFileSync(path.join(__dirname, 'report.json'), JSON.stringify(report, null, 2) + '\n', { mode: 0o600 });
console.log(JSON.stringify({ traces: traces.length, transitions: traces.reduce((n, t) => n + t.actions.length, 0) }));
