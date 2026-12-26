// Do the lane advice, the lanes drawn on the road and the driving line agree?   node game/tools/check-lanes.mjs [scene ...]
// Reads the exported routes and data/roundabouts.js. Exit code 1 when something disagrees.
import fs from 'node:fs'; import path from 'node:path';
const root = path.join(import.meta.dirname, '../..'), win = {}; new Function('window', fs.readFileSync(root + '/data/roundabouts.js', 'utf8'))(win); const RB = win.FS_ROUNDABOUTS;
const want = process.argv.slice(2), names = want.length ? want : ['rio-10', 'rio-5', 'rio-8', 'rio-9', 'rio-6']; let bad = 0, unsure = 0, seen = 0;
const flares = new Map(); for (const r of RB) for (const m of r.moves) { const n = r.arms.find(a => a.id === m.from)?.lanesIn; if (m.lane && n < 2 && m.lane !== 'single' && /widens/.test(m.note || '')) { flares.set(`${r.name}, ${m.from}`, (flares.get(`${r.name}, ${m.from}`) || 0) + 1); continue; } if (m.lane === 'middle' && !(n >= 3) || /left|right/.test(m.lane) && !(n >= 2) || m.lane === 'single' && n > 1) { bad++; console.log(`WRONG  web app: ${r.name}, ${m.from} to ${m.to}: advice ${m.lane}, lanesIn ${n}`); } }
for (const [k, n] of flares) { unsure++; console.log(`UNSURE web app: ${k}: the road widens but no lane lines can be seen. ${n} moves have a general-rule lane, and the app says "One lane in"`); }
for (const name of names) {
  const d = JSON.parse(fs.readFileSync(`${root}/game/data/${name}.json`)), P = d.paths[0].P, S = [0]; for (let i = 1; i < P.length; i++) S.push(S[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]));
  for (const e of d.route.events) { const a = e.approach, lane = e.lane; if (!lane && !a) continue; seen++; if (lane === '') { console.log(`unknown ${name} ${Math.round(e.s)} m ${e.rb}: no lane given (${e.laneSource})`); continue; } const at = `${name} ${Math.round(e.s)} m ${e.rb || e.kind}`, say = (k, t) => { k === 'WRONG' ? bad++ : unsure++; console.log(`${k.padEnd(6)} ${at}: ${t}`); };
    const rb = RB.find(r => r.id === e.rb), i0 = Math.max(1, S.findIndex(s => s > e.s - 12)), dir = Math.atan2(P[i0][0] - P[i0 - 1][0], P[i0][1] - P[i0 - 1][1]);
    // the road under the driving line 12 m before the line, and which of its lanes the line is in
    let q = null; for (const w of d.roads) { if (w.service || w.ring) continue; for (let i = 1; i < w.pts.length; i++) { const [x0, y0] = w.pts[i - 1], [x1, y1] = w.pts[i], dx = x1 - x0, dy = y1 - y0, l = Math.hypot(dx, dy) || 1, t = Math.max(0, Math.min(1, ((P[i0][0] - x0) * dx + (P[i0][1] - y0) * dy) / l / l)), ex = P[i0][0] - x0 - dx * t, ey = P[i0][1] - y0 - dy * t, far = Math.hypot(ex, ey), c = Math.cos(Math.atan2(dx, dy) - dir); if (far < w.half + 1 && Math.abs(c) > .8 && (!q || far < q.far)) q = { w, far, side: (ex * dy - ey * dx) / l * Math.sign(c) }; } }
    const n = a?.n ?? (q?.w.oneway ? q.w.lanes || 1 : 1), idx = q?.w.oneway && n > 1 && q.w.lanes === n ? Math.max(0, Math.min(n - 1, Math.floor((q.side + q.w.half) / (2 * q.w.half / n)))) : null;
    if (lane === 'middle' && n < 3) say('WRONG', `advice middle, but ${n} lane(s) drawn`); else if (a && lane && lane !== 'single' && a.mine !== { left: 0, middle: Math.floor((n - 1) / 2), right: n - 1 }[lane]) say('WRONG', `advice ${lane}, but approach.mine is ${a.mine} of ${n}`);
    if (lane === 'single' && n > 1) say('WRONG', `advice single lane, but ${n} lanes drawn`);
    if (/left|right/.test(lane || '') && n < 2) say('UNSURE', `advice ${lane}, but only one lane is drawn (${q?.w.name || 'road'}${q ? `, half width ${q.w.half} m, ${q.w.oneway ? 'one-way' : 'two-way'}` : ''}): lane choice cannot be marked`);
    if (a && idx !== null && idx !== a.mine) say('WRONG', `driving line is in lane ${idx} of ${n}, but approach.mine is ${a.mine}`);
    if (rb && lane) { const p = P[Math.max(0, S.findIndex(s => s > e.s) - 1)], arm = rb.arms.map(x => [x, x.entry && Math.hypot((x.entry[1] - d.center[1]) * 111320 * Math.cos(d.center[0] * Math.PI / 180) - p[0], (x.entry[0] - d.center[0]) * 111250 - p[1])]).filter(x => x[1] !== undefined && x[1] !== null).sort((x, y) => x[1] - y[1])[0]; if (arm && arm[1] < 25 && arm[0].lanesIn !== n) say('UNSURE', `web app says ${arm[0].lanesIn} lane(s) in at ${arm[0].id}, the road has ${n}`); }
  }
}
console.log(`${seen} places looked at, ${bad} wrong, ${unsure} unsure`); process.exitCode = bad ? 1 : 0;
