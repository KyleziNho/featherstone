// Smooth shapes from traced points. The points are guides for a fit, never corners of the shape.
//   fair(points, {tol, step, closed})   one smooth curve that stays within tol metres of every guide
// A guide is [x, y] or [x, y, r]. A third number marks a real corner, rounded with radius r (0 = sharp).
export const STEP = .25;
const dist = (a, b) => Math.hypot(b[0] - a[0], b[1] - a[1]);
export const length = P => P.reduce((s, p, i) => i ? s + dist(P[i - 1], p) : 0, 0);
// The point and the direction (unit vector) s metres along a line.
export function at(P, s) { let i = 1; for (; i < P.length - 1; i++) { const l = dist(P[i - 1], P[i]); if (s <= l) break; s -= l; } const a = P[i - 1], b = P[i], l = dist(a, b) || 1e-9, t = Math.max(0, Math.min(1, s / l)); return { p: [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t], t: [(b[0] - a[0]) / l, (b[1] - a[1]) / l] }; }
export function cut(P, s0, s1, step = STEP) { const n = Math.max(1, Math.ceil((s1 - s0) / step - 1e-6)), o = []; for (let i = 0; i <= n; i++) o.push(at(P, s0 + (s1 - s0) * i / n).p); return o; }
export const even = (P, step = STEP) => cut(P, 0, length(P), step);
// Least squares: near the guides, with as little change of bend as possible. Banded Cholesky, both axes at once.
function solve(n, near, lambda) {
  const A = Array.from({ length: n }, () => [0, 0, 0, 0]), B = Array.from({ length: n }, () => [0, 0]), D = [-1, 3, -3, 1];
  for (const [i, w, p] of near) { A[i][0] += w; B[i][0] += w * p[0]; B[i][1] += w * p[1]; }
  for (let i = 0; i + 3 < n; i++) for (let a = 0; a < 4; a++) for (let b = 0; b <= a; b++) A[i + a][a - b] += lambda * D[a] * D[b]; // A[row][k] = entry (row, row - k)
  for (let i = 0; i < n; i++) for (let k = Math.min(3, i); k >= 0; k--) { const j = i - k; let s = A[i][k]; for (let m = 1; m <= 3 - k && m <= j; m++) s -= A[i][k + m] * A[j][m]; A[i][k] = k ? s / A[j][0] : Math.sqrt(Math.max(s, 1e-14)); }
  for (const ax of [0, 1]) { for (let i = 0; i < n; i++) { let s = B[i][ax]; for (let k = 1; k <= 3 && k <= i; k++) s -= A[i][k] * B[i - k][ax]; B[i][ax] = s / A[i][0]; } for (let i = n - 1; i >= 0; i--) { let s = B[i][ax]; for (let k = 1; k <= 3 && i + k < n; k++) s -= A[i + k][k] * B[i + k][ax]; B[i][ax] = s / A[i][0]; } }
  return B;
}
// Guides far apart get weaker ones in between, along a spline that does not overshoot, so a tight nose cannot make the straight next to it bulge.
function between(G) { const o = []; for (let i = 0; i < G.length - 1; i++) { const p1 = G[i], p2 = G[i + 1], L = dist(p1, p2), n = Math.ceil(L / 1.2), r = (a, b) => a.map((v, k) => 2 * v - b[k]), p0 = G[i - 1] || r(p1, p2), p3 = G[i + 2] || r(p2, p1), t1 = Math.sqrt(dist(p0, p1)), t2 = t1 + Math.sqrt(L), t3 = t2 + Math.sqrt(dist(p2, p3)); o.push([p1[0], p1[1], 1]);
  for (let k = 1; k < n; k++) { const t = t1 + (t2 - t1) * k / n, m = (a, b, u, v) => [0, 1].map(j => (a[j] * (v - t) + b[j] * (t - u)) / (v - u)), a1 = m(p0, p1, 0, t1), a2 = m(p1, p2, t1, t2), a3 = m(p2, p3, t2, t3), b1 = m(a1, a2, 0, t2), b2 = m(a2, a3, t1, t3); o.push([...m(b1, b2, t1, t2), 0]); } } o.push([G.at(-1)[0], G.at(-1)[1], 1]); return o; }
