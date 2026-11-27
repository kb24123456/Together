function CalendarPhone({initial='normal',index=0,darkMode=false}){
 const sample=[{id:1,dates:(initial==='normal'?['2026-10-09']:initial==='second'?['2026-10-09','2026-10-10','2026-10-12','2026-10-13','2026-10-16']:['2026-10-09','2026-10-10','2026-10-11','2026-10-12','2026-10-13']),times:[initial==='normal'?'':'09:00'],reminder:initial==='normal'?'none':'at'}];
 const [groups,setGroups]=React.useState(sample);
 const active=1;
 const [month,setMonth]=React.useState(9);
 const [open,setOpen]=React.useState(initial!=='summary');
 const [result,setResult]=React.useState(false);
 const [title,setTitle]=React.useState('给宠物狗喂药');
 const drag=React.useRef(null);
 const current=groups.find(g=>g.id===active);
 const total=groups.reduce((n,g)=>n+g.dates.length*g.times.length,0);
 const multi=total>1;
 const key=d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;
 const first=new Date(2026,month,1),start=new Date(2026,month,1-first.getDay());
 const cells=Array.from({length:42},(_,i)=>{const d=new Date(start);d.setDate(d.getDate()+i);return d});
 const shortDate=s=>{const d=new Date(s+'T12:00:00');return `${d.getMonth()+1}月${d.getDate()}日`};
 function update(fn){setGroups(gs=>gs.map(g=>g.id===active?fn(g):g));}
 function toggleDate(s){update(g=>({...g,dates:g.dates.includes(s)?g.dates.filter(d=>d!==s):[...g.dates,s].sort()}));}
 function beginDrag(e,s){e.preventDefault();const baseline=[...current.dates];const add=!baseline.includes(s);drag.current={start:s,baseline,add};toggleDate(s);e.currentTarget.setPointerCapture(e.pointerId);}
 function moveDrag(e){if(!drag.current)return;const el=document.elementFromPoint(e.clientX,e.clientY)?.closest('[data-day]');if(!el||!e.currentTarget.contains(el))return;const end=el.dataset.day,lo=drag.current.start<end?drag.current.start:end,hi=drag.current.start>end?drag.current.start:end;const a=new Date(lo+'T12:00:00'),b=new Date(hi+'T12:00:00');const next=new Set(drag.current.baseline);while(a<=b){const s=key(a);drag.current.add?next.add(s):next.delete(s);a.setDate(a.getDate()+1)}update(g=>({...g,dates:[...next].sort()}));}
 function addTime(){update(g=>({...g,times:[...g.times,'']}));}
 const times=current.times;
 return <IosFrame darkMode={darkMode}><div className="app" data-phone={index}><div className="nav"><button className="icon-btn" aria-label="取消创建" onClick={()=>{setResult(false);setOpen(true)}}><Icon name="close"/></button><div className="navtitle"><Mascot/><b>{result?'待办':'新建待办'}</b></div><button className="save-btn" aria-label={total>1?`创建 ${total} 条`:'添加任务'} disabled={!title.trim()||!total} onClick={()=>{setOpen(false);setResult(true)}}><Icon name="check"/></button></div>
 {result?<div className="resultbody"><div className="notice"><Icon name="check"/> 已创建 {total} 条任务</div>{groups.flatMap(g=>g.dates.map(date=><section className="resultday" key={g.id+date}><h3>{shortDate(date)}</h3>{g.times.map((time,i)=><div className="taskrow" key={i}><span className="taskcheck"/><div><strong>{title}</strong>{time&&<small>{time}</small>}</div></div>)}</section>))}</div>:<><div className="editor"><textarea className="titleinput" rows="1" aria-label="任务标题" value={title} onChange={e=>setTitle(e.target.value)}/><textarea className="notesinput" rows="1" aria-label="备注" placeholder="添加备注"/><button className="addsub"><Icon name="plus" size={19}/>添加子任务</button></div><div className="attributes"><button className={multi?'selectedchip':''} onClick={()=>setOpen(true)}><Icon name="calendar" size={17}/>{current.dates.length===1?shortDate(current.dates[0]):'日期'}</button>{<><button onClick={()=>setOpen(true)}><Icon name="clock" size={17}/>时间</button><button onClick={()=>setOpen(true)}><Icon name="bell" size={17}/>提醒</button></>}<button className="squarechip" aria-label="紧急"><Icon name="flag" size={17}/></button></div></>}
 {open&&!result&&<><button className="scrim" aria-label="收起日期面板" onClick={()=>setOpen(false)}/><section className="sheet calendar-sheet multi-mode" role="dialog" aria-label="日期安排"><div className="native-calendar"><div className="native-month"><h2>{month+1}月 <span>2026年</span></h2><div className="month-nav"><button aria-label="上个月" onClick={()=>setMonth(m=>m-1)}>‹</button><button className="today" aria-label="今天" onClick={()=>{setMonth(9);update(g=>({...g,dates:g.dates.includes('2026-10-09')?g.dates:[...g.dates,'2026-10-09'].sort()}))}}>Today</button><button aria-label="下个月" onClick={()=>setMonth(m=>m+1)}>›</button></div></div><div className="native-week">{'日一二三四五六'.split('').map(w=><span key={w}>{w}</span>)}</div><div className="native-grid" onPointerMove={moveDrag} onPointerUp={()=>drag.current=null} onPointerCancel={()=>drag.current=null}>{cells.map(d=>{const s=key(d),visible=d.getMonth()===((month%12)+12)%12,selected=current.dates.includes(s);const prev=new Date(d),next=new Date(d);prev.setDate(d.getDate()-1);next.setDate(d.getDate()+1);const left=selected&&d.getDay()!==0&&prev.getMonth()===d.getMonth()&&current.dates.includes(key(prev)),right=selected&&d.getDay()!==6&&next.getMonth()===d.getMonth()&&current.dates.includes(key(next));return visible?<button key={s} data-day={s} aria-label={shortDate(s)} aria-pressed={!!selected} onPointerDown={e=>beginDrag(e,s)} onClick={e=>{if(e.detail===0)toggleDate(s)}} className={(selected?'picked ':'')+(left?'joined-left ':'')+(right?'joined-right ':'')+(s==='2026-10-09'?'today-date':'')}><span>{d.getDate()}</span></button>:<span key={s} className="empty-day"/>})}</div></div>

 <div className="native-settings"><div className="native-setting"><div><Icon name="clock" size={19}/><span>时间</span></div><div className="time-values">{times.map((time,i)=><input key={i} type="time" step="300" aria-label={`时间 ${i+1}`} value={time} onChange={e=>update(g=>({...g,times:g.times.map((t,j)=>j===i?e.target.value:t)}))}/>)}{<button className="inline-add-time" aria-label="添加一次任务" onClick={addTime}><Icon name="plus" size={18}/></button>}</div></div><div className="native-setting"><div><Icon name="bell" size={19}/><span>提醒</span></div><select aria-label="提醒方式" disabled={!times.some(Boolean)} value={current.reminder} onChange={e=>update(g=>({...g,reminder:e.target.value}))}><option value="none">{times.some(Boolean)?'无提醒':'需先设置时间'}</option><option value="at">准时提醒</option><option value="5">提前5分钟</option></select></div></div>
 </section></>}
 </div></IosFrame>
}

function CalendarPreview(){
 const [flow,setFlow]=React.useState(false),[dark,setDark]=React.useState(false),[large,setLarge]=React.useState(false);
 const states=flow?[['normal','交互预览']]:[['normal','单个日期'],['first','连续日期'],['second','零散日期']];
 return <main className={(dark?'dark ':'')+(large?'large':'')}><header className="boardhead"><div><div className="eyebrow">一二 / 日期安排</div><h1>选好日期，就安排好了。</h1></div><div className="boardcontrols"><button onClick={()=>setFlow(!flow)}>{flow?'返回总览':'体验选择'}</button><button onClick={()=>setDark(!dark)}>{dark?'浅色':'深色'}</button><button onClick={()=>setLarge(!large)} aria-label="切换大字号">Aa</button></div></header><div className={'phones '+(flow?'single':'')}>{states.map(([initial,name],i)=><article className="phonecol" key={initial}><div className="caption"><h2>{name}</h2></div><CalendarPhone initial={initial} darkMode={dark} index={i}/></article>)}</div></main>
}
ReactDOM.createRoot(document.getElementById('root')).render(<CalendarPreview/>);
