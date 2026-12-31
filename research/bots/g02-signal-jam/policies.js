'use strict';

const {Lcg32}=require('../common/rng');

class VisibleMemoryScript{
  constructor(){this.code=[]}
  act(obs){
    const s=obs.state;
    if(s.phase==='transmit'){this.code=s.visibleCode.slice();return 'switch'}
    const shape=this.code[s.step];
    const room=s.visibleLayout.indexOf(shape);
    if(room<0)throw new Error('receiver legend does not contain remembered signal');
    return `room_${room}`;
  }
}
class UniformLegal{
  constructor(seed){this.rng=new Lcg32(seed)}
  act(obs){const a=obs.actionMask.filter(x=>x.startsWith('room_')||x==='switch');return a[this.rng.int(a.length)]}
}
class TabularQ{
  constructor({seed,epsilon=0,alpha=.2,gamma=.95}={}){this.rng=new Lcg32(seed);this.epsilon=epsilon;this.alpha=alpha;this.gamma=gamma;this.explore=epsilon>0;this.code=[];this.table=new Map()}
  state(obs){const s=obs.state;return `${this.code[s.step]}:${s.visibleLayout.join('')}:${s.step}`}
  row(key){if(!this.table.has(key))this.table.set(key,[0,0,0,0]);return this.table.get(key)}
  act(obs){
    const s=obs.state;
    if(s.phase==='transmit'){this.code=s.visibleCode.slice();return 'switch'}
    const row=this.row(this.state(obs));let action;
    if(this.explore&&this.rng.random()<this.epsilon)action=this.rng.int(4);
    else{action=0;for(let i=1;i<4;i++)if(row[i]>row[action])action=i}
    return `room_${action}`;
  }
  learn(before,action,result,after){
    if(!action.startsWith('room_'))return 0;
    const row=this.row(this.state(before)),idx=Number(action.slice(5));
    const next=after.terminal||after.state.phase==='transmit'?0:Math.max(...this.row(this.state(after)));
    const reward=result.rewardComponents.scoreDelta+result.rewardComponents.signalsDelta*1-result.rewardComponents.errorsDelta*2;
    row[idx]+=(this.alpha*(reward+this.gamma*next-row[idx]));return reward;
  }
  stopExploration(){this.explore=false;this.epsilon=0}
}
module.exports={VisibleMemoryScript,UniformLegal,TabularQ};
