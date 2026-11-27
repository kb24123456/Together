const MOTION_DURATION=8.4;
const MOTION_KEYS=[
 {t:0,day:11,down:false},{t:.55,day:11,down:true},
 {t:1.1,day:11,down:true},{t:1.85,day:12,down:true},
 {t:2.6,day:13,down:true},{t:3.35,day:14,down:true},
 {t:4.1,day:15,down:true},{t:4.75,day:15,down:true},
 {t:5.3,day:14,down:true},{t:5.85,day:13,down:true},
 {t:6.4,day:14,down:true},{t:6.95,day:15,down:true},
 {t:7.35,day:15,down:false},{t:8.4,day:15,down:false}
];
const CROSS_KEYS=[
 {t:0,day:9,down:false},{t:.55,day:9,down:true},
 {t:1.1,day:9,down:true},{t:2.6,day:16,down:true},
 {t:3.35,day:15,down:true},{t:4.1,day:14,down:true},
 {t:4.85,day:13,down:true},{t:6.0,day:13,down:true},
 {t:7.35,day:13,down:false},{t:8.4,day:13,down:false}
];
function dayKey(day){return '2026-10-'+String(day).padStart(2,'0')}
function sampleMotion(t,cross){
 const keys=cross?CROSS_KEYS:MOTION_KEYS;
 let i=0;while(i+1<keys.length&&keys[i+1].t<=t)i++;
 const a=keys[i],b=keys[Math.min(i+1,keys.length-1)];
 const mix=a===b?0:Math.min(1,Math.max(0,(t-a.t)/(b.t-a.t)));
 const pos=d=>({col:(d+3)%7,row:Math.floor((d+3)/7)});
 const pa=pos(a.day),pb=pos(b.day);
 const x=pa.col+(pb.col-pa.col)*mix,y=pa.row+(pb.row-pa.row)*mix;
 const day=Math.round(y)*7+Math.round(x)-3;
 const start=keys[0].day,dates=t<.55?[dayKey(start)]:Array.from({length:Math.abs(day-start)+1},(_,n)=>dayKey(Math.min(day,start)+n));
 return {dates,focus:dayKey(day),down:a.down,x,y,t};
}
function MotionPreview(){
 const [dark,setDark]=React.useState(false),[cross,setCross]=React.useState(false),[manual,setManual]=React.useState(false),[playing,setPlaying]=React.useState(true),[time,setTime]=React.useState(0),[generation,setGeneration]=React.useState(0),[slow,setSlow]=React.useState(false);
 const clock=React.useRef({time:0,last:0});
 const reduced=React.useMemo(()=>window.matchMedia('(prefers-reduced-motion: reduce)').matches,[]);
 React.useEffect(()=>{if(reduced)setPlaying(false)},[reduced]);
 React.useEffect(()=>{let raf;clock.current.last=performance.now();function tick(now){const dt=(now-clock.current.last)/1000;clock.current.last=now; if(playing&&!manual&&!window.__motionExport){clock.current.time=Math.min(MOTION_DURATION,clock.current.time+dt*(slow?.4:1));setTime(clock.current.time);if(clock.current.time>=MOTION_DURATION)setPlaying(false);}raf=requestAnimationFrame(tick)}raf=requestAnimationFrame(tick);return()=>cancelAnimationFrame(raf)},[playing,manual,slow]);
 const frame=React.useMemo(()=>sampleMotion(time,cross),[time,cross]);
 React.useEffect(()=>{window.__seek=t=>{clock.current.time=t;setTime(t);setPlaying(false)};return()=>delete window.__seek},[]);
 function replay(nextCross=cross){setCross(nextCross);setManual(false);clock.current.time=0;setTime(0);setPlaying(true);setGeneration(g=>g+1)}
 const phase=time<.55?'按下日期':time<4.75?'胶囊随手指延伸':time<6.0?'回拖，范围自然缩回':time<7.35?'继续延伸': '松手，选中状态停稳';
 return <main className={'motion-board '+(dark?'dark':'')}><header className="boardhead"><div><div className="eyebrow">一二 / 日期多选微交互</div><h1>顺着手指，铺开日期。</h1></div><div className="boardcontrols"><button onClick={()=>setDark(!dark)}>{dark?'浅色':'深色'}</button></div></header><div className="motion-layout"><article className="phonecol"><div className="caption"><h2>{manual?'手动体验':'动画预览'}</h2></div><CalendarPhone key={generation} initial="normal" darkMode={dark} demoFrame={manual?null:frame} onInteract={()=>{setManual(true);setPlaying(false)}}/></article><aside className="motion-controls"><div className="motion-phase" aria-live="polite">{manual?'直接点按或拖动日历':phase}</div><p>胶囊逐格连接，反向拖动沿原路收回。<br/>日期数字和日历布局保持稳定。</p><div className="play-controls"><button className="primary-play" onClick={()=>time>=MOTION_DURATION?replay():setPlaying(!playing)} disabled={manual}>{playing?'暂停':'播放'}</button><button onClick={()=>replay()}>重播</button><button onClick={()=>{setManual(!manual);setPlaying(false)}}>{manual?'返回动画':'自己试试'}</button></div><label className="scrub-label">动画进度<input type="range" min="0" max={MOTION_DURATION} step=".01" value={time} disabled={manual} aria-label="动画进度" onChange={e=>{const t=Number(e.target.value);clock.current.time=t;setTime(t);setPlaying(false)}}/></label><div className="demo-options"><button aria-pressed={!cross} onClick={()=>replay(false)}>同周延伸与回缩</button><button aria-pressed={cross} onClick={()=>replay(true)}>跨周选择</button><button aria-pressed={slow} onClick={()=>setSlow(!slow)}>慢放</button></div><p className="preview-note">触点与播放控件用于展示动画。<br/>触觉反馈需在后续真机版本体验。</p></aside></div></main>
}
ReactDOM.createRoot(document.getElementById('root')).render(<MotionPreview/>);
