// Stage 1 robot: checks the sim's geometry without graphics.   node tools/check-world.mjs [--only id,id] [--json out.json] [-v]
// Every roundabout move and every practice route is driven as a line, and compared with the dataset and with solid objects.
import fs from 'node:fs';
import { geo, RB, ROUTES, loadOsm, buildWorld, solids, filletsOnly } from './lib-world.mjs';
const { RoadMap, headingAt, angDiff, laneFor, defaultLane, segNear, segHit, DEG } = geo;
const arg = k => { const i = process.argv.indexOf('--' + k); return i < 0 ? null : process.argv[i + 1]; }, V = process.argv.includes('-v');
const only = arg('only')?.split(','), osm = loadOsm(), RADIUS = +(arg('radius') || 600), CAR = .88;
const tests = {}, faults = [];
const ok = (check, pass, id, detail, sev = 2) => { const t = tests[check] ||= { pass: 0, fail: 0 }; if (pass) t.pass++; else { t.fail++; faults.push({ check, id, sev, detail }); } return pass; };
const ll = (m, x, y) => m.proj.from(x, y).map(v => v.toFixed(6)).join(',');
const motorway = e => /^motorway/.test(e.way.tags.highway);
const onRoad = (m, w, x, y, h) => !!m.covered(x, y, null, 0, h) || (w ? w.inFillet(x, y) : false) || m.rings.some(r => r.mini && Math.hypot(x - r.c[0], y - r.c[1]) < 6.6);
// Runs of consecutive bad samples, so one fault is one line
function runs(P, bad) { const o = []; let r = null; P.forEach((p, i) => { const b = bad(p, i); if (b) { if (!r) o.push(r = { i, n: 0, worst: b, at: p }); r.n++; if (b.v > r.worst.v) { r.worst = b; r.at = p; } } else r = null; }); return o; }

