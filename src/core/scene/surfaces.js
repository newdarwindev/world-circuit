/* A visit owns one live image and one procedural browser canvas.
   Surfaces cannot submit a game input or award. */
(function(root){
  'use strict';
  const views=['off','browser','game','angle'];
  const close=img=>{if(img&&typeof img.close==='function')img.close()};
  function create(options={}){
    const pages=options.channels||root.WCChannels;
    const project=options.project||root.WCProjector;
    const dirty=options.invalidate||(()=>{});
    let page=pages.initial(),mode='off',feed=null,front=null,ctx=null,stamp='',shot=null;
    let generation=0,seq=-1,frames=0,dropped=0,revision=0,draws=0,kind='',destroyed=false;
    let screens=[],zoom=false;
    function release(){
      close(feed);feed=null;kind='';seq=-1;generation++;revision++;
    }
    function configure(which,magnify=false){
      if(destroyed||!views.includes(which))return false;
      if(mode!==which){
        if(mode==='game')release();
        mode=which;stamp='';screens=[];
      }
      zoom=mode!=='off'&&!!magnify;
      dirty();return true;
    }
    function reset(){
      release();screens=[];shot=null;stamp='';dirty();
    }
    function update(next){
      if(destroyed)return;
      shot=next;
      if(mode==='browser'||mode==='game')dirty();
    }
    function accept(image,meta){
      if(destroyed||mode!=='game'||!image||image.width!==640||image.height!==360||
          !meta||!Number.isSafeInteger(meta.seq)||meta.seq<=seq||
          !['game','diagram'].includes(meta.kind)){
        if(image!==feed)close(image);
        dropped++;return false;
      }
      if(feed!==image)close(feed);
      feed=image;kind=meta.kind;seq=meta.seq;revision++;frames++;dirty();
      return true;
    }
    function act(input){
      if(destroyed||mode!=='browser')return false;
      page=pages.step(page,input);stamp='';dirty();return true;
    }
    function begin(){screens=[]}
    function note(id,quad,target=mode){
      if(quad&&quad.length===4)screens.push({id,quad:quad.map(p=>p.slice()),target});
    }
    function hit(x,y){
      if(!Number.isFinite(x)||!Number.isFinite(y))return null;
      for(const s of screens){
        const point=project.uv(s.quad,x,y);
        if(point)return {x:point.x,y:point.y,view:s.id,target:s.target};
      }
      return null;
    }
    function press(x,y){
      const p=hit(x,y);
      return !!p&&p.target==='browser'&&act({type:'press',x:p.x,y:p.y});
    }
    function canvas(){
      if(!front){
        front=root.document.createElement('canvas');front.width=640;front.height=360;
        ctx=front.getContext('2d',{alpha:false});
      }
      return ctx;
    }
    function display(now,game,reduced){
      if(destroyed||mode==='off'||mode==='angle')return null;
      if(mode==='game'&&feed)return {source:feed,version:revision,id:1};
      const time=reduced?0:Math.floor(now*20);
      const key=[game,mode,page.revision,shot?.tick,time].join('|');
      if(key!==stamp){
        if(!canvas())return null;
        ctx.save();
        if(mode==='game'){
          ctx.fillStyle='#0a1a30';ctx.fillRect(0,0,640,360);ctx.fillStyle='#92f6d6';
          ctx.font='bold 28px system-ui';ctx.textAlign='center';
          ctx.fillText('Waiting for the game view',320,185);
        }else pages.paint(ctx,640,360,page,{time:time/20,game,shot,reduced});
        ctx.restore();stamp=key;revision++;draws++;
      }
      return {source:front,version:revision,id:0};
    }
    function stats(){
      return {mode,zoom,generation,seq,kind,frames,dropped,draws,hasFrame:!!feed,
        allocatedBytes:(feed?640*360*4:0)+(front?640*360*4:0),
        page:page.page,selection:{...page},text:pages.text(page),
        screens:screens.map(s=>({...s,quad:s.quad.map(p=>p.slice())}))};
    }
    function destroy(){
      if(destroyed)return;
      destroyed=true;release();screens=[];shot=null;
      if(front)front.width=front.height=1;
      front=ctx=null;
    }
    return {configure,reset,accept,update,act,display,stats,begin,note,hit,press,destroy,
      get mode(){return mode},get zoom(){return zoom}};
  }
  const api=Object.freeze({create});
  root.WCSurfaces=api;
  if(typeof module==='object'&&module.exports)module.exports=api;
})(globalThis);
