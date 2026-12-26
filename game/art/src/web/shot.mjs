// node shot.mjs url out.png w h  : waits for window.__done, prints window.__log
import {spawn} from 'node:child_process';import fs from 'node:fs';
const [,,url,out,w=1600,h=900]=process.argv,port=9400+(process.pid%400),prof=`${import.meta.dirname}/prof-${process.pid}`;
const c=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless=new',`--remote-debugging-port=${port}`,`--user-data-dir=${prof}`,'--no-first-run','--use-angle=metal','about:blank'],{stdio:'ignore'});
const bye=x=>{c.kill();setTimeout(()=>{fs.rmSync(prof,{recursive:true,force:true,maxRetries:3});process.exit(x)},500)};setTimeout(()=>{console.log('TIMEOUT');bye(1)},50000);const wait=ms=>new Promise(r=>setTimeout(r,ms));
for(let i=0;i<60;i++){try{await fetch(`http://127.0.0.1:${port}/json/version`);break}catch{await wait(200)}}
const t=await(await fetch(`http://127.0.0.1:${port}/json/new?about:blank`,{method:'PUT'})).json(),ws=new WebSocket(t.webSocketDebuggerUrl);await new Promise(r=>ws.onopen=r);let id=0;const p={};
ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.id)return p[m.id]?.(m.result);if(m.method=='Runtime.exceptionThrown')console.log('EXC',m.params.exceptionDetails.exception?.description);if(m.method=='Runtime.consoleAPICalled')console.log(...m.params.args.map(a=>a.value??a.description));if(m.method=='Log.entryAdded'&&m.params.entry.level=='error')console.log('ERR',m.params.entry.text,m.params.entry.url||'')};
const s=(method,params={})=>new Promise(r=>{p[++id]=r;ws.send(JSON.stringify({id,method,params}))});
await s('Runtime.enable');await s('Log.enable');await s('Page.enable');await s('Emulation.setDeviceMetricsOverride',{width:+w,height:+h,deviceScaleFactor:1,mobile:false});await s('Page.navigate',{url});
for(let i=0;i<150;i++){await wait(250);const o=await s('Runtime.evaluate',{expression:'!!window.__done'});if(o?.result?.value)break}
await wait(300);const g=await s('Page.captureScreenshot');fs.writeFileSync(out,Buffer.from(g.data,'base64'));bye(0);
