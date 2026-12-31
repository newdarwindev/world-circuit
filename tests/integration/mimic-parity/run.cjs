'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const port = require(path.resolve(__dirname, '../../../research/bots/g08-mimic/port.js'));

const ROOT = path.resolve(__dirname, '../../..');
const HTML = path.join(ROOT, 'dist/dev20/source/src/games/director-cut/index.html');
const SOURCE_SHA256 = '5c4c8be34487f8ce3916c538bfe530dadcfa6f7ae5bd1d5fd8cea19894fe85c5';
const sourceText = fs.readFileSync(HTML, 'utf8');
assert.equal(crypto.createHash('sha256').update(sourceText).digest('hex'), SOURCE_SHA256);
const script = sourceText.split('<script>').at(-1).split('</script>')[0];
const ACTIONS = ['Bow', 'Hop', 'Wave', 'Gasp', 'Grin'];
const SCALES = [1, 0.76, 1.2, 0.8, 1];

function native(seed) {
  let now = 0;
  let raf = null;
  class Element {
    constructor(id = '') {
      this.id = id; this.textContent = ''; this.innerHTML = ''; this.hidden = false;
      this.disabled = false; this.value = id === 'speed' ? '1600' : id === 'count' ? '1' : id === 'scene' ? '0' : '';
      this.checked = false; this.style = {}; this.dataset = {}; this.attributes = {};
      this.classList = { add() {}, remove() {}, toggle() {} };
      this.children = new Map();
    }
    setAttribute(k, v) { this.attributes[k] = String(v); }
    getAttribute(k) { return this.attributes[k] ?? null; }
    focus() {}
    animate() { return { cancel() {} }; }
    querySelector(selector) {
      const key = selector.replace(/^#/, '');
      if (!this.children.has(key)) this.children.set(key, new Element(key));
      return this.children.get(key);
    }
  }
  const map = new Map();
  const $ = id => { if (!map.has(id)) map.set(id, new Element(id)); return map.get(id); };
  const pads = Array.from({ length: 6 }, (_, i) => new Element('pad' + i));
  const bridge = { begins: 0, finishes: [], abandons: 0, begin() { this.begins++; }, finish(r) { this.finishes.push(r); }, abandon() { this.abandons++; } };
  const document = { hidden: false, body: { classList: { toggle() {} } }, getElementById: $, querySelectorAll() { return pads; }, addEventListener() {} };
  const sandbox = { URLSearchParams, Uint32Array, document, window: { WCBridge: bridge, location: { search: '?seed=' + seed } },
    performance: { now: () => now }, requestAnimationFrame(f) { raf = f; }, matchMedia() { return { matches: false }; }, console };
  vm.runInNewContext(script, sandbox, { timeout: 1000 });
  return {
    $, pads, bridge,
    start() { $('mimic').onclick(); $('go').onclick(); },
    continue() { $('go').onclick(); },
    act(i) { pads[i].onclick(); },
    tick(ms) { now += ms; assert.ok(raf, 'native RAF callback missing'); const f = raf; raf = null; f(now); },
    view() { return { phaseText: $('phase').textContent, cue: $('cue').textContent, hint: $('hint').textContent,
      scoreText: $('score').textContent, notes: $('notes').textContent, beatMarkup: $('beats').innerHTML,
      padEnabled: pads.slice(0, 5).map(p => !p.disabled) }; },
  };
}

function q(value) { return Math.round(value * 1e8) / 1e8; }
function scenario(seed) {
  if (seed % 6 === 0) return { kind: 'wrong-action', at: seed % 12, timing: .5 };
  if (seed % 6 === 1) return { kind: 'early', at: seed % 12, timing: .19 };
  if (seed % 6 === 2) return { kind: 'late', at: seed % 12, timing: .81 };
  if (seed % 6 === 3) return { kind: 'edge-green', at: seed % 12, timing: .2 };
  if (seed % 6 === 4) return { kind: 'edge-spot', at: seed % 12, timing: .38 };
  return { kind: 'center', at: -1, timing: .5 };
}

function runCase(seed) {
  const episode = new port.MimicEpisode({ seed });
  const game = native(seed);
  game.start();
  const scenarioSpec = scenario(seed);
  const trace = { seed, scenario: scenarioSpec, nativeWatch: [], portWatch: [], phases: [], actions: [], nativeResult: null, portResult: null };
  let nativeRound = 0;
  let nativeCueIndex = 0;
  let actionCount = 0;
  for (let round = 0; round < 3 && !episode.observe().terminal; round++) {
    const length = round + 3;
    assert.equal(episode.observe().phase, 'watch');
    for (let i = 0; i < length; i++) {
      const po = episode.observe();
      const nv = game.view();
      const nativeCue = nv.cue.match(/Ollo · (.+)$/)?.[1]?.toLowerCase() ?? null;
      trace.nativeWatch.push({ round: round + 1, index: i, cue: nativeCue, phase: nv.phaseText });
      trace.portWatch.push({ round: po.round, index: po.cueIndex, cue: po.cue === null ? null : ACTIONS[po.cue].toLowerCase(), phase: po.phase });
      trace.phases.push({ boundary: 'watch-cue', native: nv.phaseText, port: po.phase, nativeHint: nv.hint, portCue: po.cue });
      assert.equal(nativeCue, ACTIONS[po.cue].toLowerCase(), `seed ${seed} watch cue mismatch at ${round}:${i}`);
      assert.equal(po.round, round + 1);
      assert.equal(po.cueIndex, i);
      const duration = 1600 * SCALES[i % SCALES.length];
      game.tick(duration);
      const r = episode.step('continue');
      assert.equal(r.accepted, true);
      nativeCueIndex++;
    }
    assert.match(game.view().phaseText, /Round/);
    assert.equal(episode.observe().phase, 'ready');
    assert.equal(game.view().cue, 'Your turn!');
    game.tick(1550);
    assert.match(game.view().hint, /^Cue 1 \/ /);
    assert.equal(episode.step('continue').observation.phase, 'live');
    for (let i = 0; i < length; i++) {
      const index = actionCount;
      const po = episode.observe();
      const nv = game.view();
      const expectedVisible = po.cue === null ? `Move ${i + 1} ?` : `Move ${i + 1} · ${ACTIONS[po.cue]}`;
      trace.phases.push({ boundary: 'live-cue', native: nv.phaseText, port: po.phase, nativeCue: nv.cue, portCue: po.cue,
        nativeLegalPads: nv.padEnabled, portLegalActions: po.legalActions });
      assert.equal(po.cue, null, 'port must hide cues during recall');
      assert.equal(nv.cue, expectedVisible, `seed ${seed} native recall cue visibility mismatch`);
      assert.deepEqual(po.legalActions, [0, 1, 2, 3, 4]);
      assert.deepEqual(nv.padEnabled, [true, true, true, true, true]);
      const visibleWatched = trace.nativeWatch.find(x => x.round === round + 1 && x.index === i).cue;
      const correctAction = ACTIONS.map(x => x.toLowerCase()).indexOf(visibleWatched);
      const plan = scenarioSpec.at === index ? scenarioSpec : { timing: .5, kind: 'center' };
      const target = plan.kind === 'wrong-action' ? (correctAction + 1) % 5 : correctAction;
      const duration = 1600 * SCALES[i % SCALES.length];
      const elapsed = duration * plan.timing;
      assert.equal(po.responseDurationMs, duration, `seed ${seed} response duration mismatch`);
      game.tick(elapsed);
      game.act(target);
      const nativeAfterAction = game.view();
      const portResult = episode.step(target, { elapsedMs: elapsed });
      actionCount++;
      trace.actions.push({ round: round + 1, index: i, target: ACTIONS[target].toLowerCase(), timingFraction: plan.timing,
        nativeScoreText: nativeAfterAction.scoreText, nativePhase: nativeAfterAction.phaseText,
        nativeCue: nativeAfterAction.cue, nativeNotes: nativeAfterAction.notes,
        portAccepted: portResult.accepted, portReward: portResult.reward, portScore: portResult.observation.score,
        portPhase: portResult.observation.phase, event: portResult.events[0] || null });
      const within = plan.timing >= .2 && plan.timing <= .8;
      const correct = target === correctAction && within;
      const sourceDelta = correct ? (Math.abs(.5 - plan.timing) <= .12 ? 100 : 70) : 0;
      assert.equal(portResult.accepted, true);
      if (!correct) {
        game.tick(duration - elapsed);
        assert.equal(portResult.observation.phase, 'miss');
        assert.equal(portResult.reward, 0);
        assert.equal(game.bridge.finishes.at(-1)?.outcome, 'loss');
        trace.nativeResult = { finish: game.bridge.finishes.at(-1), visiblePhase: nativeAfterAction.phaseText,
          nextVisiblePhase: game.view().phaseText, nextCue: game.view().cue, nextNotes: game.view().notes,
          scoreText: game.view().scoreText };
        trace.portResult = episode.result();
        assert.equal(trace.nativeResult.finish?.score[0], trace.portResult?.score[0], `seed ${seed} terminal score mismatch`);
        break;
      }
      assert.equal(portResult.reward, sourceDelta / 100, `seed ${seed} reward mismatch`);
      if (i + 1 < length) assert.equal(portResult.observation.roundPoints, sourceDelta + po.roundPoints);
      else {
        assert.equal(portResult.observation.roundPoints, 0);
        assert.equal(portResult.observation.scoreBanked, po.scoreBanked + po.roundPoints + sourceDelta);
      }
      game.tick(duration - elapsed);
      if (i + 1 < length) {
        assert.equal(portResult.observation.phase, 'live');
      } else if (round < 2) {
        assert.equal(portResult.observation.phase, 'next');
        assert.equal(episode.step('continue').observation.phase, 'watch');
        game.continue();
      } else {
        assert.equal(portResult.observation.phase, 'done');
        assert.equal(portResult.terminal, true);
        trace.nativeResult = { finish: game.bridge.finishes.at(-1), visiblePhase: game.view().phaseText, scoreText: game.view().scoreText };
        trace.portResult = episode.result();
        assert.equal(game.bridge.finishes.at(-1)?.outcome, 'win');
        assert.equal(game.bridge.finishes.at(-1)?.score[0], portResult.observation.score);
      }
    }
  }
  return trace;
}

const cases = [];
for (let seed = 0; seed < 24; seed++) cases.push(runCase(seed + 1));
const failures = cases.filter(c => c.portResult?.outcome === 'loss');
const report = { schema: 'wc-g08-mimic-parity-v1', source: path.relative(ROOT, HTML), source_sha256: SOURCE_SHA256,
  bot: 'research/bots/g08-mimic/port.js', bot_source_sha256: crypto.createHash('sha256').update(fs.readFileSync(path.join(ROOT, 'research/bots/g08-mimic/port.js'))).digest('hex'),
  method: 'Node VM executes the exact native inline game script with a deterministic stub clock, DOM, and WCBridge; bot simulator is called as exported. Seed query controls native source PRNG.',
  cases, summary: { count: cases.length, scenarios: cases.reduce((m, c) => (m[c.scenario.kind] = (m[c.scenario.kind] || 0) + 1, m), {}),
    watch_cues_compared: cases.reduce((n, c) => n + c.nativeWatch.length, 0), actions_compared: cases.reduce((n, c) => n + c.actions.length, 0),
    successful_full_games: cases.filter(c => c.portResult?.outcome === 'win').length,
    immediate_terminal_failures: failures.length,
    failure_action_window_mismatches: failures.filter(c => c.actions.at(-1)?.portPhase === 'miss' && c.actions.at(-1)?.nativeCue?.endsWith('?')).length,
    native_wrong_move_reveals_expected_action: failures.filter(c => c.scenario.kind === 'wrong-action' && /^Wanted /.test(c.actions.at(-1)?.nativeNotes || '')).length,
    qualified: 'Cue order and action/reward/terminal score matched for these scripted cases. Failure transition timing and native UI action affordances remain semantic mismatches documented in NOTES.md.' } };
const out = path.join(__dirname, 'report.json');
fs.writeFileSync(out, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report.summary));
