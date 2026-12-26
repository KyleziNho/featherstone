// Turns a RoadMap into three.js meshes. Flat surfaces are painted in a fixed order with no depth writes, so nothing z-fights.
import * as THREE from './three.js';
import { clamp, DEG, angDiff, segNear, offsetLine, resample, headingAt, rng } from './geo.js';
import { FACES } from './signs.js';

const CELL = 220;
export class Builder {
  constructor(world) { this.w = world; this.cells = new Map(); }
  cell(x, y) { const k = Math.floor(x / CELL) + ',' + Math.floor(y / CELL); let c = this.cells.get(k); if (!c) this.cells.set(k, c = { p: [], n: [], c: [], u: [], i: [] }); return c; }
  // corners: [x, y, h] counter-clockwise from the visible side
  poly(P, col, uv, flat) {
    const c = this.cell(P[0][0], P[0][1]), b = c.p.length / 3; let nx = 0, ny = 0, nz = 0; const V = P.map(q => [q[0], (q[2] || 0) + this.w.hill(q[0], q[1]), -q[1]]);
    if (flat) ny = 1; else { for (let i = 0; i < V.length; i++) { const p = V[i], q = V[(i + 1) % V.length]; nx += (p[1] - q[1]) * (p[2] + q[2]); ny += (p[2] - q[2]) * (p[0] + q[0]); nz += (p[0] - q[0]) * (p[1] + q[1]); } const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l; }
    V.forEach((v, i) => { c.p.push(v[0], v[1], v[2]); c.n.push(nx, ny, nz); c.c.push(col[0], col[1], col[2]); if (uv) c.u.push(uv[i][0], uv[i][1]); else c.u.push(P[i][0] / 6, P[i][1] / 6); });
    for (let i = 2; i < V.length; i++) c.i.push(b, b + i - 1, b + i);
  }
  box(x, y, h0, sx, sy, sz, ang, col) { // centre x,y; ang = compass heading of local +y
    const s = Math.sin(ang), c = Math.cos(ang), q = (a, b, h) => [x + a * c + b * s, y - a * s + b * c, h], X = sx / 2, Y = sy / 2, h1 = h0 + sz, d = col.map(v => v * .8);
    this.poly([q(-X, -Y, h1), q(X, -Y, h1), q(X, Y, h1), q(-X, Y, h1)], col);
    this.poly([q(-X, -Y, h0), q(X, -Y, h0), q(X, -Y, h1), q(-X, -Y, h1)], col); this.poly([q(X, Y, h0), q(-X, Y, h0), q(-X, Y, h1), q(X, Y, h1)], col);
    this.poly([q(X, -Y, h0), q(X, Y, h0), q(X, Y, h1), q(X, -Y, h1)], d); this.poly([q(-X, Y, h0), q(-X, -Y, h0), q(-X, -Y, h1), q(-X, Y, h1)], d);
  }
  meshes(mat, order) {
    const out = [];
    for (const c of this.cells.values()) { if (!c.i.length) continue; const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(c.p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(c.n, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(c.c, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(c.u, 2)); g.setIndex(c.i); g.computeBoundingSphere(); const m = new THREE.Mesh(g, mat); m.renderOrder = order || 0; m.matrixAutoUpdate = false; out.push(m); }
    return out;
  }
}
export const hex = h => { const c = new THREE.Color(h); return [c.r, c.g, c.b]; };
export const COL = { road: hex(0x55575b), pave: hex(0x9b9992), verge: hex(0x6f8a4c), kerb: hex(0xb9b7b0), white: hex(0xf3f3ee), hedge: hex(0x41552f), hedge2: hex(0x4d5f35), pole: hex(0x8d9194), dark: hex(0x1c1d1f), wall: hex(0x8f8b84), earth: hex(0x64793f) };

function noiseTex(base, spread, size) {
  const c = document.createElement('canvas'); c.width = c.height = size; const g = c.getContext('2d'), d = g.createImageData(size, size), r = rng(7);
  for (let i = 0; i < size * size; i++) { const v = base + (r() - .5) * spread; d.data[i * 4] = d.data[i * 4 + 1] = d.data[i * 4 + 2] = v; d.data[i * 4 + 3] = 255; }
  g.putImageData(d, 0, 0); g.globalAlpha = .08; for (let i = 0; i < 260; i++) { g.fillStyle = r() < .5 ? '#000' : '#fff'; g.fillRect(r() * size, r() * size, 1 + r() * 7, 1 + r() * 3); }
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8; t.colorSpace = THREE.SRGBColorSpace; return t;
}
function wallTex() {
  const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'); g.fillStyle = '#f4f0ea'; g.fillRect(0, 0, 128, 128);
  g.strokeStyle = 'rgba(0,0,0,.10)'; for (let y = 0; y < 128; y += 6) { g.beginPath(); g.moveTo(0, y); g.lineTo(128, y); g.stroke(); }
  g.fillStyle = '#fff'; g.fillRect(34, 34, 60, 50); g.fillStyle = '#39444f'; g.fillRect(38, 38, 25, 42); g.fillRect(66, 38, 24, 42); g.fillStyle = 'rgba(190,210,225,.35)'; g.fillRect(38, 38, 25, 14); g.fillRect(66, 38, 24, 14);
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 4; t.colorSpace = THREE.SRGBColorSpace; return t;
}
let MATS;
export function mats() {
  if (MATS) return MATS;
  const flat = (o = {}) => new THREE.MeshLambertMaterial({ vertexColors: true, depthWrite: false, ...o });
  const asphalt = noiseTex(215, 70, 256), grass = noiseTex(205, 80, 256);
  return MATS = {
    ground: new THREE.MeshLambertMaterial({ map: grass, color: 0x7d9455, depthWrite: false }), hillGround: new THREE.MeshLambertMaterial({ map: grass, color: 0x7d9455, polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 300 }),
    verge: flat({ map: grass }), pave: flat({ map: asphalt }), road: flat({ map: asphalt }), paint: flat(),
    high: new THREE.MeshLambertMaterial({ vertexColors: true, map: asphalt, side: THREE.DoubleSide }), highPaint: new THREE.MeshLambertMaterial({ vertexColors: true, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -40 }),
    solid: new THREE.MeshLambertMaterial({ vertexColors: true }), wall: new THREE.MeshLambertMaterial({ vertexColors: true, map: wallTex() }), tree: new THREE.MeshLambertMaterial({ vertexColors: true }),
  };
}

export class World {
  constructor(map, opts = {}) {
    this.map = map; this.opts = opts; this.group = new THREE.Group(); this.hill = opts.hill || (() => 0); this.r = rng(opts.seed || 5);
    this.fillets = new Map(); this.filletList = []; this.pads = opts.pads || []; this.atlas = opts.atlas;
    this.layers = {}; for (const k of ['verge', 'pave', 'road', 'paint', 'high', 'highPaint', 'solid', 'wall', 'sign']) this.layers[k] = new Builder(this);
    this.signalNodes(); this.ground(); this.makeFillets(); this.roads(); this.markings(); this.islands(); this.furniture(); this.buildings(); this.vegetation(); if (opts.extras) opts.extras(this);
    const M = mats(), O = { verge: 1, pave: 2, road: 3, paint: 4, high: 6, highPaint: 7, solid: 8, wall: 8, sign: 9 };
    for (const k in this.layers) for (const m of this.layers[k].meshes(k === 'sign' ? this.atlas.mat : M[k], O[k])) this.group.add(m);
    this.lamps();
  }
  covered(x, y, except, margin, h) { return this.map.covered(x, y, except, margin, h) || this.inFillet(x, y); }
  inFillet(x, y) { for (const f of this.fillets.get(Math.floor(x / 20) + ',' + Math.floor(y / 20)) || []) if (inPoly(x, y, f)) return true; return false; }
  inPad(x, y, m = 0) { return this.pads.some(p => Math.abs(x - p.x) < p.w + m && Math.abs(y - p.y) < p.w + m); }
  free(x, y, r = .4) { return !this.map.covered(x, y, null, -r) && !this.inPad(x, y, r) && !this.inFillet(x, y); }

  ground() {
    const M = mats(), R = this.map.radius + 900;
    if (this.opts.hill) { const b = new Builder(this), s = 12, n = 34; for (let i = -n; i < n; i++) for (let j = -n; j < n; j++) b.poly([[i * s, j * s], [i * s + s, j * s], [i * s + s, j * s + s], [i * s, j * s + s]], [1, 1, 1], null, true); for (const m of b.meshes(M.hillGround, 0)) this.group.add(m); }
    const g = new THREE.PlaneGeometry(2 * R, 2 * R); g.rotateX(-Math.PI / 2); const uv = g.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * R / 7, uv.getY(i) * R / 7);
    const m = new THREE.Mesh(g, M.ground); m.renderOrder = -1; this.group.add(m);
  }
  ribbon(layer, P, h, l, r, col, lift = 0) { // l, r: offsets to the left (+) and right (-)
    const A = offsetLine(P, l), B = offsetLine(P, r), b = this.layers[layer];
    for (let i = 1; i < P.length; i++) { const h0 = (h ? h[i - 1] : 0) + lift, h1 = (h ? h[i] : 0) + lift; b.poly([[A[i - 1][0], A[i - 1][1], h0], [B[i - 1][0], B[i - 1][1], h0], [B[i][0], B[i][1], h1], [A[i][0], A[i][1], h1]], col, null, true); }
  }
  disc(layer, x, y, r, col, n = 18) { const P = []; for (let i = 0; i < n; i++) P.push([x + r * Math.cos(i / n * 2 * Math.PI), y + r * Math.sin(i / n * 2 * Math.PI), 0]); this.layers[layer].poly(P, col, null, true); }
  flatPoly(layer, P, col) { if (area(P) < 0) P = P.slice().reverse(); this.layers[layer].poly(P, col, null, true); }

  urban(w) { const t = w.tags; if (t.sidewalk === 'no') return false; return t.highway === 'residential' || t.lit === 'yes' || !!t.sidewalk || w.limit === 30 || w.limit === 20; }
  roads() {
    for (const w of this.map.ways) {
      if (w.under) continue; const hi = w.high;
      if (!hi) {
        const pv = this.urban(w) && !w.service && !w.ring && !/motorway/.test(w.tags.highway); w.pave = pv ? 1.9 : 0;
        this.ribbon(pv ? 'pave' : 'verge', w.pts, null, w.half + (pv ? 1.9 : 1), -w.half - (pv ? 1.9 : 1), pv ? COL.pave : COL.verge);
        this.ribbon('road', w.pts, null, w.half, -w.half, COL.road);
      } else {
        this.ribbon('high', w.pts, w.h, w.half, -w.half, COL.road, .02);
        for (const s of [1, -1]) { // embankment or deck side
          const e = offsetLine(w.pts, s * w.half), v = offsetLine(w.pts, s * (w.half + .35)), b = this.layers.solid;
          for (let i = 1; i < e.length; i++) {
            const h0 = w.h[i - 1], h1 = w.h[i]; if (h0 < .05 && h1 < .05) continue; const mx = (v[i][0] + v[i - 1][0]) / 2, my = (v[i][1] + v[i - 1][1]) / 2; if (this.map.covered(mx, my, w, 0, (h0 + h1) / 2)) continue;
            const a = e[i - 1], c = e[i], a2 = v[i - 1], c2 = v[i], up = Math.min(h0, h1) > 1.5 ? .85 : .12, lo = w.deck ? [h0 - 1.1, h1 - 1.1] : [0, 0], col = w.deck ? COL.wall : COL.earth;
            const f = (P, k) => b.poly(s > 0 ? P : P.slice().reverse(), k);
            f([[...a, h0], [...c, h1], [...c, h1 + up], [...a, h0 + up]], COL.pole); f([[...a, h0 + up], [...c, h1 + up], [...c2, h1 + up], [...a2, h0 + up]], COL.pole); f([[...c2, lo[1]], [...a2, lo[0]], [...a2, h0 + up], [...c2, h1 + up]], col);
          }
        }
        if (w.deck) { const A = offsetLine(w.pts, w.half + .35), B = offsetLine(w.pts, -w.half - .35); for (let i = 1; i < A.length; i++) this.layers.solid.poly([[...A[i], w.h[i] - 1.1], [...B[i], w.h[i] - 1.1], [...B[i - 1], w.h[i - 1] - 1.1], [...A[i - 1], w.h[i - 1] - 1.1]], COL.wall); }
      }
      for (const k of [0, w.nodes.length - 1]) if (this.map.use.get(w.nodes[k]).length > 1 && !hi) this.disc('road', ...w.P[k], w.half, COL.road);
    }
    for (const p of this.pads) this.flatPoly('road', [[p.x - p.w, p.y - p.w], [p.x + p.w, p.y - p.w], [p.x + p.w, p.y + p.w], [p.x - p.w, p.y + p.w]], COL.road);
    this.kerbs();
  }
  // Rounded corners where roads meet, so junction mouths flare like real ones.
  makeFillets() {
    const { use, pos } = this.map;
    for (const [n, list] of use) {
      const arms = []; for (const [w, i] of list) for (const d of [-1, 1]) { const j = i + d; if (j < 0 || j >= w.nodes.length || w.under || w.high) continue; const P = d > 0 ? w.pts.slice(w.idx[i]) : w.pts.slice(0, w.idx[i] + 1).reverse(); arms.push({ w, a: headingAt(P, 0) }); }
      if (arms.length < 3) continue; const c = pos.get(n); arms.sort((p, q) => p.a - q.a); const mini = this.map.ringNode.get(n)?.mini, ring = arms.some(a => a.w.ring);
      arms.forEach((A, k) => {
        const B = arms[(k + 1) % arms.length], th = (B.a - A.a + 4 * Math.PI) % (2 * Math.PI); if (th < .35 || th > 2.75) return; // B is clockwise of A
        const r = A.w.service || B.w.service ? 3.5 : ring ? 11 : mini ? 10 : 5.5, ua = [Math.sin(A.a), Math.cos(A.a)], ub = [Math.sin(B.a), Math.cos(B.a)];
        // A's right edge meets B's left edge
        const p = [c[0] + ua[1] * A.w.half, c[1] - ua[0] * A.w.half], q = [c[0] - ub[1] * B.w.half, c[1] + ub[0] * B.w.half], det = -ua[0] * ub[1] + ub[0] * ua[1]; if (Math.abs(det) < .1) return;
        const t = (-(q[0] - p[0]) * ub[1] + ub[0] * (q[1] - p[1])) / det, X = [p[0] + ua[0] * t, p[1] + ua[1] * t]; if (Math.hypot(X[0] - c[0], X[1] - c[1]) > 40) return;
        const T = Math.min(r / Math.tan(th / 2), 22), a = [X[0] + ua[0] * T, X[1] + ua[1] * T], b = [X[0] + ub[0] * T, X[1] + ub[1] * T], arc = []; for (let i = 0; i <= 8; i++) { const s = i / 8; arc.push([(1 - s) ** 2 * a[0] + 2 * s * (1 - s) * X[0] + s * s * b[0], (1 - s) ** 2 * a[1] + 2 * s * (1 - s) * X[1] + s * s * b[1]]); }
        const poly = [[c[0] * .3 + X[0] * .7, c[1] * .3 + X[1] * .7], ...arc]; this.filletList.push({ poly, arc, ring, pave: this.urban(A.w) && this.urban(B.w) && !ring && !A.w.service && !B.w.service });
        let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; for (const [x, y] of poly) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
        for (let i = Math.floor(x0 / 20); i <= Math.floor(x1 / 20); i++) for (let j = Math.floor(y0 / 20); j <= Math.floor(y1 / 20); j++) { const k2 = i + ',' + j; (this.fillets.get(k2) || this.fillets.set(k2, []).get(k2)).push(poly); }
      });
    }
    for (const f of this.filletList) { for (let i = 2; i < f.poly.length; i++) this.flatPoly('road', [f.poly[0], f.poly[i - 1], f.poly[i]], COL.road); if (f.pave) this.ribbon('pave', f.arc, null, 1.9, -1.9, COL.pave); }
  }
  kerbLine(P, s, except, noFillet) { // s: +1 kerb sits left of the line
    const b = this.layers.solid, Q = resample(P, 2.5), O = offsetLine(Q, s * .16), h = .11;
    for (let i = 1; i < Q.length; i++) {
      const m = offsetLine([Q[i - 1], Q[i]], s * .25), x = (m[0][0] + m[1][0]) / 2, y = (m[0][1] + m[1][1]) / 2; if (this.map.covered(x, y, except, .05, 0) || !noFillet && this.inFillet(x, y) || this.inPad(x, y, 1)) continue;
      const a = Q[i - 1], c = Q[i], f = (V, k) => b.poly(s > 0 ? V : V.slice().reverse(), k); f([[a[0], a[1], 0], [c[0], c[1], 0], [c[0], c[1], h], [a[0], a[1], h]], COL.kerb); f([[a[0], a[1], h], [c[0], c[1], h], [O[i][0], O[i][1], h], [O[i - 1][0], O[i - 1][1], h]], COL.kerb);
    }
  }
  hasKerb(w) { return !w.high && !w.under && (w.pave || w.ring || w.rank >= 4 || w.oneway && !w.service) && w.tags.highway !== 'motorway'; }
  kerbs() {
    for (const w of this.map.ways) if (this.hasKerb(w)) { this.kerbLine(offsetLine(w.pts, w.half), 1, w); this.kerbLine(offsetLine(w.pts, -w.half), -1, w); }
    for (const f of this.filletList) if (f.pave || f.ring) this.kerbLine(f.arc, 1, null, true);
  }

  dash(w, off, on, gap, wid, from = 0, to = 1e9) {
    const O = resample(offsetLine(w.pts, off).map((p, i) => [p[0], p[1], w.h[i]]), 1), lay = w.high ? 'highPaint' : 'paint'; let run = [];
    const flush = () => { if (run.length > 1) this.ribbon(lay, run, run.map(p => p[2]), wid / 2, -wid / 2, COL.white, w.high ? .04 : 0); run = []; };
    O.forEach((p, i) => { const k = i % (on + gap); if (i >= from && i <= to && k <= on && !this.crossing(p, w)) run.push(p); else flush(); if (k === on) flush(); }); flush();
  }
  crossing(p, w) { // hide paint where another road runs across this one
    const ends = [w.nodes[0], w.nodes[w.nodes.length - 1]];
    for (const s of this.map.near(p[0], p[1])) { const o = s.w; if (o === w || o.under || o.service) continue; const [d, t] = segNear(p[0], p[1], s.a, s.b); if (d > o.half - .1 || Math.abs(s.ha + (s.hb - s.ha) * t - p[2]) > 2) continue; if (o.ring !== w.ring) { if (o.ring) return true; continue; } const joined = ends.includes(o.nodes[0]) || ends.includes(o.nodes[o.nodes.length - 1]); if (!joined && o.rank >= w.rank) return true; if (joined && o.rank > w.rank) return true; }
    for (let k = 0; k < 2; k++) if (this.map.use.get(ends[k]).length > 2 && !this.map.ringNode.has(ends[k])) { const q = w.P[k ? w.P.length - 1 : 0]; if (Math.hypot(p[0] - q[0], p[1] - q[1]) < 5) return true; } return false;
  }
  markings() {
    const map = this.map;
    for (const w of map.ways) {
      if (w.under || w.service) continue; const fast = w.limit > 40, res = /residential|living/.test(w.tags.highway), L = len(w.pts);
      if (!w.oneway) {
        if (w.lanes !== 1 && !res && w.half > 2.6) { const n0 = map.ringNode.has(w.nodes[0]), n1 = map.ringNode.has(w.nodes[w.nodes.length - 1]), a = n0 ? 45 : 0, b = n1 ? L - 45 : 1e9; if (n0) this.dash(w, 0, 4, 2, .12, 0, 45); if (n1) this.dash(w, 0, 4, 2, .12, Math.max(a, b)); this.dash(w, 0, fast ? 3 : 2, fast ? 6 : 4, .1, a, b); }
        if (w.lanes >= 4) for (const s of [1, -1]) this.dash(w, s * w.half / 2, 2, 4, .1);
      } else if (w.lanes > 1) for (let i = 1; i < w.lanes; i++) this.dash(w, -w.half + 2 * w.half * i / w.lanes, 2, w.ring ? 3 : 4, .1);
      if (fast && !w.ring && w.lanes !== 1 && w.half > 3) for (const s of [1, -1]) this.dash(w, s * (w.half - .3), 1e9, 0, .12);
    }
    this.giveWays = [];
    for (const r of map.rings) for (const a of map.arms(r)) if (a.entry) this.giveWay(a.entry.e, r.mini ? (x, y) => Math.hypot(x - r.c[0], y - r.c[1]) < 6.2 : (x, y) => r.project(x, y)[1] < r.half, true, r);
    for (const [n, list] of map.use) {
      if (map.ringNode.has(n) || map.nodeTags.get(n)?.highway === 'traffic_signals') continue;
      for (const [w, i] of list) {
        if (i > 0 && i < w.nodes.length - 1 || w.high || w.under) continue; const maj = list.map(q => q[0]).filter(v => v !== w); if (!maj.length) continue;
        const thru = maj.filter(v => { const q = list.find(z => z[0] === v); return q[1] > 0 && q[1] < v.nodes.length - 1; }), M = thru.length ? thru : maj.length === 2 && maj[0].tags.name === maj[1].tags.name && maj[0].tags.name !== w.tags.name ? maj : [];
        if (!M.length || M[0].rank < w.rank) continue; const e = (map.inn.get(n) || []).find(q => q.way === w); if (!e || e.L < 6) continue;
        this.giveWay(e, (x, y) => M.some(v => { for (let k = 1; k < v.pts.length; k++) if (segNear(x, y, v.pts[k - 1], v.pts[k])[0] < v.half) return true; return false; }), !w.service, null, M);
      }
    }
    for (const [n, t] of map.nodeTags) if (t.crossing === 'zebra' && map.pos.has(n)) this.zebra(n, map.pos.get(n));
    for (const s of this.signals.values()) if (s.e) { const e = s.e, off = e.way.oneway ? 0 : e.way.half / 2, hw = e.way.oneway ? e.way.half : e.way.half / 2, d = headingAt(e.pts, 1); this.bar(s.p[0] - Math.cos(d) * off - Math.sin(d) * 2, s.p[1] + Math.sin(d) * off - Math.cos(d) * 2, d, hw * 2 - .3, .3, s.h); }
  }
  bar(x, y, d, w, t, h = 0) { const s = Math.sin(d), c = Math.cos(d), X = w / 2, Y = t / 2; this.layers[h > .05 ? 'highPaint' : 'paint'].poly([[-X, -Y], [X, -Y], [X, Y], [-X, Y]].map(([a, b]) => [x + a * c + b * s, y - a * s + b * c, h + (h > .05 ? .04 : 0)]), COL.white, null, true); }
  giveWay(e, inside, full, ring, major) {
    const two = !e.way.oneway, W = e.way.half, u0 = two ? .15 : -W + .2, u1 = W - .2, pts = [], n = Math.max(3, Math.round((u1 - u0) / .3)), back = resample(e.pts.slice().reverse(), .25).slice(0, 260);
    for (let k = 0; k <= n; k++) { const L = offsetLine(back, -(u0 + (u1 - u0) * k / n)), q = L.find(p => !inside(p[0], p[1])); if (q) pts.push(q); } // walk back until clear of the main road
    if (pts.length < 3) return; const d = headingAt(e.pts, 1), mid = pts[pts.length >> 1]; e.stop = { x: mid[0], y: mid[1], d }; this.giveWays.push({ e, x: mid[0], y: mid[1], d, ring, major });
    if (!full || e.way.high) return; const s = Math.sin(d), c = Math.cos(d), P = resample(pts, .1);
    const seg = (i, b) => { const q = P.slice(i, i + 7); if (q.length > 1) this.ribbon('paint', q.map(p => [p[0] - s * b, p[1] - c * b]), null, .1, -.1, COL.white); };
    for (let i = 0; i < P.length; i += 9) { seg(i, .15); if (!ring || ring.mini) seg(i, .5); }
    if (e.way.rank >= 2 && e.L > 14) { const T = (a, b) => [mid[0] - s * (3.2 + b) + c * a, mid[1] - c * (3.2 + b) - s * a]; for (const k of [1, -1]) this.flatPoly('paint', [T(-.62 * k, 0), T(-.42 * k, 0), T(0, 2.6), T(0, 3.4)], COL.white); this.flatPoly('paint', [T(-.62, 0), T(.62, 0), T(.55, .25), T(-.55, .25)], COL.white); }
  }
  zebra(n, p) {
    const [w, k] = this.map.use.get(n)[0]; if (w.high) return; const P = w.pts, i = clamp(w.idx[k], 1, P.length - 1), d = Math.atan2(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]), s = Math.sin(d), c = Math.cos(d);
    for (let a = -w.half + .4, j = 0; a < w.half - .1; a += .6, j++) if (j % 2 === 0) this.bar(p[0] + a * c, p[1] - a * s, d, .6, 2.8);
    for (const g of [-1, 1]) { const a = g * (w.half + .5), x = p[0] + a * c, y = p[1] - a * s; for (let j = 0; j < 5; j++) this.layers.solid.box(x, y, j * .5, .1, .1, .5, d, j % 2 ? COL.white : COL.dark); this.layers.solid.box(x, y, 2.5, .3, .3, .3, d, hex(0xf0a020)); }
  }

