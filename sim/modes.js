// Drills. Each one sets up a real place, watches the drive, and returns at most three short lines.
import * as THREE from './three.js';
import { clamp, DEG, MPH, angDiff, laneFor, resample, offsetLine } from './geo.js';
import { inPoly, COL } from './world.js';
import { BITE } from './car.js';
import { INTERIOR, EXTERIOR } from './cockpit.js';
export const FALLBACK = { id: 'm54-j2-fordhouses', name: 'M54 Junction 2', center: [52.63812, -2.12591], arms: null, moves: [] };
export const roundabouts = () => (window.FS_ROUNDABOUTS || []).filter(r => r.trueRoundabout !== false);

// Shared fault table: [points, importance, message]
export const F = {
  crash: [70, 100, 'You hit another car. Stop and wait if you are not sure.'], redlight: [50, 98, 'You went through a red light. Cover the brake on the way in.'], cutin: [40, 95, 'You pulled out too close. Wait until the car from the right has room.'], sticky: [15, 80, 'You waited when it was clear. If the gap is safe, take it.'],
  fastin: [25, 90, 'Too fast on the way in. Aim for second gear and 15 mph by the line.'], fastline: [25, 91, 'Too fast over the line. Be slow enough to stop, then go if clear.'], wrongexit: [10, 60, 'Different exit. Not a fault if it was safe. Count exits as you pass them.'], stall: [8, 70, 'You stalled. Clutch down, start, breathe, bite, go.'],
  sigin: [12, 72, ''], sigout: [10, 68, 'Signal left just after you pass the exit before yours.'], lane: [12, 74, 'Wrong lane at the line. Pick your lane early, off the big sign.'], mirror: [8, 50, 'Check mirrors before you signal and before you slow down.'], mirrorout: [5, 45, 'Check your left mirror before you leave the roundabout.'], kerb: [15, 78, 'You touched the kerb or verge. Slow down more before you steer.'], timeout: [10, 55, 'Out of time. Have another go.'],
};
export function grade(faults, good, extra = {}) { const T = { ...F, ...extra }, u = [...new Set(faults)].filter(f => T[f]), n = f => faults.filter(q => q === f).length, score = Math.max(0, 100 - u.reduce((s, f) => s + T[f][0] * Math.min(2, n(f)), 0)); u.sort((a, b) => T[b][1] - T[a][1]); const lines = u.slice(0, 2).map(f => T[f][2]); if (!lines.length) lines.push('Clean run. Do it once more to lock it in.'); if (good) lines.push(good); return { score, lines, faults: u }; }

export function onRoad(app, x, y, h) { const r = app.map.roadAt(x, y, h); if (r && r.over < .2) return r; return app.world.inFillet(x, y) || app.world.inPad(x, y) || app.map.rings.some(q => q.mini && Math.hypot(x - q.c[0], y - q.c[1]) < 6.6) ? { way: null, h: 0, over: 0 } : null; }
export function overlap(car, c, m = 0) { const A = car.corners(m), s = Math.sin(c.dir), k = Math.cos(c.dir), inB = (x, y) => { const dx = x - c.x, dy = y - c.y; return Math.abs(dx * s + dy * k) < 2.02 && Math.abs(dx * k - dy * s) < .87; }; if (A.some(p => inB(...p)) || inB(...car.mid) || inB(...car.front)) return true; for (const f of [-2, 0, 2]) for (const r of [-.86, .86]) if (inPoly(c.x + s * f + k * r, c.y + k * f - s * r, A)) return true; return false; }

export class Drill {
  constructor(app, q) { this.app = app; this.q = q; this.t = 0; this.faults = []; this.over = false; this.prog = 0; }
  fault(f, once = true) { if (!once || !this.faults.includes(f)) this.faults.push(f); }
  common(dt) {
    const { app } = this, car = app.car; this.t += dt; for (const e of car.events) if (e === 'stall') { this.fault('stall', false); app.ui.say('Stalled', 'Clutch down, then start the engine.', 5, false); }
    for (const c of app.traffic.cars) if (Math.hypot(c.x - car.mid[0], c.y - car.mid[1]) < 5 && overlap(car, c)) { this.fault('crash'); car.v = 0; this.end(); return; }
    if (Math.abs(car.v) > .5) { const off = car.corners().filter(p => !onRoad(app, p[0], p[1], car.h)).length; if (off && !this.off) { this.fault('kerb'); app.sound.click(120, .12, .2); car.bump = .03; } this.off = off > 0; }
  }
  end() { if (this.over) return; this.over = true; this.app.finish(this.result()); }
}

