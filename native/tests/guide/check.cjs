const assert=require('node:assert/strict');
const path=require('node:path'), {pathToFileURL}=require('node:url');
const base=path.resolve(process.argv[2]);
const target=process.argv[3]?path.resolve(process.argv[3]):null;
if(target)require('node:fs').mkdirSync(target,{recursive:true,mode:0o700});
const {chromium}=require(path.join(base,"bridge/node_modules/playwright-core"));
(async()=>{
 const browser=await chromium.launch({...(process.env.CHROMIUM?{executablePath:process.env.CHROMIUM}:{channel:'chrome'}),headless:true,args:['--disable-background-networking']});
 try{
  const errors=[],profiles=[];
  for(const [width,height] of [[1366,920],[390,844]]){
   const context=await browser.newContext({offline:true,viewport:{width,height}});
   const page=await context.newPage();
   page.on('pageerror',e=>errors.push(String(e)));page.on('request',r=>{if (!r.url().startsWith('file:'))errors.push(r.url())});
   await page.goto(pathToFileURL(path.join(base,'PLAYTEST.html')).href);
   await page.evaluate(async()=>{await Promise.all([...document.images].map(i=>{i.loading='eager';return i.decode()}));await document.fonts.ready});
   if(target)await page.screenshot({path:path.join(target,'guide-'+width+'.png')});
   const links=await page.locator('a[href]').evaluateAll(items=>items.map(a=>a.href));
   for(const link of links)assert(require('node:fs').existsSync(require('node:url').fileURLToPath(link)),link);
   const all=await page.locator('#actor option').allTextContents();assert.equal(all.length,15);
   let seen=0;
   for(const a of all){await page.selectOption('#actor',a);
    for(const view of ['room','portrait','angles']){
     const btn=page.locator('[data-look="'+view+'"]');
     const absent=view==='portrait'&&['Beetle','Otter','Leopard'].includes(a);
     assert.equal(await btn.isDisabled(),absent);if(absent)continue;
     await btn.click();const link=await page.locator('#cast').evaluate(async el=>{await el.decode();return el.src});
     assert(link.endsWith('/'+a.toLowerCase()+'-'+view+'.jpg'));seen++;
     assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'horizontal overflow '+width);
    }}
   assert.equal(seen,42);profiles.push({width,height,views:seen});await context.close();
  }
  assert.deepEqual(errors,[]);console.log(JSON.stringify({profiles,errors}));
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
