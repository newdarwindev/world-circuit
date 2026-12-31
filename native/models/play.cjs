// Offline acceptance for the native renderer's read-only game interface.
'use strict';
const {chromium} = require('../bridge/node_modules/playwright-core');
const fs = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { strict: assert } = require('node:assert');
const file = pathToFileURL(path.resolve(__dirname,'../bridge/Studio.html')).href;
const out = path.resolve(process.argv[2]);
const modes = {
  'portal-arcade':'Portal Arcade','zoo-shift':'Zoo Shift','game-mutation':'Game Mutation','camera-tag':'Camera Tag',
  'world-anarchy':'Floor Is Lava — World Anarchy','windowball':'Windowball','perspective-break':'Perspective Break','director-cut':"Director's Cut"
};
const problems = [];
async function read(view) {
  return view.evaluate(() => {
    const buttons = [...document.querySelectorAll('button')].filter(b => b.getBoundingClientRect().width>0)
        .map(b => [b.id,b.getAttribute('aria-label') || b.innerText.slice(0,32)]).slice(0,32);
    try {
      const board = window.WCBoardRead();
      return {buttons,board};
    } catch(e) { return {buttons,error:e.message}; }
  });
}
async function test(browser,id) {
  const ctx = await browser.newContext({viewport:{width:1200,height:720},offline:true});
  try {
    const page = await ctx.newPage();
    page.setDefaultTimeout(4300);
    page.on('pageerror', e => {
      const detail = String(e.stack||e.message).split('\n').slice(0,3).map(row=>row.replace(/(?:file:|data:)[^\s]+?(?=:\d+:\d+|$)/g,'<local>')).join(' ').slice(0,280);
      if(!problems.some(row=>row[1]===detail)) problems.push([id,detail]);
    });
    await ctx.route('**/*', r => r.request().url()===file ? r.continue() : r.abort());
    await page.goto(file);
    await page.getByRole('button',{name:'Play '+modes[id],exact:true}).click();
    const host = page.locator('iframe#player');
    await host.waitFor({state:'visible'});
    const view = await (await host.elementHandle()).contentFrame();
    await view.waitForFunction(()=>typeof window.WCBoardRead==='function');
    await page.waitForTimeout(430);
    await view.evaluate(()=>{
      const script=[];
      const collect=e=>script.push({
        x:e.clientX,y:e.clientY,scroll:[scrollX,scrollY],name:(e.target.closest('button')?.innerText||'').slice(0,48)
      });
      window.addEventListener("pointerdown",collect,true);
      window.readStartInputs=()=>script;
    });
    const choose={
      "camera-tag":"#start",windowball:"#center","game-mutation":"#action","world-anarchy":"#go",
      "director-cut":"#go","zoo-shift":"#fullShift","perspective-break":"button:has-text('Solo practice')",
      "portal-arcade":"button:has-text('▷ Practice')"
    };
    const button=view.locator(choose[id]).first();
    await button.click({timeout:3000});
    try { await require('./start.cjs')[id](view,page); }
    catch(e) { problems.push([id,'start',e.message.slice(0,160)]); }
    const start=await read(view);
    const result={id,offset:await host.boundingBox(),start,events:await view.evaluate(()=>window.readStartInputs())};
    if (start.error) problems.push([id,start.error]);
    if (start.board) {
      const b=start.board;
      assert.equal(b.mode,id);
      assert.equal(b.v,1);
      assert.ok(b.items.length>0 && b.items.length<=150);
      if (b.rejected) problems.push([id,'rejected items',b.rejected]);
      const twin=await view.evaluate(()=>{
        const a=window.WCBoardRead();
        const b=window.WCBoardRead();
        return JSON.stringify(a)===JSON.stringify(b);
      });
      if (!twin) problems.push([id,'non-repeatable instant read']);
    }
    const samples=[];
    for(let k=0;k<15;k++){
      if(k===1) await page.keyboard.down(id==='windowball'||id==='camera-tag'?'w':'ArrowRight');
      if(k===9) await page.keyboard.up(id==='windowball'||id==='camera-tag'?'w':'ArrowRight');
      if(k===11 && !['director-cut','windowball','world-anarchy'].includes(id)) await page.keyboard.press('Space');
      if(k===4 && id==='director-cut') await view.locator('#pad button').first().click({timeout:300}).catch(()=>{});
      if(k===5 && id==='perspective-break') await page.keyboard.press('d');
      await page.waitForTimeout(165);
      const snap=await read(view);
      if(snap.error && !problems.some(p=>p[0]===id))problems.push([id,snap.error]);
      samples.push(snap.board||null);
    }
    const valid=samples.filter(Boolean);
    const last=await read(view);
    result.last=last;
    result.samples=samples;
    result.unique=new Set(valid.map(b=>JSON.stringify(b.items))).size;
    if(!valid.some(b=>['play','watch'].includes(b.phase))) problems.push([id,'No active coverage']);
    if(valid.some(s=>s.rejected)) problems.push([id,'Rejected data']);
    console.log('active',id,valid.length, result.unique);
    await page.screenshot({path:path.join(out,id+'.png')});
    fs.writeFileSync(path.join(out,id+'.json'),JSON.stringify(result,null,2)+'\n');
    console.log(id,start.error || (start.board?[start.board.variant,start.board.phase,start.board.items.length,start.board.rejected]:'no board yet'));
  } finally { await ctx.close(); }
}
(async() => {
  fs.mkdirSync(out,{mode:0o700});
  const browser=await chromium.launch({headless:true,...process.env.CHROMIUM?{executablePath:process.env.CHROMIUM}:{channel:'chrome'},args:['--disable-background-networking']});
  try {
    for(const id of (process.argv[3]?process.argv[3].split(','):Object.keys(modes))) {
      try {await test(browser,id);}catch(e) {problems.push([id,e.message.slice(0,300)]);}
    }
  }finally{ await browser.close(); }
  const summary={stage:'live-board-observation',modes:Object.keys(modes),problems};
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify(summary,null,2)+'\n');
  if(problems.length){console.error(problems);process.exitCode=1;}
})();