export class Roundabout extends Drill {
  static make(app, q) { const all = roundabouts(), m = new Roundabout(app, q); m.rb = all.find(r => r.id === q.rb) || (q.rb ? null : all.find(r => r.id === 'legs-lane-cromwell')) || all.find(r => r.id === FALLBACK.id) || FALLBACK; return m; }
  get lat() { return this.rb.center; } get radius() { return 620; }
  build(map) { // before the world is made
    const ring = this.ring = map.rings.slice().sort((a, b) => Math.hypot(...a.c) - Math.hypot(...b.c))[0], arms = map.arms(ring), rb = this.rb, near = (arm, k) => { if (ring.mini) return arms.filter(a => a[k] && !a.service).sort((a, b) => Math.abs(angDiff(a.b * DEG, arm.bearing * DEG)) - Math.abs(angDiff(b.b * DEG, arm.bearing * DEG)))[0]; const p = map.proj.to(...arm[k]); return arms.filter(a => a[k] && !a.service).map(a => { const q = map.pos.get(a[k].n); return [Math.hypot(q[0] - p[0], q[1] - p[1]), a]; }).sort((a, b) => a[0] - b[0])[0]?.[1]; };
    if (!rb.arms) rb.arms = arms.filter(a => !a.service).map(a => ({ id: a.id, name: a.ref || a.name, bearing: a.b, motorway: a.motorway, entry: a.entry && map.proj.from(...map.pos.get(a.entry.n)), exit: a.exit && map.proj.from(...map.pos.get(a.exit.n)) }));
    const E = this.E = rb.arms.filter(a => a.entry && !a.motorway), X = this.X = rb.arms.filter(a => a.exit && !a.motorway), pick = (l, id) => l.find(a => a.id === id), moves = this.moves = rb.moves.filter(m => pick(E, m.from) && pick(X, m.to));
    const from = pick(E, this.q.from) ? this.q.from : null, to = pick(X, this.q.to) ? this.q.to : null; let mv = from && to ? moves.find(m => m.from === from && m.to === to) || { from, to } : null;
    if (!mv) { const c = moves.filter(m => (!from || m.from === from) && (!to || m.to === to) && m.from !== m.to), f = from || E[0].id; mv = c[Math.floor(Math.random() * c.length)] || { from: f, to: to || (X.find(a => a.id !== f) || X[0]).id }; }
    this.mv = mv = { ...mv }; this.from = pick(E, mv.from); this.to = pick(X, mv.to); const en = this.en = near(this.from, 'entry').entry, ex = this.ex = near(this.to, 'exit').exit, dist = this.dist = a => (a.exit.s - en.s + ring.L) % ring.L || ring.L;
    this.exits = arms.filter(a => a.exit && !a.service).map(dist).sort((a, b) => a - b); this.mine = dist({ exit: ex }); if (!mv.exitNo) mv.exitNo = this.exits.indexOf(this.mine) + 1;
    if (!mv.signalOn) { const t = angDiff(ex.b * DEG, en.b * DEG + Math.PI); mv.signalOn = mv.from === mv.to ? 'right' : t < -.7 ? 'left' : t > .7 ? 'right' : 'none'; } if (!mv.lane) { this.noLane = true; mv.lane = mv.signalOn === 'right' ? 'right' : 'left'; } // not known: only for drawing the line
    this.edges = [...map.extend(en.e, 230, true).slice(0, -1), ...map.route(en.e, null, { toEdge: ex.e }), ...map.extend(ex.e, 150, false).slice(1)]; this.path = map.path(this.edges, laneFor(mv.lane === 'single' ? 'left' : mv.lane));
  }
  ready() { // after the world exists
    const { app, path, en, ring } = this, map = app.map, st = en.e.stop || { x: map.pos.get(en.n)[0], y: map.pos.get(en.n)[1] }; this.sLine = path.project(st.x, st.y).s; this.sExit = this.sLine + this.mine * (ring.mini ? .6 : 1); if (ring.mini) { this.sExit = this.sLine + 4; while (this.sExit < path.L && Math.hypot(path.at(this.sExit).x - ring.c[0], path.at(this.sExit).y - ring.c[1]) < 6) this.sExit++; } else { const p = map.pos.get(this.ex.n), q = path.project(p[0], p[1], this.sExit, 40); if (q.d < 12) this.sExit = q.s; }
    const s0 = Math.max(4, this.sLine - 200), p = path.at(s0); app.car.reset(p.x, p.y, p.dir, p.h); this.prog = s0; this.sE = ring.mini ? ring.project(st.x, st.y)[0] : ring.nodeS.get(en.n); this.sPrev = this.sLine + (this.exits.filter(d => d < this.mine - 1).pop() || 0) / (ring.mini ? this.mine / Math.max(1, this.sExit - this.sLine) : 1);
    this.sig = [...app.world.signals.values()].filter(z => !z.cross && this.edges.includes(z.e)).map(z => ({ z, s: path.project(...z.p).s })); this.entrySig = this.sig.find(q => Math.abs(q.s - this.sLine) < 22); this.traffic();
    const m = this.mv, T = ['', 'first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh'][m.exitNo]; this.turnSay = m.from === m.to ? 'go all the way round and come back' : { left: 'turn left', right: 'turn right', none: 'go ahead' }[m.signalOn]; this.cue = `At the roundabout, ${this.turnSay}, ${T} exit.`; this.laneSay = this.noLane ? 'Lane not known here. Follow the signs and arrows' : m.lane === 'single' ? 'One lane in' : `${m.lane[0].toUpperCase() + m.lane.slice(1)} lane (${m.laneSource})`;
  }
  traffic() {
    const { app, ring } = this, { map, traffic } = app, arms = map.arms(ring), routes = [], L = ring.L;
    for (const i of arms) for (const o of arms) { if (!i.entry || !o.exit || i.service || o.service || i.entry === this.en || i === o) continue; const e = map.route(i.entry.e, null, { toEdge: o.exit.e }); if (!e || e.length > 60) continue; const d = (o.exit.s - i.entry.s + L) % L || L, passes = (this.sE - i.entry.s + L) % L < d - 1; routes.push({ e: [...map.extend(i.entry.e, 220, true).slice(0, -1), ...e, ...map.extend(o.exit.e, 160, false).slice(1)], w: passes ? 3 : 1, lane: d < L * .5 ? 'left' : 'right' }); }
    if (!routes.length) return; const total = routes.reduce((s, r) => s + r.w, 0), pick = () => { let k = traffic.r() * total; for (const r of routes) if ((k -= r.w) <= 0) return r; return routes[0]; }, want = ring.mini ? 4 : ring.R > 60 ? 13 : ring.R > 21 ? 9 : 6;
    for (let i = 0; i < want * 3 && traffic.cars.length < want; i++) { const r = pick(), pl = traffic.plan(r.e, r.lane); traffic.add(r.e, traffic.r() * pl.path.L * .55, r.lane); } let next = 1; traffic.spawner = dt => { if ((next -= dt) > 0) return; next = 1.2 + traffic.r() * 3.2; if (traffic.cars.length < want) { const r = pick(); traffic.add(r.e, 2, r.lane); } };
  }
  intro() { return { title: this.rb.name, lines: [this.cue.replace('At the roundabout, ', '').replace(/^./, c => c.toUpperCase()), `From ${this.from.name}. ${this.laneSay}.`, this.app.autoClutch ? 'Clutch help is on. You change gear.' : 'Clutch down, first gear, find the bite.'] }; }
  begin() { this.app.ui.say(this.cue, this.laneSay, 10); }
  update(dt) {
    this.common(dt); if (this.over) return; const { app, path } = this, car = app.car, [fx, fy] = car.front, pr = path.project(fx, fy, this.prog, 45); if (pr.d < 12) this.prog = pr.s; const D = this.D = this.sLine - pr.s, L = app.looks, now = app.now, tr = app.traffic, small = this.ring.R < 32, green = !this.entrySig || app.world.signalState(this.entrySig.z, now) === 'green', gate = { ring: this.ring, sE: this.sE };
    if (D > 0 && !this.crossed) {
      if (D < 75 && !this.reminded) { this.reminded = 1; app.ui.say(this.cue, this.laneSay, 6, false); }
      const want = { left: -1, right: 1, none: 0 }[this.mv.signalOn]; if (D < 90 && want && car.ind === want) this.sigT = (this.sigT || 0) + dt; if (D < 12) this.sigAt = car.ind; if (D < 170) for (const k of ['M', 'L', 'R']) if (now - L[k] < .1) this.looked = 1;
      if (D < 16 && !this.v16) { this.v16 = car.mph || .1; const w = this.en.e.way; if (car.mph > (this.entrySig ? 32 : small ? 23 : 28)) { this.fault('fastin'); app.ui.hint('Slower. Second gear.'); } if (/seen/.test(this.mv.laneSource || '') && !this.noLane && w.lanes > 1 && Math.abs(pr.lat) > w.half / w.lanes * 1.15) this.fault('lane'); }
      if (D < 45 && car.mph > (small ? 32 : 38) && !this.coach) { this.coach = 1; app.ui.hint('Brake now, then second gear.'); }
      this.clear = tr.ringClear(gate, car, 2.9) && green; if (D < 9 && car.mph < 1.5 && this.clear && car.on) { this.free = (this.free || 0) + dt; if (this.free > 3) this.fault('sticky'); if (this.free > 1.6 && !this.nudged) { this.nudged = 1; app.ui.hint('Clear on the right. Go when ready.'); } } else this.free = 0;
    } else if (!this.crossed) {
      this.crossed = now; if (car.mph > (this.entrySig ? 30 : small ? 21 : 26)) this.fault('fastline'); if (!this.entrySig && !tr.ringClear(gate, car, 1.35)) this.fault('cutin'); const m = this.mv.signalOn; F.sigin[2] = m === 'none' ? 'Going ahead: no signal on the way in, then left to come off.' : `Signal ${m} on the way in, before you slow down.`; if (m === 'none' ? this.sigAt : (this.sigT || 0) < 1) this.fault('sigin'); if (!this.looked) this.fault('mirror');
    } else {
      if (now - this.crossed < 5 && tr.brakeNow > 3.4) this.fault('cutin'); const s = pr.s; if (s > this.sPrev - 12 && s < this.sExit + 4 && car.ind < 0) this.sigOut = 1; if (s < this.sExit && now - L.L < .1) this.lookL = 1; if (s > this.sExit + 6 && !this.out) { this.out = 1; if (!this.sigOut) this.fault('sigout'); if (!this.lookL) this.fault('mirrorout'); }
      if (this.ring.project(...car.mid)[1] > this.ring.half + 14 && pr.d > 14) { this.fault('wrongexit'); this.end(); return; } if (s > this.sExit + 55 || s > path.L - 8) { this.end(); return; }
    }
    for (const q of this.sig) if (!q.done && pr.s > q.s - 1) { q.done = 1; if (app.world.signalState(q.z, now).startsWith('red') && pr.d < 8) this.fault('redlight'); } if (this.t > 200) { this.fault('timeout'); this.end(); }
  }
  result() { return { mode: 'roundabout', id: `${this.rb.id}:${this.mv.from}>${this.mv.to}`, title: 'Roundabout', ...grade(this.faults, this.crossed && !this.faults.includes('cutin') && !this.faults.includes('crash') ? 'Good gap choice.' : '') }; }
  next() { const m = this.moves.filter(q => q.from !== q.to && !(q.from === this.mv.from && q.to === this.mv.to)), p = m[Math.floor(Math.random() * m.length)]; return { mode: 'roundabout', rb: this.rb.id, ...(p ? { from: p.from, to: p.to } : {}) }; }
}

