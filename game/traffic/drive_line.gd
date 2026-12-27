class_name DriveLine
extends RefCounted
## A line someone drives along: map points about 1 m apart, height, and a sensible speed at each.
var x := PackedFloat32Array()
var y := PackedFloat32Array()
var h := PackedFloat32Array()
var v := PackedFloat32Array()
var S := PackedFloat32Array()
var L := 0.0
var n := 0
var gives: Array = []      ## [{s, kind: ring|giveway|oncoming, node}]
var stops: Array = []      ## [{s, id}] traffic lights
var zebras: Array = []     ## [{s, node}]
var winks: Array = []      ## [[from, to, side]]
var leave := 1e9           ## traffic changes to another line here, because this one stops further on. -1 = it leads nowhere, not used
var next: Array = []       ## [that line, metres along it, how far to the right of it we are]
var end_at := Vector3.ZERO  ## where it ends, seen from the learner's route: metres along, to the right, away
var unused := false        ## turns right round in the road: no car drives it
var joins: Array = []     ## metres where another road joins or crosses
var pins: Array = []       ## narrow places on it: [{pin, a, b, own}], a to b along the line, own = the parked car is on our side

static func from_points(P: Array, speeds: Array) -> DriveLine:
	var l := DriveLine.new()
	for i in P.size():
		l.x.append(P[i][0]); l.y.append(P[i][1]); l.h.append(P[i][2] if P[i].size() > 2 else 0.0)
		l.v.append(speeds[i] if i < speeds.size() else 11.0)
	l.finish()
	return l

static func from_floats(f: PackedFloat32Array, at: int, count: int) -> DriveLine:
	var l := DriveLine.new()
	l.x.resize(count); l.y.resize(count); l.h.resize(count); l.v.resize(count)
	for i in count:
		var k := (at + i) * 4
		l.x[i] = f[k]; l.y[i] = f[k + 1]; l.h[i] = f[k + 2]; l.v[i] = f[k + 3]
	l.finish()
	return l

func finish() -> void:
	n = x.size()
	S.resize(n)
	S[0] = 0.0
	for i in range(1, n): S[i] = S[i - 1] + sqrt((x[i] - x[i - 1]) ** 2 + (y[i] - y[i - 1]) ** 2)
	L = S[n - 1]

func idx(s: float) -> int:
	var i := clampi(int(s / maxf(L, 0.01) * (n - 1)), 0, n - 2)
	while i > 0 and S[i] > s: i -= 1
	while i < n - 2 and S[i + 1] < s: i += 1
	return i

func at(s: float) -> Vector3:   ## map x, y, height
	var i := idx(s)
	var t := clampf((s - S[i]) / maxf(S[i + 1] - S[i], 0.001), 0.0, 1.0)
	return Vector3(lerpf(x[i], x[i + 1], t), lerpf(y[i], y[i + 1], t), lerpf(h[i], h[i + 1], t))

func dir(s: float) -> float:
	var a := at(maxf(0.0, s - 1.3))
	var b := at(minf(L, s + 1.3))
	return atan2(b.x - a.x, b.y - a.y)

func speed(s: float) -> float: return v[idx(clampf(s, 0.0, L))]

## Nearest place on the line: Vector3(s, sideways (+ = right of the line), distance). win = points either side of the hint.
func project(px: float, py: float, hint := -1.0, win := 40) -> Vector3:
	var a := 1
	var b := n
	if hint >= 0.0:
		var i := idx(hint)
		a = maxi(1, i - win); b = mini(n, i + win)
	var bd := 1e18
	var out := Vector3(0, 0, 1e9)
	for i in range(a, b):
		var dx := x[i] - x[i - 1]
		var dy := y[i] - y[i - 1]
		var l := dx * dx + dy * dy
		var t := clampf(((px - x[i - 1]) * dx + (py - y[i - 1]) * dy) / l, 0.0, 1.0) if l > 0.0 else 0.0
		var ex := px - x[i - 1] - dx * t
		var ey := py - y[i - 1] - dy * t
		var d := ex * ex + ey * ey
		if d < bd:
			bd = d
			out = Vector3(S[i - 1] + t * (S[i] - S[i - 1]), signf(dy * ex - dx * ey), 0)
	var q := sqrt(bd)
	return Vector3(out.x, out.y * q, q)