  islands() {
    for (const r of this.map.rings) {
      const [x, y] = r.c;
      if (r.mini) { this.disc('road', x, y, 6.6, COL.road); this.disc('paint', x, y, 1.5, COL.white, 24); for (let k = 0; k < 3; k++) { const a0 = k * 2.094, arc = []; for (let i = 0; i <= 6; i++) { const a = a0 + i / 6 * 1.1; arc.push([x + 3.2 * Math.sin(a), y + 3.2 * Math.cos(a)]); } this.ribbon('paint', arc, null, .12, -.12, COL.white); const a = a0 + 1.1, t = [Math.cos(a), -Math.sin(a)], m = [Math.sin(a), Math.cos(a)], q = arc[6]; this.flatPoly('paint', [[q[0] + t[0] * .9, q[1] + t[1] * .9], [q[0] + m[0] * .4, q[1] + m[1] * .4], [q[0] - m[0] * .4, q[1] - m[1] * .4]], COL.white); } continue; }
      const inner = r.inner = resample(offsetLine(r.line, -r.half - .3), Math.max(1.5, r.R / 14)), thru = this.map.ways.some(w => !w.ring && w.P.some(p => inPoly(p[0], p[1], inner)));
      if (r.R > 40 || thru || inner.length < 7) continue; const H = clamp(r.R * .055, .35, 1.3), S = [[1, .1], [.82, H * .55], [.5, H * .9]], b = this.layers.solid, at = (p, [k, h]) => [x + (p[0] - x) * k, y + (p[1] - y) * k, h];
      for (let i = 1; i < inner.length; i++) { const p = inner[i - 1], q = inner[i]; for (let k = 1; k < S.length; k++) b.poly([at(q, S[k - 1]), at(p, S[k - 1]), at(p, S[k]), at(q, S[k])], COL.earth); b.poly([at(q, S[2]), at(p, S[2]), [x, y, H]], COL.earth); }
    }
  }
  signalNodes() {
    this.signals = new Map(); const map = this.map;
    for (const [n, t] of map.nodeTags) {
      const cross = t.highway === 'crossing'; if (t.highway !== 'traffic_signals' && !(cross && t.crossing === 'traffic_signals') || !map.pos.has(n)) continue; const p = map.pos.get(n), h = map.nodeH.get(n);
      if (cross) { if (!map.use.get(n)[0][0].under) this.signals.set(n, { n, p, e: null, h, cross, phase: 'G' }); continue; }
      const jd = q => { const o = map.out.get(n)?.find(f => !(f.way === q.way && f.back !== q.back)); return o ? (map.use.get(o.b).length > 1 ? o.L : o.L + 500) : 1e9; }, e = (map.inn.get(n) || []).slice().sort((a, b) => jd(a) - jd(b))[0]; if (!e || e.way.under) continue;
      let ring = null; for (const r of map.rings) if (!r.mini && r.R > 30 && r.project(...p)[1] < 45) ring = r;
      this.signals.set(n, { n, p, e, h, ring, phase: ring ? (e.way.ring ? 'B' : 'A') : Math.abs(Math.sin(headingAt(e.pts, 1) - .4)) > .7 ? 'A' : 'B' });
    }
  }
  // UK sequence: red, red+amber, green, amber, red
  signalState(s, t) { if (s.phase === 'G') return 'green'; const T = 34, u = ((t + (s.phase === 'B' ? T / 2 : 0)) % T + T) % T; return u < 2 ? 'redamber' : u < 13 ? 'green' : u < 16 ? 'amber' : 'red'; }