// ---------- Stalling ----------
export class Stall extends Drill {
  static make(app, q) { return new Stall(app, q); }
  get lat() { return [52.6415, -2.1146]; } get radius() { return 420; } auto = false;
  build(map) { const w = map.ways.filter(w => w.tags.name === 'Cat and Kittens Lane').sort((a, b) => b.pts.length - a.pts.length)[0], e = map.edges.filter(e => e.way === w && !e.back); this.path = map.path(e); const o = this.path.project(0, 0).s; this.s0 = clamp(o - 130, 8, 1e9); this.sH = this.s0 + 105; const a = this.path.at(this.s0), b = this.path.at(this.sH + 60); this.d = [(b.x - a.x), (b.y - a.y)]; const l = Math.hypot(...this.d); this.d = this.d.map(v => v / l); this.o = this.path.at(this.sH); }
  worldOpts() { const { d, o } = this; return { hedges: false, hill: (x, y) => { const s = (x - o.x) * d[0] + (y - o.y) * d[1] + 12, t = clamp(s / 110, 0, 1); return s <= 0 ? 0 : 9 * (t * t * (3 - 2 * t)); } }; } // an invented hill, about 1 in 9 at its steepest
  ready() { this.rep = 0; this.clean = 0; this.why = []; this.place(); this.gauge(); }
  place() { const c = this.app.car, hill = this.rep >= 5, p = this.path.at(hill ? this.sH + 22 : this.s0 + 4), h = this.app.world.hill(p.x, p.y); c.reset(p.x, p.y, p.dir, h); this.app.snap = true; this.stage = -1; this.rt = 0; this.moved = 0; this.bad = null; this.back = 0; this.maxV = 0; this.wait = 0; this.rate = 0; this.pc = c.clutch; this.gasAt = 0; this.app.input.kClutch = 0; this.ox = [p.x, p.y, p.dir]; }
  intro() { return { title: 'Stop stalling', lines: ['10 quick starts: 5 flat, 5 on a hill.', 'Watch the yellow band. That is the bite.', 'Tap the clutch key to hover in the bite.'] }; }
  begin() { this.say(); }
  say() { this.app.ui.say(`Start ${this.rep + 1} of 10${this.rep >= 5 ? ', on the hill' : ''}`, 'Clutch down. First gear.', 6, this.rep === 0 || this.rep === 5); }
  gauge() { // floating bite gauge, seen in the headset and on screen
    if (this.app._gauge) { this.app._gauge.visible = true; return; } const g = this.app._gauge = new THREE.Group(), P = (w, h, c, z) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: c, depthTest: false, transparent: true })); m.position.z = z; m.renderOrder = 40 + z * 1000; m.layers.set(INTERIOR); g.add(m); return m; }; P(.075, .29, 0x0d1116, 0); P(.055, .27, 0x2a3138, .001); const z = P(.055, .27 * (BITE[0] - BITE[1]), 0xffd35c, .002); z.position.y = .135 - .27 * (BITE[0] + BITE[1]) / 2; g.zone = z; g.mark = P(.075, .009, 0xffffff, .003); g.position.set(.66, 1.17, -.75); g.rotation.y = -.35; this.app.cockpit.body.add(g);
  }
  extra3d() { const g = this.app._gauge, c = this.app.car.clutch; if (!g) return; g.mark.position.y = .135 - .27 * c; const inB = c < BITE[0] && c > BITE[1]; g.zone.material.color.setHex(inB ? 0x5fd38a : 0xffd35c); }
  leave() { if (this.app._gauge) this.app._gauge.visible = false; }
  update(dt) {
    this.t += dt; this.rt += dt; const c = this.app.car, ui = this.app.ui, hill = this.rep >= 5; const r = (this.pc - c.clutch) / dt; this.pc = c.clutch; if (c.clutch < BITE[0] + .03 && c.clutch > BITE[1] - .05) { this.rate = Math.max(this.rate * .97, r); this.gasAt = Math.max(this.gasAt * .99, c.gas); }
    const fwd = (c.x - this.ox[0]) * Math.sin(this.ox[2]) + (c.y - this.ox[1]) * Math.cos(this.ox[2]); this.back = Math.max(this.back, -fwd); if (this.wait > 0) { if ((this.wait -= dt) <= 0) { if (++this.rep >= 10) { this.end(); return; } this.place(); this.say(); } return; }
    if (c.events.includes('stall')) { this.fault('stall', false); const w = c.gear !== 1 ? 'gear' : c.handbrake && c.clutch < .5 ? 'hb' : this.rate > 1.1 ? 'fast' : this.gasAt < .12 && hill ? 'gas' : this.gasAt < .06 ? 'gas' : 'fast'; this.why.push(w); ui.say('Stalled', STALL[w][2], 3, false); this.wait = 2; return; }
    if (this.back > .7 && !this.bad) { this.bad = 'roll'; this.why.push('roll'); ui.hint('Rolling back. Clutch up to the bite, or brake.'); }
    const st = c.gear === 0 ? 0 : c.handbrake && c.clutch > BITE[0] - .04 ? 1 : c.handbrake ? 2 : Math.abs(c.v) < 1.2 ? 3 : 4; if (st !== this.stage) { this.stage = st; ui.hint(['Clutch down. First gear.', hill ? 'A bit of gas. Raise the clutch to the yellow band.' : 'Light gas. Raise the clutch to the yellow band.', 'Hold your feet still. Handbrake off.', 'Keep still. Let it roll.', 'Now bring the clutch all the way up.'][st]); }
    if (c.mph > 4 && c.clutch < .12 && c.on) { this.clean += this.bad ? 0 : 1; ui.say(this.bad ? 'Moving, but it rolled back' : 'Clean start', '', 1.6, false); this.wait = 1.3; } if (this.t > 260) { this.end(); }
  }
  result() { const n = f => this.why.filter(w => w === f).length, top = Object.keys(STALL).sort((a, b) => n(b) - n(a))[0], lines = []; if (n(top)) lines.push(STALL[top][2]); else lines.push('No stalls. Try it again with less gas.'); lines.push(`${this.clean} of ${this.rep} clean starts.`); return { mode: 'stall', id: 'cat-and-kittens-lane', title: 'Stop stalling', score: Math.max(0, Math.round(this.clean / Math.max(1, this.rep) * 100)), lines, faults: [...new Set(this.why)] }; }
}
const STALL = { fast: [0, 0, 'Clutch came up too fast. Pause in the bite for two seconds.'], gas: [0, 0, 'Not enough gas. Set the gas first, then find the bite.'], roll: [0, 0, 'You rolled back. Find the bite before the handbrake comes off.'], hb: [0, 0, 'Handbrake was still on. Release it once you feel the bite.'], gear: [0, 0, 'Wrong gear. Check you are in first before you start.'] };

