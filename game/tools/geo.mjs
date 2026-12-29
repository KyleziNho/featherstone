// Map maths: OSM -> local metres (x east, y north), directed road graph, roundabouts, routing.
import { Terrain } from './terrain.mjs';
export const DEG = Math.PI / 180;
export const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
export const angDiff = (a, b) => { let d = (a - b) % (2 * Math.PI); if (d > Math.PI) d -= 2 * Math.PI; if (d < -Math.PI) d += 2 * Math.PI; return d; };
export const MPH = 0.44704;
const DRIVE = /^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|service)(_link)?$/;
export const RANK = { motorway: 7, trunk: 6, primary: 5, secondary: 4, tertiary: 3, unclassified: 2, residential: 2, living_street: 1, service: 0 };
export const rankOf = t => RANK[t.highway.replace('_link', '')] ?? 0;

export class Projection {
  constructor(lat, lon) { this.lat = lat; this.lon = lon; this.kx = 111320 * Math.cos(lat * DEG); this.ky = 111132; }
  to(lat, lon) { return [(lon - this.lon) * this.kx, (lat - this.lat) * this.ky]; }
  from(x, y) { return [this.lat + y / this.ky, this.lon + x / this.kx]; }
}

function limitOf(t) {
  const m = /^(\d+) mph/.exec(t.maxspeed || '');
  if (m) return +m[1];
  const h = t.highway;
  if (h.startsWith('motorway')) return 70;
  if (h.startsWith('service')) return 15;
  if (h === 'residential' || h === 'living_street') return 30;
  return 0; // unknown: say nothing rather than invent a sign
}
function widthOf(t, ring) {
  if (/^\d+(\.\d+)?$/.test(t.width || '')) return +t.width;
  const lanes = +t.lanes || 0, one = t.oneway === 'yes' || ring;
  const cls = t.highway.replace('_link', '');
  if (ring) return lanes ? Math.max(6, lanes * 4.1) : 6.5;
  if (cls === 'service') return t.service === 'driveway' ? 3.2 : one ? 3.8 : 4.8;
  if (one) return lanes ? Math.max(4.2, lanes * 3.5 + .5) : 4.6;
  if (lanes === 1) return 4;
  if (lanes >= 2) return lanes * 3.35;
  return { motorway: 7.3, trunk: 7.3, primary: 7.3, secondary: 7, tertiary: 6.6, unclassified: 5.6, residential: 5.6, living_street: 5 }[cls] || 5.5;
}

// Centripetal-ish Catmull-Rom through every node, so angular map lines become drivable curves.
function smoothLine(P, before, after, reach = 90) {
  const out = [], idx = [];
  for (let i = 0; i < P.length - 1; i++) {
    const p1 = P[i], p2 = P[i + 1], p0 = P[i - 1] || before || p1, p3 = P[i + 2] || after || p2;
    const L = Math.hypot(p2[0] - p1[0], p2[1] - p1[1]);
    idx.push(out.length); out.push(p1);
    if (L < 3) continue;
    const l0 = Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) || L, l2 = Math.hypot(p3[0] - p2[0], p3[1] - p2[1]) || L;
    const tan = (a, b, c, la, lc) => { // finite-difference tangent, limited so long straights do not bulge
      const ux = (b[0] - a[0]) / (la || 1), uy = (b[1] - a[1]) / (la || 1), vx = (c[0] - b[0]) / (lc || 1), vy = (c[1] - b[1]) / (lc || 1);
      let x = ux * lc + vx * la, y = uy * lc + vy * la; const m = Math.hypot(x, y) || 1; return [x / m, y / m];
    };
    const same = (a, b) => a[0] === b[0] && a[1] === b[1];
    const d = [(p2[0] - p1[0]) / L, (p2[1] - p1[1]) / L];
    let t1 = same(p0, p1) ? d : tan(p0, p1, p2, l0, L), t2 = same(p3, p2) ? d : tan(p1, p2, p3, L, l2);
    if (t1[0] * d[0] + t1[1] * d[1] < .5) t1 = d; if (t2[0] * d[0] + t2[1] * d[1] < .5) t2 = d; // real corners stay corners
    const turn = Math.abs(Math.atan2(t1[0] * t2[1] - t1[1] * t2[0], t1[0] * t2[0] + t1[1] * t2[1])) + Math.acos(clamp(t1[0] * d[0] + t1[1] * d[1], -1, 1));
    const n = turn < .02 ? Math.max(1, Math.ceil(L / 12)) : Math.max(2, Math.min(24, Math.ceil(Math.max(L / 5, turn / .06))));
    const m = Math.min(L, reach);
    for (let k = 1; k < n; k++) {
      const s = k / n, s2 = s * s, s3 = s2 * s, a = 2 * s3 - 3 * s2 + 1, b = (s3 - 2 * s2 + s) * m, c = -2 * s3 + 3 * s2, e = (s3 - s2) * m;
      out.push([a * p1[0] + b * t1[0] + c * p2[0] + e * t2[0], a * p1[1] + b * t1[1] + c * p2[1] + e * t2[1]]);
    }
  }
  idx.push(out.length); out.push(P[P.length - 1]);
  return { pts: out, idx };
}

