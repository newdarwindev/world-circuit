'use strict';
const {Lcg32}=require('../common/rng');

function control(action){
 if(action==='jump_dash_right')return {type:'control',key:'dash',input:{right:true,jump:true}};
 const map={idle:{},right:{right:true},left:{left:true},jump_right:{right:true,jump:true},
  dash_right:{right:true,dash:true},jump_dash_right:{right:true,jump:true,dash:true}};
 const input=map[action]||{};
 return {type:'control',key:action.includes('jump')?'jump':action.includes('dash')?'dash':undefined,input};
}
class EdgeJumpScript{
 act(obs){const s=obs.state;if(s.mode==='ready')return 'start';if(s.mode==='cleared')return 'next_room';
  if(s.mode!=='run')return 'tick';const floor=s.platforms[s.ground],next=s.platforms[s.ground+1];
  const jump=s.ground>=0&&floor&&next&&floor.end-s.position.x<110;
  return control(jump?'jump_right':'right');
 }
}
class UniformLegal{
 constructor(seed){this.rng=new Lcg32(seed)}
 act(obs){const s=obs.state;if(s.mode==='ready')return 'start';if(s.mode==='cleared')return 'next_room';if(s.mode!=='run')return 'tick';
  const actions=['idle','right','left','jump_right','dash_right','jump_dash_right'];return control(actions[this.rng.int(actions.length)]);
 }
}
class TabularQ{
 constructor({seed,epsilon=0,alpha=.2,gamma=.98}={}){this.rng=new Lcg32(seed);this.epsilon=epsilon;this.alpha=alpha;this.gamma=gamma;this.explore=epsilon>0;this.table=new Map()}
 state(obs){const s=obs.state,p=s.platforms[s.ground];const gap=p?Math.floor(Math.max(0,p.end-s.position.x)/60):99;return `${s.roomIndex}:${s.ground}:${gap}:${s.ground<0?1:0}:${s.hp}`}
 row(k){if(!this.table.has(k))this.table.set(k,Array(6).fill(0));return this.table.get(k)}
 act(obs){const s=obs.state;if(s.mode==='ready')return 'start';if(s.mode==='cleared')return 'next_room';if(s.mode!=='run')return 'tick';
  const row=this.row(this.state(obs));let i;if(this.explore&&this.rng.random()<this.epsilon)i=this.rng.int(6);else{i=0;for(let j=1;j<6;j++)if(row[j]>row[i])i=j;}
  return control(['idle','right','left','jump_right','dash_right','jump_dash_right'][i]);
 }
 learn(before,action,result,after){if(typeof action!=='object'||action.type!=='control')return 0;
  const actions=['idle','right','left','jump_right','dash_right','jump_dash_right'];const key=actions.findIndex(name=>JSON.stringify(control(name))===JSON.stringify(action));if(key<0)return 0;
  const row=this.row(this.state(before)),reward=result.rewardComponents.scoreDelta;
  const future=after.terminal||after.state.mode==='lost'||after.state.mode==='won'?0:Math.max(...this.row(this.state(after)));
  row[key]+=(this.alpha*(reward+this.gamma*future-row[key]));return reward;
 }
 stopExploration(){this.explore=false;this.epsilon=0}
}
module.exports={EdgeJumpScript,UniformLegal,TabularQ,control};
