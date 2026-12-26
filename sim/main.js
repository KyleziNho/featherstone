import * as THREE from './three.js';
import { loadData, RoadMap, clamp } from './geo.js';
import { World } from './world.js';
import { SignAtlas } from './signs.js';
import { Car, RATIO, FINAL, WR } from './car.js';
import { Input } from './input.js';
import { Cockpit, INTERIOR, EXTERIOR } from './cockpit.js';
import { Traffic } from './traffic.js';
import { UI, Sound } from './ui.js';
import { MODES, onRoad, grade } from './modes.js';
import { VR } from './vr.js';

const $ = id => document.getElementById(id), SKY = 0xb9c6d1, ls = (k, d) => { try { return localStorage.getItem(k) ?? d; } catch { return d; } };
class App {
  constructor() {
    const r = this.renderer = new THREE.WebGLRenderer({ canvas: $('c'), antialias: true, powerPreference: 'high-performance' }); r.setPixelRatio(Math.min(devicePixelRatio, 1.75));
    this.scene = new THREE.Scene(); this.scene.background = new THREE.Color(SKY); this.scene.fog = new THREE.Fog(SKY, 120, 620); this.scene.add(new THREE.HemisphereLight(0xe8f0f8, 0x6f7560, 2.1)); const sun = new THREE.DirectionalLight(0xfff0d8, 1.7); sun.position.set(-.5, .8, .45); this.scene.add(sun); this.scene.traverse(o => { if (o.isLight) o.layers.enableAll(); });
    this.camera = new THREE.PerspectiveCamera(66, 1, .04, 1400); this.camera.rotation.order = 'YXZ'; this.camera.layers.enable(INTERIOR); this.cockpit = new Cockpit(r); this.scene.add(this.cockpit.root); this.cockpit.head.add(this.camera);
    this.car = new Car(); this.input = new Input(); this.traffic = new Traffic(this.scene); this.traffic.player = this.car; this.sound = new Sound(); this.ui = new UI(this); this.atlas = new SignAtlas(r.capabilities.getMaxAnisotropy()); this.vignette = ls('fs-sim-vig', '1') === '1'; this.vr = new VR(this); this.input.vr = this.vr;
    this.over = new THREE.OrthographicCamera(-9, 9, 9, -9, 1, 60); this.over.layers.enable(EXTERIOR); this.looks = { M: -9, L: -9, R: -9, SL: -9, SR: -9, B: -9 }; this.now = 0; this.look = { y: 0, p: 0, dy: 0, dp: 0, back: true }; this.state = 'load';
    this.binds(); addEventListener('resize', () => this.size()); this.size(); this.ui.keysList(); r.setAnimationLoop((t, f) => this.frame(t, f)); this.load(this.params());
  }
  params() { const q = Object.fromEntries(new URLSearchParams(location.search)); if (!MODES[q.mode]) q.mode = 'roundabout'; return q; }
  size() { if (this.renderer.xr.isPresenting) return; const w = innerWidth, h = innerHeight; this.renderer.setSize(w, h, false); this.camera.aspect = w / h; this.camera.fov = clamp(66 * Math.min(1.25, 1.62 / Math.max(.6, w / h)), 50, 85); this.camera.updateProjectionMatrix(); }
  binds() {
    const i = this.input, c = this.car, run = () => this.state === 'run', shift = d => { if (run()) this.shift(clamp(c.gear + d, -1, 5)); }; i.on('up', () => shift(1)); i.on('down', () => shift(-1)); i.on('hand', () => { if (run()) { c.handbrake = !c.handbrake; this.sound.click(300, .06, .1); } }); i.on('indL', () => { c.ind = c.ind < 0 ? 0 : -1; c.steerAcc = 0; }); i.on('indR', () => { c.ind = c.ind > 0 ? 0 : 1; c.steerAcc = 0; }); i.on('ignite', () => run() && c.start());
    i.on('reset', () => this.retry()); i.on('done', () => { if (run()) this.drill.done?.(); }); i.on('ghost', () => { this.ghost = !this.ghost; }); $('bmenu').onclick = () => this.menu(); $('bset').onclick = () => this.ui.settings(); $('setclose').onclick = () => { $('settings').hidden = true; i.capture = null; };
    let drag = null; const cv = $('c'), L = this.look, up = () => { drag = null; L.back = true; }; cv.addEventListener('pointerdown', e => { drag = [e.clientX, e.clientY, L.dy, L.dp]; L.back = false; try { cv.setPointerCapture(e.pointerId); } catch { } }); cv.addEventListener('pointermove', e => { if (drag) { L.dy = clamp(drag[2] - (e.clientX - drag[0]) * .005, -2.6, 2.6); L.dp = clamp(drag[3] - (e.clientY - drag[1]) * .004, -.7, .5); } }); cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
  }
  shift(t) { const c = this.car; if (t === c.gear) return; const moving = t === -1 && c.v > .6; if (this.autoClutch && !moving) { this.ac = { t: .28, g: t }; return; } if (moving || !c.shift(t)) { this.sound.click(90, .15, .25); this.ui.hint(moving ? 'Stop before reverse.' : 'Clutch fully down to change gear.'); } }
  // Clutch help: dips at low speed and for gear changes, feeds the bite with the gas.
  helpClutch(dt) {
    const c = this.car, roll = Math.abs(c.v * RATIO[c.gear]) * FINAL / WR * 9.55; let t = 0;
    if (this.ac) { t = 1; this.ac.t -= dt; if (this.ac.t < .1 && c.gear !== this.ac.g) c.shift(this.ac.g); if (this.ac.t <= 0) this.ac = null; } else if (c.gear && roll < 1050) t = c.gas > .04 && !c.handbrake ? clamp(.64 - (c.rpm - 860) / 1500 * .4, .36, .64) : c.brake > .05 || c.handbrake || c.gear > 1 && roll < 700 ? 1 : .53;
    this.acl += clamp(t - this.acl, -dt * (roll > 1050 ? 3.4 : 1.4), dt * 12); return this.acl;
  }
  async load(q) {
    this.state = 'load'; this.q = q; $('menu').hidden = true; this.ui.card({ title: 'Building the road…', lines: [], buttons: [] });
    try {
      if (!window.FS_ROUNDABOUTS) await new Promise(r => { const s = document.createElement('script'); s.src = '../data/roundabouts.js'; s.onload = s.onerror = r; document.head.append(s); });
      const data = await loadData(); await new Promise(r => setTimeout(r, 20)); const t0 = performance.now(); this.drill?.leave?.(); this.world?.dispose(); this.world = null; this.traffic.clear(); this.traffic.parked = null; if (this.atlas.map.size > 260) { this.atlas.tex.dispose(); this.atlas = new SignAtlas(this.renderer.capabilities.getMaxAnisotropy()); }
      const d = this.drill = MODES[q.mode].make(this, q), [la, lo] = d.lat; this.map = new RoadMap(data, la, lo, d.radius); d.build(this.map); this.world = new World(this.map, { atlas: this.atlas, ...(d.worldOpts?.() || {}) }); this.scene.add(this.world.group); this.traffic.setup(this.map, this.world, q.seed ? +q.seed : Date.now() % 1e6);
      this.autoClutch = q.clutch ? q.clutch !== '1' : d.auto ?? true; this.ghost = !!d.ghost; this.prepare(d); this.buildMs = performance.now() - t0; this.ui.card({ ...d.intro(), vr: 'A or right trigger: start', foot: 'Practises decisions, looking and sequence. It will not feel like your real car. Signs are rebuilt from map data, so real ones may differ.', buttons: [['Drive', () => this.go(), true], ['Other drills', () => this.menu()]] });
    } catch (e) { console.error(e); this.ui.card({ title: 'Could not load', lines: [e.message], buttons: [['Try again', () => location.reload(), true]] }); }
  }
  prepare(d) { this.car.reset(0, 0, 0); this.acl = 1; this.ac = null; this.input.kClutch = 0; this.input.hGear = undefined; d.ready(); if (this.world) this.world.tick(this.now); for (const k in this.looks) this.looks[k] = -9; Object.assign(this.look, { dy: 0, dp: 0, back: true }); this.snap = this.snapM = true; for (let i = 0; i < 90; i++) this.traffic.update(1 / 30, this.now += 1 / 30); this.state = 'ready'; }
  go() { if (this.state !== 'ready') return; this.sound.init(); this.ui.hideCard(); this.input.down.clear(); this.state = 'run'; this.drill.begin(); }
  retry() { if (this.state === 'load') return; if (this.state === 'ready') return this.go(); this.restart({ ...this.q, ...(this.drill.again?.() || {}) }); }
  async restart(q) { // same place: keep the world, only reset the run
    const old = this.drill, d = MODES[q.mode].make(this, q); old.leave?.(); if (q.mode !== this.q.mode || String(d.lat) !== String(old.lat)) { await this.load(q); return this.go(); }
    if (old.mv && !q.from) Object.assign(d.q = { ...q }, { from: old.mv.from, to: old.mv.to }); this.q = d.q; this.traffic.clear(); this.drill = d; d.build(this.map); this.prepare(d); this.go();
  }
  // Free drive: rebuild the world around the car without stopping the run.
  async hop(q) { const c = this.car, ll = this.map.proj.from(c.x, c.y), keep = { dir: c.dir, h: c.h, v: c.v, w: c.w, gear: c.gear, odo: c.odo }; this.state = 'load'; await new Promise(r => setTimeout(r, 30)); const data = await loadData(), [la, lo] = q.at.split(',').map(Number); this.world.dispose(); this.traffic.clear(); this.map = new RoadMap(data, la, lo, this.drill.radius); if (this.atlas.map.size > 160) { this.atlas.tex.dispose(); this.atlas = new SignAtlas(this.renderer.capabilities.getMaxAnisotropy()); } this.world = new World(this.map, { atlas: this.atlas }); this.scene.add(this.world.group); this.traffic.setup(this.map, this.world, Date.now() % 1e6); const [x, y] = this.map.proj.to(...ll), d = this.drill = MODES.free.make(this, { ...q, pose: { ...keep, x, y } }); this.q = d.q; const ac = this.acl; d.build(this.map); d.ready(); c.odo = keep.odo; this.acl = ac; this.snap = this.snapM = true; this.state = 'run'; }
  finish(r) {
    this.state = 'done'; this.last = r; this.ui.speak(r.lines[0]); try { const a = JSON.parse(localStorage.getItem('fs-sim') || '[]'); a.push({ t: Date.now(), mode: r.mode, id: r.id, score: r.score, faults: r.faults }); localStorage.setItem('fs-sim', JSON.stringify(a.slice(-500))); } catch { } const nx = !!this.drill.next;
    this.ui.card({ title: r.title, score: r.score, lines: r.lines.slice(0, 3), vr: nx ? 'A: retry   B: next' : 'A: retry', buttons: [['Retry', () => this.retry(), true], ...(nx ? [[this.drill.nextLabel || 'Next one', () => this.nextUp()]] : []), ['Other drills', () => this.menu()]] });
  }
  nextUp() { const n = this.drill.next?.(); if (n) this.restart(n); }
  menu() { const g = $('mgrid'); g.textContent = ''; const names = { roundabout: ['Roundabouts', 'Gaps, lanes, signals'], stall: ['Stop stalling', '10 starts, flat and hill'], bends: ['Bends', 'Right speed before you steer'], parking: ['Parking', 'Bays, parallel, right side'], free: ['Free drive', 'From the test centre'] }; for (const k in names) { if (!MODES[k]) continue; const b = document.createElement('button'), s = document.createElement('small'); b.textContent = names[k][0]; s.textContent = names[k][1]; b.append(s); b.onclick = () => this.load({ mode: k }); g.append(b); } $('card').hidden = true; $('menu').hidden = false; $('menu').onclick = e => { if (e.target === $('menu')) { $('menu').hidden = true; if (this.state !== 'run') $('card').hidden = false; } }; }