// lane offset for a one-way branch near a point where a two-way road splits: keeps opposite lanes apart
const SPLIT = 3.3;
export class RoadMap {
  constructor(data, lat, lon, radius, path = null) { this.routeLine = path;
    this.proj = new Projection(lat, lon); this.radius = radius; this.data = data;
    const nodeTags = new Map(); this.nodeTags = nodeTags;
    for (const e of data.roads) if (e.type === 'node') nodeTags.set(e.id, e.tags);
    const ways = [], use = new Map(), pos = new Map();
    for (const e of data.roads) {
      if (e.type !== 'way' || !DRIVE.test(e.tags.highway) || e.tags.tunnel === 'yes' && e.tags.highway === 'service') continue;
      const raw = e.geometry.map(g => g ? this.proj.to(g.lat, g.lon) : null);
      // clip to the longest run that is near enough
      let run = null, best = null;
      raw.forEach((p, i) => {
        const near = p && Math.hypot(p[0], p[1]) < radius + 60;
        const link = i && raw[i - 1] && p && segDist(0, 0, raw[i - 1], p) < radius;
        if (near || link) { if (!run) run = [link && i ? i - 1 : i, i]; run[1] = i; if (!best || run[1] - run[0] > best[1] - best[0]) best = run; } else run = null;
      });
      if (!best || best[1] - best[0] < 1) continue;
      const nodes = e.nodes.slice(best[0], best[1] + 1), P = raw.slice(best[0], best[1] + 1);
      const ring = /roundabout|circular/.test(e.tags.junction || '');
      const w = { id: e.id, tags: e.tags, nodes, P, ring, oneway: ring || e.tags.oneway === 'yes' || e.tags.highway === 'motorway', rank: rankOf(e.tags), lanes: +e.tags.lanes || 0, limit: limitOf(e.tags), half: widthOf(e.tags, ring) / 2, service: e.tags.highway === 'service' };
      ways.push(w);
      nodes.forEach((n, i) => { pos.set(n, P[i]); (use.get(n) || use.set(n, []).get(n)).push([w, i]); });
    }
    this.ways = ways; this.use = use; this.pos = pos;
    for (const w of ways) {
      const ext = (n, other) => { // continuation past the way end, so curves join smoothly
        const here = pos.get(n), dir = Math.atan2(here[1] - other[1], here[0] - other[0]); let best, bd = .9;
        for (const [v, i] of use.get(n)) for (const j of [i - 1, i + 1]) {
          if (v === w && (j < 0 || j >= v.nodes.length || pos.get(v.nodes[j]) === other)) continue; if (j < 0 || j >= v.nodes.length || v.ring !== w.ring) continue;
          const q = v.P[j], d = Math.abs(angDiff(Math.atan2(q[1] - here[1], q[0] - here[0]), dir)); if (d < bd) { bd = d; best = q; }
        }
        return best;
      };
      const N = w.nodes.length;
      const s = smoothLine(w.P, ext(w.nodes[0], w.P[1]), ext(w.nodes[N - 1], w.P[N - 2]), w.tags.highway === 'service' ? 12 : 90); // yards have tight corners beside long straights
      w.pts = s.pts; w.idx = s.idx;
    }
    this.findRings(); this.elevate(); this.buildEdges(); this.buildGrid();
  }

