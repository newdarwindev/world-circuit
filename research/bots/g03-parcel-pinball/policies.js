'use strict';

const { Lcg32 } = require('../common/rng');

class VisibleHintScript {
  act(obs) {
    if (obs.terminal) return 'wait';
    const s = obs.state;
    if (s.phase === 'ready') return 'start';
    if (s.flight) return 'wait';
    const targetAim = s.targetShape === 1 ? 2 : -2;
    if (s.aim < targetAim) return 'move_right';
    if (s.aim > targetAim) return 'move_left';
    return 'launch';
  }
}

class UniformLegal {
  constructor(seed) { this.rng = new Lcg32(seed); }
  act(obs) {
    const actions = obs.actionMask.filter(action => action !== 'start');
    return actions.length ? actions[this.rng.int(actions.length)] : 'start';
  }
}

class TabularQ {
  constructor({ seed, epsilon = 0, alpha = 0.2, gamma = 0.95 } = {}) {
    this.rng = new Lcg32(seed); this.epsilon = epsilon; this.alpha = alpha; this.gamma = gamma;
    this.explore = epsilon > 0; this.table = new Map();
  }
  state(obs) { const s=obs.state; return `${s.visibleRules.join('.')}:${s.targetShape}:${s.aim}:${s.flight ? 1 : 0}`; }
  row(state) { if (!this.table.has(state)) this.table.set(state, [0,0,0,0]); return this.table.get(state); }
  act(obs) {
    if (obs.state.phase === 'ready') return 'start';
    const state=this.state(obs), row=this.row(state);
    if (this.explore && this.rng.random() < this.epsilon) return ['move_left','wait','move_right','launch'][this.rng.int(4)];
    let best=0;
    for (let i=1;i<row.length;i++) if(row[i]>row[best]) best=i;
    return ['move_left','wait','move_right','launch'][best];
  }
  learn(before, action, result, after) {
    const actions=['move_left','wait','move_right','launch'];
    const index=actions.indexOf(action), state=this.state(before), row=this.row(state);
    const next=after.terminal?0:Math.max(...this.row(this.state(after)));
    const reward=result.rewardComponents.scoreDelta + result.rewardComponents.deliveryDelta * 0.5;
    row[index] += this.alpha * (reward + this.gamma * next - row[index]);
    return reward;
  }
  stopExploration() { this.explore=false; this.epsilon=0; }
}

module.exports={VisibleHintScript,UniformLegal,TabularQ};
