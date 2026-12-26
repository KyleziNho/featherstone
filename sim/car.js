// The learner's car: engine, clutch, gearbox, tyres. Origin is the rear axle.
import { clamp, MPH } from './geo.js';
export const RATIO = { '-1': -3.6, 0: 0, 1: 3.7, 2: 2.05, 3: 1.4, 4: 1.05, 5: .82 }, FINAL = 3.95, WR = .3;
const MASS = 1180, WB = 2.5, JE = .16, IDLE = 850;
const RAD = Math.PI / 30;
export const BITE = [.62, .3]; // pedal travel where the clutch starts to grip, and where it holds fully
export class Car {
  constructor() { this.L = 4; this.W = 1.76; this.reset(0, 0, 0); }
  reset(x, y, dir, h = 0) { Object.assign(this, { x, y, dir, h, slope: 0, v: 0, w: IDLE * RAD, gear: 0, clutch: 0, gas: 0, brake: 0, steer: 0, handbrake: true, on: true, ind: 0, latG: 0, slide: 0, longA: 0, stalls: 0, grip: 0, pitch: 0, roll: 0, steerAcc: 0, bump: 0, odo: 0, slipT: 0 }); this.events = []; }
  get rpm() { return this.w / RAD; }
  get mph() { return Math.abs(this.v) / MPH; }
  get bite() { return clamp((BITE[0] - this.clutch) / (BITE[0] - BITE[1]), 0, 1); }
  get front() { return [this.x + Math.sin(this.dir) * 3.2, this.y + Math.cos(this.dir) * 3.2]; }
  get mid() { return [this.x + Math.sin(this.dir) * 1.25, this.y + Math.cos(this.dir) * 1.25]; }
  corners(m = 0) { const s = Math.sin(this.dir), c = Math.cos(this.dir), o = []; for (const [f, r] of [[3.2, -.87], [3.2, .87], [-.75, .87], [-.75, -.87]]) o.push([this.x + s * (f + Math.sign(f) * m) + c * (r + Math.sign(r) * m), this.y + c * (f + Math.sign(f) * m) - s * (r + Math.sign(r) * m)]); return o; }
  start() { if (!this.on) { if (this.gear !== 0 && this.clutch < BITE[0]) { this.events.push('jerk'); return; } this.on = true; this.w = 1000 * RAD; this.events.push('start'); } }
  shift(g) { if (g === this.gear) return true; if (this.clutch < .55 && g !== 0) { this.events.push('grind'); return false; } if (g === -1 && this.v > .6) { this.events.push('grind'); return false; } this.gear = g; this.events.push('gear'); return true; }
  step(dt, surf) { // surf: {mu, rough}
    const n = Math.max(1, Math.ceil(dt / .001)), h = dt / n, k = RATIO[this.gear] * FINAL / WR; let a0 = this.v;
    const mu = surf.mu * 9.81;
    for (let i = 0; i < n; i++) {
      const cap = this.bite ** 1.6 * 230; let Te = 0;
      if (this.on) {
        const rpm = this.w / RAD, wot = 128 * clamp(.55 + rpm / 5000, .55, 1) * clamp((6600 - rpm) / 700, 0, 1), idle = clamp((IDLE - rpm) * .2, 0, 46);
        Te = wot * this.gas + idle - (10 + rpm * .0042) * (1 - this.gas * .6) + 13.5 * clamp(1 - Math.abs(rpm - IDLE) / 400, 0, 1);
        if (rpm < 430) { this.on = false; this.stalls++; this.events.push('stall'); }
      } else Te = -this.w * 3;
      const wg = this.gear ? this.v * k : this.w, slip = this.w - wg, Tc = this.gear ? cap * Math.tanh(slip / 2.5) : 0;
      this.w = Math.max(0, this.w + (Te - Tc) / JE * h); this.slipT = Tc;
      let F = Tc * k - 9.81 * MASS * Math.sin(Math.atan(this.slope)) - .42 * this.v * Math.abs(this.v);
      const hold = this.brake * 9.2 * MASS + (this.handbrake ? 3900 : 0) + (120 + (surf.rough || 0) * 900) + (!this.on && this.gear && this.bite > .5 ? 1500 : 0), lim = Math.min(hold, mu * MASS);
      if (Math.abs(this.v) < .03 && Math.abs(F) < lim) this.v = 0; else { const s = this.v ? Math.sign(this.v) : Math.sign(F); let a = (clamp(F, -mu * MASS, mu * MASS) - s * lim) / MASS; const nv = this.v + a * h; this.v = this.v && Math.sign(nv) !== Math.sign(this.v) && Math.abs(F) < lim ? 0 : nv; }
    }
    this.longA += ((this.v - a0) / dt - this.longA) * Math.min(1, dt * 8);
    const delta = this.steer * .62, want = this.v * Math.tan(delta) / WB, maxA = Math.max(.5, mu * .92 - Math.abs(this.longA) * .3), maxY = maxA / Math.max(1, Math.abs(this.v)); // beyond the grip limit the car runs wide
    const yaw = clamp(want, -maxY, maxY); this.slide = clamp((Math.abs(want) - maxY) / Math.max(.05, maxY), 0, 1); if (this.slide && this.v > 4) this.v -= this.slide * 1.6 * dt; this.latG = yaw * this.v / 9.81;
    this.dir += yaw * dt; this.x += Math.sin(this.dir) * this.v * dt; this.y += Math.cos(this.dir) * this.v * dt; this.odo += Math.abs(this.v) * dt;
    this.pitch += (clamp(-this.longA * .006, -.05, .04) - this.pitch) * Math.min(1, dt * 7); this.roll += (this.latG * .06 - this.roll) * Math.min(1, dt * 6);
    // indicators cancel when the wheel comes back
    if (this.ind) { if (this.steer * this.ind > .12) this.steerAcc = 1; else if (this.steerAcc && Math.abs(this.steer) < .035) { this.ind = 0; this.steerAcc = 0; } } else this.steerAcc = 0;
  }
}
