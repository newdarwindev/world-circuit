'use strict';
// Real, isolated browser interactions against the extracted offline review.
// Deliberately synthetic ratings remain in ephemeral test contexts.
const fs=require("node:fs"), assert=require("node:assert/strict");
const path=require("node:path"), {pathToFileURL}=require("node:url");
const [kit,root,work]=process.argv.slice(2).map(x=>path.resolve(x));
const {chromium}=require(path.join(kit,"bridge/node_modules/playwright-core"));
fs.mkdirSync(work,{mode:0o700,recursive:true});
const checks=[],errors=[];
const read=async d=>{const s=await d.createReadStream(),b=[];for await(const chunk of s)b.push(chunk);return JSON.parse(Buffer.concat(b).toString())};
async function open(browser,name,width,height){
 const ctx=await browser.newContext({viewport:{width,height},offline:true,reducedMotion:"reduce",acceptDownloads:true});
 const page=await ctx.newPage();
 page.setDefaultTimeout(8500);
 page.on("pageerror",e=>errors.push(e.message));
 page.on("request",r=>{if(!r.url().startsWith("file:"))errors.push("Non-local request")});
 page.on("console",m=>{if(m.type()==="error")errors.push(m.text().slice(0,120))});
 await page.goto(pathToFileURL(path.join(root,name)).href);
 await loaded(page);
 await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
 return page;
}
async function loaded(p){
 await p.waitForFunction(()=>{const v=document.querySelector("video"); return v.readyState>=2&&v.videoWidth===1920&&v.videoHeight===1080&&v.duration===8&&!v.seeking});
 await p.evaluate(async()=>{await document.fonts.ready;await Promise.all([...document.images].map(i=>i.decode()))});
 assert.equal(await p.locator('#error').innerText(),'');
 assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'overflow');
}
async function owner(browser,width,height){
 const p=await open(browser,'Owner.html',width,height), click=x=>p.locator(x).click();
 const photo=path.join(work,'owner-'+width+'.png');
 await p.screenshot({path:photo});
 assert.equal(await p.locator('#artist').textContent(),'Owl');
 assert(await p.locator('#ref').evaluate(i=>i.naturalWidth===1672));
 await click('#play');await p.waitForFunction(()=>document.querySelector('video').currentTime>.14);
 await click('#play');
 const index=()=>p.locator('input').inputValue().then(Number);
 const start=await index();await click('#next');await p.waitForFunction(n=>Number(document.querySelector('input').value)===n,start+1);
 await click('#prev');await p.waitForFunction(n=>Number(document.querySelector('input').value)===n,start);
 await click('#start');
 async function place(pane,x,y){
  const node=p.locator('.pins').nth(pane);
  const rect=await node.boundingBox();
  await node.click({position:{x:Math.round(rect.width*x),y:Math.round(rect.height*y)}});
 }
 await place(0,.25,.45);await place(0,.25,.45);
 assert.match(await p.locator('#result').textContent(),/right edge/);
 await click('#undo');assert.equal(await p.locator('.pins g').count(),0);
 for(const [s,x,y] of [[0,.25,.45],[0,.75,.45],[1,.25,.45],[1,.75,.45],[0,.5,.5],[1,.5,.5]])await place(s,x,y);
 const file=p.waitForEvent('download');await click('#save');const sample=await read(await file);
 assert.equal(sample.approval,"UNKNOWN");assert(sample.offset_percent<1);
 await click('#next');assert.equal(await p.locator('.pins g').count(),0);
 await click('#toggle');assert(await p.locator('#angles').isVisible());
 await click('#wide');await loaded(p);await click('#wide');
 let count=0;
 for(const el of await p.locator('.strip button').all()){
  await el.click();await loaded(p);
  const name=(await el.textContent()).toLowerCase();
  const supported=!['beetle','otter','leopard'].includes(name);
  const portrait=p.locator('#portrait');
  assert.equal(await portrait.isEnabled(),supported);
  if(supported){await portrait.click();await loaded(p);
   assert((await p.locator('video').getAttribute('src')).endsWith('/'+name+'.mp4'));
   assert((await p.locator('#ref').getAttribute('src')).endsWith('/'+name+'.png'));count++;}
  await click('#room');await loaded(p);count++;
 }
 assert.equal(count,27);
 checks.push({owner:width,views:count,syntheticAlignedOffset:sample.offset_percent});
 await p.context().close();
}
async function score(browser,session,width,height,exercise){
 const p=await open(browser,'Session-'+session+'/Review.html',width,height);
 const btn=key=>p.locator('#'+key);
 assert(!(await btn('finish').isEnabled()));
 assert.equal(await p.locator('.ratings [aria-pressed=true]').count(),0);
 await p.screenshot({path:path.join(work,'form-'+session+'-'+width+'.png')});
 await btn('pin').click();await loaded(p);assert(await p.locator('img').isVisible());
 await btn('repeat').click();assert(await p.locator('video').evaluate(v=>v.loop));await btn('repeat').click();
 await btn('next').click();await p.waitForFunction(()=>document.querySelector('#counter').textContent.startsWith('001'));
 await btn('prev').click();await p.waitForFunction(()=>document.querySelector('#counter').textContent.startsWith('000'));
 const first=p.locator('.ratings button').first();
 await first.click();assert.equal(await first.getAttribute('aria-pressed'),'true');
 await first.click();assert.equal(await first.getAttribute('aria-pressed'),'false');
 await p.locator('#note').fill('Synthetic form validation');
 const save=p.waitForEvent('download');await btn('draft').click();const draft=await read(await save);
 assert.equal(draft.scores.length,15);assert.equal(draft.schema,'studio-draft/1');
 await p.reload();await loaded(p);assert.equal(await p.locator('#note').inputValue(),'Synthetic form validation');
 const inject=d=>p.locator('#importer').setInputFiles({name:'test.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(d))});
 await inject({...draft,session:session==='A'?'B':'A'});await p.waitForFunction(()=>document.querySelector('#error').textContent.includes('draft'));
 p.once('dialog',d=>d.accept());await inject(draft);
 await p.waitForFunction(()=>!document.querySelector('#error').textContent);
 for(let i=0;i<15;i++){
  await p.locator('.slots button').nth(i).click();await loaded(p);
  if(exercise)for(let j=0;j<5;j++)await p.locator('.ratings').nth(j).locator('button').nth((i+j)%5).click();
 }
 if(exercise){
  await p.waitForFunction(()=>!document.querySelector('#finish').disabled);
  const done=p.waitForEvent('download');await btn('finish').click();const output=await read(await done);
  assert.equal(output.schema,'studio-scores/1');assert.equal(output.session,session);
  assert(output.scores.every((r,i)=>r.likeness===1+i%5&&r.composition===1+(i+4)%5));
  await first.click();await first.click();assert(!(await btn('finish').isEnabled()));
 }
 checks.push({session,width,loaded:15,draft:true,syntheticExport:exercise});
 await p.context().close();
}
(async()=>{
 const browser=await chromium.launch({...(process.env.CHROMIUM?{executablePath:process.env.CHROMIUM}:{channel:"chrome"}),headless:true});
 try{
  for(const [w,h] of [[1440,950],[390,844]]){
   await owner(browser,w,h);
   for(const id of ['A','B'])await score(browser,id,w,h,w>600);
  }
  assert.deepEqual(errors,[]);
  console.log(JSON.stringify({checks,errors,human:'UNKNOWN',synthetic_only:true}));
 }finally{await browser.close()}
})().catch(e=>{console.error(e.stack,errors);process.exitCode=1});
