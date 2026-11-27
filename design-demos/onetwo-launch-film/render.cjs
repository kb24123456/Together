const fs = require('fs');
const path = require('path');
const { spawn, spawnSync } = require('child_process');
const { chromium } = require('playwright-core');
const ffmpeg = process.env.FILM_FFMPEG || require('ffmpeg-static');
const ffprobe = process.env.FILM_FFPROBE || require('ffprobe-static').path;
const ROOT = __dirname, WIDTH = 1920, HEIGHT = 1080, FPS = 60, DURATION = 25;
const WORK = path.join(ROOT, 'work'), OUT = path.join(ROOT, 'output');
const CHROME = process.env.FILM_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const sampleTimes = [0,1.4,2.8,4.6,7.1,8.1,9.8,12.1,13.6,15.6,18.6,19.8,20.8,21.8,22.5,24.98];
function run(args) {
  const result = spawnSync(ffmpeg, ['-hide_banner','-loglevel','error','-y', ...args], {encoding:'utf8'});
  if (result.status !== 0) throw Error(result.stderr || `FFmpeg exited ${result.status}`);
}
async function createPage(browser, failures) {
  const page = await browser.newPage({viewport:{width:WIDTH,height:HEIGHT},deviceScaleFactor:1});
  page.on('pageerror', error => failures.push(error.message));
  page.on('console', msg => {if(msg.type()==='error') failures.push(msg.text());});
  await page.addInitScript(() => {window.__seekRender=true;window.__recording=true;});
  await page.goto('file://'+path.join(ROOT,'index.html'), {waitUntil:'load'});
  await page.waitForFunction(() => window.__ready === true);
  return page;
}
async function seek(page, time) {
  await page.evaluate(t=>window.__seek(t),time);
  await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(resolve)));
}
async function check(browser) {
  const failures=[], page=await createPage(browser,failures);
  fs.mkdirSync(path.join(OUT,'keyframes'),{recursive:true});
  const assets=await page.evaluate(()=>[...document.images].map(i=>({src:i.getAttribute('src'),ok:i.complete&&i.naturalWidth>0})));
  for(const asset of assets) if(!asset.ok) failures.push('Missing image: '+asset.src);
  for(const time of sampleTimes) {
    await seek(page,time);
    await page.screenshot({path:path.join(OUT,'keyframes',`t-${time.toFixed(2)}.png`)});
  }
  const first=await page.evaluate(()=>{window.__seek(9.8);return document.getElementById('hero-phone').style.transform});
  const repeated=await page.evaluate(()=>{window.__seek(1);window.__seek(24.9);window.__seek(9.8);return document.getElementById('hero-phone').style.transform});
  if(first!==repeated) failures.push('Non-deterministic seek');
  await page.setViewportSize({width:960,height:700});
  await seek(page,24.98);
  const controls=await page.evaluate(()=>({stage:document.getElementById('stage').getBoundingClientRect().toJSON(),ready:window.__ready}));
  await page.close();
  const report={failures,assets:assets.length,sampledSeconds:sampleTimes,deterministicSeek:first===repeated,scaledPreview:controls};
  fs.writeFileSync(path.join(OUT,'qa-browser.json'),JSON.stringify(report,null,2)+'\n');
  if(failures.length) throw Error(failures.join('\n'));
  console.log(`Browser QA passed: ${assets.length} images, ${sampleTimes.length} frames, deterministic reverse seeking.`);
}
async function segment(browser, index, workers) {
  const failures=[],page=await createPage(browser,failures);
  const start=Math.floor(index*FPS*DURATION/workers),end=Math.floor((index+1)*FPS*DURATION/workers);
  const destination=path.join(WORK,`segment-${index}.mp4`);
  const encoder=spawn(ffmpeg,['-hide_banner','-loglevel','error','-y','-f','image2pipe','-vcodec','mjpeg','-framerate',String(FPS),'-i','pipe:0','-an','-c:v','libx264','-preset','medium','-crf','17','-pix_fmt','yuv420p','-r',String(FPS),'-threads','2','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709',destination],{stdio:['pipe','ignore','pipe']});
  let errorText='';encoder.stderr.on('data',data=>errorText+=data.toString());
  const finished=new Promise((resolve,reject)=>{encoder.on('error',reject);encoder.on('exit',code=>code===0?resolve():reject(Error(errorText)));});
  encoder.stdin.on('error',()=>{});
  for(let frame=start;frame<end;frame++) {
    await seek(page,frame/FPS);
    const jpeg=await page.screenshot({type:'jpeg',quality:98,caret:'hide'});
    if(!encoder.stdin.write(jpeg)) await new Promise(resolve=>encoder.stdin.once('drain',resolve));
    if((frame-start)%150===0)console.log(`Segment ${index+1}/${workers}: ${frame-start}/${end-start} frames`);
  }
  encoder.stdin.end();await finished;await page.close();
  if(failures.length)throw Error(failures.join('\n'));
  console.log(`Segment ${index+1}/${workers}: complete (${end-start} frames).`);
  return destination;
}
(async()=>{
  fs.mkdirSync(WORK,{recursive:true});fs.mkdirSync(OUT,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:CHROME,args:['--force-color-profile=srgb']});
  try {
    await check(browser);
    if(process.argv.includes('--check'))return;
    const workers=Number(process.env.FILM_WORKERS||3);
    const segments=await Promise.all(Array.from({length:workers},(_,i)=>segment(browser,i,workers)));
    const listing=path.join(WORK,'concat.txt');
    fs.writeFileSync(listing,segments.map(file=>`file '${file.replace(/'/g,"'\\''")}'`).join('\n')+'\n');
    const silent=path.join(OUT,'onetwo-25s-silent.mp4');
    run(['-f','concat','-safe','0','-i',listing,'-c','copy','-movflags','+faststart',silent]);
    const final=path.join(OUT,'onetwo-25s.mp4');
    run(['-i',silent,'-i',path.join(ROOT,'assets/soundtrack.wav'),'-map','0:v:0','-map','1:a:0','-c:v','copy','-c:a','aac','-b:a','192k','-af','loudnorm=I=-17:TP=-1.5:LRA=9','-t',String(DURATION),'-movflags','+faststart',final]);
    const metadata=spawnSync(ffprobe,['-v','error','-show_format','-show_streams','-of','json',final],{encoding:'utf8'});
    if(metadata.status!==0)throw Error(metadata.stderr);
    const parsed=JSON.parse(metadata.stdout);fs.writeFileSync(path.join(OUT,'qa-media.json'),JSON.stringify(parsed,null,2)+'\n');
    const v=parsed.streams.find(s=>s.codec_type==='video'),a=parsed.streams.find(s=>s.codec_type==='audio');
    if(!v||!a||v.width!==WIDTH||v.height!==HEIGHT||Number(v.nb_frames)!==FPS*DURATION||Math.abs(Number(parsed.format.duration)-DURATION)>.05)throw Error('Output media specification mismatch');
    const decoded=spawnSync(ffmpeg,['-hide_banner','-i',final,'-vf','blackdetect=d=0.1:pix_th=0.03','-af','volumedetect','-f','null','-'],{encoding:'utf8'});
    fs.writeFileSync(path.join(OUT,'qa-decode.txt'),decoded.stderr);
    if(decoded.status!==0||/black_start:/.test(decoded.stderr))throw Error('Decode/black-frame QA failed');
    for(const time of [0,4.6,9.8,15.6,19.8,24.98])run(['-ss',String(time),'-i',final,'-frames:v','1',path.join(OUT,'keyframes',`decoded-${time.toFixed(2)}.png`)]);
    run(['-ss','19.35','-i',final,'-frames:v','1',path.join(OUT,'poster.png')]);
    console.log(`Delivered: ${final}; ${v.nb_frames} frames, ${v.avg_frame_rate}fps, stereo audio.`);
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