  // Heights: w.h is metres above the ground surface (terrain.mjs), so it is 0 except on bridges and their approaches.
  elevate() {
    const use = this.use, dB = new Map();
    const ringNodes = new Set(); for (const r of this.rings) for (const n of r.nodes) ringNodes.add(n);
    const spread = (seed, dist, stop, max) => {
      const q = [...seed]; for (const n of q) dist.set(n, 0);
      while (q.length) {
        const n = q.shift(), d = dist.get(n); if (d > max || stop(n) && d > 0) continue;
        for (const [w, i] of use.get(n) || []) for (const j of [i - 1, i + 1]) {
          const m = w.nodes[j]; if (m === undefined || j < 0) continue;
          const nd = d + Math.hypot(w.P[i][0] - w.P[j][0], w.P[i][1] - w.P[j][1]);
          if (nd < (dist.get(m) ?? 1e9) - .01) { dist.set(m, nd); q.push(m); }
        }
      }
    };
    const bridges = this.ways.filter(w => w.tags.bridge && w.tags.bridge !== 'no' && !(w.ring && +w.tags.layer < 1) && (+w.tags.layer || 1) >= 1 && this.crosses(w));
    const seeds = new Set(); for (const w of bridges) { w.deck = true; for (const n of w.nodes) seeds.add(n); }
    // A ring carried over a motorway stays at ground level: the thing below is simply not drawn above it.
    for (const w of bridges) if (w.ring) w.deck = false;
    const flatRing = new Set(ringNodes);
    for (const n of [...seeds]) if (flatRing.has(n)) seeds.delete(n);
    // Motorways that pass UNDER a ring (ring is the bridge) would cut across it: hide them.
    for (const w of this.ways) if (w.tags.highway === 'motorway') for (const r of this.rings) if (Math.hypot(w.P[0][0] - r.c[0], w.P[0][1] - r.c[1]) < 700 && this.wayCrossesRing(w, r)) w.under = true;
    // Real ground, then how far each bridge and its approaches stand above it.
    spread(seeds, dB, () => false, 170); this.nearDeck = n => dB.has(n) && dB.get(n) < 170; const T = this.terrain = new Terrain(this);
    // Bridge approaches need a point every 2 m, because their height is measured from uneven ground.
    for (const w of this.ways) if (!w.under && !w.ring && w.nodes.some(this.nearDeck)) { const P = [], I = []; w.pts.forEach((p, i) => { if (w.idx.includes(i)) w.idx.forEach((q, k) => { if (q === i) I[k] = P.length; }); P.push(p); const q = w.pts[i + 1]; if (!q) return; const n = Math.ceil(Math.hypot(q[0] - p[0], q[1] - p[1]) / 2); for (let k = 1; k < n; k++) P.push([p[0] + (q[0] - p[0]) * k / n, p[1] + (q[1] - p[1]) * k / n]); }); w.pts = P; w.idx = I; } this.nodeH = new Map(); for (const n of this.pos.keys()) this.nodeH.set(n, 0);
    const deckOf = new Map(); for (const w of bridges) if (w.deck) { const N = w.nodes, end = k => { const n = N[k], p = this.pos.get(n); let b = null; for (const [v, i] of use.get(n) || []) if (!v.tags.bridge) for (const j of [i - 1, i + 1]) if (v.P[j]) b ||= v.P[j]; const q = w.P[k ? k - 1 : 1], a = b ? Math.atan2(b[0] - p[0], b[1] - p[1]) : Math.atan2(p[0] - q[0], p[1] - q[1]); return Math.max(...[8, 13, 18].map(d => T.dtm(p[0] + Math.sin(a) * d, p[1] + Math.cos(a) * d))); }; const a = end(0), b = end(N.length - 1); for (const n of N) { const p = this.pos.get(n), d0 = Math.hypot(p[0] - w.P[0][0], p[1] - w.P[0][1]), d1 = Math.hypot(p[0] - w.P.at(-1)[0], p[1] - w.P.at(-1)[1]), z = a + (b - a) * d0 / (d0 + d1 || 1); deckOf.set(n, Math.max(z, deckOf.get(n) ?? -99)); } w.ends = [a, b]; }
    const extra = (w, p) => { let z = T.dtm(p[0], p[1]); for (const [n, h] of deckOf) { const q = this.pos.get(n), d = Math.hypot(q[0] - p[0], q[1] - p[1]); if (d < 22) z = Math.max(z, h); } return Math.max(0, z - T.at(p[0], p[1]) - .25); };
    for (const w of this.ways) {
      w.h = new Float32Array(w.pts.length); w.high = false; if (w.under || w.ring || !w.nodes.some(n => dB.has(n) && dB.get(n) < 170)) continue;
      if (w.deck) { let L = 0; const S = [0]; for (let i = 1; i < w.pts.length; i++) S.push(L += Math.hypot(w.pts[i][0] - w.pts[i - 1][0], w.pts[i][1] - w.pts[i - 1][1])); w.pts.forEach((p, i) => { w.h[i] = Math.max(.03, w.ends[0] + (w.ends[1] - w.ends[0]) * S[i] / L - T.at(p[0], p[1])); }); w.high = true; }
      else if (seeds.size) { w.pts.forEach((p, i) => { w.h[i] = extra(w, p); }); if (Math.max(...w.h) < .3) w.h.fill(0); else w.high = true; }
    }
    // Ease every raised stretch in and out at 6 % or less (or the slope of the ground, if steeper), across joins too.
    const raised = this.ways.filter(w => !w.under && !w.ring && w.nodes.some(this.nearDeck));
    for (const w of raised) w.g = w.pts.map(p => T.at(p[0], p[1]));
    for (let round = 0; round < 5; round++) for (const w of raised) {
      for (const i of w.idx) { const n = w.nodes[w.idx.indexOf(i)]; for (const [v, k] of use.get(n) || []) if (v.g && v.h && !flatRing.has(n)) w.h[i] = Math.max(w.h[i], v.h[v.idx[k]]); }
      const ease = (i, j) => { const d = Math.hypot(w.pts[i][0] - w.pts[j][0], w.pts[i][1] - w.pts[j][1]); w.h[i] = Math.max(w.h[i], w.h[j] - .06 * d, Math.min(w.h[j] + w.g[j] - .06 * d - w.g[i], w.h[j])); };
      if (w.deck) continue;
      for (let i = 1; i < w.pts.length; i++) if (w.h[i - 1] > .02) ease(i, i - 1);
      for (let i = w.pts.length - 2; i >= 0; i--) if (w.h[i + 1] > .02) ease(i, i + 1);
      if (Math.max(...w.h) > .02) w.high = true;
    }
    // Roads that meet must agree on the height of the join.
    for (const [n, l] of use) { let z = Math.max(0, ...l.map(([w, i]) => w.h[w.idx[i]])); if (flatRing.has(n)) z = 0; if (z < .02 && !l.some(([w]) => w.high)) continue; this.nodeH.set(n, z); for (const [w, i] of l) if (!w.under) { w.h[w.idx[i]] = z; if (z > .02) w.high = true; } }
  }
  // Real height of a point that is h above the ground surface. On a bridge the road is level across, whatever lies below.
  abs(x, y, h = 0) {
    const T = this.terrain; if (!(h > .02)) return (h || 0) + T.at(x, y); let b = null, bd = 9;
    for (const s of this.near(x, y)) { if (!s.w.high || s.w.under) continue; const [d, t] = segNear(x, y, s.a, s.b), z = s.ha + (s.hb - s.ha) * t; if (d - s.w.half < bd && Math.abs(z - h) < 1.5) { bd = d - s.w.half; b = (s.ha + T.at(...s.a)) * (1 - t) + (s.hb + T.at(...s.b)) * t; } }
    return b ?? h + T.at(x, y);
  }
  crosses(w) { // does this bridge pass over another road (rather than a stream or path)?
    const a = w.P[0], b = w.P[w.P.length - 1];
    for (const v of this.ways) { if (v === w || v.nodes.some(n => w.nodes.includes(n))) continue; for (let i = 1; i < v.P.length; i++) if (segHit(a, b, v.P[i - 1], v.P[i])) return true; }
    return false;
  }
  wayCrossesRing(w, r) { for (let i = 1; i < w.pts.length; i++) for (let j = 1; j < r.line.length; j++) if (segHit(w.pts[i - 1], w.pts[i], r.line[j - 1], r.line[j])) return true; return false; }

