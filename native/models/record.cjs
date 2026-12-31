// Time-sampled, offline rehearsal. Only this game's own frame and surface
// are captured. The only game controls below are its regular user inputs.
'use strict';
const {chromium}=require('../bridge/node_modules/playwright-core');
const {clean}=require('../bridge/observer.cjs');
const path=require('node:path'),fs=require('node:fs');
const {createHash}=require('node:crypto');
const {pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const start=require('./start.cjs'), act=require('./showcase.cjs');
const manifest=require('./stage.json');
const digest=data=>createHash('sha256').update(data).digest('hex');
const input=path.resolve(__dirname,'../bridge/Studio.html');
const source=pathToFileURL(input).href;
const names=['Portal Arcade','Zoo Shift','Game Mutation','Camera Tag','Floor Is Lava — World Anarchy','Windowball','Perspective Break',"Director's Cut"];
const steps=["button:has-text('▷ Practice')","#fullShift","#action","#start","#go","#center","button:has-text('Solo practice')","#go"];
const order=['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];
const output=path.resolve(process.argv[2]);
const FPS=24, COUNT=FPS*6;
const put=(name,body)=>fs.writeFileSync(path.join(output,name),body,{mode:0o600});
const log=(...x)=>console.log(...x);
async function record(browser,mode) {
  const index=order.indexOf(mode), errors=[];
  assert.ok(index>=0);
  const ctx=await browser.newContext({viewport:{width:1200,height:720},deviceScaleFactor:1,offline:true});
  try{
    const page=await ctx.newPage();
    page.setDefaultTimeout(5500);
    await ctx.route('**/*',r=>r.request().url()===source?r.continue():r.abort());
    page.on('pageerror',e=>{if(!errors.includes(e.message))errors.push(e.message)});
    await page.clock.install({time:new Date('2026-12-31T15:00:00.000Z')});
    await page.goto(source);
    await page.getByRole('button',{name:'Play '+names[index],exact:true}).click();
    const host=page.locator('iframe#player');
    await host.waitFor({state:'visible'});
    const frame=await (await host.elementHandle()).contentFrame();
    await frame.waitForFunction(()=>typeof window.WCBoardRead==='function');
    if(mode==='zoo-shift'){
      await frame.locator('#cards > button').first().click();
      await frame.getByRole('button',{name:'Start shift',exact:true}).click();
    }else{
      await frame.locator(steps[index]).first().click();
    }
    if(mode!=='zoo-shift') await start[mode](frame,page);
    else await frame.waitForFunction(()=>window.WCBoardRead?.()?.phase==='play');
    const now=await page.evaluate(()=>Date.now());
    await page.clock.pauseAt(new Date(now+130));
    const bounds=await host.boundingBox();
    const taps=[];
    const frames=[],blobs=[], jpegs=new Set(), states=new Set();
    let offset=0,elapsed=0,goal=0;
    const stamp=async()=>{
      const {b,v}=await frame.evaluate(()=>{
        const b=window.WCBoardRead?.();
        const v=window.WCGame?.scene?.({width:1200,height:720,split:false,reduced:false});
        return {b,v};
      });
      const shot=clean(mode,v);
      assert.ok(shot && b?.v===1 && b.mode===mode && b.rejected===0,['Unobserved board at',frames.length,'scene',!!shot,'frame',v?.tick,'reader',b?.phase,b?.mode,'rejections',b?.rejected,'size',b?.items?.length].join(' '));
      assert.ok(['play','watch'].includes(b.phase),'Take stopped at '+frames.length+' ('+b.phase+')');
      const sx=bounds.width/b.frame[0],sy=bounds.height/b.frame[1];
      const viewport=[bounds.x+b.local[0]*sx,bounds.y+b.local[1]*sy,b.local[2]*sx,b.local[3]*sy];
      assert.ok(viewport[0]>=-1 && viewport[1]>=-1 && viewport[0]+viewport[2]<=1201 && viewport[1]+viewport[3]<=721,'Partially visible board '+viewport.join(','));
      shot.board={v:1,variant:b.variant,phase:b.phase,size:b.size,viewport,items:b.items};
      if (b.cue) shot.board.cue=b.cue;
      const jpeg=await page.screenshot({type:'jpeg',quality:85,timeout:7000});
      jpegs.add(digest(jpeg));
      states.add(digest(JSON.stringify([b.items,b.cue])));
      if(!frames.length || frames.length===72) put(mode+'-'+frames.length+'.jpg',jpeg);
      frames.push([offset,jpeg.length,shot]);
      blobs.push(jpeg);
      offset+=jpeg.length;
    };
    const pause=async(ms)=>{
      goal+=ms;
      while(frames.length<COUNT && Math.round(frames.length*1000/FPS)<=goal){
        const t=Math.round(frames.length*1000/FPS);
        if(t>elapsed)await page.clock.runFor(t-elapsed);
        elapsed=t;
        await stamp();
      }
      const rest=Math.min(goal,COUNT*1000/FPS)-elapsed;
      if(rest>0){await page.clock.runFor(rest);elapsed+=rest}
    };
    await act[mode](frame,page,pause);
    if(frames.length<COUNT)await pause(6000);
    assert.equal(frames.length,COUNT);
    assert.deepEqual(errors,[]);
    assert.ok(states.size>=2 && jpegs.size>=3,'motion not observed');
    const buffer=Buffer.concat(blobs);
    const file={schema:'wc-stage-record/1',mode,product:manifest.stage,original:manifest.game,
      origin:'Visible offline board, normal controls, stepped browser clock',fps:FPS,size:[1200,720],frames,
      bytes:offset,sha256:digest(buffer),measure:{images:jpegs.size,states:states.size},errors};
    put(mode+'.frames',buffer);
    put(mode+'.json',JSON.stringify(file)+'\n');
    log('CAPTURED',mode,frames.length,jpegs.size,states.size,offset);
  }finally{await ctx.close()}
}
(async()=>{
  assert.equal(digest(fs.readFileSync(input)),manifest.stage);
  fs.mkdirSync(output,{recursive:true,mode:0o700});
  const browser=await chromium.launch({...process.env.CHROMIUM?{executablePath:process.env.CHROMIUM}:{channel:'chrome'},headless:true,args:['--disable-background-networking']});
  try{
    for(const mode of process.argv[3]?process.argv[3].split(','):order){
      try{await record(browser,mode)}catch(e){log('FAILED',mode,e.stack.split('\n').slice(0,3).join(' ').slice(0,340));process.exitCode=1}
    }
  }finally{await browser.close()}
})()
