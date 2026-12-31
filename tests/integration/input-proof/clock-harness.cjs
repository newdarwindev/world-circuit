'use strict';
const vm=require('node:vm');
const fs=require('node:fs');
const path=require('node:path');
const root=path.resolve(__dirname,'../../..');
function makeClock(){
  const frameQueue=[],listeners={},messages=[],calls=[];let inputPort=null,observed={phase:'live',turn:1,score:0,duo:true};
  const parent={postMessage:m=>messages.push(m)};
  const doc={hidden:false,addEventListener:(type,fn)=>((listeners['doc:'+type]??=[]).push(fn))};
  const win={document:doc,parent,requestAnimationFrame(fn){frameQueue.push(fn);return frameQueue.length},addEventListener:(type,fn)=>((listeners[type]??=[]).push(fn))};
  const ctx=vm.createContext({window:win,document:doc,parent,globalThis:null,
    WCConfig:{game:'G08',modeId:'director-cut',serial:33,seed:77,frame:1,route:'standalone'},
    addEventListener:(type,fn)=>((listeners[type]??=[]).push(fn)),
    Node:class{},console,Map,Set,Array,Object,Number,String,Math,JSON,
    performance:{now:()=>0}});
  ctx.globalThis=ctx;
  const code=fs.readFileSync(path.join(root,'src/core/runtime/clock.js'),'utf8');
  vm.runInContext(code,ctx,{filename:'clock.js'});
  const api=win.WCGame;
  api.observe(()=>observed);
  const ready=()=>listeners['doc:DOMContentLoaded'][0]();
  const frame=t=>{const fn=frameQueue.shift();if(!fn)throw Error('no queued frame');fn(t)};
  const freeze=value=>listeners.message.forEach(fn=>fn({source:parent,data:{type:'wc:freeze',serial:33,value}}));
  return {api,ctx,frameQueue,frame,ready,freeze,messages,calls,port:()=>inputPort,setObserved:value=>{observed=value}};
}
module.exports={makeClock};