  findRings() {
    this.rings = [];
    const next = new Map(), wayAt = new Map();
    for (const w of this.ways) if (w.ring) for (let i = 0; i < w.nodes.length - 1; i++) { const a = w.nodes[i]; (next.get(a) || next.set(a, []).get(a)).push(w.nodes[i + 1]); wayAt.set(a + '>' + w.nodes[i + 1], [w, i]); }
    const done = new Set();
    for (const s of next.keys()) {
      if (done.has(s)) continue;
      const seen = new Map([[s, null]]), q = [s]; let end;
      while (q.length && end === undefined) { const n = q.shift(); for (const m of next.get(n) || []) { if (m === s) { end = n; break; } if (!seen.has(m)) { seen.set(m, n); q.push(m); } } }
      if (end === undefined) continue;
      const loop = []; for (let n = end; n !== null; n = seen.get(n)) loop.unshift(n);
      loop.forEach(n => done.add(n));
      const line = [], nodeS = new Map(); let S = 0, half = 0, lanes = 1; const segS = [0];
      loop.forEach((n, k) => {
        const m = loop[(k + 1) % loop.length], [w, i] = wayAt.get(n + '>' + m); half = Math.max(half, w.half); lanes = Math.max(lanes, w.lanes || 1);
        nodeS.set(n, S);
        for (let j = w.idx[i]; j < w.idx[i + 1]; j++) { const p = w.pts[j], q = w.pts[j + 1]; line.push(p); S += Math.hypot(q[0] - p[0], q[1] - p[1]); segS.push(S); }
      });
      line.push(line[0]);
      this.addRing({ nodes: loop, line, segS, L: S, nodeS, half, lanes, mini: false });
    }
    for (const [n, t] of this.nodeTags) if (t.highway === 'mini_roundabout' && this.pos.has(n)) {
      const c = this.pos.get(n), R = 3.4, line = [], segS = [0]; let S = 0;
      for (let i = 0; i <= 24; i++) { const a = -i / 24 * 2 * Math.PI; line.push([c[0] + R * Math.cos(a), c[1] + R * Math.sin(a)]); if (i) segS.push(S += 2 * Math.PI * R / 24); }
      this.addRing({ nodes: [n], line, segS, L: S, nodeS: new Map([[n, 0]]), half: 2.4, lanes: 1, mini: true, c });
    }
  }
  addRing(r) {
    if (!r.c) { let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; for (const [x, y] of r.line) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); } r.c = [(x0 + x1) / 2, (y0 + y1) / 2]; }
    r.R = r.line.reduce((s, p) => s + Math.hypot(p[0] - r.c[0], p[1] - r.c[1]), 0) / r.line.length;
    r.set = new Set(r.nodes); r.id = this.rings.length;
    r.project = (x, y) => { let b = 1e9, s = 0; for (let i = 1; i < r.line.length; i++) { const [d, t] = segNear(x, y, r.line[i - 1], r.line[i]); if (d < b) { b = d; s = r.segS[i - 1] + t * (r.segS[i] - r.segS[i - 1]); } } return [s, b]; };
    this.rings.push(r);
  }
  // Arms in driving (clockwise) order. Each arm: exit edge first, then entry edge.
  arms(ring) {
    if (ring.arms) return ring.arms;
    const ev = [];
    for (const n of ring.nodes) {
      const s = ring.nodeS.get(n);
      for (const e of this.out.get(n) || []) if (!e.way.ring || !e.ringOf(ring)) ev.push({ s, n, e, out: true });
      for (const e of this.inn.get(n) || []) if (!e.way.ring || !e.ringOf(ring)) ev.push({ s, n, e, out: false });
    }
    const brg = v => { const p = v.out ? along(v.e.pts, 25) : along(v.e.pts, -25); return Math.atan2(p[0] - ring.c[0], p[1] - ring.c[1]); };
    for (const v of ev) { v.b = (brg(v) / DEG + 360) % 360; if (ring.mini) v.s = ring.L * ((v.b + 270) % 360) / 360; } ev.sort((a, b) => a.s - b.s || b.out - a.out);
    const arms = []; const used = new Set();
    for (const v of ev) {
      if (used.has(v)) continue; used.add(v);
      const a = { b: v.b, exit: v.out ? v : null, entry: v.out ? null : v };
      let best, bs = 1e9;
      for (const u of ev) {
        if (used.has(u) || u.out === v.out) continue;
        if (u.e.way === v.e.way && !v.e.way.oneway && u.e.a === v.e.b && u.e.b === v.e.a && u.e.L === v.e.L) { best = u; break; }
        const gap = v.out ? (u.s - v.s + ring.L) % ring.L : (v.s - u.s + ring.L) % ring.L, dn = Math.abs(((u.b - v.b + 540) % 360) - 180);
        const same = (u.e.way.tags.name && u.e.way.tags.name === v.e.way.tags.name) || (u.e.way.tags.ref && u.e.way.tags.ref === v.e.way.tags.ref);
        if (gap < Math.max(45, ring.R * 1.1) && dn < (same ? 75 : 45) && gap - (same ? 40 : 0) < bs && u.e.way.oneway && v.e.way.oneway) { best = u; bs = gap - (same ? 40 : 0); }
      }
      if (best) { used.add(best); if (best.out) a.exit = best; else a.entry = best; }
      const w = (a.exit || a.entry).e.way; a.way = w; a.name = w.tags.name || ''; a.ref = w.tags.ref || ''; a.motorway = [a.exit, a.entry].some(q => q && /^motorway/.test(q.e.way.tags.highway));
      if (a.motorway && !a.ref) a.ref = this.refBeyond(a);
      a.service = w.service; a.s = (a.exit || a.entry).s;
      if (a.exit && a.entry) { const x = Math.sin(a.exit.b * DEG) + Math.sin(a.entry.b * DEG), y = Math.cos(a.exit.b * DEG) + Math.cos(a.entry.b * DEG); a.b = (Math.atan2(x, y) / DEG + 360) % 360; }
      arms.push(a);
    }
    arms.sort((p, q) => p.b - q.b); arms.forEach((a, i) => { a.i = i; a.id = 'arm' + i; });
    return ring.arms = arms;
  }
  refBeyond(a) { let e = (a.exit || a.entry).e; const fwd = !!a.exit; for (let k = 0; k < 8 && e; k++) { if (e.way.tags.ref) return e.way.tags.ref; e = (fwd ? this.out.get(e.b) : this.inn.get(e.a) || [])?.[0]; } return ''; }

  buildEdges() {
    this.edges = []; this.out = new Map(); this.inn = new Map();
    const ringNode = new Map(); for (const r of this.rings) for (const n of r.nodes) ringNode.set(n, r); this.ringNode = ringNode;
    const add = (way, a, b, pts, h, back) => {
      if (pts.length < 2) return; let L = 0; for (let i = 1; i < pts.length; i++) L += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
      const e = { way, a, b, pts, h, L, back, ring: way.ring ? ringNode.get(a) : null, ringOf(r) { return this.ring === r && way.ring && r.set.has(b); } };
      this.edges.push(e); (this.out.get(a) || this.out.set(a, []).get(a)).push(e); (this.inn.get(b) || this.inn.set(b, []).get(b)).push(e);
    };
    for (const w of this.ways) {
      let s = 0;
      for (let i = 1; i < w.nodes.length; i++) if (i === w.nodes.length - 1 || this.use.get(w.nodes[i]).length > 1 || ringNode.has(w.nodes[i]) || this.nodeTags.get(w.nodes[i])?.highway === 'traffic_signals') {
        const pts = w.pts.slice(w.idx[s], w.idx[i] + 1), h = Array.from(w.h.slice(w.idx[s], w.idx[i] + 1));
        add(w, w.nodes[s], w.nodes[i], pts, h, false);
        if (!w.oneway) add(w, w.nodes[i], w.nodes[s], pts.slice().reverse(), h.slice().reverse(), true);
        s = i;
      }
    }
  }
  buildGrid() {
    this.grid = new Map(); const G = 20;
    for (const w of this.ways) for (let i = 1; i < w.pts.length; i++) {
      const a = w.pts[i - 1], b = w.pts[i], m = w.half + 1, s = { w, i, a, b, ha: w.h[i - 1], hb: w.h[i] };
      for (let x = Math.floor((Math.min(a[0], b[0]) - m) / G); x <= Math.floor((Math.max(a[0], b[0]) + m) / G); x++) for (let y = Math.floor((Math.min(a[1], b[1]) - m) / G); y <= Math.floor((Math.max(a[1], b[1]) + m) / G); y++) { const k = x * 100003 + y; (this.grid.get(k) || this.grid.set(k, []).get(k)).push(s); }
    }
  }
  near(x, y) { return this.grid.get(Math.floor(x / 20) * 100003 + Math.floor(y / 20)) || []; }
  // Is this point on tarmac of a road other than `except`? margin shrinks (+) or grows (-) the test.
  covered(x, y, except, margin = 0, h = null) {
    for (const s of this.near(x, y)) { if (s.w === except || s.w.under) continue; const [d, t] = segNear(x, y, s.a, s.b); if (d < s.w.half - margin && (h === null || Math.abs(s.ha + (s.hb - s.ha) * t - h) < 2)) return s.w; }
    return null;
  }
  // Road under a point at about height h.
  roadAt(x, y, h = 0) {
    let best = null, bd = 1e9;
    for (const s of this.near(x, y)) { if (s.w.under) continue; const [d, t] = segNear(x, y, s.a, s.b), sh = s.ha + (s.hb - s.ha) * t; if (Math.abs(sh - h) > 2.5) continue; const q = d - s.w.half; if (q < bd) { bd = q; best = { way: s.w, d, over: q, h: sh, dir: Math.atan2(s.b[0] - s.a[0], s.b[1] - s.a[1]), side: Math.sign((s.b[0] - s.a[0]) * (y - s.a[1]) - (s.b[1] - s.a[1]) * (x - s.a[0])) }; } }
    return best;
  }

  route(from, toNode, opts = {}) { // edge-based Dijkstra, no U-turns
    const dist = new Map([[from, 0]]), prev = new Map(), q = [from], done = new Set();
    while (q.length) {
      let k = 0; for (let i = 1; i < q.length; i++) if (dist.get(q[i]) < dist.get(q[k])) k = i;
      const e = q.splice(k, 1)[0]; if (done.has(e)) continue; done.add(e);
      if (opts.toEdge ? e === opts.toEdge : e.b === toNode) { const r = [e]; while (prev.has(r[0])) r.unshift(prev.get(r[0])); return r; }
      for (const f of this.out.get(e.b) || []) { if (f.way === e.way && f.back !== e.back) continue; const d = dist.get(e) + f.L * (f.way.service ? 4 : 1); if (d < (dist.get(f) ?? 1e9)) { dist.set(f, d); prev.set(f, e); q.push(f); } }
    }
    return null;
  }
  // Walk a road backwards from an entry edge / forwards from an exit edge, taking the straightest main road.
  extend(edge, dist, back, stopAtRing = true) {
    const out = [edge]; let L = edge.L, e = edge; const seen = new Set([edge]);
    while (L < dist) {
      const n = back ? e.a : e.b; if (stopAtRing && this.ringNode.has(n)) break;
      const end = back ? headingAt(e.pts, 0) : headingAt(e.pts, 1); let best, bs = 1e9;
      for (const f of (back ? this.inn : this.out).get(n) || []) {
        if (seen.has(f) || (f.way === e.way && f.back !== e.back) || f.way.ring && stopAtRing) continue;
        const turn = Math.abs(angDiff(back ? headingAt(f.pts, 1) : headingAt(f.pts, 0), end)); if (turn > .95) continue;
        const score = turn + Math.abs(f.way.rank - e.way.rank) * .35 + (f.way.service ? 2 : 0); if (score < bs) { bs = score; best = f; }
      }
      if (!best) break; e = best; seen.add(e); L += e.L; if (back) out.unshift(e); else out.push(e);
    }
    return out;
  }
  splitOff(e, p) {
    if (!e.way.oneway || e.way.ring) return -9; let o = -9;
    if (e._opp === undefined) { e._opp = [];  // opposite branches that meet this road end to end
      for (const n of [e.a, e.b]) { if (this.ringNode.has(n)) continue; for (const f of [...(this.out.get(n) || []), ...(this.inn.get(n) || [])]) if (f !== e && f.way.oneway && !f.way.ring && !f.back && (n === e.a ? f.b === n : f.a === n)) { const he = headingAt(e.pts, n === e.a ? 0 : 1), hf = headingAt(f.pts, n === e.a ? 1 : 0); if (Math.abs(angDiff(he, hf)) > 2.2) e._opp.push(f); } } }
    for (const f of e._opp) { let d = 1e9; for (let i = 1; i < f.pts.length; i++) d = Math.min(d, segNear(p[0], p[1], f.pts[i - 1], f.pts[i])[0]); o = Math.max(o, (SPLIT - d) / 2); }
    return o;
  }
  // Drivable line: join the map lines, slide into the lane gradually, smooth, 1 m steps.
  path(edges, laneFn = defaultLane, blend = null, pick = null) { // blend(x, y) = half window in metres for lane changes
    let pts = [];
    edges.forEach((e, k) => {
      const off = laneFn(e, k), r = this.ringNode.get(e.a);
      if (k && r && r.mini) { // bend round the painted circle
        const near = p => Math.hypot(p[0] - r.c[0], p[1] - r.c[1]) < 7.5; while (pts.length && near(pts[pts.length - 1])) pts.pop();
        const a0 = headingAt(edges[k - 1].pts, 1) + Math.PI + .5, a1 = headingAt(e.pts, 0) - .5; let sw = (a1 - a0) % (2 * Math.PI); if (sw < 0) sw += 2 * Math.PI; if (sw > 5.4) sw = 0;
        for (let i = 0; i <= 10; i++) { const a = a0 + sw * i / 10; pts.push([r.c[0] + 3.9 * Math.sin(a), r.c[1] + 3.9 * Math.cos(a), 0, 0]); }
        e.pts.forEach((p, i) => { if (!near(p)) pts.push([p[0], p[1], e.h[i], Math.max(off, this.splitOff(e, p))]); }); return;
      }
      e.pts.forEach((p, i) => { if (i || !k) pts.push([p[0], p[1], e.h[i], Math.max(off, this.splitOff(e, p))]); });
    });
    const off = []; let P; // 1 m samples carrying lane offset
    P = resample(pts, 1); { let k = 1, base = 0; const seg = []; for (let i = 1; i < pts.length; i++) seg.push(base += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])); P.forEach((p, i) => { while (k < seg.length && seg[k - 1] < i) k++; off.push(pts[Math.min(k, pts.length - 1)][3]); }); }
    P = smoothPts(P, 4); let O = off; const W = blend && P.map(p => blend(p[0], p[1])); for (let q = 0; q < 2; q++) O = O.map((v, i) => { const r = Math.min(blend ? W[i] : 9, i, O.length - 1 - i); let t = 0; for (let z = i - r; z <= i + r; z++) t += O[z]; return t / (2 * r + 1); });
    const Q = P.map((p, i) => { const a = P[Math.max(0, i - 2)], c = P[Math.min(P.length - 1, i + 2)], l = Math.hypot(c[0] - a[0], c[1] - a[1]) || 1; return [p[0] - (c[1] - a[1]) / l * O[i], p[1] + (c[0] - a[0]) / l * O[i], p[2]]; });
    return this.follow(new Path(resample(smoothPts(Q, 3), 1), edges), pick);
  }
  // Where the lanes were traced (game/data/lanes.json), a car keeps to the traced line. Where two lanes are painted for
  // the same way through it takes the first one named, or lane 'pick'.
  follow(path, pick = null) {
    this.traced ||= Object.entries(this.data.lanes || {}).filter(([, j]) => typeof j === 'object').flatMap(([rb, j]) => Object.entries(j).filter(([, a]) => a.paths).flatMap(([from, a]) => Object.entries(a.paths).flatMap(([to, p]) => [p, ...(p.also || [])].map(q => ({ rb, from, to, lane: q.lane, also: q !== p, P: resample(smoothLine(q.points.map(z => this.proj.to(...z)), null, null).pts, 1) }))))).filter(t => Math.hypot(...t.P[0]) < this.radius);
    let best = null; for (const t of this.traced) { if (pick === null ? t.also : t.lane !== pick) continue; const n = t.P.length, dir = (i, j) => Math.atan2(t.P[j][0] - t.P[i][0], t.P[j][1] - t.P[i][1]), L = n - 1;
      const starts = []; path.P.forEach((p, i) => { const d = Math.hypot(p[0] - t.P[0][0], p[1] - t.P[0][1]); if (d < 11 && Math.abs(angDiff(path.at(path.S[i]).dir, dir(0, 5))) < .6) { const z = starts.at(-1); if (z && i - z[1] < 25) { if (d < z[0]) starts.splice(-1, 1, [d, i]); } else starts.push([d, i]); } });
      for (const [d0, i0] of starts) { let e = [1e9]; for (let i = i0 + Math.floor(L * .7); i < Math.min(path.P.length, i0 + L * 1.4 + 5); i++) { const p = path.P[i], d = Math.hypot(p[0] - t.P[n - 1][0], p[1] - t.P[n - 1][1]); if (d < e[0]) e = [d, i]; } if (e[0] > 11 || Math.abs(angDiff(path.at(path.S[e[1]]).dir, dir(n - 6, n - 1))) > .6) continue;
        let sum = 0; for (let k = 0; k < Math.min(30, n); k++) sum += path.project(...t.P[k], path.S[i0], 60).d; let far = 0; for (let k = 0; k < n; k += 4) far = Math.max(far, path.project(...t.P[k], path.S[Math.min(e[1], i0 + k)], 40).d); if (far < 12 && (!best || sum < best.sum)) best = { t, i0, i1: e[1], sum }; } }
    if (!best) return path; const { t, i0, i1 } = best, W = 26, at = (i, k) => { const q = t.P[k], p = path.P[i]; return [q[0] - p[0], q[1] - p[1]]; }, a = at(i0, 0), b = at(i1, t.P.length - 1), ease = u => { u = clamp(u, 0, 1); return u * u * (3 - 2 * u); }, out = [];
    for (let i = 0; i < i0 - 1; i++) { const w = ease((i - i0 + W) / W), p = path.P[i]; out.push([p[0] + a[0] * w, p[1] + a[1] * w, p[2]]); } for (const q of t.P) out.push([q[0], q[1], 0]); for (let i = i1 + 2; i < path.P.length; i++) { const w = ease((i1 + W - i) / W), p = path.P[i]; out.push([p[0] + b[0] * w, p[1] + b[1] * w, p[2]]); }
    // Only the join and the traced part are smoothed and spaced again. The rest of the route stays exactly as it was.
    const k0 = Math.max(0, i0 - W - 4), k1 = Math.min(path.P.length, i1 + W + 4), tail = path.P.length - k1, o = new Path([...path.P.slice(0, k0), ...resample(smoothPts(out.slice(k0, out.length - tail), 2), 1), ...path.P.slice(k1)], path.edges); o.lane = t; const more = this.follow2(o, t); return more; }
  // A route can pass the same roundabout again, or another traced one.
  follow2(path, was) { const keep = this.traced; this.traced = keep.filter(t => t !== was && Math.hypot(t.P[0][0] - was.P[0][0], t.P[0][1] - was.P[0][1]) > 9); const o = this.traced.length ? this.follow(path) : path; this.traced = keep; (o.traced ||= []).unshift(was); return o; }
}
export const defaultLane = e => e.way.oneway ? 0 : e.way.lanes === 1 ? .25 : e.way.half * .5;

