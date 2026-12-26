// Other drivers. They follow real lanes, give way at roundabouts and lights, and react to the learner.
import * as THREE from './three.js';
import { clamp, MPH, angDiff, laneFor, rng } from './geo.js';
import { carGeo, carTrim } from './cockpit.js';
const N = 26, COLS = [0xc9ced3, 0x2d3136, 0x8a1f24, 0x24518c, 0xf0f0ee, 0x6d7479, 0x3d5a45, 0xa9a08c];
export class Traffic {
  constructor(scene) {
    this.cars = []; const mk = (g, m, n = N) => { const i = new THREE.InstancedMesh(g, m, n); i.frustumCulled = false; i.count = 0; i.renderOrder = 10; scene.add(i); return i; };
    this.body = mk(carGeo(), new THREE.MeshLambertMaterial({ vertexColors: true })); this.trim = mk(carTrim(), new THREE.MeshLambertMaterial({ vertexColors: true })); this.lights = mk(new THREE.BoxGeometry(.2, .13, .08), new THREE.MeshBasicMaterial(), N * 6);
    const sh = new THREE.PlaneGeometry(2.2, 4.6); sh.rotateX(-Math.PI / 2); this.shadow = mk(sh, new THREE.MeshBasicMaterial({ color: 0, transparent: true, opacity: .38, depthWrite: false })); this.shadow.renderOrder = 7.5; this.r = rng(11); this.t = 0; this.blink = 0; this.maxBrakeForPlayer = 0;
  }
  clear() { this.cars.length = 0; this.maxBrakeForPlayer = 0; this.spawner = null; }
  setup(map, world, seed = 11) { this.map = map; this.world = world; this.r = rng(seed); this.cache = new Map(); }
  // Path plus speed plan and stopping points
  plan(edges, which) {
    const key = edges.map(e => this.map.edges.indexOf(e)).join() + which; if (this.cache.has(key)) return this.cache.get(key);
    const p = this.map.path(edges, laneFor(which)), n = p.P.length, V = new Float32Array(n), gates = []; let k = 0;
    edges.forEach(e => { e._cap = (e.way.limit || 30) * MPH * .93; }); let ei = 0; const ends = []; let acc = 0; for (const e of edges) ends.push(acc += e.L); const scale = p.L / acc;
    for (let i = 0; i < n; i++) { while (ei < ends.length - 1 && p.S[i] > ends[ei] * scale) ei++; let c = 0; for (let j = Math.max(0, i - 3); j < Math.min(n, i + 4); j++) c = Math.max(c, Math.abs(p.K[j])); V[i] = Math.min(edges[ei]._cap, Math.sqrt(2 / Math.max(c, 1e-4))); }
    for (let i = n - 2; i >= 0; i--) V[i] = Math.min(V[i], Math.sqrt(V[i + 1] ** 2 + 2 * 1.6));
    edges.forEach((e, i) => {
      const nx = edges[i + 1]; if (!nx) return; const sg = this.world.signals.get(e.b), ring = this.map.ringNode.get(e.b);
      if (sg && !sg.cross && sg.e.way === e.way) gates.push({ s: p.project(...sg.p).s - 4.5, sig: sg });
      if (ring && (nx.way.ring || ring.mini) && !e.way.ring && e.stop) { const q = p.project(e.stop.x, e.stop.y); gates.push({ s: q.s - 2.6, ring, sE: ring.mini ? ring.project(...p.P[p.idx(q.s + 3)])[0] : ring.nodeS.get(e.b), sig2: !!(sg && !sg.cross) }); }
      else if (!ring && e.stop && !(sg && !sg.cross)) { const q = p.project(e.stop.x, e.stop.y); gates.push({ s: q.s - 2.6, give: e, n: this.map.pos.get(e.b) }); }
    });
    // where this car leaves each ring, for signalling and conflict checks
    const rings = []; edges.forEach((e, i) => { const r = this.map.ringNode.get(e.b), nx = edges[i + 1], p0 = this.map.pos.get(e.b); if (!r || !nx) return; if (!e.way.ring && (nx.way.ring || r.mini)) rings.push({ r, inS: p.project(...p0).s, outS: 1e9, inR: r.nodeS.get(e.b) }); const c = rings[rings.length - 1]; if (c && c.r === r && c.outS === 1e9 && !nx.way.ring) { c.outS = p.project(...p0).s + (r.mini ? 4 : 0); c.outR = r.nodeS.get(e.b); } });
    for (const c of rings) if (c.r.mini) { let lo = 1e9, hi = -1; for (let i = 0; i < n; i++) if (Math.hypot(p.P[i][0] - c.r.c[0], p.P[i][1] - c.r.c[1]) < 6 && Math.abs(p.S[i] - c.inS) < 20) { lo = Math.min(lo, p.S[i]); hi = p.S[i]; } if (hi > 0) { c.inS = lo; c.outS = hi; const q = p.at(hi - 1); c.outR = c.r.project(q.x, q.y)[0]; } }
    for (const c of rings) { const at0 = p.at(Math.max(0, c.inS - 25)).dir, at1 = p.at(Math.min(p.L, c.outS + 20)).dir, t = angDiff(at1, at0); c.turn = t < -.6 ? -1 : t > .6 || c.outS - c.inS > c.r.L * .62 ? 1 : 0; }
    const o = { path: p, V, gates, rings, edges }; this.cache.set(key, o); return o;
  }
  add(edges, s, which = 'left', v) { if (this.cars.length >= N) return null; const pl = this.plan(edges, which); if (pl.path.L < 30) return null; const q = pl.path.at(s); for (const c of this.cars) if (Math.hypot(c.x - q.x, c.y - q.y) < 14) return null; if (this.player && Math.hypot(this.player.x - q.x, this.player.y - q.y) < 30) return null; const i = pl.path.idx(s), c = { ...pl, s, v: v ?? pl.V[i], a: 0, x: q.x, y: q.y, dir: q.dir, h: q.h, col: COLS[Math.floor(this.r() * COLS.length)], wait: 0, pass: new Set(), ind: 0, hw: .95 + this.r() * .5, T: 2.5 + this.r() * .7 }; this.cars.push(c); return c; }
  ringClear(g, me, T) { // is it safe to enter at sE?
    const r = g.ring, test = (x, y, v, exitR) => { const [s, d] = r.project(x, y); if (d > r.half + .8) return true; let u = (g.sE - s + r.L) % r.L; if (exitR !== undefined) { const toExit = (exitR - s + r.L) % r.L; if (toExit < u - 1) return true; } if (u > r.L - 6) return false; return u > Math.max(3.5, v * T) + 3; };
    for (const c of this.cars) { if (c === me) continue; const z = c.rings.find(q => q.r === r && c.s < q.outS + 3); if (z && c.s > z.inS - 5 && !test(c.x, c.y, Math.max(c.v, 2), z.outR)) return false; }
    if (this.player && me !== this.player) { const [mx, my] = this.player.mid; if (!test(mx, my, Math.max(Math.abs(this.player.v), 2))) return false; } return true;
  }
  roadClear(g, me, T) { const test = (x, y, v, dir) => { const dx = g.n[0] - x, dy = g.n[1] - y, d = Math.hypot(dx, dy); if (d < 6) return false; return (dx * Math.sin(dir) + dy * Math.cos(dir)) / d < .8 || d > v * (T + 1.5) + 6 || v < 1; }; for (const c of this.cars) if (c !== me && Math.abs(angDiff(c.dir, g.give.stop.d)) > .5 && !test(c.x, c.y, c.v, c.dir)) return false; const p = this.player; return !(p && Math.abs(angDiff(p.dir, g.give.stop.d)) > .5 && !test(...p.mid, Math.abs(p.v), p.dir)); }
  update(dt, now) {
    this.t += dt; const P = this.player, pm = P && P.mid; this.brakeNow = 0;
    for (let i = this.cars.length - 1; i >= 0; i--) {
      const c = this.cars[i], p = c.path; let vt = c.V[p.idx(c.s + c.v * .3)], gap = 1e9, vl = 0, lead = null;
      const look = 12 + c.v * 3.2; const see = (x, y, v, L, who) => { if (Math.hypot(x - c.x, y - c.y) > look + 6) return; const q = p.project(x, y, c.s, Math.ceil(look) + 4); if (q.d > 1.75 || q.s <= c.s + .5) return; const g = q.s - c.s - L; if (g < gap) { gap = g; vl = v; lead = who; } };
      for (const o of this.cars) if (o !== c) see(o.x, o.y, Math.max(0, o.v * Math.cos(o.dir - c.dir)), 4.1, o); if (P) see(pm[0], pm[1], Math.max(0, P.v * Math.cos(P.dir - c.dir)), 4.3, P);
      const idm = (g, vv) => { const s0 = 2, des = s0 + Math.max(0, c.v * c.hw + c.v * (c.v - vv) / (2 * Math.sqrt(1.8 * 2.2))); return 1.8 * (1 - (c.v / Math.max(.5, vt)) ** 4 - (des / Math.max(.3, g)) ** 2); };
      let a = idm(gap, vl); if (lead === P && a < 0) this.brakeNow = Math.max(this.brakeNow, -a);
      for (const g of c.gates) { if (c.pass.has(g) || g.s < c.s - 2) continue; const d = g.s - c.s; if (d > Math.max(12, c.v * c.v / 2.6 + 6)) break; let ok = true; if (g.sig) { const st = this.world.signalState(g.sig, now); ok = st === 'green' || st === 'amber' && d < c.v * c.v / 5; } else { const T = Math.max(1.6, c.T - Math.max(0, c.wait - 8) * .08); ok = d > 9 && c.v > 3 ? false : g.ring ? this.ringClear(g, c, T) && (d < 14 || c.v < 2) : this.roadClear(g, c, T); } if (ok) { if (d < 1.5 || g.ring && d < 5 && c.v > 2) c.pass.add(g); } else { a = Math.min(a, idm(Math.max(.2, d + 1.6), 0)); if (c.v < .5) c.wait += dt; break; } }
      c.a = clamp(a, -7.5, 2.2); c.v = Math.max(0, c.v + c.a * dt); if (c.v < .05 && c.a < .1) c.v = 0; c.s += c.v * dt; const q = p.at(c.s); c.x = q.x; c.y = q.y; c.h = q.h; c.slope = q.slope; const ah = p.at(c.s + 1.3), bk = p.at(c.s - 1.3); c.dir = Math.atan2(ah.x - bk.x, ah.y - bk.y) || c.dir;
      c.ind = 0; for (const z of c.rings) { if (c.s < z.inS - 2 && c.s > z.inS - 55) c.ind = z.turn; else if (c.s >= z.inS - 2 && c.s < z.outS + 6) { const lead2 = Math.min((z.outS - z.inS) * .5, 26); c.ind = c.s > z.outS - lead2 ? -1 : z.turn > 0 ? 1 : z.turn; } }
      if (c.s > p.L - 6) this.cars.splice(i, 1);
    }
    this.maxBrakeForPlayer = Math.max(this.maxBrakeForPlayer * (1 - dt * .4), this.brakeNow); this.spawner?.(dt); this.draw(dt);
  }
  draw(dt) {
    this.blink = (this.blink + dt) % .72; const on = this.blink < .4, M = this._M ||= new THREE.Matrix4(), Q = this._Q ||= new THREE.Quaternion(), E = this._E ||= new THREE.Euler(0, 0, 0, 'YXZ'), V = this._V ||= new THREE.Vector3(), S = this._S ||= new THREE.Vector3(1, 1, 1), C = this._C ||= new THREE.Color(); let n = 0, l = 0;
    const lamp = (c, x, y, z, col) => { V.set(x, y, z).applyQuaternion(Q); V.x += c.x; V.y += c.h; V.z -= c.y; M.compose(V, Q, S); this.lights.setMatrixAt(l, M); this.lights.setColorAt(l++, C.setHex(col)); };
    const list = this.cars.concat(this.parked || []); for (const c of list) { if (n >= N) break; const hy = c.h + (this.world?.hill(c.x, c.y) || 0); E.set(Math.atan(c.slope || 0), -c.dir, 0); Q.setFromEuler(E); M.compose(V.set(c.x, hy, -c.y), Q, S); this.body.setMatrixAt(n, M); this.body.setColorAt(n, C.setHex(c.col)); this.trim.setMatrixAt(n, M); M.compose(V.set(c.x, hy + .03, -c.y), Q, S); this.shadow.setMatrixAt(n, M); n++; if (c.a < -.6 || c.v === 0 && !c.parked) for (const x of [-.62, .62]) lamp(c, x, .8, 2.07, 0xff2418); if (c.ind && on) { lamp(c, c.ind * .78, .72, 2.07, 0xffa51f); lamp(c, c.ind * .8, .62, -2.09, 0xffa51f); lamp(c, c.ind * .92, .9, -.7, 0xffa51f); } }
    for (const m of [this.body, this.trim, this.shadow]) { m.count = n; m.instanceMatrix.needsUpdate = true; } this.body.instanceColor && (this.body.instanceColor.needsUpdate = true); this.lights.count = l; this.lights.instanceMatrix.needsUpdate = true; if (this.lights.instanceColor) this.lights.instanceColor.needsUpdate = true;
  }
}
