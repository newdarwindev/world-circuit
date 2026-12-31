'use strict';

const { Lcg32 } = require('./port');

class PublicCueMemory {
  constructor() { this.currentRound = null; this.rounds = new Map(); }
  reset() { this.currentRound = null; this.rounds.clear(); }
  observe(observation) {
    if (observation.phase !== 'watch' || observation.cue === null) return;
    const round = observation.round;
    if (round !== this.currentRound) {
      this.currentRound = round;
      this.rounds.set(round, []);
    }
    const cues = this.rounds.get(round);
    if (cues.length === observation.cueIndex) cues.push(observation.cue);
    else if (cues[observation.cueIndex] !== observation.cue) throw new Error('cue history changed during demonstration');
  }
  expected(observation) { return this.rounds.get(observation.round)?.[observation.cueIndex]; }
}

class MemoryScript {
  constructor() { this.memory = new PublicCueMemory(); }
  beginEpisode() { this.memory.reset(); }
  observe(obs) { this.memory.observe(obs); }
  act(obs) {
    const move = this.memory.expected(obs);
    if (!Number.isInteger(move)) throw new Error(`missing public cue memory at round ${obs.round} index ${obs.cueIndex}`);
    return { action: move, elapsedMs: obs.responseDurationMs / 2 };
  }
}

class UniformLegal {
  constructor(seed) { this.rng = new Lcg32(seed); }
  observe() {}
  act(obs) {
    const legal = obs.legalActions.filter(Number.isInteger);
    if (legal.length === 0) throw new Error('no move available');
    return { action: legal[this.rng.int(legal.length)], elapsedMs: obs.responseDurationMs / 2 };
  }
}

class TabularQ {
  constructor({ seed, epsilon = 0, alpha = 0.2, gamma = 0.95 } = {}) {
    this.memory = new PublicCueMemory();
    this.rng = new Lcg32(seed);
    this.epsilon = epsilon;
    this.alpha = alpha;
    this.gamma = gamma;
    this.table = new Map();
    this.exploration = epsilon > 0;
  }
  beginEpisode() { this.memory.reset(); }
  observe(obs) { this.memory.observe(obs); }
  _row(state) {
    if (!this.table.has(state)) this.table.set(state, [0, 0, 0, 0, 0]);
    return this.table.get(state);
  }
  act(obs) {
    const state = this.memory.expected(obs);
    if (!Number.isInteger(state)) throw new Error(`Q policy lacks public cue memory for round ${obs.round}`);
    const legal = obs.legalActions.filter(Number.isInteger);
    const row = this._row(state);
    let action;
    if (this.exploration && this.rng.random() < this.epsilon) action = legal[this.rng.int(legal.length)];
    else action = legal.reduce((best, candidate) => row[candidate] > row[best] ? candidate : best, legal[0]);
    return { action, elapsedMs: obs.responseDurationMs / 2, qState: state };
  }
  learn({ state, action, result, nextState = null }) {
    const row = this._row(state);
    const failed = result.events.some(e => e.type === 'wrong_move');
    const shapedReward = failed ? -1 : result.rewardComponents.sourceScoreDelta / 100;
    const future = nextState === null ? 0 : Math.max(...this._row(nextState));
    row[action] += this.alpha * (shapedReward + this.gamma * future - row[action]);
    return shapedReward;
  }
  stopExploration() { this.exploration = false; this.epsilon = 0; }
}

module.exports = { MemoryScript, UniformLegal, TabularQ, PublicCueMemory };