export class Path {
  constructor(P, edges) {
    this.P = P; this.edges = edges; this.S = [0]; for (let i = 1; i < P.length; i++) this.S.push(this.S[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]));
    this.L = this.S[this.S.length - 1];
    this.K = P.map((p, i) => { const a = P[Math.max(0, i - 4)], c = P[Math.min(P.length - 1, i + 4)]; const h1 = Math.atan2(p[0] - a[0], p[1] - a[1]), h2 = Math.atan2(c[0] - p[0], c[1] - p[1]); return i < 4 || i > P.length - 5 ? 0 : angDiff(h2, h1) / 4; });
  }
  idx(s) { let i = clamp(Math.floor(s / (this.L / (this.P.length - 1 || 1))), 0, this.P.length - 2); while (i > 0 && this.S[i] > s) i--; while (i < this.P.length - 2 && this.S[i + 1] < s) i++; return i; }
  at(s) { const i = this.idx(s), a = this.P[i], b = this.P[i + 1], t = clamp((s - this.S[i]) / (this.S[i + 1] - this.S[i] || 1), 0, 1); return { x: a[0] + (b[0] - a[0]) * t, y: a[1] + (b[1] - a[1]) * t, h: a[2] + (b[2] - a[2]) * t, dir: Math.atan2(b[0] - a[0], b[1] - a[1]), k: this.K[i], slope: (b[2] - a[2]) / (this.S[i + 1] - this.S[i] || 1) }; }
  project(x, y, hint = null, win = 60) { let b = 1e9, s = 0, lat = 0; const lo = hint === null ? 1 : Math.max(1, this.idx(hint) - win), hi = hint === null ? this.P.length : Math.min(this.P.length, this.idx(hint) + win); for (let i = lo; i < hi; i++) { const p = this.P[i - 1], q = this.P[i], [d, t] = segNear(x, y, p, q); if (d < b) { b = d; s = this.S[i - 1] + t * (this.S[i] - this.S[i - 1]); lat = Math.sign((q[1] - p[1]) * (x - p[0]) - (q[0] - p[0]) * (y - p[1])) * d; } } return { s, d: b, lat }; } // lat + = right of line
}

