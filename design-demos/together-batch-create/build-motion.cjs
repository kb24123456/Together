const fs=require('fs'),path=require('path'),root=__dirname;
let html=fs.readFileSync(path.join(root,'index.html'),'utf8');
const css=['styles.css','calendar-v2.css','calendar-motion.css'].map(f=>fs.readFileSync(path.join(root,f),'utf8')).join('\n');
const a=html.indexOf('<style>')+7,b=html.indexOf('</style>',a);html=html.slice(0,a)+css+html.slice(b);
const start=html.indexOf('function Phone('),end=html.indexOf('</script></body>',start);
html=html.slice(0,start)+['calendar-motion.jsx','motion-preview.jsx'].map(f=>fs.readFileSync(path.join(root,f),'utf8')).join('\n')+html.slice(end);
html=html.replace('<title>一二 · 批量安排预览</title>','<title>一二 · 日期多选动画</title>');
fs.writeFileSync(path.join(root,'calendar-motion.html'),html);
