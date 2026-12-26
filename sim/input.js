// Keyboard, gamepad, wheel + pedals. Everything ends up as one `ctl` object.
import { clamp } from './geo.js';
export const ACTIONS = [ // id, label, default keys
  ['gas', 'Gas', 'KeyW', 'ArrowUp'], ['brake', 'Brake', 'KeyS', 'ArrowDown'], ['left', 'Steer left', 'KeyA', 'ArrowLeft'], ['right', 'Steer right', 'KeyD', 'ArrowRight'],
  ['clutch', 'Clutch (hold)', 'ShiftLeft', 'ShiftRight'], ['up', 'Gear up', 'KeyE'], ['down', 'Gear down', 'KeyQ'], ['hand', 'Handbrake', 'Space'],
  ['indL', 'Signal left', 'KeyZ'], ['indR', 'Signal right', 'KeyC'], ['mirL', 'Left mirror', 'KeyJ'], ['mirM', 'Middle mirror', 'KeyK'], ['mirR', 'Right mirror', 'KeyL'],
  ['shL', 'Left shoulder', 'KeyU'], ['shR', 'Right shoulder', 'KeyO'], ['back', 'Look behind', 'KeyI'], ['ignite', 'Start engine', 'KeyF'], ['reset', 'Reset / retry', 'KeyR'], ['ghost', 'Overhead view', 'KeyG'], ['done', 'Finish', 'Enter']];
