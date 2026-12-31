'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const RULES = 'windowball@v1;world-circuit-r1';
const SOURCE_PATH = path.resolve(__dirname, '../../../dist/dev13/source/src/games/windowball/index.html');
const SOURCE_SHA256 = 'd72312e4d01eb7036b5cc37345e6846e701308f82c2dc0547cd57bb13a211124';

function loadNative() {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  const digest = crypto.createHash('sha256').update(source).digest('hex');
  if (digest !== SOURCE_SHA256) throw new Error(`Windowball source pin changed: ${digest}`);
  const start = source.indexOf('const wcRules=(()=>{');
  const end = source.indexOf('function syncCircuitView(){', start);
  if (start < 0 || end < 0) throw new Error('could not locate native pure Windowball functions');
  const nativeSource = source.slice(start, end);
  const nativeFactory = new Function(`${nativeSource}\nreturn wcRules;`);
  const rules = nativeFactory();
  return { WC_VENUES: rules.venues, wcInitial: rules.initial, wcStep: rules.step, digest, sourceText: source };
}

const NATIVE = loadNative();

function deepFreeze(value) {
  if (value && typeof value === 'object' && !Object.isFrozen(value)) {
    Object.freeze(value);
    for (const child of Object.values(value)) deepFreeze(child);
  }
  return value;
}
function clone(value) { return JSON.parse(JSON.stringify(value)); }
function legalControlMask(cpu, phase) {
  if (phase === 'ready') return deepFreeze({ actionTypes: ['start'] });
  if (phase !== 'play') return deepFreeze({ actionTypes: [] });
  return deepFreeze({ actionTypes: ['tick'],
    p0: [-1, 0, 1],
    p1: cpu ? [] : [-1, 0, 1],
    power0: [false, true],
    power1: cpu ? [] : [false, true],
    focus: [0, 1],
    cpu: [cpu],
  });
}

class WindowballEpisode {
  constructor({ seed = 108, route = 'standalone', venueId = undefined, cpu = true, rules = RULES } = {}) {
    if (rules !== RULES) throw new Error(`unsupported rules ${rules}`);
    if (!['standalone', 'side-rally'].includes(route)) throw new Error(`unsupported route ${route}`);
    if (typeof cpu !== 'boolean') throw new Error('cpu must be boolean');
    this.rules = rules;
    this.cpu = cpu;
    this.state = NATIVE.wcInitial(seed, route, venueId);
    this.state.phase = 'ready';
    this.started = false;
    this.finishCount = 0;
  }

  observe() {
    const state = clone(this.state);
    return deepFreeze({ modeId: 'G06', rulesVersion: this.rules, state,
      actionMask: legalControlMask(this.cpu, state.phase), terminal: state.phase === 'end',
      terminalResult: state.terminal ? clone(state.terminal) : null,
      tickHz: 60, decisionsPerGameTick: 1 });
  }

  step(action) {
    const before = this.observe();
    if (before.terminal) return deepFreeze({ accepted: false, reason: 'episode_terminal',
      observation: before, reward: 0, rewardComponents: { scoreDelta: [0, 0] }, terminal: true, events: [] });
    if (this.state.phase === 'ready') {
      if (action !== 'start') return this._reject(before, 'start_required');
      this.state.phase = 'play';
      this.started = true;
      return deepFreeze({ accepted: true, observation: this.observe(), reward: 0,
        rewardComponents: { scoreDelta: [0, 0] }, terminal: false,
        events: [{ type: 'match_started', tick: this.state.tick }] });
    }
    if (this.state.phase !== 'play') return this._reject(before, 'phase_not_playing');
    if (!action || typeof action !== 'object' || Array.isArray(action)) return this._reject(before, 'action_object_required');
    if (![-1, 0, 1].includes(action.p0 ?? 0)) return this._reject(before, 'invalid_p0');
    if (!this.cpu && ![-1, 0, 1].includes(action.p1 ?? 0)) return this._reject(before, 'invalid_p1');
    if (this.cpu && action.p1 !== undefined && action.p1 !== 0) return this._reject(before, 'p1_controlled_by_cpu');
    if (action.focus !== undefined && ![0, 1].includes(action.focus)) return this._reject(before, 'invalid_focus');
    for (const field of ['power0', 'power1']) if (action[field] !== undefined && typeof action[field] !== 'boolean')
      return this._reject(before, `invalid_${field}`);
    if (this.cpu && action.power1) return this._reject(before, 'power1_controlled_by_cpu');
    if (action.runId !== undefined && (typeof action.runId !== 'string' || action.runId.length > 32))
      return this._reject(before, 'invalid_run_id');

    const input = { p0: action.p0 ?? 0, p1: action.p1 ?? 0,
      cpu: this.cpu, power0: action.power0 ?? false, power1: action.power1 ?? false,
      focus: action.focus ?? this.state.focus };
    if (action.runId !== undefined) input.runId = action.runId;
    const previousScore = this.state.score.slice();
    const next = NATIVE.wcStep(this.state, input);
    this.state = next;
    if (before.state.phase === 'play' && next.phase === 'end') this.finishCount++;
    const scoreDelta = [next.score[0] - previousScore[0], next.score[1] - previousScore[1]];
    const events = clone(next.events);
    return deepFreeze({ accepted: true, observation: this.observe(),
      reward: scoreDelta[0] - scoreDelta[1],
      rewardComponents: { scoreDelta, scoreForP0: scoreDelta[0], scoreForP1: scoreDelta[1] },
      terminal: next.phase === 'end', events, replayDigest: this.replayDigest() });
  }

  _reject(observation, reason) {
    return deepFreeze({ accepted: false, reason, observation,
      reward: 0, rewardComponents: { scoreDelta: [0, 0] },
      terminal: observation.terminal, events: [] });
  }

  replayDigest() {
    return crypto.createHash('sha256').update(JSON.stringify({ rules: this.rules,
      state: this.state })).digest('hex');
  }
}

module.exports = { RULES, SOURCE_PATH, SOURCE_SHA256, NATIVE, WindowballEpisode, legalControlMask };
