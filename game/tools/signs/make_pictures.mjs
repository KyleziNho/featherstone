// Cuts the official sign pictures out of their white background, once.   node make_pictures.mjs <folder with the unzipped gov.uk JPG sets>
// Source: gov.uk "Traffic sign images" (Crown copyright, Open Government Licence v3.0). Nothing is redrawn: only the background goes,
// and on 670 and 629.2A the example number is blanked, because export.mjs writes the real number there in the Transport alphabet.
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { execFileSync } from 'node:child_process'; import { pathToFileURL } from 'node:url';
const IN = process.argv[2], OUT = import.meta.dirname, CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const LIST = [ // our name, file, outline, areas to blank (fractions of the plate)
  ['602', 'regulatory-signs/602', 'tri'], ['606', 'regulatory-signs/606', 'disc'], ['610', 'regulatory-signs/610', 'disc'], ['611.1', 'regulatory-signs/611.1', 'disc'],
  ['670', 'speed-limit-signs/670', 'disc', [[.1, .27, .8, .46]]], ['670V20', 'speed-limit-signs/670V20', 'disc'], ['670V30', 'speed-limit-signs/670V30', 'disc'], ['670V40', 'speed-limit-signs/670', 'disc'], ['670V50', 'speed-limit-signs/670V50', 'disc'], ['671', 'speed-limit-signs/671', 'disc'],
  ['510', 'warning-signs/510', 'tri'], ['512', 'warning-signs/512', 'tri'], ['512L', 'warning-signs/512L', 'tri'], ['543', 'warning-signs/543', 'tri'],
  ['629.2A', 'low-bridge-signs/629.2A', 'disc', [[.1, .225, .315, .3], [.585, .225, .315, .3], [.1, .272, .8, .45]]], ['970', 'bus-and-cycle-signs/970', 'box']];
const src = LIST.map(([n, f, o, blank]) => ({ n, o, blank: blank || [], uri: 'data:image/jpeg;base64,' + fs.readFileSync(path.join(IN, f + '.jpg')).toString('base64') }));
const page = `<body><script>const L=${JSON.stringify(src)};
Promise.all(L.map(l=>new Promise(r=>{const i=new Image();i.onload=()=>{l.i=i;r()};i.src=l.uri}))).then(()=>{document.body.innerHTML=L.map(l=>{
 const W=l.i.width,H=l.i.height,c=document.createElement('canvas');c.width=W;c.height=H;const g=c.getContext('2d',{willReadFrequently:true});g.drawImage(l.i,0,0);const D=g.getImageData(0,0,W,H),d=D.data;
 let x0=W,x1=0,y0=H,y1=0;for(let y=0;y<H;y++)for(let x=0;x<W;x++){const k=(y*W+x)*4;if(Math.min(d[k],d[k+1],d[k+2])<200){x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y)}}
 if(l.o==='tri'){const out=new Uint8Array(W*H),q=[0,W-1,(H-1)*W,H*W-1];for(let x=0;x<W;x++)q.push(x,(H-1)*W+x);for(let y=0;y<H;y++)q.push(y*W,y*W+W-1);while(q.length){const p=q.pop();if(out[p]||d[p*4+1]<130)continue;out[p]=1;const x=p%W,y=p/W|0;if(x)q.push(p-1);if(x<W-1)q.push(p+1);if(y)q.push(p-W);if(y<H-1)q.push(p+W)}
  const mid=((y0+3)*W+((x0+x1)>>1))*4,R=[d[mid],d[mid+1],d[mid+2]];for(let p=0;p<W*H;p++){const x=p%W,y=p/W|0;if(out[p]){d[p*4+3]=Math.max(0,Math.min(255,255*(255-d[p*4+1])/(255-R[1])));if(d[p*4+3]<28)d[p*4+3]=0;d[p*4]=R[0];d[p*4+1]=R[1];d[p*4+2]=R[2]}else{let e=false;for(let a=-2;a<3&&!e;a++)for(let b=-2;b<3;b++)if(out[p+a*W+b]){e=true;break}if(e){d[p*4]=R[0];d[p*4+1]=R[1];d[p*4+2]=R[2]}}}g.putImageData(D,0,0)}
 const w=x1-x0+1,h=y1-y0+1,o=document.createElement('canvas');o.width=w;o.height=h;const q=o.getContext('2d');if(l.o==='disc'){q.beginPath();q.ellipse(w/2,h/2,w/2-.6,h/2-.6,0,0,7);q.clip()}q.drawImage(c,-x0,-y0);
 q.fillStyle='#fff';q.beginPath();q.arc(w/2,h/2,w*.392,0,7);q.clip();for(const b of l.blank)q.fillRect(b[0]*w,b[1]*h,b[2]*w,b[3]*h);return '<p>'+l.n+'|'+w+'x'+h+'|'+o.toDataURL('image/png').slice(22)+'</p>'}).join('')});</script></body>`;
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'fs-cut-')); fs.writeFileSync(tmp + '/a.html', page);
const out = execFileSync(CHROME, ['--headless=new', '--disable-gpu', '--no-first-run', `--user-data-dir=${tmp}/p`, '--virtual-time-budget=8000', '--dump-dom', pathToFileURL(tmp + '/a.html').href], { maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'ignore'] }).toString();
for (const m of out.matchAll(/<p>([^|<]+)\|([^|]+)\|([^<]+)<\/p>/g)) { fs.writeFileSync(`${OUT}/${m[1]}.png`, Buffer.from(m[3], 'base64')); console.log(m[1], m[2]); }
fs.rmSync(tmp, { recursive: true, force: true });