// ---------- Bends ----------
const stopDist = v => v * .67 + v * v / (2 * 6.57); // Highway Code typical stopping distance
export class Bends extends Drill {
  static make(app, q) { return new Bends(app, q); }
  get lat() { return [52.63405, -2.1006]; } get radius() { return 760; }
  build(map) {
    const mine = w => /^Moseley Road$/.test(w.tags.name || '') && w.limit === 60 && w.lanes === 1, start = map.edges.find(e => mine(e.way) && e.a === 224426266) || map.edges.filter(e => mine(e.way)).sort((a, b) => b.pts[0][0] - a.pts[0][0])[0]; const r = map.route(start, 29577978) || map.extend(start, 1200, false); this.path = map.path(r); const P = this.path, B = this.bends = []; let run = null;
    for (let i = 4; i < P.P.length - 4; i++) { const k = P.K[i]; if (Math.abs(k) > 1 / 130 && (!run || Math.sign(k) === run.sg)) { run ||= { s: P.S[i], sg: Math.sign(k), k: 0, a: 0 }; run.k = Math.max(run.k, Math.abs(k)); run.a += k * (P.S[i] - P.S[i - 1]); run.e = P.S[i]; } else if (run) { if (Math.abs(run.a) > .3) B.push(run); run = null; } }
    for (const b of B) { const R = 1 / b.k, m = r[0].way.half + 1.5, see = 2 * R * Math.acos(clamp(1 - m / R, -1, 1)) + 8; let v = Math.sqrt(2.5 * R); const vs = () => stopDist(v) > see / 2; while (v > 4.5 && vs()) v -= .1; b.safe = Math.max(10, Math.floor(v / MPH / 5 + .3) * 5); b.dir = b.a < 0 ? 'left' : 'right'; } // single track: be able to stop in half of what you can see
  }
  ready() { const s = 14, p = this.path.at(s), c = this.app.car; c.reset(p.x, p.y, p.dir); this.prog = s; this.i = 0; this.done0 = []; }
  intro() { return { title: 'Bends: Moseley Road', lines: [`${this.bends.length} real bends. Limit 60, but 60 is far too fast.`, 'Single track. Stop in half of what you can see.', this.q.coach === '0' ? 'No coach this time. You judge the speed.' : 'The coach tells you when to brake.'] }; }
  begin() { this.app.ui.say('Follow the road ahead.', 'Brake on the straight. Off the brake to steer.', 7); }
  update(dt) {
    this.common(dt); if (this.over) return; const c = this.app.car, f = c.front, pr = this.path.project(f[0], f[1], this.prog, 50); if (pr.d < 10) this.prog = pr.s; const b = this.bends[this.i], coach = this.q.coach !== '0', ui = this.app.ui; if (c.slide > .15 && c.mph > 12) this.fault('wide');
    if (b) {
      const d = b.s - pr.s, vs = b.safe * MPH, need = c.v * 1.3 + Math.max(0, c.v * c.v - vs * vs) / 5; if (coach && !b.told && d > 0 && d < Math.max(need, 22)) { b.told = 1; const fast = c.mph > b.safe + 2; ui.say(fast ? `Brake now. Bend ${b.dir}, about ${b.safe}.` : `Bend ${b.dir}, about ${b.safe}. Speed is fine.`, '', 3.5, fast); }
      if (d <= 0 && b.v === undefined) { b.v = c.mph; const o = b.v - b.safe; if (o > 8) this.fault('bendfast', false); else if (o > 3) this.fault('bendwarm', false); if (!coach) ui.say(o > 3 ? `${Math.round(b.v)} mph. About ${b.safe} was right.` : `Good entry: ${Math.round(b.v)} mph.`, '', 2.5, false); } if (d < 0 && pr.s < b.e && c.brake > .3 && c.v > 4) this.fault('bendbrake'); if (pr.s > b.e) this.i++;
    } if (pr.s > this.path.L - 25) this.end(); if (this.t > 330) { this.fault('timeout'); this.end(); }
  }
  result() { const D = this.bends.filter(b => b.v !== undefined), ok = D.filter(b => b.v <= b.safe + 3).length, w = D.slice().sort((a, b) => (b.v - b.safe) - (a.v - a.safe))[0], g = grade(this.faults, '', BEND); const lines = [g.faults.length ? g.lines[0] : 'Every bend at a sensible speed.', `${ok} of ${D.length} bends entered at the right speed.`]; if (w && w.v > w.safe + 3) lines.push(`Worst: ${w.dir} bend at ${Math.round(w.v)} mph. About ${w.safe} was right.`); return { mode: 'bends', id: 'moseley-road', title: 'Bends', ...g, lines }; }
  next() { return { mode: 'bends', coach: this.q.coach === '0' ? '1' : '0' }; } get nextLabel() { return this.q.coach === '0' ? 'With coach' : 'Without coach'; }
}
const BEND = { kerb: [15, 78, 'You ran onto the verge. Slow more on the straight, then steer.'], bendfast: [15, 92, 'Too fast into the bend. Brake earlier, while the road is straight.'], bendwarm: [5, 75, 'A bit quick into the bend. Lift off a few seconds sooner.'], bendbrake: [8, 80, 'You braked in the bend. Finish braking before you steer.'], wide: [20, 94, 'The car ran wide. That is what too fast feels like.'] };

