/* Parking lessons: car geometry and paths. Metres, x east, y north, heading in radians anticlockwise from east.
   Position is the middle of the rear axle. Steering k = 1/turn radius, + is left. Works in the page and in node. */
(function (root) {
  const CAR = { rear: .75, base: 2.5, front: .85, half: .885, R: 4.2 }, D = Math.PI / 180, K = 1 / CAR.R;
  const step = (p, ds, k) => { if (!k) return { x: p.x + ds * Math.cos(p.h), y: p.y + ds * Math.sin(p.h), h: p.h }; const h = p.h + ds * k; return { x: p.x + (Math.sin(h) - Math.sin(p.h)) / k, y: p.y - (Math.cos(h) - Math.cos(p.h)) / k, h }; };
  const at = (p, f, l) => [p.x + f * Math.cos(p.h) - l * Math.sin(p.h), p.y + f * Math.sin(p.h) + l * Math.cos(p.h)];
  const corners = p => [[-CAR.rear, CAR.half], [CAR.base + CAR.front, CAR.half], [CAR.base + CAR.front, -CAR.half], [-CAR.rear, -CAR.half]].map(c => at(p, ...c));
  const parked = (cx, cy, h) => ({ x: cx - (4.1 / 2 - CAR.rear) * Math.cos(h), y: cy - (4.1 / 2 - CAR.rear) * Math.sin(h), h });
  const segD = (p, a, b) => { const dx = b[0] - a[0], dy = b[1] - a[1], t = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy))); return Math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dy * t); };
  const inside = (p, q) => { let s = 0; for (let i = 0; i < 4; i++) { const a = q[i], b = q[(i + 1) % 4]; s += Math.sign((b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])); } return Math.abs(s) === 4; };
  const gap = (A, B) => { if (A.some(p => inside(p, B)) || B.some(p => inside(p, A))) return 0; let m = 1e9; for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) m = Math.min(m, segD(A[i], B[j], B[(j + 1) % 4]), segD(B[i], A[j], A[(j + 1) % 4])); return m; };
  const run = (p, segs) => { const out = [p]; for (const s of segs) out.push(p = step(p, s.d, s.k)); return out; };
  const clear = (start, segs, cars) => { let m = 1e9, p = start; for (const s of segs) { const n = Math.max(1, Math.ceil(Math.abs(s.d) / .05)); for (let i = 0; i <= n; i++) { const c = corners(step(p, s.d * i / n, s.k)); for (const q of cars) m = Math.min(m, gap(c, corners(q))); } p = step(p, s.d, s.k); } return m; };
  const S = (d, k = 0) => ({ d, k }), Q = 45 * D * CAR.R, shift = (start, segs, x) => ({ ...start, x: start.x + x - run(start, segs).at(-1).x });
  const L = {};
  { // Reverse into a bay on the left, 45 degree method. Bay: x -1.25..1.25, y -5..0
    const cars = [parked(-2.5, -2.6, 90 * D), parked(2.5, -2.6, 90 * D), parked(5, -2.6, -90 * D)]; let best;
    for (let b = .3; b < 2.6; b += .1) { const start = { x: 0, y: 1.95, h: Math.PI }, y1 = start.y + CAR.R * (1 - Math.cos(45 * D)) - (b + CAR.R) * Math.SQRT1_2, segs = [S(2), S(Q, -K), S(-b), S(-Q, K), S(-(y1 + 3.95))], st = shift(start, segs, 0), g = clear(st, segs, cars); if (y1 > -3 && g >= .5) best = { start: st, segs, gap: g, cars }; }
    L['reverse-bay'] = best;
  }
  { // Parallel park on the left behind a parked car centred on x = 0. Kerb is y = 0
    const cars = [parked(0, 1.13, Math.PI)], y0 = 1.13 + 2 * CAR.half + 1, y1 = .25 + CAR.half, b = (y0 - y1 - 2 * CAR.R * (1 - Math.cos(45 * D))) / Math.SQRT1_2;
    // Start turning when the two cars are level. That fixes how much room is left in front at the end.
    const start = { x: 4.3, y: y0, h: Math.PI }, segs = [S(3), S(-Q, K), S(-b), S(-Q, -K)], best = { start, segs, cars, gap: clear(start, segs, cars), room: run(start, segs).at(-1).x - 3.35 - 2.05 };
    L.parallel = best;
  }
  { // Drive forward into a bay on the left, bays either side empty
    const cars = [parked(-5, -2.6, 90 * D), parked(5, -2.6, 90 * D)], start = { x: 0, y: 4.5, h: Math.PI }, segs = [S(2.5), S(2 * Q, K), S(start.y - CAR.R + 1.4)], st = shift(start, segs, 0);
    L['forward-bay'] = { start: st, segs, cars, gap: clear(st, segs, cars) };
  }
  { // Pull up on the right, then reverse two car lengths. Road is 7.3 m wide, right kerb is y = 7.3
    const R = 14, a = 24 * D, y0 = 1.5, y1 = 7.3 - .3 - CAR.half, b = (y1 - y0 - 2 * R * (1 - Math.cos(a))) / Math.sin(a), start = { x: 0, y: y0, h: Math.PI }, segs = [S(2), S(a * R, -1 / R), S(b), S(a * R, 1 / R), S(1.5), S(-8.4)];
    L['pull-up-right'] = { start: shift(start, segs, 0), segs, cars: [], gap: 99 };
  }
  root.PG = { CAR, D, K, step, at, corners, gap, run, clear, lessons: L };
})(typeof window === 'undefined' ? globalThis : window);