  surface() {
    const c = this.car, m = c.mid, f = c.front, r = onRoad(this, m[0], m[1], c.h), hl = this.world.hill; let h = hl(c.x, c.y), slope = this.world.opts.hill ? (hl(f[0], f[1]) - h) / 3.2 : 0;
    if (r?.way?.high) { const A = this.map.roadAt(c.x, c.y, c.h), Z = this.map.roadAt(f[0], f[1], c.h); if (A && Z) { h = A.h; slope = (Z.h - A.h) / 3.2; } } else if (!r && c.h > .5 && !this.world.opts.hill) h = c.h; const k = this.snap ? 1 : .25; c.h += (h - c.h) * k; c.slope += (slope - c.slope) * k; return r ? { mu: .8, rough: 0 } : { mu: .42, rough: 1 };
  }
  gaze(dt) {
    const i = this.input, L = this.look, cam = this.camera; if (!this.renderer.xr.isPresenting) {
      let y = 0, p = -.03; const at = id => { const d = this.cockpit.mirrors[id].dir; y = Math.atan2(-d.x, -d.z); p = Math.asin(d.y); }; if (i.held('mirM')) at('M'); else if (i.held('mirL')) at('L'); else if (i.held('mirR')) at('R'); else if (i.held('shL')) y = 1.75; else if (i.held('shR')) y = -1.75; else if (i.held('back')) y = 2.75; else y = this.state === 'run' ? clamp(-this.car.steer * 1.1, -.45, .45) : 0;
      if (L.back) { L.dy *= Math.exp(-dt * 6); L.dp *= Math.exp(-dt * 6); } const k = 1 - Math.exp(-dt * 13); L.y += (y - L.y) * k; L.p += (p - L.p) * k; cam.rotation.set(clamp(L.p + L.dp, -1.2, 1), L.y + L.dy, 0, 'YXZ');
    }
    const v = this._v ||= new THREE.Vector3(), q = this._q ||= new THREE.Quaternion(), S = this.looks, D = this._d ||= {}; cam.getWorldDirection(v); this.cockpit.body.getWorldQuaternion(q).invert(); v.applyQuaternion(q); for (const id of ['M', 'L', 'R']) { D[id] = v.dot(this.cockpit.mirrors[id].dir) > .966 ? (D[id] || 0) + dt : 0; if (D[id] > .16) S[id] = this.now; } const y = Math.atan2(-v.x, -v.z); if (y > 1.3) S.SL = this.now; if (y < -1.3) S.SR = this.now; if (Math.abs(y) > 2.25) S.B = this.now;
  }
  frame(t, xf) {
    const dt = clamp((t - (this.pt ?? t)) / 1000, 0, .05); this.pt = t; this.vr.update(dt, xf); if (!this.world) { this.renderer.render(this.scene, this.camera); return; }
    const c = this.car, ctl = this.input.update(dt, c.mph), paused = !$('settings').hidden || !$('menu').hidden, xr = this.renderer.xr.isPresenting;
    if (this.state === 'run' && !paused && dt) {
      this.now += dt; c.gas = ctl.gas; c.brake = ctl.brake; c.steer = ctl.steer; c.clutch = this.autoClutch ? Math.max(ctl.clutch, this.helpClutch(dt)) : ctl.clutch; if (this.input.hGear !== undefined && this.input.hGear !== c.gear) this.shift(this.input.hGear);
      const sf = this.surface(); this.snap = false; c.step(dt, sf); if (sf.rough) c.bump += ((Math.random() - .5) * .05 * Math.min(1, c.mph / 15) - c.bump) * .3; else c.bump *= .85; if (c.events.includes('stall')) this.sound.click(70, .25, .35); this.traffic.update(dt, this.now); this.drill.update(dt); c.events.length = 0;
    } else if (this.state !== 'run') { if (this.snap) this.surface(); if (this.state === 'ready') { this.now += dt; this.traffic.update(dt, this.now); } }
    this.world.tick(this.now); this.cockpit.pose(c); const bl = this.cockpit.dials(c, dt); this.gaze(dt); this.ui.tick(dt); this.ui.hud(c); this.sound.update(c, bl, this.state === 'run');
    this.cockpit.renderMirror(this.scene, this.snapM); this.snapM = false; this.drill.extra3d?.(dt); this.renderer.render(this.scene, this.camera); this.info = { calls: this.renderer.info.render.calls, tris: this.renderer.info.render.triangles }; if (this.ghost && !xr) this.ghostView(); $('ghostlbl').hidden = !(this.ghost && !xr);
  }
  ghostCam() { const c = this.car, m = c.mid, o = this.over; o.position.set(m[0], c.h + 30, -m[1]); o.quaternion.setFromAxisAngle(new THREE.Vector3(0, 1, 0), -c.dir).multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -Math.PI / 2)); return o; }
  ghostView() { const r = this.renderer, s = Math.round(Math.min(innerWidth * .3, innerHeight * .42)), x = innerWidth - s - 14, y = innerHeight - s - 40; r.setScissorTest(true); r.setScissor(x, y, s, s); r.setViewport(x, y, s, s); r.render(this.scene, this.ghostCam()); r.setScissorTest(false); r.setViewport(0, 0, innerWidth, innerHeight); }
}
const app = window.FS_SIM = new App();
// Test hook: same inputs a pedal set would give. x = east, y = north, dir = radians clockwise from north.
window.__sim = {
  app, get state() { return app.state; }, get car() { const c = app.car; return { x: c.x, y: c.y, h: c.h, dir: c.dir, v: c.v, mph: c.mph, gear: c.gear, rpm: c.rpm, clutch: c.clutch, on: c.on, handbrake: c.handbrake, ind: c.ind, slide: c.slide, front: c.front, mid: c.mid }; }, get mode() { return app.q?.mode; }, get cue() { return app.drill?.cue; },
  get path() { return app.drill?.path?.P; }, at: s => app.drill.path.at(s), get s() { return app.drill?.prog; }, get lineS() { return app.drill?.sLine; }, get exitS() { return app.drill?.sExit; }, get clear() { return app.drill?.clear; }, get move() { return app.drill?.mv; }, get faults() { return [...(app.drill?.faults || [])]; }, get score() { return app.last && app.state === 'done' ? app.last.score : grade(app.drill?.faults || []).score; }, get result() { return app.last; }, get traffic() { return app.traffic.cars.map(c => ({ x: c.x, y: c.y, dir: c.dir, v: c.v, ind: c.ind })); }, get info() { return app.info; },
  setInput(o) { app.input.robot = o ? { gas: 0, brake: 0, steer: 0, clutch: 0, ...o } : null; }, press: a => app.input.fire(a), hold(a, v) { (app.input.robotHeld ||= {})[a] = v; }, set autoClutch(v) { app.autoClutch = v; }, get autoClutch() { return app.autoClutch; }, go: () => app.go(), retry: () => app.retry(), load: q => app.load(q), onRoad: (x, y, h = 0) => !!onRoad(app, x, y, h),
};