// ---------- Parking ----------
const TASKS = { forward: 'Forward into a bay', reverse: 'Reverse into a bay', parallel: 'Parallel park', right: 'Pull up on the right' }, BW = 2.5, BL = 5;
export class Parking extends Drill {
  static make(app, q) { const d = new Parking(app, q); d.task = TASKS[q.task] ? q.task : 'reverse'; d.q.task = d.task; d.bay = /forward|reverse/.test(d.task); return d; }
  get lat() { return this.bay ? [52.640545, -2.11383] : [52.6299, -2.1128]; } get radius() { return this.bay ? 330 : 360; } ghost = true; auto = true;
  build(map) { if (this.bay) { this.pad = { x: 100, y: 0, w: 26 }; return; } const e = this.e = map.edges.find(e => e.way.id === 150787558 && !e.back && e.L > 90); this.path = map.path([e]); this.half = e.way.half; }
  worldOpts() { if (!this.bay) return {}; const p = this.pad; return { pads: [p], hedges: true, extras: w => { for (const row of [-1, 1]) for (let i = -9; i <= 9; i++) { const x = p.x + (i - .5) * BW, y = p.y + row * (7 + BL / 2); w.layers.paint.poly([[x - .05, y - BL / 2], [x + .05, y - BL / 2], [x + .05, y + BL / 2], [x - .05, y + BL / 2]], COL.white, null, true); } } }; }
  ready() {
    const { app } = this, c = app.car, tr = app.traffic; this.stage = 0; this.hold = 0; this.moves = 0; this.lastDir = 0; tr.parked = []; const park = (x, y, dir, col) => tr.parked.push({ x, y, dir, h: 0, col, v: 0, a: 0, ind: 0, parked: true });
    if (this.bay) { const p = this.pad, y = p.y + 7 + BL / 2; this.box = { x: p.x + 2 * BW, y, w: BW, l: BL }; for (const [i, k] of [[1, 0x2d3136], [3, 0xc9ced3], [-3, 0x24518c], [6, 0x8a1f24]]) park(p.x + i * BW, y - .1, i % 2 ? Math.PI : 0, k); for (const [i, k] of [[-2, 0xf0f0ee], [4, 0x3d5a45]]) park(p.x + i * BW, p.y - 7 - BL / 2, 0, k); c.reset(p.x + (this.task === 'forward' ? -13 : -9), p.y - 1.2, Math.PI / 2); }
    else { const P = this.path, at = (s, lat) => { const q = P.at(s), m = P.at(s); return [q.x - Math.cos(q.dir) * lat, q.y + Math.sin(q.dir) * lat, q.dir]; }, side = this.half / 2 - .25 - .88; this.sP = 62; if (this.task === 'parallel') { const q = at(this.sP, side); park(q[0], q[1], q[2], 0x8a1f24); } const s = at(this.task === 'parallel' ? 36 : 22, 0); c.reset(...s); this.at = at; }
    this.target(); this.guide(); const m = this.cue = { forward: 'Drive forward into the marked bay.', reverse: 'Reverse into the marked bay.', parallel: 'Pull up beside the red car. Reverse park behind it.', right: 'Pull up on the right when it is safe.' }[this.task]; }
  target() { // green outline: seen by the driver and from above
    const a = this.app; a._tgt?.removeFromParent(); let q; if (this.bay) { const b = this.box; q = [b.x, b.y, 0, b.w - .25, b.l - .2]; } else if (this.task === 'parallel') { const p = this.at(this.sP - 7.2, this.half / 2 - .25 - .9); q = [p[0], p[1], p[2], 1.95, 6.6]; } else { const p = this.at(this.sP, -(this.half * 1.5 - .2 - .95)); q = [p[0], p[1], p[2], 1.95, 9]; }
    const m = a._tgt = new THREE.Mesh(new THREE.PlaneGeometry(q[3], q[4]), new THREE.MeshBasicMaterial({ color: 0x3fe08a, transparent: true, opacity: .3, depthWrite: false })); m.rotation.set(-Math.PI / 2, 0, -q[2], 'YXZ'); m.quaternion.setFromAxisAngle(new THREE.Vector3(0, 1, 0), -q[2]).multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -Math.PI / 2)); m.position.set(q[0], 0, -q[1]); m.renderOrder = 5; a.world.group.add(m);
  }
  guide() { if (this.app._guide) { this.app._guide.visible = true; return; } const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(4 * 24 * 2 * 3), 3)); const l = this.app._guide = new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: 0xffd35c, depthTest: false })); l.frustumCulled = false; l.layers.set(EXTERIOR); l.renderOrder = 45; this.app.scene.add(l); }
  extra3d() { // where the tyres will go with the wheel held as it is
    const l = this.app._guide, c = this.app.car, a = l.geometry.attributes.position; let n = 0; const dir = c.gear < 0 ? -1 : 1, k = Math.tan(c.steer * .62) / 2.5; const pts = [[0, -.75], [0, .75], [2.5, -.75], [2.5, .75]]; for (const [f, r] of pts) { let x = c.x, y = c.y, d = c.dir, p = null; for (let i = 0; i <= 24; i++) { const X = x + Math.sin(d) * f + Math.cos(d) * r, Y = y + Math.cos(d) * f - Math.sin(d) * r; if (p) { a.setXYZ(n++, p[0], .05, -p[1]); a.setXYZ(n++, X, .05, -Y); } p = [X, Y]; d += k * dir * .32; x += Math.sin(d) * dir * .32; y += Math.cos(d) * dir * .32; } } a.needsUpdate = true;
    const vr = this.app.vr.active && this.app.ghost; if (vr && !this.app._gp) { const rt = new THREE.WebGLRenderTarget(384, 384), m = new THREE.Mesh(new THREE.PlaneGeometry(.3, .3), new THREE.MeshBasicMaterial({ map: rt.texture })); m.position.set(-.12, 1.13, -.72); m.rotation.y = .5; m.layers.set(INTERIOR); this.app.cockpit.body.add(m); this.app._gp = { rt, m }; } const G = this.app._gp; if (G) { G.m.visible = vr; if (vr && (this.fr = (this.fr || 0) + 1) % 3 === 0) { const r = this.app.renderer; r.xr.enabled = false; r.setRenderTarget(G.rt); r.render(this.app.scene, this.app.ghostCam()); r.setRenderTarget(null); r.xr.enabled = true; } }
  }
  leave() { if (this.app._guide) this.app._guide.visible = false; if (this.app._gp) this.app._gp.m.visible = false; this.app._tgt?.removeFromParent(); this.app.traffic.parked = null; }
  intro() { return { title: TASKS[this.task], lines: [this.cue, 'Yellow lines from above show where the tyres will go.', 'Stop, handbrake on. That ends it.'] }; }
  begin() { this.app.ui.say(this.cue, 'Slow is good. Look all round first.', 7); }
  gap(side) { const c = this.app.car, P = this.path; return Math.min(...c.corners().map(p => this.half * (side > 0 ? .5 : 1.5) - side * -P.project(p[0], p[1]).lat * 1).map(v => v)); } // metres from tyres to the kerb on that side
  update(dt) {
    this.t += dt; const { app } = this, c = app.car, L = app.looks, now = app.now, ui = app.ui; for (const e of c.events) if (e === 'stall') this.fault('stall', false); for (const p of app.traffic.parked) if (overlap(c, p)) { this.fault('bump'); c.v = 0; this.end(); return; }
    const d = Math.abs(c.v) < .15 ? 0 : Math.sign(c.v); if (d && d !== this.lastDir) { this.moves++; this.lastDir = d; if (d < 0) { const ok = now - Math.max(L.SL, L.SR) < 9 && now - L.B < 9; if (!ok && !this.revd) this.fault('look'); this.revd = 1; } } if (d < 0 && now - L.B > 5 && now - L.M > 5) { this.blind = (this.blind || 0) + dt; if (this.blind > 3) this.fault('lookback'); }
    if (!this.bay && c.corners().some(p => !onRoad(app, p[0], p[1], 0))) this.fault('kerb'); if (Math.abs(c.mph) > 9 && this.stage && this.bay) this.fault('fastpark');
    if (this.task === 'right') { const g = this.gap(-1), P = this.path.project(...c.mid); if (this.stage === 0 && d === 0 && g < 1 && c.mph < .3) { this.stage = 1; this.y0 = P.s; this.g1 = g; ui.say('Reverse back two car lengths.', 'Look behind. Stay close to the kerb.', 7); } else if (this.stage === 1) { this.g1 = Math.max(this.g1, g); if (this.y0 - P.s > 7.5 && d === 0) { this.stage = 2; if (this.g1 > 1.3) this.fault('drift'); ui.say('Drive on when it is safe.', 'Both ways, and over your left shoulder.', 7); this.t2 = now; } } else if (this.stage === 2) { if (d > 0 && !this.chk) { this.chk = 1; if (now - L.SL > 8) this.fault('rejoin'); } if (P.s > this.y0 + 8 && P.lat < .9) { this.end(); return; } } }
    else { if (d) this.stage = 1; if (this.stage && d === 0 && c.handbrake) { this.hold += dt; if (this.hold > .7) this.end(); } else this.hold = 0; } if (this.t > 240) { this.fault('timeout'); this.end(); }
  }
  done() { this.end(); }
  result() {
    const c = this.app.car, C = c.corners(); let good = ''; if (this.bay && !this.faults.includes('bump')) { const b = this.box, out = C.filter(p => Math.abs(p[0] - b.x) > b.w / 2 || Math.abs(p[1] - b.y) > b.l / 2 + .25).length, inn = C.every(p => Math.abs(p[0] - b.x) < b.w * 1.5 && Math.abs(p[1] - b.y) < b.l); if (!inn) this.fault('missed'); else if (out) this.fault('online'); const fwd = Math.cos(c.dir) > 0; if (inn && (this.task === 'forward') !== fwd) this.fault('wayround'); const off = C.reduce((s, p) => s + p[0], 0) / 4 - b.x; if (inn && !out) good = `Inside the lines, ${Math.round(Math.abs(off) * 100)} cm off centre.`; }
    if (this.task === 'parallel' && !this.faults.includes('bump')) { const g = this.gap(1), P = this.path.project(...c.mid), a = Math.abs(angDiff(c.dir, this.path.at(P.s).dir)), behind = this.sP - P.s; if (behind < 3.8 || behind > 15) this.fault('missed'); else { if (g > .6) this.fault('far'); if (a > .09) this.fault('angle'); if (g <= .6 && g > -.1) good = `${Math.round(Math.max(0, g) * 100)} cm from the kerb.`; } } if (this.moves > 6) this.fault('shunt');
    return { mode: 'parking', id: this.task, title: TASKS[this.task], ...grade(this.faults, good, PARK) };
  }
  next() { const k = Object.keys(TASKS); return { mode: 'parking', task: k[(k.indexOf(this.task) + 1) % 4] }; } get nextLabel() { return TASKS[this.next().task]; }
}
const PARK = { bump: [70, 100, 'You touched a parked car. Stop sooner and pull forward to fix it.'], missed: [45, 96, 'Not in the space yet. Use the view from above and go slower.'], online: [20, 88, 'Over the line. Straighten the wheels as you become parallel.'], wayround: [25, 87, 'Right bay, wrong way round. Check which way you were asked.'], far: [15, 85, 'Too far from the kerb. Steer back a little later.'], angle: [12, 84, 'Not parallel. Straighten the wheels before you stop.'], look: [25, 92, 'Look all round before you reverse: both shoulders and behind.'], lookback: [15, 90, 'Look out of the back window while you reverse.'], drift: [15, 82, 'You drifted from the kerb. Tiny steering, very slow.'], rejoin: [20, 91, 'Check your left shoulder before you pull back across.'], shunt: [10, 60, 'Lots of small moves. Reset sooner and take a wider start.'], fastpark: [10, 70, 'Too quick. Use the clutch bite to crawl.'], kerb: [15, 86, 'You touched the kerb. Glance at the mirror nearest it.'] };

