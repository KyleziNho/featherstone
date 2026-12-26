// Do the lane advice, the lanes drawn on the road and the driving line agree?   node game/tools/check-lanes.mjs [scene ...]
// Reads the exported routes and data/roundabouts.js. Exit code 1 when something disagrees.
import fs from 'node:fs'; import path from 'node:path';
const root = path.join(import.meta.dirname, '../..'), win = {}; new Function('window', fs.readFileSync(root + '/data/roundabouts.js', 'utf8'))(win); const RB = win.FS_ROUNDABOUTS;
const want = process.argv.slice(2), names = want.length ? want : ['rio-10', 'rio-5', 'rio-8', 'rio-9', 'rio-6']; let bad = 0, unsure = 0, seen = 0;
const wrong = t => { bad++; console.log('WRONG  web app: ' + t); }, KNOWN = ['left', 'middle', 'right', 'single'], hidden = new Map();
// Lane lines that cannot be seen, or a lane marked not known: then no lane may be given anywhere, not even from the general rule.
const unseen = (r, m) => !!r.arms.find(a => a.id === m.from)?.widens || /lane lines are not clear|cannot be seen|lane not known/i.test(m.note || '') || /not known|clash/.test(m.laneSource || '');
for (const r of RB) for (const m of r.moves) {
  const n = r.arms.find(a => a.id === m.from)?.lanesIn, at = `${r.name}, ${m.from} to ${m.to}`;
  if (unseen(r, m)) { const k = `${r.name}, ${m.from}`; hidden.set(k, (hidden.get(k) || 0) + 1); if (m.lane) wrong(`${at}: lane "${m.lane}" given, but the notes say it cannot be seen`); if (!/not known|clash/.test(m.laneSource || '')) wrong(`${at}: laneSource "${m.laneSource}" does not say the lane is not known`); continue; }
  if (!KNOWN.includes(m.lane)) { wrong(`${at}: lane "${m.lane}" with no reason why it is not known`); continue; }
  if (m.lane === 'middle' && !(n >= 3) || /left|right/.test(m.lane) && !(n >= 2) || m.lane === 'single' && n > 1) wrong(`${at}: advice ${m.lane}, lanesIn ${n}`);
}
for (const [k, n] of hidden) console.log(`unknown web app: ${k}: ${n} move(s) with no lane given`);
new Function('window', fs.readFileSync(root + '/data/routes.js', 'utf8'))(win);
// Quizzes: run the app's own rule on every move. A lane that was not seen must never be asked for.
const app = fs.readFileSync(root + '/app.js', 'utf8'), rule = app.match(/^const laneAsked = (.*);$/m), asked = rule && new Function('return ' + rule[1])(); let asks = 0;
if (!asked || (app.match(/ask: '[^']*lane/gi) || []).length !== 1 || !/laneAsked\(from, mv\) && \{ ask: '[^']*lane/i.test(app)) wrong('app.js: the lane question is not guarded by laneAsked');
else for (const r of RB) for (const m of r.moves) { const a = r.arms.find(a => a.id === m.from); if (!asked(a, m)) continue; asks++; if (!/seen/.test(m.laneSource) || !m.lane) wrong(`${r.name}, ${m.from} to ${m.to}: the quiz scores lane "${m.lane}", which is not confirmed (${m.laneSource})`); }
// Route tips: no lane may be named unless its arrows were seen.
const names1 = /\b(left|right|middle|left-hand|right-hand) lane\b/i;
for (const t of win.FS_ROUTES) t.steps.forEach((s, i) => { const r = RB.find(r => r.id === s.rb), m = r?.moves.find(m => m.from === s.from && m.to === s.to); if ((s.kind === 'roundabout' || r) && !(m?.lane && /seen/.test(m.laneSource)) && names1.test(`${s.say} ${s.tip}`)) wrong(`route ${t.id}, step ${i + 1}: names a lane at ${r?.name || 'a roundabout'}, but it is not confirmed there`); });
console.log(`${asks} moves where a quiz asks for the lane, all from arrows seen in the photo`);
// the web app's arm whose entry is within 25 m of the driving line at s
const nearArm = (rb, d, P, S, s) => { const p = P[Math.max(0, S.findIndex(q => q > s) - 1)], a = rb.arms.filter(x => x.entry).map(x => [x, Math.hypot((x.entry[1] - d.center[1]) * 111320 * Math.cos(d.center[0] * Math.PI / 180) - p[0], (x.entry[0] - d.center[0]) * 111250 - p[1])]).sort((x, y) => x[1] - y[1])[0]; return a && a[1] < 25 ? a[0] : null; };
for (const name of names) {
  const d = JSON.parse(fs.readFileSync(`${root}/game/data/${name}.json`)), P = d.paths[0].P, S = [0]; for (let i = 1; i < P.length; i++) S.push(S[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]));
  for (const e of d.route.events) { const a = e.approach, lane = e.lane; if (!lane && !a) continue; seen++; const hid = RB.find(r => r.id === e.rb), arm0 = hid && nearArm(hid, d, P, S, e.s); if (lane && arm0?.widens) { bad++; console.log(`WRONG  ${name} ${Math.round(e.s)} m ${e.rb}: lane ${lane} given, but it cannot be seen there`); continue; } if (lane === '') { console.log(`unknown ${name} ${Math.round(e.s)} m ${e.rb}: no lane given (${e.laneSource})`); continue; } const at = `${name} ${Math.round(e.s)} m ${e.rb || e.kind}`, say = (k, t) => { k === 'WRONG' ? bad++ : unsure++; console.log(`${k.padEnd(6)} ${at}: ${t}`); };
    const rb = RB.find(r => r.id === e.rb), i0 = Math.max(1, S.findIndex(s => s > e.s - 12)), dir = Math.atan2(P[i0][0] - P[i0 - 1][0], P[i0][1] - P[i0 - 1][1]);
    // the road under the driving line 12 m before the line, and which of its lanes the line is in
    let q = null; for (const w of d.roads) { if (w.service || w.ring) continue; for (let i = 1; i < w.pts.length; i++) { const [x0, y0] = w.pts[i - 1], [x1, y1] = w.pts[i], dx = x1 - x0, dy = y1 - y0, l = Math.hypot(dx, dy) || 1, t = Math.max(0, Math.min(1, ((P[i0][0] - x0) * dx + (P[i0][1] - y0) * dy) / l / l)), ex = P[i0][0] - x0 - dx * t, ey = P[i0][1] - y0 - dy * t, far = Math.hypot(ex, ey), c = Math.cos(Math.atan2(dx, dy) - dir); if (far < w.half + 1 && Math.abs(c) > .8 && (!q || far < q.far)) q = { w, far, side: (ex * dy - ey * dx) / l * Math.sign(c) }; } }
    const n = a?.n ?? (q?.w.oneway ? q.w.lanes || 1 : 1), idx = q?.w.oneway && n > 1 && q.w.lanes === n ? Math.max(0, Math.min(n - 1, Math.floor((q.side + q.w.half) / (2 * q.w.half / n)))) : null;
    if (lane === 'middle' && n < 3) say('WRONG', `advice middle, but ${n} lane(s) drawn`); else if (a && lane && lane !== 'single' && a.mine !== { left: 0, middle: Math.floor((n - 1) / 2), right: n - 1 }[lane]) say('WRONG', `advice ${lane}, but approach.mine is ${a.mine} of ${n}`);
    if (lane === 'single' && n > 1) say('WRONG', `advice single lane, but ${n} lanes drawn`);
    if (/left|right/.test(lane || '') && n < 2) say('UNSURE', `advice ${lane}, but only one lane is drawn (${q?.w.name || 'road'}${q ? `, half width ${q.w.half} m, ${q.w.oneway ? 'one-way' : 'two-way'}` : ''}): lane choice cannot be marked`);
    if (a && idx !== null && idx !== a.mine) say('WRONG', `driving line is in lane ${idx} of ${n}, but approach.mine is ${a.mine}`);
    if (rb && lane) { const arm = nearArm(rb, d, P, S, e.s); if (arm && arm.lanesIn !== n) say('UNSURE', `web app says ${arm.lanesIn} lane(s) in at ${arm.id}, the road has ${n}`); }
  }
}
console.log(`${seen} places looked at, ${bad} wrong, ${unsure} unsure`); process.exitCode = bad ? 1 : 0;