function piece(G, tol, step) {
  G = G.filter((p, i) => !i || dist(p, G[i - 1]) > .02); if (G.length < 3) return even(G, step); G = between(G);
  const S = [0]; for (let i = 1; i < G.length; i++) S.push(S[i - 1] + dist(G[i - 1], G[i])); const n = Math.max(12, Math.round(S.at(-1) / step)) + 1, at = S.map(s => Math.round(s / S.at(-1) * (n - 1)));
  const run = l => { const X = solve(n, G.map((p, i) => [at[i], i && i < G.length - 1 ? p[2] ? 1 : .2 : 1e3, p]), l); let e = 0; G.forEach((p, i) => { let d = 9; for (let k = Math.max(1, at[i] - 6); k <= Math.min(n - 1, at[i] + 6); k++) { const a = X[k - 1], b = X[k], L = dist(a, b) ** 2 || 1e-9, t = Math.max(0, Math.min(1, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / L)); d = Math.min(d, Math.hypot(p[0] - a[0] - t * (b[0] - a[0]), p[1] - a[1] - t * (b[1] - a[1]))); } e = Math.max(e, p[2] ? d : d * .5); }); return [X, e]; };
  let lo = -3, hi = 8, best = run(10 ** lo)[0]; for (let k = 0; k < 16; k++) { const m = (lo + hi) / 2, [X, e] = run(10 ** m); if (e <= tol) { lo = m; best = X; } else hi = m; } return best;
}
// Round one corner between two finished pieces.
function fillet(A, B, r) {
  if (!r) return [A, B]; const a = at(A, length(A)).t, b = at(B, 0).t, th = Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1]))); if (th < .05) return [A, B];
  const t = Math.min(r * Math.tan(Math.min(th, 2.9) / 2), length(A) * .48, length(B) * .48), LA = length(A), p = at(A, LA - t), q = at(B, t), den = p.t[0] * q.t[1] - p.t[1] * q.t[0], u = Math.abs(den) < 1e-3 ? t : ((q.p[0] - p.p[0]) * q.t[1] - (q.p[1] - p.p[1]) * q.t[0]) / den, c = u > 0 && u < t * 3 ? [p.p[0] + p.t[0] * u, p.p[1] + p.t[1] * u] : A.at(-1), w = Math.cos(th / 2), n = Math.max(4, Math.ceil(th / .12)), arc = []; // a true arc, as a weighted curve
  for (let i = 1; i < n; i++) { const s = i / n, k0 = (1 - s) ** 2, k1 = 2 * s * (1 - s) * w, k2 = s * s, d = k0 + k1 + k2; arc.push([0, 1].map(j => (k0 * p.p[j] + k1 * c[j] + k2 * q.p[j]) / d)); }
  return [[...cut(A, 0, LA - t), ...arc], cut(B, t, length(B))];
}
export function fair(G, { tol = .12, step = STEP, closed = false } = {}) {
  if (G.length < 3 && !closed) return even(G, step);
  if (closed) { const k = G.findIndex(p => p[2] !== undefined); if (k < 0) { const m = Math.min(G.length, 6), W = [...G.slice(-m), ...G, ...G.slice(0, m + 1)], X = piece(W, tol, step), near = p => X.reduce((b, q, i) => dist(q, p) < b[0] ? [dist(q, p), i] : b, [1e9, 0])[1]; // go round with an overlap, then keep one turn
      const h = X.length >> 1, i = near(G[0]) < h ? near(G[0]) : 0; let j = X.length - 1, bd = 1e9; for (let q = X.length - 1; q > h; q--) { const d = dist(X[q], X[i]); if (d < bd) { bd = d; j = q; } } const R = X.slice(i, j + 1), e = [R[0][0] - R.at(-1)[0], R[0][1] - R.at(-1)[1]]; return R.map((p, q) => { const t = Math.max(0, (q - R.length + 13) / 12); return [p[0] + e[0] * t, p[1] + e[1] * t]; }).slice(0, -1); }
    G = [...G.slice(k), ...G.slice(0, k + 1)]; }
  const cs = G.map((p, i) => p[2] !== undefined && i && i < G.length - 1 ? i : -1).filter(i => i > 0), cuts = [0, ...cs, G.length - 1], L = []; for (let i = 1; i < cuts.length; i++) L.push(piece(G.slice(cuts[i - 1], cuts[i] + 1), tol, step));
  for (let i = 1; i < L.length; i++) [L[i - 1], L[i]] = fillet(L[i - 1], L[i], G[cuts[i]][2]); if (closed && L.length > 1) { const [a, b] = fillet(L.at(-1), L[0], G[0][2]); L[L.length - 1] = a; L[0] = b; }
  const o = []; for (const l of L) for (const p of l) if (!o.length || dist(o.at(-1), p) > .004) o.push(p); if (closed && dist(o[0], o.at(-1)) < .02) o.pop(); return o;
}
// Best circle through points: [x, y, r] and the worst miss.
export function circle(P) { let sx = 0, sy = 0, sxx = 0, syy = 0, sxy = 0, sz = 0, sxz = 0, syz = 0, n = P.length; const mx = P.reduce((s, p) => s + p[0], 0) / n, my = P.reduce((s, p) => s + p[1], 0) / n; for (const p of P) { const x = p[0] - mx, y = p[1] - my, z = x * x + y * y; sx += x; sy += y; sxx += x * x; syy += y * y; sxy += x * y; sz += z; sxz += x * z; syz += y * z; } const D = sxx * syy - sxy * sxy, a = (sxz * syy - syz * sxy) / D / 2, b = (syz * sxx - sxz * sxy) / D / 2, r = Math.sqrt(sz / n + a * a + b * b); return { c: [a + mx, b + my], r, off: Math.max(...P.map(p => Math.abs(Math.hypot(p[0] - mx - a, p[1] - my - b) - r))) }; }