// ---------- Free drive ----------
export class Free extends Drill {
  static make(app, q) { return new Free(app, q); }
  get lat() { return this.q.at ? this.q.at.split(',').map(Number) : [52.6396, -2.1141]; } get radius() { return 1150; }
  build(map) { this.e = map.edges.filter(e => e.way.tags.name === 'Cat and Kittens Lane' && !e.back && e.L > 60).sort((a, b) => Math.hypot(...a.pts[0]) - Math.hypot(...b.pts[0]))[0]; }
  ready() { const c = this.app.car, k = this.q.pose; if (k) { c.reset(k.x, k.y, k.dir, k.h); Object.assign(c, { v: k.v, w: k.w, gear: k.gear, handbrake: false }); this.t = this.q.t || 0; this.faults = this.q.f || []; } else { const p = this.app.map.path([this.e]), o = p.at(clamp(p.project(0, 0).s, 6, p.L - 30)); c.reset(o.x, o.y, o.dir); } this.traffic(); }
  traffic() { const { map, traffic: tr, car } = this.app, E = map.edges.filter(e => !e.way.service && !e.way.under && !e.way.ring && e.L > 40), spawn = first => { const e = E[Math.floor(tr.r() * E.length)], a = e.pts[0], d = Math.hypot(a[0] - car.x, a[1] - car.y); if (d < (first ? 50 : 130) || d > 480) return; const ch = [e]; let L = e.L; while (L < 900) { const l = ch[ch.length - 1], o = (map.out.get(l.b) || []).filter(f => !(f.way === l.way && f.back !== l.back) && !f.way.service && !f.way.under); if (!o.length) break; const f = o[Math.floor(tr.r() * o.length)]; ch.push(f); L += f.L; } if (L > 250) tr.add(ch, 5, 'left'); }; for (let i = 0; i < 90 && tr.cars.length < 13; i++) spawn(true); let n = 0; tr.spawner = dt => { for (let i = tr.cars.length - 1; i >= 0; i--) if (Math.hypot(tr.cars[i].x - car.x, tr.cars[i].y - car.y) > 620) tr.cars.splice(i, 1); if ((n -= dt) < 0 && tr.cars.length < 13) { n = .6; spawn(false); } }; }
  intro() { return { title: 'Free drive', lines: ['Start on Cat and Kittens Lane, by the test centre.', 'Three minutes. Go anywhere nearby.', 'Press Enter to finish early.'] }; }
  begin() { if (!this.q.pose) this.app.ui.say('Drive on when you are ready.', 'Follow the road ahead.', 7); }
  update(dt) {
    this.common(dt); if (this.over) return; const { app } = this, c = app.car, m = c.mid, r = app.map.roadAt(m[0], m[1], c.h); if (r && r.over < 0) { const lim = r.way.limit; if (lim && c.mph > lim + 4) { this.sp = (this.sp || 0) + dt; if (this.sp > 2.5) { this.fault('speeding'); app.ui.hint(`Limit here is ${lim}.`); this.sp = -20; } } else this.sp = Math.min(0, this.sp || 0) + (this.sp < 0 ? dt : 0); const w = r.way, al = Math.cos(c.dir - r.dir) > 0 ? 1 : -1; if (!w.oneway && w.half > 2.6 && w.lanes !== 1 && c.mph > 8 && r.side * al < 0 && r.d > .6 && Math.abs(Math.cos(c.dir - r.dir)) > .9) { this.ws = (this.ws || 0) + dt; if (this.ws > 2.5) { this.fault('wrongside'); app.ui.hint('Keep left.'); this.ws = -10; } } else this.ws = Math.min(0, this.ws || 0); if (w.oneway && c.mph > 5 && al * Math.sign(c.v) < 0 && Math.abs(Math.cos(c.dir - r.dir)) > .8) { this.ow = (this.ow || 0) + dt; if (this.ow > 1.5) { this.fault('wrongway'); app.ui.hint('One way. Turn round when safe.'); this.ow = -10; } } }
    for (const s of app.world.signals.values()) { if (s.cross) continue; const f = c.front, h = s.e.stop?.d ?? Math.atan2(s.e.pts[s.e.pts.length - 1][0] - s.e.pts[s.e.pts.length - 2][0], s.e.pts[s.e.pts.length - 1][1] - s.e.pts[s.e.pts.length - 2][1]), dx = f[0] - s.p[0], dy = f[1] - s.p[1], al = dx * Math.sin(h) + dy * Math.cos(h), la = Math.abs(dx * Math.cos(h) - dy * Math.sin(h)); if (la > s.e.way.half + .5 || Math.abs(angDiff(c.dir, h)) > .7) { s.last = undefined; continue; } if (s.last !== undefined && s.last < -.5 && al >= -.5 && c.v > .5 && app.world.signalState(s, app.now).startsWith('red')) this.fault('redlight'); s.last = al; }
    if (Math.hypot(...m) > this.radius - 420 && !this.moving) { this.moving = true; const ll = app.map.proj.from(...m), at = ll.map(v => v.toFixed(6)).join(); app.ui.hint('Loading the next bit of road'); const q = { mode: 'free', at, t: this.t, f: this.faults }; app.hop(q); return; } if (this.t > 180) this.end();
  }
  done() { this.end(); }
  result() { return { mode: 'free', id: 'featherstone', title: 'Free drive', ...grade(this.faults, `${(this.app.car.odo / 1609).toFixed(1)} miles driven.`, FREE) }; }
  again() { return { at: undefined, pose: undefined, t: 0, f: [] }; }
}
const FREE = { speeding: [20, 88, 'Over the limit. Check the sign each time the road changes.'], wrongside: [40, 96, 'You were on the right-hand side. Keep left.'], wrongway: [40, 97, 'Wrong way on a one-way road. Look for the arrows and signs.'] };
export const MODES = { roundabout: Roundabout, stall: Stall, bends: Bends, parking: Parking, free: Free };
