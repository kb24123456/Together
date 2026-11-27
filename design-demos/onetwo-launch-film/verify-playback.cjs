const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { chromium } = require('playwright-core');
(async () => {
  const browser = await chromium.launch({headless:true,executablePath:process.env.FILM_CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
  try {
    const page = await browser.newPage();
    await page.addInitScript(() => {window.__seekRender = true;});
    await page.goto('file://'+path.join(__dirname,'index.html'));
    await page.waitForFunction(() => window.__ready);
    const result = await page.evaluate(async () => {
      const video = document.createElement('video');
      video.src='output/onetwo-25s.mp4';video.muted=true;
      document.body.append(video);
      await new Promise((resolve,reject) => {video.onloadedmetadata=resolve;video.onerror=()=>reject(Error('Media load failed'));});
      const metadata={duration:video.duration,width:video.videoWidth,height:video.videoHeight};
      await video.play();
      await new Promise((resolve,reject) => {
        const timer=setTimeout(()=>reject(Error('Playback timed out')),32000);
        video.onended=()=>{clearTimeout(timer);resolve();};
        video.onerror=()=>{clearTimeout(timer);reject(Error('Playback failed'));};
      });
      return {...metadata,ended:video.ended,currentTime:video.currentTime,error:video.error};
    });
    result.sha256=crypto.createHash('sha256').update(fs.readFileSync(path.join(__dirname,'output/onetwo-25s.mp4'))).digest('hex');
    fs.writeFileSync(path.join(__dirname,'output/qa-playback.json'),JSON.stringify(result,null,2)+'\n');
    if(!result.ended||result.error||result.duration!==25)throw Error('Playback specification mismatch');
    console.log(JSON.stringify(result));
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