export function checkPath(m, w, S, path, edges, id, trim = 12) {
  const P = path.P, side = (i, o) => { const a = P[Math.max(0, i - 1)], b = P[Math.min(P.length - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [P[i][0] - (b[1] - a[1]) / l * o, P[i][1] + (b[0] - a[0]) / l * o]; };
  const inside = i => i > trim && i < P.length - trim;
  let c = runs(P, (p, i) => inside(i) && !onRoad(m, w, p[0], p[1], p[2]) && { v: 1 });
  ok('line on tarmac', !c.length, id, c.map(r => `centre of car off the road for ${r.n} m at ${ll(m, ...r.at)}`).join('; '), 1);
  for (const [nm, s] of [['left', 1], ['right', -1]]) { c = runs(P, (p, i) => inside(i) && onRoad(m, w, p[0], p[1], p[2]) && !onRoad(m, w, ...side(i, s * CAR), p[2]) && { v: 1 }).filter(r => r.n > 1); ok('wheels on tarmac', !c.length, id, c.map(r => `${nm} wheels off for ${r.n} m at ${ll(m, ...r.at)}`).join('; '), 3); }
  c = runs(P, (p, i) => inside(i) && Math.abs(path.K[i]) > 1 / 4.2 && { v: Math.abs(path.K[i]) }); ok('line is steerable', !c.length, id, c.map(r => `radius ${(1 / r.worst.v).toFixed(1)} m at ${ll(m, ...r.at)}`).join('; '), 2);
  // two-way roads: keep left of the centre line, away from corners
  c = []; for (const e of edges) {
    if (e.way.oneway || e.way.lanes === 1 || e.L < 40) continue; const E = e.pts; let S0 = 0; const cum = [0]; for (let i = 1; i < E.length; i++) cum.push(S0 += Math.hypot(E[i][0] - E[i - 1][0], E[i][1] - E[i - 1][1]));
    const bad = runs(P, (p, pi) => { const pd = Math.atan2(P[Math.min(P.length - 1, pi + 1)][0] - P[Math.max(0, pi - 1)][0], P[Math.min(P.length - 1, pi + 1)][1] - P[Math.max(0, pi - 1)][1]); let eh = 0, b = 1e9, s = 0, lat = 0, dh = 0; for (let i = 1; i < E.length; i++) { const [d, t] = segNear(p[0], p[1], E[i - 1], E[i]); if (d < b) { b = d; s = cum[i - 1] + t * (cum[i] - cum[i - 1]); lat = Math.sign((E[i][0] - E[i - 1][0]) * (p[1] - E[i - 1][1]) - (E[i][1] - E[i - 1][1]) * (p[0] - E[i - 1][0])) * d; dh = e.h[i - 1] - p[2]; eh = Math.atan2(E[i][0] - E[i - 1][0], E[i][1] - E[i - 1][1]); } } return Math.abs(angDiff(eh, pd)) < 1 && b < e.way.half && s > 16 && s < e.L - 16 && Math.abs(dh) < 2 && lat < .5 && { v: 1 - lat }; });
    for (const r of bad) if (r.n > 2) c.push(`on or over the centre line of ${e.way.tags.name || e.way.id} for ${r.n} m at ${ll(m, ...r.at)}`);
  }
  ok('keeps left on two-way roads', !c.length, id, c.join('; '), 1);
  if (S) {
    const hits = new Map(); P.forEach((p, i) => { if (!inside(i)) return; for (const q of S.near(p[0], p[1])) { if (q.hi < p[2] + .06 || q.lo > p[2] + 1.7) continue; const [d] = segNear(p[0], p[1], q.a, q.b); if (d < CAR + .05) { const k = q.tag, o = hits.get(k); if (!o || d < o.d) hits.set(k, { d, at: p, n: (o?.n || 0) + 1 }); else o.n++; } } });
    ok('no solid object in the lane', !hits.size, id, [...hits].map(([k, o]) => `${k} ${o.d.toFixed(2)} m from the car's line at ${ll(m, ...o.at)} (${o.n} touches)`).join('; '), 1);
  }
  c = runs(P, (p, i) => i && Math.abs(P[i][2] - P[i - 1][2]) > .12 && { v: Math.abs(P[i][2] - P[i - 1][2]) }); ok('no steps in road height', !c.length, id, c.map(r => `${r.worst.v.toFixed(2)} m jump at ${ll(m, ...r.at)}`).join('; '), 1);
}
// Exits passed on the ring, the way the dataset counts them (car parks and drives left out)
function countExits(m, ring, edges, isArm = () => false) { let n = 0, svc = 0; const names = [], i0 = edges.findIndex(e => ring.set.has(e.b)); if (ring.mini) return null; for (let i = i0; i < edges.length - 1; i++) { const node = edges[i].b; if (!ring.set.has(node)) break; if (i > i0 || !edges[i + 1].ringOf(ring)) for (const o of m.out.get(node) || []) if (!o.ringOf(ring)) { if (o.way.service && !isArm(o)) svc++; else { n++; names.push(o.way.tags.name || o.way.tags.ref || o.way.tags.highway); } } if (!edges[i + 1].ringOf(ring)) break; } return { n, svc, names }; }
function miniExits(m, ring, a, b) { // clockwise from the entry arm
  const n = ring.nodes[0], base = headingAt(a.pts, 1) + Math.PI, L = (m.out.get(n) || []).filter(e => !e.way.service).map(e => ({ e, a: (angDiff(headingAt(e.pts, 0), base) + 2 * Math.PI) % (2 * Math.PI) })).map(q => (q.a < .05 ? q.a += 2 * Math.PI : 0, q)).sort((p, q) => p.a - q.a); return { n: L.findIndex(q => q.e === b) + 1, svc: 0, names: L.map(q => q.e.way.tags.name) }; }
const nearestEdge = (list, m, pt, pick) => { let b = null, bd = 1e9; for (const q of list) { const n = m.pos.get(pick(q)), d = Math.hypot(n[0] - pt[0], n[1] - pt[1]); if (d < bd) { bd = d; b = q; } } return b && { e: b, d: bd }; };

const worldFaults = (m, w, id) => {
  // Bridges: whatever OSM puts on a higher layer must really be higher, with room for a car, and M54 must not be missing
  const seen = new Set(); for (const a of m.ways) { if (!a.tags.bridge) continue; for (const b of m.ways) { if (a === b || a.nodes.some(n => b.nodes.includes(n)) || a.service || b.service) continue; for (let i = 1; i < a.pts.length; i++) for (let j = 1; j < b.pts.length; j++) if (segHit(a.pts[i - 1], a.pts[i], b.pts[j - 1], b.pts[j])) { const k = a.id + '/' + b.id; if (seen.has(k)) continue; seen.add(k); const gap = a.h[i] - b.h[j], la = +a.tags.layer || 1, lb = +b.tags.layer || (b.tags.bridge ? 1 : 0); if (la === lb) continue; ok('bridge clearance', (la > lb ? gap : -gap) > 3.5 || b.under, id, `${a.tags.name || a.tags.ref} should pass ${la > lb ? 'over' : 'under'} ${b.tags.name || b.tags.ref || b.tags.highway}, height gap ${gap.toFixed(1)} m at ${ll(m, ...a.pts[i])}`, 1); } } }
  for (const x of m.ways) if (x.under) ok('motorway drawn', false, id, `${x.tags.ref || x.tags.highway} way ${x.id} is hidden (under)`, 2);
  // Signs: facing the driver, on the correct side, right number
  for (const s of w.posts || []) {
    const [a, b, , d] = s.quad, nx = (b[1] - a[1]) * (d[2] - a[2]), ny = -(b[0] - a[0]) * (d[2] - a[2]), nl = Math.hypot(nx, ny) || 1; // quad normal in plan
    const facing = -(nx * Math.sin(s.face) + ny * Math.cos(s.face)) / nl; ok('sign face points at its driver', facing > .9, id, `${s.id} at ${ll(m, s.x, s.y)}`, 1);
    { const over = [a, b].filter(q => m.covered(q[0], q[1], null, .1, s.z)); ok('sign clear of the road', !over.length, id, `${s.id} board overhangs the road at ${ll(m, s.x, s.y)}`, 2); }
    if (/^st/.test(s.id)) continue;
    let best = null, bd = 1e9; for (const e of m.edges) { if (e.way.under) continue; for (let i = 1; i < e.pts.length; i++) { const p = e.pts[i - 1], q = e.pts[i]; if (Math.abs(p[0] - s.x) > 80 || Math.abs(p[1] - s.y) > 80) continue; const dir = Math.atan2(q[0] - p[0], q[1] - p[1]); if (Math.abs(angDiff(dir, s.face)) > .8) continue; const [dd] = segNear(s.x, s.y, p, q); const g = dd - e.way.half + (e.way.service ? 2 : 0); if (g < bd) { bd = g; best = { e, lat: Math.sign((q[0] - p[0]) * (s.y - p[1]) - (q[1] - p[1]) * (s.x - p[0])), dd }; } } }
    if (/^cv|^tl|^kl/.test(s.id)) continue; if (!ok('sign has a road to face', best && bd < 8, id, `${s.id} at ${ll(m, s.x, s.y)}, nearest matching road ${bd.toFixed(1)} m away`, 3)) continue;
    if (/^(gw|ra|ads|sg|b)/.test(s.id)) ok('sign on the left', best.lat > 0, id, `${s.id} on the right of ${best.e.way.tags.name || best.e.way.id} at ${ll(m, s.x, s.y)}`, 2);
    if (/^l\d/.test(s.id)) ok('limit sign matches the road', best.e.way.limit === +s.id.slice(1) || m.edges.some(e => e.way.limit === +s.id.slice(1) && e.pts.some((p, i) => i && segNear(s.x, s.y, e.pts[i - 1], p)[0] < e.way.half + 4 && Math.abs(angDiff(Math.atan2(p[0] - e.pts[i - 1][0], p[1] - e.pts[i - 1][1]), s.face)) < .6)), id, `sign ${s.id.slice(1)} beside ${best.e.way.tags.name || best.e.way.id} (${best.e.way.limit || 'unknown'}) at ${ll(m, s.x, s.y)}`, 1);
  }
};
// Limit changes a driver meets must be signed, facing them, within 30 m of the change
function checkLimits(m, w, edges, id) { let cur = 0; const out = []; edges.forEach((e, i) => { if (e.way.service || e.way.ring) return; const l = e.way.limit; if (!l) return; if (cur && l !== cur && e.L > 6) { const p = e.pts[0], d = headingAt(e.pts, 0); const hit = (w.posts || []).some(s => s.id === 'l' + l && Math.hypot(s.x - p[0], s.y - p[1]) < 45 && Math.abs(angDiff(s.face, d)) < .9); out.push({ hit, t: `${cur} to ${l} on ${e.way.tags.name || e.way.id}${edges[i - 1]?.way.ring ? ' (leaving a roundabout)' : ''} at ${ll(m, ...p)}` }); } cur = l; }); const b = out.filter(o => !o.hit); ok('limit change is signed', !b.length, id, 'no sign: ' + b.map(o => o.t).join('; '), 1); }

const stats = {};
for (const r of RB) {
  if (r.trueRoundabout === false || only && !only.includes(r.id)) continue;
  const m = new RoadMap(osm, ...r.center, RADIUS), w = await buildWorld(m), S = solids(w);
  const ring = m.rings.slice().sort((a, b) => Math.hypot(...a.c) - Math.hypot(...b.c))[0];
  if (!ok('roundabout found', ring && Math.hypot(...ring.c) < 30, r.id, ring ? `nearest is ${Math.hypot(...ring.c).toFixed(0)} m away` : 'none', 1)) continue;
  ok('mini flag agrees', ring.mini === !!r.mini, r.id, `sim ${ring.mini}, data ${r.mini}`, 2);
  let area = 0; ring.line.forEach((p, i) => { const q = ring.line[(i + 1) % ring.line.length]; area += p[0] * q[1] - q[0] * p[1]; }); ok('ring runs clockwise', area < 0, r.id, 'anticlockwise', 1);
  worldFaults(m, w, r.id);
  { const shown = m.arms(ring).filter(a => a.exit && !a.service), want = r.arms.filter(a => a.exit); ok('direction sign shows every exit', shown.length === want.length, r.id, `sign shows ${shown.length} (${shown.map(a => a.ref || a.name).join(', ')}), dataset has ${want.length} (${want.map(a => a.name).join(', ')})`, 1); }
  const ins = ring.nodes.flatMap(n => (m.inn.get(n) || []).filter(e => !e.ringOf(ring))), outs = ring.nodes.flatMap(n => (m.out.get(n) || []).filter(e => !e.ringOf(ring)));
  const armOf = id => r.arms.find(a => a.id === id), near = (L, a, k, inn) => { const B = a.bearing * DEG, P0 = m.proj.to(...(a[k] || a.entry || a.exit)); let b = null, bs = 1e9; for (const e of L) { const n = m.pos.get(inn ? e.b : e.a), far = geo.along(e.pts, inn ? -25 : 25), db = Math.abs(angDiff(Math.atan2(far[0] - ring.c[0], far[1] - ring.c[1]), B)), s = Math.hypot(n[0] - P0[0], n[1] - P0[1]) + db * (ring.mini ? 40 : 25) + (e.way.service ? 8 : 0); if (s < bs) { bs = s; b = e; } } return { e: b, s: bs }; };
  for (const v of r.moves) {
    const id = `${r.id} ${v.from}>${v.to}`, A = armOf(v.from), Bm = armOf(v.to); if (!ok('arms exist in data', A && Bm, id, 'missing arm', 2)) continue;
    const a = near(ins, A, 'entry', true), b = near(outs, Bm, 'exit', false); if (!ok('arms exist in sim', a.e && b.e, id, 'no matching road in the sim', 1)) continue;
    let mid; if (ring.mini) mid = [a.e, b.e]; else mid = m.route(a.e, null, { toEdge: b.e });
    if (!ok('path exists', !!mid, id, 'the sim finds no way round', 1)) continue;
    const stay = mid.slice(1, -1).every(e => e.ringOf(ring)); ok('stays on the ring', stay, id, `route leaves the ring: ${mid.map(e => e.way.tags.name || e.way.tags.highway).join(' > ')}`, 1);
    const listed = new Set(r.arms.filter(z => z.exit).map(z => near(outs, z, 'exit', false).e)), x = ring.mini ? miniExits(m, ring, a.e, b.e) : countExits(m, ring, mid, o => listed.has(o)); ok('exit number', x.n === v.exitNo, id, `data says exit ${v.exitNo}, sim passes ${x.n} (${x.names.join(', ')}${x.svc ? `; plus ${x.svc} service` : ''})`, 1);
    const all = [...m.extend(a.e, 160, true).slice(0, -1), ...mid, ...m.extend(b.e, 120, false).slice(1)];
    ok('avoids motorway', !all.some(motorway), id, all.filter(motorway).map(e => e.way.tags.ref || e.way.tags.highway).slice(0, 2).join(), 1);
    const p = m.path(all, /left|right|middle/.test(v.lane) ? laneFor(v.lane) : defaultLane);
    // clockwise: the centre must be on the driver's right all the way round
    let wrong = 0, close = 1e9; p.P.forEach((q, i) => { if (!i) return; const d = Math.hypot(q[0] - ring.c[0], q[1] - ring.c[1]); close = Math.min(close, d); if (d > ring.R + 2) return; const o = p.P[i - 1], cr = (q[0] - o[0]) * (ring.c[1] - o[1]) - (q[1] - o[1]) * (ring.c[0] - o[0]); if (cr > 0) wrong++; }); ok('goes round clockwise', wrong < 3, id, `centre is on the driver's left for ${wrong} m`, 1);
    if (ring.mini) ok('goes round the painted circle', close > 1.5 + CAR - .3, id, `car centre passes ${close.toFixed(1)} m from the middle`, 2);
    // same carriageway as the dataset's own line
    let far = 0, at; for (const q of v.path) { const [X, Y] = m.proj.to(...q), z = p.project(X, Y); if (z.d > far) { far = z.d; at = q; } } ok('matches the dataset line', far < 12, id, `${far.toFixed(0)} m apart at ${at}`, 2);
    checkPath(m, w, S, p, all, id); checkLimits(m, w, all, id);
  }
  // On each arm, the way in and the way out must leave room for two cars to pass
  for (const a of m.arms(ring)) { if (!a.entry || !a.exit || a.service) continue; const I = m.path(m.extend(a.entry.e, 150, true)), O = m.path(m.extend(a.exit.e, 150, false)); let b = 1e9, at; for (const p of I.P.slice(4, -4)) { const q = O.project(p[0], p[1]); if (q.d < b) { const z = O.at(q.s), t = I.project(p[0], p[1]); if (q.s < 4 || q.s > O.L - 4 || Math.abs(angDiff(z.dir, I.at(t.s).dir)) < 2.2) continue; b = q.d; at = p; } } if (at) ok('room to pass oncoming traffic', b > 1.95, `${r.id} ${a.name || a.ref || a.id}`, `sim lines for opposite directions are only ${b.toFixed(1)} m apart at ${ll(m, ...at)}`, 1); }
  stats[r.id] = { rings: m.rings.length, signs: (w.posts || []).length, lost: (w.lostPosts || []).length };
}

// Routes: match the dataset line to the sim's one-way edges (Viterbi), then drive it
const big = new RoadMap(osm, 52.645, -2.095, 9000), bigW = await filletsOnly(big);
function match(m, line) {
  const pts = geo.resample(line.map(q => m.proj.to(...q)), 12), idx = new Map(); let edgeSet = m.edges; const G = 60, grid = new Map(); for (const e of edgeSet) for (let i = 1; i < e.pts.length; i++) { const a = e.pts[i - 1], b = e.pts[i]; for (let x = Math.floor((Math.min(a[0], b[0]) - 14) / G); x <= Math.floor((Math.max(a[0], b[0]) + 14) / G); x++) for (let y = Math.floor((Math.min(a[1], b[1]) - 14) / G); y <= Math.floor((Math.max(a[1], b[1]) + 14) / G); y++) { const k = x + ',' + y; (grid.get(k) || grid.set(k, new Set()).get(k)).add(e); } }
  const reach = e => { if (idx.has(e)) return idx.get(e); const o = new Map([[e, { c: 0, via: [] }]]), q = [{ e, d: 0, via: [] }]; while (q.length) { q.sort((a, b) => a.d - b.d); const z = q.shift(); for (const f of m.out.get(z.e.b) || []) { if (f.way === z.e.way && f.back !== z.e.back) continue; const d = z.d + (z.e === e ? 0 : z.e.L); if (d > 45 || o.has(f)) continue; const via = [...z.via, f]; o.set(f, { c: d, via }); q.push({ e: f, d, via }); } } idx.set(e, o); return o; };
  const segs = [], gaps = []; let prev = null, back = [], gap = null;
  const flush = () => { if (!prev) return; let e = [...prev].sort((a, b) => a[1] - b[1])[0][0]; const seq = [e]; for (let i = back.length - 1; i > 0; i--) { const q = back[i].get(e); if (q !== e) { const via = reach(q).get(e).via; seq.unshift(q, ...via.slice(0, -1)); } e = q; } segs.push(seq); prev = null; back = []; };
  for (let i = 0; i < pts.length; i++) {
    const p = pts[i], A = pts[Math.max(0, i - 1)], B = pts[Math.min(i + 1, pts.length - 1)], dir = Math.atan2(B[0] - A[0], B[1] - A[1]), cur = new Map();
    for (const e of grid.get(Math.floor(p[0] / G) + ',' + Math.floor(p[1] / G)) || []) { let b = 1e9, h = 0; for (let k = 1; k < e.pts.length; k++) { const [d] = segNear(p[0], p[1], e.pts[k - 1], e.pts[k]); if (d < b) { b = d; h = Math.atan2(e.pts[k][0] - e.pts[k - 1][0], e.pts[k][1] - e.pts[k - 1][1]); } } const t = Math.abs(angDiff(h, dir)); if (b < 14 && t < 2) cur.set(e, b * b / 8 + t * 3); }
    let next = new Map(), bk = new Map(); for (const [e, c] of cur) { if (!prev) { next.set(e, c); continue; } let best = 1e9, from = null; for (const [q, v] of prev) { const r = reach(q).get(e); if (r) { const s = v + r.c * .15 + (q === e ? 0 : .3) + c; if (s < best) { best = s; from = q; } } } if (from) { next.set(e, best); bk.set(e, from); } }
    if (!next.size) { flush(); if (!gap) gaps.push(gap = { at: m.proj.from(...p), m: 0, illegal: cur.size > 0 }); gap.m += 12; for (const [e, c] of cur) next.set(e, c); if (!next.size) continue; bk = new Map(); } else gap = null;
    back.push(bk); prev = next;
  }
  flush(); return { segs, gaps };
}
if (!only || only.includes('routes')) for (const q of ROUTES) {
  const M = match(big, q.path); let km = 0;
  for (const g of M.gaps) { const c = big.proj.to(...g.at), hq = big.proj.to(52.640545, -2.11383), centre = Math.hypot(c[0] - hq[0], c[1] - hq[1]) < 130; ok(centre ? 'test centre yard is on the map' : g.illegal ? 'route is legal on the sim map' : 'route is on the map', false, q.id, `${g.m} m from ${g.at.map(v => v.toFixed(6))}`, centre ? 3 : 1); }
  const E = M.segs.flat(); if (!M.gaps.length) ok('route is on the map', true); ok('avoids motorway', !E.some(motorway), q.id, 'uses motorway', 1);
  // exit numbers said aloud
  let last = 0; for (const s of q.steps) { const mm = /(\d)(?:st|nd|rd|th) exit/.exec(s.say); if (s.kind !== 'roundabout' || !mm) continue; const c = big.proj.to(...s.at); let k = -1; for (let i = last; i < E.length; i++) { const r = big.ringNode.get(E[i].b); if (r && !E[i].ringOf(r) && Math.hypot(big.pos.get(E[i].b)[0] - c[0], big.pos.get(E[i].b)[1] - c[1]) < 60) { k = i; break; } } if (!ok('route roundabout found in sim', k >= 0, `${q.id} ${s.rb}`, `no roundabout near ${s.at}`, 1)) continue; last = k + 1; const ring = big.ringNode.get(E[k].b), x = ring.mini ? miniExits(big, ring, E[k], E[k + 1]) : countExits(big, ring, E.slice(k)), known = RB.find(z => z.id === s.rb); if (x.svc && known?.arms.some(a => /service/.test(a.id))) x.n += x.svc; ok('spoken exit number', x.n === +mm[1], `${q.id} ${s.rb}`, `says "${s.say}", sim passes ${x.n} (${x.names.join(', ')}${x.svc ? `; plus ${x.svc} service` : ''})`, 1); }
  // speed steps against the sim's limits
  for (const s of q.steps) { const n = s.kind === 'speed' && /(\d\d) mph/.exec(s.say); if (!n) continue; const [x, y] = big.proj.to(...s.at); const around = E.flatMap((e, i) => e.pts.some((p, k) => k && segNear(x, y, e.pts[k - 1], p)[0] < 6) ? E.slice(Math.max(0, i - 1), i + 3).map(z => z.way.limit) : []); ok('spoken limit matches the road', around.includes(+n[1]), q.id, `says ${n[1]} at ${s.at}, sim has ${around.join('/')}`, 1); }
  for (const g of M.segs) { if (g.reduce((s, e) => s + e.L, 0) < 60) continue; const p = big.path(g); km += p.L / 1000; checkPath(big, bigW, null, p, g, q.id); } stats[q.id] = { edges: E.length, km: +km.toFixed(1), dataKm: q.km, gaps: M.gaps };
}
faults.sort((a, b) => a.sev - b.sev);
console.table(tests); const by = {}; for (const f of faults) (by[f.check] ||= []).push(f);
for (const k in by) { console.log(`\n${k} [sev ${by[k][0].sev}] x${by[k].length}`); for (const f of by[k].slice(0, V ? 1e9 : 6)) console.log('  ', f.id, '|', f.detail.slice(0, V ? 1200 : 260)); }
if (arg('json')) fs.writeFileSync(arg('json'), JSON.stringify({ tests, faults, stats }, null, 1));
