'use strict';
const { Lcg32 } = require('../common/rng');
function reflectedY(y, min = 15, max = 405) {
  const span = max - min, period = span * 2;
  let offset = ((y - min) % period + period) % period;
  if (offset > span) offset = period - offset;
  return min + offset;
}
function intercept(obs) {
  const { ball } = obs.state;
  if (ball.vx >= 0) return reflectedY(ball.y);
  const frames = Math.max(0, (ball.x - 92) / -ball.vx);
  return reflectedY(ball.y + ball.vy * frames);
}
const SHOT_OFFSETS = Object.freeze([-35, 0, 45]);
function movement(target, paddle, deadband = 8) {
  return target < paddle - deadband ? -1 : target > paddle + deadband ? 1 : 0;
}
function steer(obs, offset) {
  const s=obs.state, approaching=s.ball.vx<0, target=intercept(obs)+(approaching?offset:0);
  return {p0:movement(target,s.paddles[0]),focus:0,power0:approaching&&s.ball.x<145};
}
class TrackBallScript {
  act(obs) { if(obs.state.phase==='ready')return'start'; return steer(obs,-35); }
}
class UniformLegal {
  constructor(seed) { this.rng = new Lcg32(seed); }
  act(obs) {
    if (obs.state.phase === 'ready') return 'start';
    return { p0: this.rng.int(3) - 1, focus: this.rng.int(2), power0: this.rng.int(2) === 1 };
  }
}
class TabularQ {
  constructor({ seed, epsilon = 0, alpha = 0.2 } = {}) {
    this.rng=new Lcg32(seed);this.epsilon=epsilon;this.alpha=alpha;this.explore=epsilon>0;this.table=new Map();this.option=null;this.contextKey=null;
  }
  state(obs) { const s=obs.state; return `approach:${s.ball.vx<0?1:0};score:${s.score[0]}-${s.score[1]}`; }
  row(k) { if(!this.table.has(k))this.table.set(k,[0,0,0]);return this.table.get(k); }
  beginEpisode() { this.option=null;this.contextKey=null; }
  act(obs) {
    if(obs.state.phase==='ready')return'start';
    if(this.option===null){
      const key=this.state(obs),row=this.explore?this.row(key):(this.table.get(key)||[0,0,0]);
      this.contextKey=key;let i=0;
      if(this.explore&&this.rng.random()<this.epsilon)i=this.rng.int(SHOT_OFFSETS.length);
      else for(let j=1;j<row.length;j++)if(row[j]>row[i])i=j;
      this.option=i;
    }
    return steer(obs,SHOT_OFFSETS[this.option]);
  }
  learnEpisode(terminalResult) {
    if(this.option===null)return 0;
    const key=this.contextKey||'approach:0;score:0-0',row=this.row(key),reward=terminalResult.outcome==='win'?1:terminalResult.outcome==='loss'?-1:0;
    row[this.option]+=this.alpha*(reward-row[this.option]);return reward;
  }
  stopExploration(){this.explore=false;this.epsilon=0;}
}
module.exports = { TrackBallScript, UniformLegal, TabularQ, SHOT_OFFSETS, intercept, reflectedY };
