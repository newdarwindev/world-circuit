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
    page.on('pageerror', e => problems.push([id,e.message]));
    await ctx.route('**/*', r => r.request().url()===file ? r.continue() : r.abort());
    await page.goto(file);
    await page.getByRole('button',{name:'Play '+modes[id],exact:true}).click();
    const host = page.locator('iframe#player');
    await host.waitFor({state:'visible'});
    const view = await (await host.elementHandle()).contentFrame();
    await view.waitForFunction(()=>typeof window.WCBoardRead==='function');
    await page.waitForTimeout(430);
    const start=await read(view);
    const result={id,offset:await host.boundingBox(),start};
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
    fs.writeFileSync(path.join(out,id+'.json'),JSON.stringify(result,null,2)+'\n');
    console.log(id,start.error || (start.board?[start.board.variant,start.board.phase,start.board.items.length,start.board.rejected]:'no board yet'));
  } finally { await ctx.close(); }
}
(async() => {
  fs.mkdirSync(out,{mode:0o700});
  const browser=await chromium.launch({headless:true,...process.env.CHROMIUM?{executablePath:process.env.CHROMIUM}:{channel:'chrome'},args:['--disable-background-networking']});
  try {
    for(const id of Object.keys(modes)) {
      try {await test(browser,id);}catch(e) {problems.push([id,e.message.slice(0,300)]);}
    }
  }finally{ await browser.close(); }
  const summary={stage:'live-board-observation',modes:Object.keys(modes),problems};
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify(summary,null,2)+'\n');
  if(problems.length){console.error(problems);process.exitCode=1;}
})();