export function segNear(x, y, a, b) { const dx = b[0] - a[0], dy = b[1] - a[1], l = dx * dx + dy * dy, t = l ? clamp(((x - a[0]) * dx + (y - a[1]) * dy) / l, 0, 1) : 0; return [Math.hypot(x - a[0] - dx * t, y - a[1] - dy * t), t]; }
export function segDist(x, y, a, b) { return segNear(x, y, a, b)[0]; }
export function segHit(a, b, c, d) { const f = (p, q, r) => (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]); return f(a, b, c) * f(a, b, d) < 0 && f(c, d, a) * f(c, d, b) < 0; }
export function headingAt(P, end) { const n = P.length; let a, b; if (end) { b = P[n - 1]; let i = n - 2; while (i > 0 && Math.hypot(b[0] - P[i][0], b[1] - P[i][1]) < 5) i--; a = P[i]; } else { a = P[0]; let i = 1; while (i < n - 1 && Math.hypot(a[0] - P[i][0], a[1] - P[i][1]) < 5) i++; b = P[i]; } return Math.atan2(b[0] - a[0], b[1] - a[1]); }
export function along(P, d) { if (d < 0) { P = P.slice().reverse(); d = -d; } for (let i = 1; i < P.length; i++) { const l = Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]); if (d <= l) { const t = d / l; return [P[i - 1][0] + (P[i][0] - P[i - 1][0]) * t, P[i - 1][1] + (P[i][1] - P[i - 1][1]) * t]; } d -= l; } return P[P.length - 1]; }
// Mitred parallel line; +off = left of travel.
export function offsetLine(P, off) {
  const n = P.length, out = [], closed = n > 3 && Math.hypot(P[0][0] - P[n - 1][0], P[0][1] - P[n - 1][1]) < .01;
  for (let i = 0; i < n; i++) {
    const a = P[i - 1] || (closed ? P[n - 2] : null), b = P[i], c = P[i + 1] || (closed ? P[1] : null);
    let x1 = a ? b[0] - a[0] : c[0] - b[0], y1 = a ? b[1] - a[1] : c[1] - b[1], x2 = c ? c[0] - b[0] : x1, y2 = c ? c[1] - b[1] : y1;
    const l1 = Math.hypot(x1, y1) || 1, l2 = Math.hypot(x2, y2) || 1; x1 /= l1; y1 /= l1; x2 /= l2; y2 /= l2;
    let nx = -(y1 + y2), ny = x1 + x2; const l = Math.hypot(nx, ny) || 1; nx /= l; ny /= l; const m = off / Math.max(.6, nx * -y1 + ny * x1);
    out.push([b[0] + nx * m, b[1] + ny * m]);
  }
  return out;
}
export function resample(P, step) {
  const out = [P[0]]; let need = step;
  for (let i = 1; i < P.length; i++) { const a = P[i - 1], b = P[i], l = Math.hypot(b[0] - a[0], b[1] - a[1]); if (l < 1e-6) continue; let d = need; while (d <= l) { const t = d / l; out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, (a[2] || 0) + ((b[2] || 0) - (a[2] || 0)) * t]); d += step; } need = d - l; }
  const z = P[P.length - 1]; if (Math.hypot(out[out.length - 1][0] - z[0], out[out.length - 1][1] - z[1]) > .05) out.push(z); return out;
}
function smoothPts(P, w) { for (let pass = 0; pass < 2; pass++) P = P.map((p, i) => { const r = Math.min(w, i, P.length - 1 - i); if (!r) return p; let x = 0, y = 0, h = 0; for (let j = i - r; j <= i + r; j++) { x += P[j][0]; y += P[j][1]; h += P[j][2] || 0; } const n = 2 * r + 1; return [x / n, y / n, h / n]; }); return P; }
export function rng(seed) { let s = seed >>> 0 || 1; return () => { s = Math.imul(s ^ s >>> 15, 1 | s); s = s + Math.imul(s ^ s >>> 7, 61 | s) ^ s; return ((s ^ s >>> 14) >>> 0) / 4294967296; }; }
// Lane choice on one-way multi-lane roads and rings. which: 'left' | 'middle' | 'right'
export const laneFor = which => e => { const w = e.way, n = w.lanes || 1; if (!w.oneway || n < 2) return defaultLane(e); const L = 2 * w.half / n, k = which === 'left' ? 0 : which === 'right' ? n - 1 : Math.floor((n - 1) / 2); return w.half - L * (k + .5); };
