// Local HTML artifact renderer and scoped interaction checks; no iOS runtime.
const fs=require('fs'),path=require('path'),assert=require('assert/strict');
const {chromium}=require('../onetwo-launch-film/node_modules/playwright-core');
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
 const page=await browser.newPage({viewport:{width:1150,height:1160}}),errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 await page.goto('file://'+path.join(__dirname,'calendar-motion.html'));
 await page.waitForSelector('.selection-pill');await page.evaluate(()=>document.fonts.ready);
 await page.getByRole('button',{name:'暂停',exact:true}).click();
 const selected=()=>page.locator('.native-grid [aria-pressed="true"]').count();
 const observations=[];
 for(const [t,count,label] of [[.8,1,'press'],[4.4,5,'extend'],[5.9,3,'reverse'],[8.0,5,'release']]){
  await page.evaluate(t=>window.__seek(t),t);await page.waitForTimeout(170);
  assert.equal(await selected(),count);
  assert.equal(await page.locator('.selection-pill').count(),1);
  const rect=await page.locator('.selection-pill').boundingBox();observations.push({t,count,label,width:rect.width});
  await page.locator('.phonecol').screenshot({path:path.join(__dirname,`motion-${label}.png`)});
 }
 assert(observations[1].width>observations[2].width);
 await page.evaluate(()=>window.__seek(4.75));await page.waitForTimeout(170);
 const cursor=await page.locator('.demo-touch').boundingBox(),tip=await page.locator('[data-day="2026-10-15"]').boundingBox();
 assert(Math.abs(cursor.x+cursor.width/2-tip.x-tip.width/2)<1);
 assert(Math.abs(cursor.y+cursor.height/2-tip.y-tip.height/2)<1);
 assert.equal(await page.locator('.calendar-sheet .batch-mode-button').count(),0);
 await page.getByRole('button',{name:'跨周选择',exact:true}).click();
 await page.evaluate(()=>window.__seek(1.4));await page.waitForTimeout(120);
 assert.equal(await selected(),1);
 await page.evaluate(()=>window.__seek(2.1));await page.waitForTimeout(120);
 assert.equal(await selected(),8);
 await page.evaluate(()=>window.__seek(7.9));await page.waitForTimeout(180);
 assert.equal(await selected(),5);assert.equal(await page.locator('.selection-pill').count(),2);
 await page.screenshot({path:path.join(__dirname,'calendar-motion.png'),fullPage:true});
 await page.getByRole('button',{name:'同周延伸与回缩',exact:true}).click();
 await page.evaluate(()=>window.__seek(8.0));await page.waitForTimeout(150);
 await page.getByRole('button',{name:'自己试试',exact:true}).click();
 for(let d=11;d<=15;d++)await page.locator(`[data-day="2026-10-${d}"]`).click();
 assert.equal(await selected(),0);
 const a=await page.locator('[data-day="2026-10-11"]').boundingBox(),b=await page.locator('[data-day="2026-10-15"]').boundingBox(),c=await page.locator('[data-day="2026-10-13"]').boundingBox();
 await page.mouse.move(a.x+a.width/2,a.y+a.height/2);await page.mouse.down();
 await page.mouse.move(b.x+b.width/2,b.y+b.height/2,{steps:24});assert.equal(await selected(),5);
 await page.mouse.move(c.x+c.width/2,c.y+c.height/2,{steps:12});assert.equal(await selected(),3);
 await page.mouse.up();assert.equal(await page.locator('.pressed-date').count(),0);
 await page.getByRole('button',{name:'深色',exact:true}).click();await page.waitForTimeout(120);
 await page.screenshot({path:path.join(__dirname,'calendar-motion-dark.png'),fullPage:true});
 await page.getByRole('button',{name:'浅色',exact:true}).click();
 await page.setViewportSize({width:375,height:1150});
 assert(await page.evaluate(()=>document.documentElement.scrollWidth===innerWidth));
 await page.emulateMedia({reducedMotion:'reduce'});
 assert.equal(await page.locator('.selection-pill').first().evaluate(e=>getComputedStyle(e).transitionDuration),'0s');
 await page.emulateMedia({reducedMotion:'no-preference'});await page.setViewportSize({width:1150,height:1160});
 // Capture the running self-authored scene at its real clock. Preserve elapsed
 // durations in the GIF rather than claiming a measured 60fps export.
 const framesDir=path.join(__dirname,'.motion-frames');fs.mkdirSync(framesDir,{recursive:true});
 await page.getByRole('button',{name:'同周延伸与回缩',exact:true}).click();
 const start=Date.now(),frames=[];
 for(let n=0;Date.now()-start<8700;n++){
  const t=Date.now()-start,file=path.join(framesDir,String(n).padStart(4,'0')+'.png');
  await page.locator('.phonecol').screenshot({path:file});frames.push({file,t});
  const delay=Math.max(0,50-(Date.now()-start-t));if(delay)await page.waitForTimeout(delay);
 }
 fs.writeFileSync(path.join(framesDir,'frames.json'),JSON.stringify(frames));
 assert.deepEqual(errors,[]);
 fs.writeFileSync(path.join(__dirname,'motion-verification.json'),JSON.stringify({errors,observations,crossWeek:true,manualReverse:true,narrowLayout:true,reducedMotion:true,frames:frames.length,scope:'HTML preview only; native haptics and physical-device interaction not tested'},null,2)+'\n');
 await browser.close();console.log(`Motion verified and captured: ${frames.length} frames.`);
})().catch(e=>{console.error(e);process.exit(1)});
