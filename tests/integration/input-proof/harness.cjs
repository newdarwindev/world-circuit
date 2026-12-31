'use strict';
const vm=require('node:vm');
const fs=require('node:fs');
const path=require('node:path');
const root=path.resolve(__dirname,'../../..');

class FakeEvent {
  constructor(type,init={}){Object.assign(this,init);this.type=type;this.bubbles=!!init.bubbles;this.defaultPrevented=false;this.stopped=false;}
  preventDefault(){this.defaultPrevented=true}
  stopImmediatePropagation(){this.stopped=true}
}
class FakeElement {
  constructor(tag='DIV',id='',opts={}){
    this.tagName=tag.toUpperCase();this.id=id;this.dataset=opts.dataset||{};this.type=opts.type||'';this.value=opts.value||'';
    this.parentNode=null;this.parentElement=null;this.children=[];this.attributes=new Set(opts.attributes||[]);this.classes=new Set(opts.classes||[]);
    this.isConnected=true;this.disabled=false;this.listeners={};this.onpointerdown=null;this._capture=new Set();
    this.rect=opts.rect||{left:0,top:0,width:200,height:100};
  }
  append(child){child.parentNode=this;child.parentElement=this;this.children.push(child);return child}
  addEventListener(type,fn){(this.listeners[type]??=[]).push(fn)}
  hasAttribute(name){return this.attributes.has(name)}
  hasPointerCapture(id){return this._capture.has(id)}
  setPointerCapture(id){this._capture.add(id)}
  releasePointerCapture(id){this._capture.delete(id)}
  getBoundingClientRect(){return this.rect}
  matches(selector){
    return selector.split(',').some(raw=>{
      const s=raw.trim();
      if(s==='input:not([type=checkbox]):not([type=radio]):not([type=range]),textarea,[contenteditable=true]')return this.tagName==='INPUT'&&!['checkbox','radio','range'].includes(this.type)||this.tagName==='TEXTAREA'||this.attributes.has('contenteditable');
      if(s==='input,select,textarea')return ['INPUT','SELECT','TEXTAREA'].includes(this.tagName);
      if(s==='button:focus-visible,input:focus-visible')return this.focusVisible&&['BUTTON','INPUT'].includes(this.tagName);
      if(s.startsWith('#'))return this.id===s.slice(1);
      if(s.startsWith('.'))return this.classes.has(s.slice(1));
      if(s.startsWith('[data-seat='))return String(this.dataset.seat)===s.match(/"([^"]+)"/)?.[1];
      if(s==='[data-pad]')return this.attributes.has('data-pad');
      if(s==='[id]')return !!this.id;
      if(s==='button,[role=button],summary,canvas,[data-wc-click]')return ['BUTTON','CANVAS','SUMMARY'].includes(this.tagName)||this.attributes.has('role-button')||this.attributes.has('data-wc-click');
      if(s==='button,canvas,[id],[data-pad]')return ['BUTTON','CANVAS'].includes(this.tagName)||!!this.id||this.attributes.has('data-pad');
      return s.toLowerCase()===this.tagName.toLowerCase();
    });
  }
  closest(selector){for(let node=this;node;node=node.parentElement)if(node.matches(selector))return node;return null}
  dispatchEvent(event){
    if(!event.target)event.target=this;
    for(const fn of this.listeners[event.type]||[])fn(event);
    const property=this['on'+event.type];if(typeof property==='function')property.call(this,event);
    if(event.bubbles&&!event.stopped&&this.parentElement)this.parentElement.dispatchEvent(event);
    return !event.defaultPrevented;
  }
  click(){const e=new FakeEvent('click',{detail:0,isTrusted:false,target:this});this.dispatchEvent(e)}
}
function dispatchTarget(source,listenerMap,type,fields){
  const e=new FakeEvent(type,{isTrusted:true,bubbles:true,cancelable:true,...fields});
  for(const fn of listenerMap[type]||[])fn(e);
  return e;
}
function makeInput({game,modeId,layout='native',activity='idle',actingSeat=0,duo=false}={}){
  const listeners={},records=[],sends=[],keys=[];
  const documentElement=new FakeElement('HTML','root'),body=new FakeElement('BODY','body');documentElement.append(body);
  const elements={body,root:documentElement};
  const document={documentElement,body,hidden:false,hasFocus:()=>true,addEventListener:(type,fn)=>((listeners['doc:'+type]??=[]).push(fn)),
    getElementById:id=>elements[id]||null};
  const win={document,addEventListener:(type,fn)=>((listeners[type]??=[]).push(fn)),dispatchEvent:()=>true,requestAnimationFrame:fn=>fn,
    WCZoo:{observe:()=>({modeId:activity,activity:{view:'map-reader'}})}};
  const context=vm.createContext({window:win,document,globalThis:null,WCConfig:{game,modeId,bindings:require('../../../src/core/input/layouts.js').bindings(layout,modeId),pads:true},
    WCZoo:win.WCZoo,WCGame:{game,modeId,tick:0,paused:false,replay:false,actingSeat,record:(a,t,s=0)=>records.push({action:a,target:t,seat:s}),send:m=>sends.push(m),
      input:port=>{win.inputPort=port},flush(){win.inputPort?.flush?.()}},
    addEventListener:(type,fn)=>((listeners[type]??=[]).push(fn)),KeyboardEvent:class extends FakeEvent{},PointerEvent:class extends FakeEvent{},Event:FakeEvent,
    console,Map,Set,Array,Object,Number,String,Math,JSON,Node:class{},
    localStorage:{getItem:()=>null},
  });
  context.globalThis=context;win.window=win;win.parent=win;win.WCZoo=context.WCZoo;win.WCConfig=context.WCConfig;win.WCGame=context.WCGame;
  const source=fs.readFileSync(path.join(root,'src/core/input/controls.js'),'utf8');
  vm.runInContext(source,context,{filename:'controls.js'});
  const emit=(type,fields={})=>dispatchTarget(null,listeners,type,fields);
  const key=(type,code,target=body,extra={})=>emit(type,{code,key:code.startsWith('Key')?code.slice(3).toLowerCase():code==='Space'?' ':code,...extra,target,repeat:false,metaKey:false,ctrlKey:false,altKey:false});
  return {context,win,document,listeners,records,sends,keys,body,element:(tag,id,opts={})=>{const el=new FakeElement(tag,id,opts);elements[id]=el;body.append(el);return el},
    emit,key,setActingSeat:n=>context.WCGame.actingSeat=n};
}

module.exports={FakeEvent,FakeElement,makeInput};