  post(key, x, y, face, size, poleH = 2.1, z = 0) { // face: compass heading of the traffic that reads it
    const f = this.atlas.get(...key); if (!f) return; const b = this.layers, H = size / f.a, s = Math.sin(face), c = Math.cos(face), Q = (a, k, q) => [x + a * c + k * s, y - a * s + k * c, q + z], id = key[0], w = size / 2;
    b.sign.poly([Q(-w, -.06, poleH), Q(w, -.06, poleH), Q(w, -.06, poleH + H), Q(-w, -.06, poleH + H)], [1, 1, 1], [[f.u0, f.v0], [f.u1, f.v0], [f.u1, f.v1], [f.u0, f.v1]]);
    const board = /^(ads|cv|st)/.test(id); if (id.startsWith('ads')) (this.boards ||= []).push([x, y]); if (!board) b.solid.box(x, y, z, .08, .08, poleH + H * .7, face, COL.pole); else { for (const a of [-w * .7, w * .7]) b.solid.box(x + a * c, y - a * s, z, .09, .07, poleH + H * .7, face, COL.pole); b.solid.poly([Q(w, -.045, poleH), Q(-w, -.045, poleH), Q(-w, -.045, poleH + H), Q(w, -.045, poleH + H)], COL.pole); }
  }
  // Put a sign beside the road, `d` metres before the end of an edge chain.
  nearside(chain, d, key, size, poleH, right) {
    const P = []; for (const e of chain) e.pts.forEach((q, i) => P.push([q[0], q[1], e.h[i]])); const R = resample(P, 1), i = R.length - 1 - Math.round(d); if (i < 4) return false;
    const a = R[i - 2], b = R[Math.min(R.length - 1, i + 2)], dir = Math.atan2(b[0] - a[0], b[1] - a[1]); let acc = 0, e = chain[chain.length - 1]; for (let k = chain.length - 1; k >= 0; k--) { acc += chain[k].L; if (acc >= d) { e = chain[k]; break; } }
    const s = right ? -1 : 1; for (let o = e.way.half + .6 + size * .45; o < e.way.half + 7; o += .5) { const x = R[i][0] - Math.cos(dir) * o * s, y = R[i][1] + Math.sin(dir) * o * s; if (this.free(x, y, size * .45)) { this.post(key, x, y, dir, size, poleH, R[i][2] > .3 ? R[i][2] - .3 : 0); return true; } } return false;
  }
  label(a) { return { label: (a.ref || a.name || '').split(';')[0], isRef: !!a.ref, kind: a.motorway ? 'mway' : a.way.tags.highway.startsWith('trunk') ? 'trunk' : 'other' }; }
  furniture() {
    const map = this.map, sol = this.layers.solid;
    for (const r of map.rings) {
      const arms = map.arms(r), exits = arms.filter(q => q.exit && !q.service);
      for (const a of arms) {
        if (!a.entry || a.service && r.R > 40) continue; const e = a.entry.e, chain = map.extend(e, 260, true), L = chain.reduce((s, q) => s + q.L, 0), d = headingAt(e.pts, 1), gw = e.stop || { x: 0, y: 0, d }, w = e.way, fast = w.limit >= 40, sig = chain.slice(-3).some(q => { const z = this.signals.get(q.b); return z && !z.cross; });
        if (!sig) this.nearside(chain, r.half + 3.5, FACES.giveway(), .9, 1.7);
        if (r.mini) this.nearside(chain, 7.5, FACES.mini(), .6, 1.05); if (w.service) continue;
        if (!r.mini && L > 90) this.nearside(chain, Math.min(L - 15, fast ? 150 : 85), FACES.roundabout(), .9, 1.9);
        if (sig && L > 120) this.nearside(chain, Math.min(L - 25, 125), FACES.signals(), .9, 1.9);
        if (w.rank >= 3 && L > 60 && exits.length > 1) { const base = a.b * DEG + Math.PI, list = exits.map(q => ({ ...this.label(q), rel: angDiff(q.exit.b * DEG, base) })); this.nearside(chain, Math.min(L - 8, fast ? 100 : 58), FACES.ads(r.c.map(Math.round) + a.id, w.tags.highway.startsWith('trunk'), list, r.mini), fast ? 3.4 : 2.5, 1.5); }
        if (r.inner && r.R > 8) { // chevrons and turn-left on the island, facing this entry
          let best, bd = 1e9; const s = Math.sin(gw.d), c = Math.cos(gw.d); for (const p of r.inner) { const f = (p[0] - gw.x) * s + (p[1] - gw.y) * c, l = Math.abs((p[0] - gw.x) * c - (p[1] - gw.y) * s); if (f > 0 && l * 3 + f < bd) { bd = l * 3 + f; best = p; } }
          if (best) { const X = best[0] + s * 1.3, Y = best[1] + c * 1.3, big = r.R > 20; if (!map.covered(X, Y, null, -.3)) { this.post(FACES.chevron(true), X, Y, gw.d, big ? 3 : 2, big ? .75 : .5); this.post(FACES.turnleft(), X, Y, gw.d, .7, big ? 1.75 : 1.2); } }
        }
      }
    }
    for (const g of this.giveWays) { if (g.ring || g.e.way.service) continue; if (g.e.way.nodes.some(n => map.nodeTags.get(n)?.highway === 'give_way')) this.nearside(map.extend(g.e, 40, true), (g.major?.[0]?.half || 3) + 2.5, FACES.giveway(), .75, 1.8); }
    for (const e of map.edges) { // speed-limit changes
      if (e.way.service || !e.way.limit || e.way.under || e.way.ring) continue;
      for (const f of map.out.get(e.b) || []) { if (f.way === e.way || !f.way.limit || f.way.limit === e.way.limit || f.way.ring || f.way.service || f.way.under || f.L < 6 || Math.abs(angDiff(headingAt(f.pts, 0), headingAt(e.pts, 1))) > .9) continue; for (const side of [false, true]) this.nearside([f], f.L - 4, FACES.limit(f.way.limit), .75, 2, side); }
    }
    for (const [n, list] of map.use) { // keep-left bollards where a two-way road splits round an island
      if (list.length < 3 || list.length > 4) continue; const p = map.pos.get(n), one = list.filter(([w]) => w.oneway && !w.ring && !w.service), two = list.filter(([w]) => !w.oneway && !w.service); if (one.length !== 2 || two.length !== 1 || one.some(([w]) => w.high)) continue;
      const e = (map.inn.get(n) || []).find(q => q.way === two[0][0]); if (!e) continue; const d = headingAt(e.pts, 1); for (let t = 3; t < 40; t++) { const x = p[0] + Math.sin(d) * t, y = p[1] + Math.cos(d) * t; if (this.free(x, y, .45)) { sol.box(x, y, 0, .45, .25, 1.05, d, COL.white); this.post(FACES.keepleft(), x - Math.sin(d) * .1, y - Math.cos(d) * .1, d, .44, .5); break; } }
    }
    for (const w of map.ways) { // sharp bends on faster roads
      if (w.service || w.ring || w.oneway || w.high || w.limit && w.limit < 40 || /residential/.test(w.tags.highway)) continue; const P = resample(w.pts, 2); if (P.length < 30) continue; let run = 0, i0 = 0;
      for (let i = 6; i < P.length - 6; i++) { const k = angDiff(Math.atan2(P[i + 6][0] - P[i][0], P[i + 6][1] - P[i][1]), Math.atan2(P[i][0] - P[i - 6][0], P[i][1] - P[i - 6][1])) / 12; if (Math.abs(k) > 1 / 75 && (!run || Math.sign(k) === Math.sign(run))) { if (!run) i0 = i; run += k * 2; } else { if (Math.abs(run) > .6) this.bend(w, P, i0, i, run); run = 0; } }
    }
    let names = 0; for (const g of this.giveWays) { const nm = g.e.way.tags.name; if (!nm || g.ring || g.e.way.service || names > 60 || Math.hypot(g.x, g.y) > 700) continue; const d = g.d, W = g.e.way.half * 1.5 + 1.6, x = g.x + Math.cos(d) * W - Math.sin(d) * 1.5, y = g.y - Math.sin(d) * W - Math.cos(d) * 1.5; if (this.free(x, y, .7)) { names++; this.post(FACES.street(nm), x, y, d + Math.PI, 1.5, .45); } }
  }
  bend(w, P, a, b, turn) {
    const left = turn < 0;
    for (const [i0, dir, L] of [[a - 28, 1, left], [b + 28, -1, !left]]) { const i = clamp(i0, 2, P.length - 3), p = P[i], q = P[i + dir], d = Math.atan2(q[0] - p[0], q[1] - p[1]), o = w.half + 1.1, x = p[0] - Math.cos(d) * o, y = p[1] + Math.sin(d) * o; if (Math.hypot(x, y) < 1100 && this.free(x, y)) this.post(FACES.bend(L), x, y, d, .75, 1.9); }
    if (Math.abs(turn) > .8) for (const [i, dir, L] of [[Math.max(4, a - 6), 1, left], [Math.min(P.length - 5, b + 6), -1, !left]]) { const p = P[i], q = P[clamp(i + dir * 2, 0, P.length - 1)], d = Math.atan2(q[0] - p[0], q[1] - p[1]); for (let t = 6; t < 90; t++) { const x = p[0] + Math.sin(d) * t, y = p[1] + Math.cos(d) * t; if (!this.map.covered(x, y, null, -1.4)) { (this.noHedge ||= []).push([x, y]); this.post(FACES.chevron(L), x, y, d, 1.8, 1.1); break; } } }
  }
  lamps() { // traffic light heads
    const place = [], map = this.map;
    for (const s of this.signals.values()) {
      let dirs; if (s.cross) { const [w, i] = map.use.get(s.n)[0], j = clamp(w.idx[i], 1, w.pts.length - 1), d = Math.atan2(w.pts[j][0] - w.pts[j - 1][0], w.pts[j][1] - w.pts[j - 1][1]); dirs = w.oneway ? [[d, w.half, true]] : [[d, w.half], [d + Math.PI, w.half]]; } else dirs = [[headingAt(s.e.pts, 1), s.e.way.half, s.e.way.oneway]];
      for (const [d, W, both] of dirs) for (const o of both ? [-W - .6, W + .6] : [-W - .6]) { const x = s.p[0] + Math.cos(d) * o - Math.sin(d) * .6, y = s.p[1] - Math.sin(d) * o - Math.cos(d) * .6; if (!map.covered(x, y, null, .1, s.h)) place.push({ s, x, y, d, h: s.h }); }
    }
    this.lampList = place; if (!place.length) return; const bx = new Builder(this);
    for (const p of place) { bx.box(p.x, p.y, p.h, .11, .11, 2.4, p.d, COL.dark); bx.box(p.x, p.y, p.h + 2.3, .34, .22, 1, p.d, COL.dark); bx.box(p.x, p.y, p.h + 2.24, .46, .03, 1.12, p.d, COL.white); } for (const m of bx.meshes(mats().solid, 8)) this.group.add(m);
    const im = this.lampMesh = new THREE.InstancedMesh(new THREE.CircleGeometry(.115, 14), new THREE.MeshBasicMaterial(), place.length * 3), M = new THREE.Matrix4(), Q = new THREE.Quaternion(), up = new THREE.Vector3(0, 1, 0), one = new THREE.Vector3(1, 1, 1);
    place.forEach((p, i) => { Q.setFromAxisAngle(up, -p.d); for (let k = 0; k < 3; k++) { M.compose(new THREE.Vector3(p.x - Math.sin(p.d) * .13, p.h + 3.1 - k * .3, -(p.y - Math.cos(p.d) * .13)), Q, one); im.setMatrixAt(i * 3 + k, M); im.setColorAt(i * 3 + k, new THREE.Color(0x222222)); } }); im.frustumCulled = false; im.renderOrder = 9; this.group.add(im); this.lastPhase = '';
  }
  tick(t) {
    if (!this.lampMesh) return; const st = this.lampList.map(p => this.signalState(p.s, t)), key = st.join(); if (key === this.lastPhase) return; this.lastPhase = key;
    const on = [0xff2a1a, 0xffae1a, 0x22f08a].map(c => new THREE.Color(c)), off = [0x2a0806, 0x2a1a04, 0x04200f].map(c => new THREE.Color(c));
    st.forEach((s, i) => [s.startsWith('red'), s === 'amber' || s === 'redamber', s === 'green'].forEach((v, k) => this.lampMesh.setColorAt(i * 3 + k, (v ? on : off)[k]))); this.lampMesh.instanceColor.needsUpdate = true;
  }

