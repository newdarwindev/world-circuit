'use strict';

const { Lcg32 } = require('../common/rng');

function cueFromVisibleStatus(obs) {
  const match = /Next lamp ([1-3]|complete)/.exec(obs.state.visibleStatus);
  if (!match) throw new Error(`Last Light status cue missing: ${obs.state.visibleStatus}`);
  return match[1] === 'complete' ? null : Number(match[1]);
}

class VisibleCueScript {
  act(obs) {
    const cue = cueFromVisibleStatus(obs);
    return cue === null ? 'wait' : String(cue);
  }
}

class UniformLegal {
  constructor(seed) { this.rng = new Lcg32(seed); }
  act(obs) {
    const legal = obs.actionMask.filter(action => /^[1-3]$/.test(action));
    return legal[this.rng.int(legal.length)];
  }
}

class TabularQ {
  constructor({ seed, epsilon = 0, alpha = 0.2, gamma = 0.9 } = {}) {
    this.rng = new Lcg32(seed);
    this.epsilon = epsilon;
    this.alpha = alpha;
    this.gamma = gamma;
    this.table = new Map();
    this.explore = epsilon > 0;
  }
  state(obs) { return cueFromVisibleStatus(obs); }
  row(state) {
    if (!this.table.has(state)) this.table.set(state, [0, 0, 0]);
    return this.table.get(state);
  }
  act(obs) {
    const state = this.state(obs);
    if (state === null) return 'wait';
    const legal = obs.actionMask.filter(action => /^[1-3]$/.test(action)).map(Number);
    const row = this.row(state);
    let action;
    if (this.explore && this.rng.random() < this.epsilon) action = legal[this.rng.int(legal.length)];
    else action = legal.reduce((best, candidate) => row[candidate - 1] > row[best - 1] ? candidate : best, legal[0]);
    return String(action);
  }
  learn(before, action, result, after) {
    const state = this.state(before), row = this.row(state), index = Number(action) - 1;
    const scoreDelta = result.rewardComponents.scoreDelta;
    const shaped = scoreDelta > 0 ? 1 : scoreDelta < 0 ? -1 : 0;
    const nextState = after.terminal ? null : this.state(after);
    const future = nextState === null ? 0 : Math.max(...this.row(nextState));
    row[index] += this.alpha * (shaped + this.gamma * future - row[index]);
    return shaped;
  }
  stopExploration() { this.explore = false; this.epsilon = 0; }
}

module.exports = { VisibleCueScript, UniformLegal, TabularQ, cueFromVisibleStatus };
