'use strict';
const {Lcg32}=require('../common/rng');
const {NATIVE}=require('./port');
const ACTIONS=Object.freeze(['wait','move_left','move_right','move_up','move_down','move_up_left','move_up_right','move_down_left','move_down_right','dash_right','snap_shutter']);
function routeTarget(obs){
 const s=obs.state,p={x:s.runner.x,y:s.runner.y},goal=s.goals[s.goalIndex];
 const extra=s.composition?NATIVE.composition.view(s.composition).closedOccluders:[];
 const path=NATIVE.route(p,goal,{props:s.props},extra);return path[0]||goal;
}
class RouteScript{
 act(obs){
  const s=obs.state,live=s.phase==='live';if(!live)return obs.actionMask.includes('start')?'start':obs.actionMask.includes('wait')?'wait':'wait';
  const p={x:s.runner.x,y:s.runner.y},target=routeTarget(obs),dx=target.x-p.x,dy=target.y-p.y;
  const sx=Math.abs(dx)<1?0:Math.sign(dx),sy=Math.abs(dy)<1?0:Math.sign(dy);
  const names={ '0,0':'wait','-1,0':'move_left','1,0':'move_right','0,-1':'move_up','0,1':'move_down',
   '-1,-1':'move_up_left','1,-1':'move_up_right','-1,1':'move_down_left','1,1':'move_down_right'};
  if(s.dash<=0&&dx>0&&Math.hypot(dx,dy)>170)return 'dash_right';
  return names[`${sx},${sy}`];
 }
}
class UniformLegal{
 constructor(seed){this.rng=new Lcg32(seed)}
 act(obs){if(obs.actionMask.includes('start'))return'start';if(obs.state.phase==='countdown')return'wait';
  const list=obs.actionMask.filter(a=>a!=='start'&&a!=='wait');return list[this.rng.int(list.length)]||'wait';}
}
class TabularQ{
 constructor({seed,epsilon=0,alpha=.28,gamma=.92}={}){this.rng=new Lcg32(seed);this.epsilon=epsilon;this.alpha=alpha;this.gamma=gamma;this.explore=epsilon>0;this.table=new Map()}
 target(obs){
  const s=obs.state;if(s.phase!=='live')return null;
  return routeTarget(obs);
 }
 state(obs){
  const s=obs.state,t=this.target(obs);if(!t)return `${s.phase}:${s.goalIndex||0}`;
  const dx=t.x-s.runner.x,dy=t.y-s.runner.y,dist=Math.min(15,Math.floor(Math.hypot(dx,dy)/80));
  const base=`${Math.sign(dx)},${Math.sign(dy)},${dist},${s.dash<=0?1:0}`;
  const shutters=s.composition?s.composition.shutters.map(x=>x.open?'o':'c').join(''):null;
  return shutters===null?base:`${base},${shutters}`;
 }
 row(k){if(!this.table.has(k))this.table.set(k,Array(ACTIONS.length).fill(0));return this.table.get(k)}
 act(obs){
  if(obs.state.phase==='ready')return'start';if(obs.state.phase==='countdown')return'wait';
  const row=this.row(this.state(obs));let i=0;
  if(this.explore&&this.rng.random()<this.epsilon)i=this.rng.int(ACTIONS.length);
  else for(let j=1;j<row.length;j++)if(row[j]>row[i])i=j;
  return ACTIONS[i];
 }
 potential(obs){const s=obs.state,t=this.target(obs);return t?-Math.hypot(t.x-s.runner.x,t.y-s.runner.y)/173:0}
 learn(before,action,result,after){
  const index=ACTIONS.indexOf(action);if(index<0)return 0;
  const row=this.row(this.state(before)),prevGoal=before.state.goalIndex,nextGoal=after.state.goalIndex;
  let shaped=(this.potential(after)-this.potential(before))*.35 + result.rewardComponents.scoreDelta/100;
  if(nextGoal>prevGoal)shaped+=1;
  if(after.terminal)shaped+=after.terminalResult.outcome==='win'?2:-2;
  const future=after.terminal?0:Math.max(...this.row(this.state(after)));
  row[index]+=this.alpha*(shaped+this.gamma*future-row[index]);return shaped;
 }
 stopExploration(){this.explore=false;this.epsilon=0}
}
module.exports={RouteScript,UniformLegal,TabularQ,ACTIONS,routeTarget};
