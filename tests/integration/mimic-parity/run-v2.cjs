'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const port = require(path.resolve(__dirname, '../../../research/bots/g08-mimic/port.js'));

const ROOT = path.resolve(__dirname, '../../..');
// The published report names the original dev22 file. Use its SHA-identical portable source.
const HTML = path.join(ROOT, 'src/games/director-cut/index.html');
const FIXTURE_PATH = path.join(ROOT, 'research/bots/g08-mimic/fresh-parity-fixtures.json');
const BOT_PATH = path.join(ROOT, 'research/bots/g08-mimic/port.js');
const SOURCE_SHA256 = '5c4c8be34487f8ce3916c538bfe530dadcfa6f7ae5bd1d5fd8cea19894fe85c5';
const ACTIONS = ['Bow', 'Hop', 'Wave', 'Gasp', 'Grin'];
const SCALES = [1, .76, 1.2, .8, 1];
const sourceText = fs.readFileSync(HTML, 'utf8');
assert.equal(crypto.createHash('sha256').update(sourceText).digest('hex'), SOURCE_SHA256);
const fixture = JSON.parse(fs.readFileSync(FIXTURE_PATH, 'utf8'));
assert.equal(fixture.sourceSha256, SOURCE_SHA256);
assert.equal(fixture.rules, port.RULES);
const inlineScript = sourceText.split('<script>').at(-1).split('</script>')[0];

