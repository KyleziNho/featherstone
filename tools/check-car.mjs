// Stage 1 robot: car physics, traffic behaviour and signals without graphics.   node tools/check-car.mjs
import { geo, RB, loadOsm, buildWorld } from './lib-world.mjs';
import { Car } from '../sim/car.js';
const { RoadMap, laneFor, angDiff } = geo, surf = { mu: .9, rough: 0 }; let fails = 0;
const say = (p, n, d = '') => { if (!p) fails++; console.log(p ? 'pass' : 'FAIL', n, d); };
// --- car: f(t, car) sets the pedals
const drive = (T, f, slope = 0) => { const c = new Car(); c.reset(0, 0, 0); c.clutch = 1; c.shift(1); c.handbrake = false; c.slope = slope; let peak = 0; for (let t = 0; t < T; t += 1 / 60) { f(t, c); c.slope = slope; c.step(1 / 60, surf); peak = Math.max(peak, Math.abs(c.v)); } return Object.assign(c, { peak }); };
const ramp = (t, a, b, s) => Math.max(b, a - (a - b) * t / s);
let c = drive(6, (t, c) => { c.gas = .18; c.clutch = ramp(t, 1, 0, 4); }); say(!c.stalls && c.mph > 5, 'gentle clutch with a little gas pulls away', `${c.mph.toFixed(1)} mph, stalls ${c.stalls}`);
c = drive(6, (t, c) => { c.gas = 0; c.clutch = ramp(t, 1, 0, 5); }); console.log('info  slow clutch, no gas:', c.stalls ? 'stalls' : `creeps at ${c.mph.toFixed(1)} mph`);
c = drive(3, (t, c) => { c.gas = 0; c.clutch = ramp(t, 1, 0, .15); }); say(c.stalls > 0, 'dumping the clutch with no gas stalls', `stalls ${c.stalls}`);
c = drive(3, (t, c) => { c.gas = 0; c.brake = 1; c.clutch = ramp(t, 1, 0, .5); }); say(c.stalls > 0, 'clutch up while held on the brake stalls');
c = drive(4, (t, c) => { c.gas = 0; c.brake = 1; c.clutch = 1; }); say(!c.stalls && c.v === 0, 'clutch down on the brake does not stall');
c = drive(4, (t, c) => { c.handbrake = true; c.gas = .3; c.clutch = .45; }); say(c.v < .3, 'handbrake holds at the bite', `${c.mph.toFixed(1)} mph, stalls ${c.stalls}`);
c = drive(3, (t, c) => { c.gas = 0; c.clutch = 1; }, .08); say(c.v < -.3, 'rolls back on a hill with the clutch down', `${c.v.toFixed(2)} m/s`);
{ const k = new Car(); k.reset(0, 0, 0); k.clutch = 1; k.shift(3); k.handbrake = false; k.v = 13.41; k.w = 13.41 * 1.4 * 3.95 / .3; k.clutch = 1; let d = 0; for (; k.v > 0 && d < 99;) { k.brake = 1; k.step(1 / 60, surf); d += k.v / 60; } say(d > 8 && d < 16, 'full brake from 30 mph stops in about 14 m (Highway Code)', `${d.toFixed(1)} m`); }
{ const k = new Car(); k.reset(0, 0, 0); k.v = 3; k.gear = 1; k.clutch = 1; k.steer = .5; k.handbrake = false; for (let i = 0; i < 60; i++) k.step(1 / 60, surf); say(k.dir > .2 && k.x > 0, 'steer + turns right'); }
// --- traffic at every roundabout: one car after another from every entry to every exit
const osm = loadOsm(); let Traffic; try { ({ Traffic } = await import('../sim/traffic.js')); } catch (e) { console.log('SKIP traffic:', e.message); }
const GAP = +(process.argv[2] || 4); // seconds between new cars
const scene = { add() {} };
if (Traffic) for (const r of RB) {
  if (r.trueRoundabout === false) continue; const m = new RoadMap(osm, ...r.center, 400), w = await buildWorld(m), ring = m.rings.slice().sort((a, b) => Math.hypot(...a.c) - Math.hypot(...b.c))[0];
  const near = [...m.signals || []]; const T = new Traffic(scene); T.setup(m, w, 11); T.player = null; T.draw = () => {};
  const ins = ring.nodes.flatMap(n => (m.inn.get(n) || []).filter(e => !e.ringOf(ring) && !e.way.service)), outs = ring.nodes.flatMap(n => (m.out.get(n) || []).filter(e => !e.ringOf(ring) && !e.way.service)), trips = [];
  for (const a of ins) for (const b of outs) { if (a.a === b.b && a.way === b.way) continue; const mid = ring.mini ? (a.way === b.way ? null : [a, b]) : m.route(a, null, { toEdge: b }); if (mid && mid.slice(1, -1).every(e => e.ringOf(ring))) trips.push([...m.extend(a, 120, true).slice(0, -1), ...mid, ...m.extend(b, 100, false).slice(1)]); }
  let n = 0, hit = 0, worst = 9, stuck = 0, where = '', runs = 0, done = 0; const inR = c => Math.hypot(c.x - ring.c[0], c.y - ring.c[1]) < ring.R + 30, log = new Set(), still = new Map();
  for (let t = 0; t < 150; t += 1 / 20) { if (t < 110 && Math.floor(t / GAP) !== Math.floor((t - .05) / GAP) && T.cars.length < 14) { const c = T.add(trips[n * 7 % trips.length], 2, 'left'); if (c) runs++; n++; } T.update(1 / 20, t);
    for (let i = 0; i < T.cars.length; i++) { const a = T.cars[i]; if (a.v < .05 && inR(a)) { const s = (still.get(a) || 0) + .05; still.set(a, s); stuck = Math.max(stuck, s); } else still.delete(a); for (let j = 0; j < i; j++) { const b = T.cars[j], dx = b.x - a.x, dy = b.y - a.y; if (dx * dx + dy * dy > 16) continue; const s = Math.sin(a.dir), q = Math.cos(a.dir), f = Math.abs(dx * s + dy * q), l = Math.abs(dx * q - dy * s); if (Math.abs(angDiff(a.dir, b.dir)) < .7 && f < 3.8 && l < 1.5 || f < 2.4 && l < 1.6) { const k = i + '/' + j; if (!log.has(k)) { log.add(k); hit++; where ||= m.proj.from(a.x, a.y).map(v => v.toFixed(6)).join() + ' t=' + t.toFixed(0); } } } } }
  say(!hit && stuck < 45, 'traffic ' + r.id, `${runs} cars, ${hit} overlaps${where ? ' first at ' + where : ''}, longest wait ${stuck.toFixed(0)} s, left at end ${T.cars.length}, sim lights ${[...w.signals.values()].filter(s => !s.cross && Math.hypot(s.p[0] - ring.c[0], s.p[1] - ring.c[1]) < ring.R + 30).length} (data says ${r.signals})`);
}
console.log(fails ? `${fails} FAILED` : 'all passed');