const HOLD = new Set(['gas', 'brake', 'left', 'right', 'clutch', 'mirL', 'mirM', 'mirR', 'shL', 'shR', 'back']);
const store = (k, v) => { try { if (v === undefined) return JSON.parse(localStorage.getItem(k)); localStorage.setItem(k, JSON.stringify(v)); } catch { return null; } };
// Gamepad API "standard" layout. Clutch on the left bumper works as a button; axes give analogue pedals.
const STD = { steer: { a: 0 }, gas: { b: 7 }, brake: { b: 6 }, clutch: { b: 4 }, up: { b: 0 }, down: { b: 2 }, hand: { b: 1 }, indL: { b: 14 }, indR: { b: 15 }, mirL: { b: 10 }, mirR: { b: 11 }, mirM: { b: 12 }, back: { b: 13 }, ignite: { b: 3 }, reset: { b: 8 }, done: { b: 9 } };
export class Input {
  constructor() {
    this.keys = store('fs-sim-keys') || Object.fromEntries(ACTIONS.map(a => [a[0], a.slice(2)])); this.down = new Set(); this.fns = {}; this.enabled = true; this.capture = null;
    this.c = { gas: 0, brake: 0, steer: 0, clutch: 0 }; this.pads = store('fs-sim-pads') || {}; this.prev = {}; this.usingPad = false; this.vr = null; this.kClutch = 0;
    addEventListener('keydown', e => {
      if (this.capture) { e.preventDefault(); const f = this.capture; this.capture = null; f(e.code); return; }
      if (/INPUT|SELECT|TEXTAREA/.test(e.target.tagName || '')) return; const a = this.find(e.code); if (!a) return; if (!e.metaKey && !e.ctrlKey) e.preventDefault(); if (e.repeat) return; this.down.add(a); this.usingPad = false; if (!HOLD.has(a)) this.fire(a);
    });
    addEventListener('keyup', e => { const a = this.find(e.code); if (a) this.down.delete(a); }); addEventListener('blur', () => this.down.clear());
  }
  find(code) { for (const k in this.keys) if (this.keys[k].includes(code)) return k; return null; }
  remap(a, code) { for (const k in this.keys) this.keys[k] = this.keys[k].filter(c => c !== code); this.keys[a] = [code]; store('fs-sim-keys', this.keys); }
  resetKeys() { this.keys = Object.fromEntries(ACTIONS.map(a => [a[0], a.slice(2)])); store('fs-sim-keys', this.keys); }
  savePads() { store('fs-sim-pads', this.pads); }
  on(a, f) { this.fns[a] = f; }
  fire(a) { if (this.enabled || a === 'reset' || a === 'done') this.fns[a]?.(); this.fns['*']?.(a); }
  pad() { for (const p of navigator.getGamepads?.() || []) if (p && p.connected && !(p.mapping || '').startsWith('xr')) return p; return null; }
  mapFor(p) { return this.pads[p.id] || (p.mapping === 'standard' ? STD : null); }
  static read(p, m) { if (!m) return 0; if (m.b !== undefined) return p.buttons[m.b]?.value ?? 0; const v = p.axes[m.a] ?? 0; return m.lo === undefined ? v : clamp((v - m.lo) / (m.hi - m.lo), 0, 1); }
  held(a) { return this.down.has(a) || !!this.robotHeld?.[a] || !!this.padHeld?.[a] || !!this.vr?.held?.[a]; }
  update(dt, mph) {
    if (this.robot) return Object.assign(this.c, this.robot);
    const c = this.c, d = a => this.down.has(a), go = (v, t, up, dn) => t > v ? Math.min(t, v + up * dt) : Math.max(t, v - dn * dt);
    const p = this.pad(), m = p && this.mapFor(p); this.padHeld = {};
    if (p && m) {
      for (const [a] of ACTIONS) { if (!m[a] || ['gas', 'brake', 'clutch'].includes(a)) continue; const v = Input.read(p, m[a]) > .5; if (HOLD.has(a)) this.padHeld[a] = v; else if (v && !this.prev[a]) { this.usingPad = true; this.fire(a); } this.prev[a] = v; }
      for (const g of [1, 2, 3, 4, 5, -1]) if (m['g' + g]) { const v = Input.read(p, m['g' + g]) > .5; if (v) { this.hGear = g; this.hShift = true; } else if (this.hShift && this.hGear === g) this.hGear = 0; }
      let s = m.steer ? (m.steer.l !== undefined ? ((p.axes[m.steer.a] - m.steer.c) / ((p.axes[m.steer.a] < m.steer.c ? m.steer.c - m.steer.l : m.steer.r - m.steer.c) || 1)) : p.axes[m.steer.a] || 0) : 0;
      const wheel = m.steer?.l !== undefined; if (!wheel) { s = Math.abs(s) < .08 ? 0 : (Math.abs(s) - .08) / .92 * Math.sign(s); s = Math.sign(s) * Math.abs(s) ** 1.7 * clamp(1.15 - mph / 70, .3, 1); }
      const g = Input.read(p, m.gas), b = Input.read(p, m.brake), k = Input.read(p, m.clutch); if (Math.abs(s) > .05 || g > .05 || b > .05 || k > .05) this.usingPad = true;
      if (this.usingPad) { c.steer = wheel ? clamp(s, -1, 1) : go(c.steer, s, 3, 3); c.gas = g; c.brake = b; const dig = m.clutch?.b !== undefined && (k === 0 || k === 1) && m === STD; c.clutch = dig ? go(c.clutch, k, 8, c.clutch < .68 && c.clutch > .25 ? .3 : 1.6) : k; return c; }
    }
    if (this.vr?.live) { Object.assign(c, this.vr.ctl); return c; }
    const lim = clamp(1.05 - mph / 48, .1, 1), t = (d('right') ? 1 : 0) - (d('left') ? 1 : 0); // slower wheel at speed
    c.steer = t ? go(c.steer, t * lim, Math.sign(c.steer) === -t ? 2.4 : 1.15 * lim + .15, Math.sign(c.steer) === t ? 1 : 2.4) : go(c.steer, 0, 1.5, 1.5); if (t < 0) c.steer = Math.max(c.steer, -Math.max(lim, Math.abs(c.steer) - 1.5 * dt));
    c.gas = go(c.gas, d('gas') ? 1 : 0, c.gas < .35 ? 1.1 : .7, 3.5); c.brake = go(c.brake, d('brake') ? 1 : 0, c.brake < .3 ? 1.6 : .65, 4);
    // Tap-to-hover clutch: down fast, up slowly, slowest through the bite.
    this.kClutch = go(this.kClutch, d('clutch') ? 1 : 0, 6, this.kClutch < .68 && this.kClutch > .25 ? .26 : 1.6); c.clutch = this.kClutch; return c;
  }
}