function native(seed) {
  let now = 0, raf = null;
  class Element {
    constructor(id = '') {
      this.id = id; this.textContent = ''; this.innerHTML = ''; this.hidden = false; this.disabled = false;
      this.value = id === 'speed' ? '1600' : id === 'count' ? '1' : id === 'scene' ? '0' : '';
      this.checked = false; this.style = {}; this.dataset = {}; this.attributes = {}; this.children = new Map();
      this.classList = { add() {}, remove() {}, toggle() {} };
    }
    setAttribute(k, v) { this.attributes[k] = String(v); }
    getAttribute(k) { return this.attributes[k] ?? null; }
    focus() {}
    animate() { return { cancel() {} }; }
    querySelector(s) { const k = s.replace(/^#/, ''); if (!this.children.has(k)) this.children.set(k, new Element(k)); return this.children.get(k); }
  }
  const map = new Map(), $ = id => { if (!map.has(id)) map.set(id, new Element(id)); return map.get(id); };
  const pads = Array.from({ length: 6 }, (_, i) => new Element('pad' + i));
  const bridge = { begins: 0, finishes: [], abandons: 0, begin() { this.begins++; }, finish(r) { this.finishes.push(r); }, abandon() { this.abandons++; } };
  const document = { hidden: false, body: { classList: { toggle() {} } }, getElementById: $, querySelectorAll() { return pads; }, addEventListener() {} };
  const sandbox = { URLSearchParams, Uint32Array, document, window: { WCBridge: bridge, location: { search: '?seed=' + seed } },
    performance: { now: () => now }, requestAnimationFrame(f) { raf = f; }, matchMedia() { return { matches: false }; }, console };
  vm.runInNewContext(inlineScript, sandbox, { timeout: 1000 });
  return { $, pads, bridge,
    start() { $('mimic').onclick(); $('go').onclick(); },
    next() { $('go').onclick(); },
    act(i) { pads[i].onclick(); },
    tick(ms) { now += ms; assert.ok(raf, 'native RAF callback missing'); const f = raf; raf = null; f(now); },
    view() { return { cue: $('cue').textContent, notes: $('notes').textContent, score: $('score').textContent,
      hint: $('hint').textContent, phaseText: $('phase').textContent, padEnabled: pads.slice(0, 5).map(p => !p.disabled) }; },
  };
}

function eq(actual, expected, message) {
  assert.deepEqual(JSON.parse(JSON.stringify(actual)), JSON.parse(JSON.stringify(expected)), message);
}

function verifyNative(game, observation, context) {
  const view = game.view();
  if (observation.phase === 'watch') {
    assert.equal(view.cue, 'Ollo · ' + ACTIONS[observation.cue]);
    assert.match(view.hint, /^Watch /);
  } else if (observation.phase === 'ready') {
    assert.equal(view.cue, 'Your turn!');
    assert.equal(view.hint, 'Stand by');
  } else if (observation.phase === 'live') {
    assert.equal(view.cue, 'Move ' + (observation.cueIndex + 1) + ' ?');
    assert.equal(Boolean(observation.responseRecorded), !view.padEnabled.some(Boolean));
    if (observation.responseRecorded) assert.equal(view.notes, observation.feedback);
  } else if (observation.phase === 'next') {
    assert.equal(view.cue, 'Pattern matched!');
  } else if (observation.phase === 'done') {
    assert.equal(view.cue, 'Three clear!');
    assert.equal(view.score, observation.score + ' pts');
  } else if (observation.phase === 'miss') {
    assert.equal(view.cue, 'New arena!');
    assert.equal(view.notes, context.feedback);
  }
  return view;
}

function compareFixtureEpisode(spec) {
  const episode = new port.MimicEpisode({ seed: spec.seed, rules: fixture.rules });
  const game = native(spec.seed);
  game.start();
  let uiChecks = 0, clockTransitions = 0, responseActions = 0;
  for (let i = 0; i < spec.trace.length; i++) {
    const row = spec.trace[i];
    eq(episode.observe(), row.before, `fixture ${spec.seed} step ${i} before observation`);
    verifyNative(game, row.before, row);
    let result;
    if (row.action === 'clock_advance_to_response_deadline') {
      const observation = episode.observe();
      const duration = observation.responseDurationMs;
      assert.equal(observation.phase, 'live');
      assert.equal(observation.responseRecorded, true);
      const elapsed = observation.responseElapsedMs;
      assert.ok(elapsed >= 0 && elapsed <= duration);
      game.tick(duration - elapsed);
      result = episode.advanceResponse();
      clockTransitions++;
    } else if (row.action === 'continue') {
      if (row.before.phase === 'watch') {
        const duration = 1600 * SCALES[row.before.cueIndex % SCALES.length];
        game.tick(duration);
      } else if (row.before.phase === 'ready') {
        game.tick(1550);
      } else if (row.before.phase === 'next') {
        game.next();
      } else throw new Error('unexpected continue in ' + row.before.phase);
      result = episode.step('continue');
    } else if (Number.isInteger(row.action)) {
      const elapsed = row.elapsedMs;
      game.tick(elapsed);
      game.act(row.action);
      result = episode.step(row.action, { elapsedMs: elapsed });
      responseActions++;
    } else throw new Error('unsupported fixture action: ' + row.action);
    assert.equal(result.accepted, row.accepted, `fixture ${spec.seed} step ${i} accepted`);
    assert.equal(result.reward, row.reward, `fixture ${spec.seed} step ${i} reward`);
    eq(result.rewardComponents, row.rewardComponents, `fixture ${spec.seed} step ${i} reward components`);
    eq(result.observation, row.after, `fixture ${spec.seed} step ${i} after observation`);
    eq(result.events, row.events, `fixture ${spec.seed} step ${i} events`);
    verifyNative(game, row.after, row);
    if (row.before.phase === 'live' && row.action !== 'clock_advance_to_response_deadline' && Number.isInteger(row.action)) {
      assert.equal(game.view().notes, row.after.feedback);
      assert.equal(game.view().score, row.after.roundPoints + ' pts');
    }
    if (row.action === 'clock_advance_to_response_deadline') {
      assert.ok(game.view().cue === 'Move ' + (row.after.cueIndex + 1) + ' ?' || ['Pattern matched!', 'Three clear!'].includes(game.view().cue));
    }
    uiChecks++;
  }
  eq(episode.result(), spec.expected, `fixture ${spec.seed} final result`);
  eq(game.bridge.finishes.at(-1), { outcome: spec.expected.outcome, score: spec.expected.score, assisted: spec.expected.assisted }, `fixture ${spec.seed} WCBridge finish`);
  assert.equal(episode.replayDigest(), spec.replayDigest, `fixture ${spec.seed} replay digest`);
  return { seed: spec.seed, trace_steps: spec.trace.length, ui_checks: uiChecks,
    cue_observations: spec.trace.filter(t => t.before.phase === 'watch').length,
    response_actions: responseActions, response_deadlines: clockTransitions,
    outcome: episode.result().outcome, score: episode.result().score[0], replay_digest_matches: true };
}

function runFailure(seed, kind) {
  const episode = new port.MimicEpisode({ seed, rules: fixture.rules });
  const game = native(seed);
  game.start();
  const pattern = port.patternForSeed(seed).slice(0, 3);
  for (let i = 0; i < 3; i++) {
    game.tick(1600 * SCALES[i]);
    const step = episode.step('continue');
    verifyNative(game, step.observation, {});
  }
  game.tick(1550);
  eq(episode.step('continue').observation, { ...episode.observe(), phase: 'live' }, 'ready to live');
  verifyNative(game, episode.observe(), {});
  const duration = 1600;
  let action = pattern[0], elapsed = 800;
  if (kind === 'wrong-action') action = (action + 1) % 5;
  if (kind === 'too-late') elapsed = duration * .81;
  if (kind === 'timeout') elapsed = null;
  let nativeFeedback = null, responseEvent = null;
  if (kind !== 'timeout') {
    game.tick(elapsed);
    game.act(action);
    const acted = episode.step(action, { elapsedMs: elapsed });
    responseEvent = acted.events[0] || null;
    assert.equal(acted.observation.phase, 'live');
    assert.equal(acted.observation.responseRecorded, true);
    assert.equal(acted.observation.terminal, false);
    const nativeView = game.view();
    assert.equal(nativeView.notes, acted.observation.feedback);
    nativeFeedback = nativeView.notes;
    assert.ok(!nativeView.padEnabled.some(Boolean));
    assert.equal(nativeView.cue, 'Move 1 ?');
    game.tick(duration - elapsed);
  } else game.tick(duration);
  const advanced = episode.advanceResponse();
  assert.equal(advanced.observation.phase, 'miss');
  assert.equal(advanced.terminal, true);
  const nativeView = game.view();
  assert.equal(nativeView.cue, 'New arena!');
  const nativeFinish = game.bridge.finishes.at(-1);
  const portResult = episode.result();
  assert.equal(nativeFinish.outcome, portResult.outcome);
  assert.equal(nativeFinish.score[0], portResult.score[0]);
  if (kind === 'wrong-action') {
    assert.match(responseEvent.feedback, /^Wanted /);
    assert.equal(responseEvent.expected, pattern[0]);
  }
  return { seed, kind, native_feedback_during_response: nativeFeedback, port_feedback: responseEvent?.feedback || advanced.events[0].feedback,
    native_miss_phase_notes: nativeView.notes,
    response_was_nonterminal_until_deadline: true, terminal_after_deadline: advanced.terminal,
    outcome: portResult.outcome, score: portResult.score[0], bridge_finish: nativeFinish };
}

const pinned = {
  source_sha256: crypto.createHash('sha256').update(sourceText).digest('hex'),
  fixture_sha256: crypto.createHash('sha256').update(fs.readFileSync(FIXTURE_PATH)).digest('hex'),
  bot_sha256: crypto.createHash('sha256').update(fs.readFileSync(BOT_PATH)).digest('hex'),
};
const fixtureCases = fixture.episodes.map(compareFixtureEpisode);
const supplementalFailures = [
  runFailure(17, 'wrong-action'),
  runFailure(18, 'too-late'),
  runFailure(19, 'timeout'),
];
const report = { schema: 'wc-g08-mimic-parity-v2', source: 'dist/dev22/source/src/games/director-cut/index.html',
  rules: fixture.rules, pins: pinned, fixture_id: fixture.id, fixture_status: fixture.status,
  fixture_cases: fixtureCases, supplemental_failures: supplementalFailures,
  summary: { fixture_episode_count: fixtureCases.length,
    fixture_steps: fixtureCases.reduce((n, c) => n + c.trace_steps, 0),
    fixture_visible_watch_cues: fixtureCases.reduce((n, c) => n + c.cue_observations, 0),
    fixture_response_actions: fixtureCases.reduce((n, c) => n + c.response_actions, 0),
    fixture_response_deadlines: fixtureCases.reduce((n, c) => n + c.response_deadlines, 0),
    fixture_terminal_wins: fixtureCases.filter(c => c.outcome === 'win').length,
    supplemental_failure_cases: supplementalFailures.length,
    supplemental_loss_outcomes: supplementalFailures.filter(c => c.outcome === 'loss').length,
  }, limitations: [
    'Native execution is the exact pinned inline game script in a Node VM with a stub DOM/RAF clock/WCBridge, not a browser or pixel/accessibility-tree test.',
    'Fixture continue actions abstract source clock transitions during watch/ready; next-pattern continue is modeled by the visible Go control.',
    'No physical timing, compositor presentation, or real keyboard dispatch is measured.'
  ] };
const reportFile = path.join(__dirname, 'report-v2.json');
const payload = JSON.stringify(report, null, 2) + '\n';
if (process.argv.includes('--check')) assert.equal(payload, fs.readFileSync(reportFile, 'utf8'));
else fs.writeFileSync(reportFile, payload);
console.log(JSON.stringify(report.summary));
