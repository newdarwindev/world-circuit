'use strict';
const {Lcg32}=require('../common/rng');
const ACTIONS=Object.freeze(['hold_lens','release','lens_left','lens_right','traveller_forward','traveller_back','wait']);
class CooperativeRouteScript{
 act(obs){
  const s=obs.state;if(s.phase==='ready')return'start';if(s.phase==='room_clear')return'next_room';
  if(s.bridgeTicks>0&&s.travellerStep<4)return'traveller_forward';
  const delta=(s.targetView-s.view+8)%8;
  if(delta!==0)return delta<=4?'lens_right':'lens_left';
  return'hold_lens';
 }
}
class UniformLegal{
 constructor(seed){this.rng=new Lcg32(seed)}
 act(obs){const x=obs.actionMask;return x[this.rng.int(x.length)]}
}
function viewDistance(state){const d=(state.targetView-state.view+8)%8;return Math.min(d,8-d)}
class TabularQ{
 constructor({seed,epsilon=0,alpha=.25,gamma=.92}={}){
  this.rng=new Lcg32(seed);this.epsilon=epsilon;this.alpha=alpha;this.gamma=gamma;this.table=new Map();this.explore=epsilon>0;
 }
 state(obs){const s=obs.state,delta=(s.targetView-s.view+8)%8;return `${s.phase}:${s.roles[0]}:${delta}:${s.bridgeTicks>0?1:0}:${Math.min(4,s.travellerStep)}:${Math.min(30,Math.floor(s.lockTicks/3))}`}
 row(key){if(!this.table.has(key))this.table.set(key,Array(ACTIONS.length).fill(0));return this.table.get(key)}
 act(obs){
  if(obs.state.phase==='ready')return'start';if(obs.state.phase==='room_clear')return'next_room';
  const key=this.state(obs),row=this.row(key),legal=obs.actionMask.filter(x=>ACTIONS.includes(x));
  let best=-Infinity,candidates=[];
  for(const action of legal){const i=ACTIONS.indexOf(action),v=Number.isFinite(row[i])?row[i]:0;if(v>best+1e-12){best=v;candidates=[action]}else if(Math.abs(v-best)<=1e-12)candidates.push(action)}
  if(this.explore&&this.rng.random()<this.epsilon)return legal[this.rng.int(legal.length)];
  return candidates.length?candidates[this.rng.int(candidates.length)]:legal[0];
 }
 learn(before,action,result,after){
  if(!ACTIONS.includes(action))return 0;
  const state=this.state(before),row=this.row(state),i=ACTIONS.indexOf(action);
  const potential=s=>{
   const d=viewDistance(s);
   const bridge=s.bridgeTicks>0?Math.max(0,4-s.travellerStep):0;
   return -0.25*d-0.15*bridge+Math.min(1,s.lockTicks/30)*0.04;
  };
  const shaped=0.08*(potential(after.state)-potential(before.state))+(result.rewardComponents.scoreDelta||0)/100;
  const done=after.terminal;
  const future=done?0:Math.max(...this.row(this.state(after)));
  row[i]+=this.alpha*(shaped+this.gamma*future-row[i]);
  if(!Number.isFinite(row[i]))row[i]=0;
  return shaped;
 }
 stopExploration(){this.explore=false;this.epsilon=0}
}
module.exports={ACTIONS,CooperativeRouteScript,UniformLegal,TabularQ,viewDistance};