  buildings() {
    const b = this.layers.wall, sld = this.layers.solid, R = this.map.radius; this.foot = new Set(); const bricks = [0xb5785c, 0xa9674e, 0xc08d6c, 0xd8cdb9, 0x9c6a57].map(hex), roofs = [0x6b4a3e, 0x55504c, 0x7a5344].map(hex);
    for (const e of this.map.data.extra) {
      const t = e.tags || {}; if (e.type !== 'way' || !t.building || !e.geometry) continue; let P = e.geometry.map(g => this.map.proj.to(g.lat, g.lon)); if (P.length < 4 || Math.hypot(P[0][0], P[0][1]) > R + 100) continue;
      P.pop(); if (area(P) < 0) P.reverse(); if (P.some(p => this.map.covered(p[0], p[1], null, .2) || this.inPad(p[0], p[1], 6))) continue;
      const big = /industrial|commercial|retail|school|agricultural|church/.test(t.building), A = area(P), H = +t['building:levels'] ? Math.min(12, t['building:levels'] * 2.7) : /garage|hut/.test(t.building) ? 2.4 : big ? (A > 1500 ? 9 : 6) : A > 400 ? 6 : 5.3, c = big ? [.74, .76, .78] : bricks[Math.floor(this.r() * bricks.length)], rc = roofs[Math.floor(this.r() * roofs.length)], lens = P.map((p, i) => { const q = P[(i + 1) % P.length]; return Math.hypot(q[0] - p[0], q[1] - p[1]); });
      P.forEach((p, i) => { const q = P[(i + 1) % P.length], l = lens[i]; if (l < .3) return; const n = Math.max(1, Math.round(l / 3.2)), m = Math.max(1, Math.round(H / 2.7)), z = H > 2.6 && l > 2; b.poly([[...p, 0], [...q, 0], [...q, H], [...p, H]], c, z ? [[0, 0], [n, 0], [n, m], [0, m]] : [[0, 0], [.1, 0], [.1, .1], [0, .1]]); this.foot.add(Math.floor(p[0] / 30) + ',' + Math.floor(p[1] / 30)); });
      if (!big && P.length <= 10 && H > 3 && A < 700) { // gable along the longest wall
        const k = lens.indexOf(Math.max(...lens)), p = P[k], q = P[(k + 1) % P.length], u = [(q[0] - p[0]) / lens[k], (q[1] - p[1]) / lens[k]], v = [-u[1], u[0]]; let a0 = 1e9, a1 = -1e9, b0 = 1e9, b1 = -1e9; for (const z of P) { const a = (z[0] - p[0]) * u[0] + (z[1] - p[1]) * u[1], g = (z[0] - p[0]) * v[0] + (z[1] - p[1]) * v[1]; a0 = Math.min(a0, a); a1 = Math.max(a1, a); b0 = Math.min(b0, g); b1 = Math.max(b1, g); }
        const o = .3, X = (a, g, h) => [p[0] + u[0] * a + v[0] * g, p[1] + u[1] * a + v[1] * g, h], bm = (b0 + b1) / 2, rh = H + Math.min(3, (b1 - b0) * .32); const f1 = [X(a0 - o, b0 - o, H - .1), X(a1 + o, b0 - o, H - .1), X(a1 + o, bm, rh), X(a0 - o, bm, rh)], f2 = [X(a1 + o, b1 + o, H - .1), X(a0 - o, b1 + o, H - .1), X(a0 - o, bm, rh), X(a1 + o, bm, rh)]; sld.poly(f1, rc); sld.poly(f2, rc.map(z => z * .85)); for (const f of [f1, f2]) sld.poly(f.slice().reverse(), [.3, .28, .26]); sld.poly([X(a0, b1, H - .1), X(a0, b0, H - .1), X(a0, bm, rh - .1)], c); sld.poly([X(a1, b0, H - .1), X(a1, b1, H - .1), X(a1, bm, rh - .1)], c);
      } else for (const t3 of THREE.ShapeUtils.triangulateShape(P.map(p => new THREE.Vector2(p[0], p[1])), [])) { let q = t3.map(i => [...P[i], H]); if (area(q) < 0) q.reverse(); sld.poly(q, big ? [.55, .57, .6] : rc); }
    }
  }
  builtNear(x, y) { const i = Math.floor(x / 30), j = Math.floor(y / 30); for (let a = -1; a < 2; a++) for (let b = -1; b < 2; b++) if (this.foot.has((i + a) + ',' + (j + b))) return true; return false; }
  vegetation() {
    const trees = [], lamps = [], hb = this.layers.solid, map = this.map, r = this.r;
    for (const w of map.ways) {
      if (w.under || w.ring || w.high || w.service && w.tags.service) continue; const rural = !this.urban(w) && w.rank <= 4 && !w.service && !w.oneway;
      if (rural && this.opts.hedges !== false) for (const s of [1, -1]) {
        const off = w.half + 1.5, L = resample(offsetLine(w.pts, s * off), 3), O = offsetLine(L, s * 1.1); let prev = 0; w.hedge = off;
        for (let i = 1; i < L.length; i++) {
          const a = L[i - 1], c = L[i], a2 = O[i - 1], c2 = O[i], mx = (c2[0] + a[0]) / 2, my = (c2[1] + a[1]) / 2; if (!this.free(mx, my, 1.4) || !this.free(c[0], c[1], .8) || !this.free(a[0], a[1], .8) || this.builtNear(mx, my) || map.rings.some(q => Math.hypot(mx - q.c[0], my - q.c[1]) < q.R + 45) || (this.noHedge || []).some(q => Math.hypot(mx - q[0], my - q[1]) < 3)) { prev = 0; continue; }
          const h1 = 1.45 + r() * .4, h0 = prev || h1, f = (P, k) => hb.poly(s > 0 ? P : P.slice().reverse(), k), k = r() < .5 ? COL.hedge : COL.hedge2; prev = h1;
          f([[a[0], a[1], 0], [c[0], c[1], 0], [c[0], c[1], h1], [a[0], a[1], h0]], k); f([[a[0], a[1], h0], [c[0], c[1], h1], [c2[0], c2[1], h1], [a2[0], a2[1], h0]], COL.hedge2); f([[c2[0], c2[1], 0], [a2[0], a2[1], 0], [a2[0], a2[1], h0], [c2[0], c2[1], h1]], k); if (r() < .06) trees.push([c2[0], c2[1]]);
        }
      } else if (!w.service) for (const p of resample(offsetLine(w.pts, w.half + 7), 24)) if (r() < .45) { const x = p[0] + (r() - .5) * 6, y = p[1] + (r() - .5) * 6; if (this.free(x, y, 2.5) && !this.builtNear(x, y)) trees.push([x, y]); }
      if (w.tags.lit === 'yes' && !w.service) { const L = resample(offsetLine(w.pts, w.half + .9), 1); for (let i = 15; i < L.length; i += 34) if (this.free(L[i][0], L[i][1], .3) && !(this.boards || []).some(b => Math.hypot(b[0] - L[i][0], b[1] - L[i][1]) < 16)) lamps.push([L[i][0], L[i][1], Math.atan2(L[i][0] - L[i - 1][0], L[i][1] - L[i - 1][1])]); }
    }
    for (let i = 0; i < 260; i++) { const x = (r() - .5) * 2 * map.radius, y = (r() - .5) * 2 * map.radius; if (this.free(x, y, 6) && !this.builtNear(x, y)) trees.push([x, y]); }
    for (const e of map.data.extra) if (e.type === 'node' && e.tags?.highway === 'street_lamp') { const [x, y] = map.proj.to(e.lat, e.lon); if (Math.hypot(x, y) < map.radius && this.free(x, y, .1)) lamps.push([x, y, 0]); }
    const M = new THREE.Matrix4(), Q = new THREE.Quaternion(), U = new THREE.Vector3(0, 1, 0), V = new THREE.Vector3(), S = new THREE.Vector3(1, 1, 1);
    const inst = (geo, mat, list, fn) => { if (!list.length) return; const im = new THREE.InstancedMesh(geo, mat, list.length); list.forEach((p, i) => { fn(p); V.set(p[0], this.hill(p[0], p[1]), -p[1]); M.compose(V, Q, S); im.setMatrixAt(i, M); }); im.renderOrder = 8; im.computeBoundingSphere(); this.group.add(im); };
    inst(treeGeo(), mats().tree, trees.filter(t => !map.rings.some(q => q.R < 40 && Math.hypot(t[0] - q.c[0], t[1] - q.c[1]) < q.R + 25)), () => { const s = .75 + r() * .7; Q.setFromAxisAngle(U, r() * 6); S.set(s, s * (.9 + r() * .3), s); });
    S.set(1, 1, 1); inst(lampGeo(), mats().solid, lamps, p => Q.setFromAxisAngle(U, -p[2]));
  }
  dispose() { this.group.traverse(o => { if (o.geometry && o.geometry !== TG && o.geometry !== LG) o.geometry.dispose(); if (o.isInstancedMesh) o.dispose(); }); this.group.removeFromParent(); }
}
const len = P => P.reduce((s, p, i) => i ? s + Math.hypot(p[0] - P[i - 1][0], p[1] - P[i - 1][1]) : 0, 0);
export const area = P => { let a = 0; for (let i = 0; i < P.length; i++) { const q = P[(i + 1) % P.length]; a += P[i][0] * q[1] - q[0] * P[i][1]; } return a / 2; };
export function inPoly(x, y, P) { let c = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) if ((P[i][1] > y) !== (P[j][1] > y) && x < (P[j][0] - P[i][0]) * (y - P[i][1]) / (P[j][1] - P[i][1]) + P[i][0]) c = !c; return c; }
export function merge(parts) { // [geometry, hexColour, matrix?] -> one vertex-coloured geometry
  const p = [], n = [], c = [], idx = []; let b = 0; const v = new THREE.Vector3();
  for (const [g, col, m] of parts) { const q = g.attributes.position, nn = g.attributes.normal, k = new THREE.Color(col), nm = m ? new THREE.Matrix3().getNormalMatrix(m) : null; for (let i = 0; i < q.count; i++) { v.fromBufferAttribute(q, i); if (m) v.applyMatrix4(m); p.push(v.x, v.y, v.z); v.fromBufferAttribute(nn, i); if (nm) v.applyMatrix3(nm).normalize(); n.push(v.x, v.y, v.z); c.push(k.r, k.g, k.b); } if (g.index) for (const i of g.index.array) idx.push(i + b); else for (let i = 0; i < q.count; i++) idx.push(i + b); b += q.count; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(n, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(c, 3)); g.setIndex(idx); return g;
}
export const at = (x, y, z, rx = 0, ry = 0, rz = 0) => new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(rx, ry, rz)).setPosition(x, y, z);
let TG, LG;
function treeGeo() { return TG ||= merge([[new THREE.CylinderGeometry(.14, .22, 2.4, 6), 0x5b4a3a, at(0, 1.2, 0)], [new THREE.IcosahedronGeometry(1.9, 1), 0x56693a, at(0, 3.7, 0)], [new THREE.IcosahedronGeometry(1.4, 1), 0x63753f, at(.9, 4.7, .4)], [new THREE.IcosahedronGeometry(1.3, 1), 0x4e6234, at(-.8, 4.6, -.5)]]); }
function lampGeo() { return LG ||= merge([[new THREE.CylinderGeometry(.06, .09, 6.5, 6), 0x8d9194, at(0, 3.25, 0)], [new THREE.BoxGeometry(1.3, .07, .07), 0x8d9194, at(.6, 6.5, 0)], [new THREE.BoxGeometry(.55, .1, .2), 0xd8dadc, at(1.3, 6.47, 0)]]); }
