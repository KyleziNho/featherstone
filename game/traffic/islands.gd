extends RefCounted
## The big roundabouts, from game/data/lanes.json: one line for every lane and way out, from 230 m before to well past the exit.
## Lanes and paths are what was read off the real markings; how many cars use each is an estimate from the kind of road.
## Runs on the loading thread: no global_*, no get_tree(), no player.

const BEFORE := 240.0
const AFTER := 640.0
const SIDE_G := 2.0           ## m/s2 sideways on the ring: 15 to 18 mph, as people really drive it

var id := ""
var c := Vector2.ZERO         ## map x, y of the middle
var r := 30.0                 ## to the outside kerb
var streams: Array = []       ## [{line, from, to, lane, rate: cars a minute, ring: metres along it to the give-way line, out: to the exit}]
var arms := {}                ## arm -> {rate, lanes: [n]}
var _seg := {}                ## road pieces by 16 m square, to know where the tarmac is


static func read(world: Node, lines: Array) -> Array:
	var path := "res://data/lanes.json"
	for q in OS.get_cmdline_user_args(): if q.begins_with("--lanes="): path = q.substr(8)      # tests
	if not FileAccess.file_exists(path): return []
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Array = []
	if not all is Dictionary: return out
	for k in all:
		if not all[k] is Dictionary: continue
		var got: RefCounted = load("res://traffic/islands.gd").new()
		if got.build(world, lines, str(k), all[k]): out.append(got)
	return out


func build(world: Node, lines: Array, name: String, d: Dictionary) -> bool:
	id = name
	var at: Array = world.data.center
	var kx := 111320.0 * cos(deg_to_rad(at[0]))
	var raw: Array = []
	for from in d:
		if not d[from] is Dictionary or not d[from].has("paths"): continue
		for to in d[from].paths:
			if d[from].paths[to].get("certain", "") == "guess" and from == to: continue      # right round where no lane is painted for it
			for p: Dictionary in [d[from].paths[to]] + d[from].paths[to].get("also", []):
				var P := PackedVector2Array()
				for q in p.get("points", []): P.append(Vector2((q[1] - at[1]) * kx, (q[0] - at[0]) * 111132.0))
				if P.size() > 3: raw.append([from, to, int(p.get("lane", 1)), P, _arrow(d[from], int(p.get("lane", 1)))])
	if raw.is_empty(): return false
	# Which roundabout of this map it is: the one these paths go round. None: it is not in this map.
	var most := 0
	for q in world.data.get("rings", []):
		var n := 0
		for w in raw: for p in w[3]: if p.distance_to(Vector2(q.c[0], q.c[1])) < q.R + q.half: n += 1
		if n > most: most = n; c = Vector2(q.c[0], q.c[1]); r = q.R + q.half
	if most < 8: return false
	_roads(world.data.roads)
	for w in raw: _stream(world, lines, w)
	_share_lanes()
	for s in streams:
		var a: Dictionary = arms.get_or_add(s.from, {"rate": 0.0, "lanes": []})
		if not a.lanes.has(s.lane): a.lanes.append(s.lane)
	_rates(world.data)
	return not streams.is_empty()


## The arrows painted on this lane, if they could be read.
static func _arrow(d: Dictionary, n: int) -> Array:
	for l in d.get("lanes", []): if int(l.n) == n and l.get("certain", "") == "seen": return l.get("arrow", [])
	return []


func _roads(roads: Array) -> void:
	for q in roads:
		for i in range(1, q.pts.size()):
			var a := Vector2(q.pts[i - 1][0], q.pts[i - 1][1])
			var b := Vector2(q.pts[i][0], q.pts[i][1])
			if minf(a.distance_to(c), b.distance_to(c)) > AFTER + 60.0: continue
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(float(q.half) + 1.0)
			for x in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
				for y in range(floori(box.position.y / 16.0), floori(box.end.y / 16.0) + 1): _seg.get_or_add(Vector2i(x, y), []).append([a, b, float(q.half), float(q.pts[i][2]), float(q.limit) * 0.42])


## Along the road from here, this way, as far as asked or until it ends: [x, y, height, direction, speed] every metre.
func _along(p: Vector3, d: float, far: float) -> Array:
	var out: Array = []
	var at := Vector2(p.x, p.y)
	var h := p.z
	var side := 1e9                              # how far right of the middle of the road we are: that stays
	while out.size() < int(far):
		var best := 9.0
		var got: Array = []
		for q in _seg.get(Vector2i(floori(at.x / 16.0), floori(at.y / 16.0)), []):
			var way: Vector2 = (q[1] - q[0]).normalized()
			if absf(q[3] - h) > 2.5 or way == Vector2.ZERO: continue
			var turn := absf(sin(atan2(way.x, way.y) - d))
			var gap_to: float = Geometry2D.get_closest_point_to_segment(at, q[0], q[1]).distance_to(at) + turn * 8.0
			if turn < 0.35 and gap_to < best: best = gap_to; got = q
		if got.is_empty(): break
		var w: Vector2 = (got[1] - got[0]).normalized()
		if w.dot(Vector2(sin(d), cos(d))) < 0.0: w = -w
		var mid := Geometry2D.get_closest_point_to_segment_uncapped(at, got[0], got[1])
		var right := Vector2(w.y, -w.x)
		var here := (at - mid).dot(right)
		if side > 1e8: side = here
		d += clampf(angle_difference(d, atan2(w.x, w.y)), -0.05, 0.05)
		at += Vector2(sin(d), cos(d)) + right * clampf(side - here, -0.06, 0.06)
		h = lerpf(h, got[3], 0.1)
		out.append([at.x, at.y, h, d, got[4]])
	return out


## Metres from the nearest edge of tarmac, below 0 = on it.
func over(p: Vector2, h: float) -> float:
	var best := 9.0
	for q in _seg.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), []):
		if absf(q[3] - h) < 3.0: best = minf(best, Geometry2D.get_closest_point_to_segment(p, q[0], q[1]).distance_to(p) - q[2])
	return best


func _stream(world: Node, lines: Array, w: Array) -> void:
	var P := _smooth(w[3])
	# Join it to the roads before and after, which the map already has lines for.
	var up := _base(lines, P[0], (P[2] - P[0]).normalized(), true)
	var on := _base(lines, P[P.size() - 1], (P[P.size() - 1] - P[P.size() - 3]).normalized(), false)
	if up.is_empty() or on.is_empty(): return
	var pts: Array = []           # [x, y, height, speed, wanted metres to the right]
	var ub: DriveLine = up[0]
	var ob: DriveLine = on[0]
	var from := maxf(1.0, up[1].x - BEFORE + minf(100.0, P[0].distance_to(c) - r))
	var s := from
	var short: float = BEFORE - (up[1].x + P[0].distance_to(c) - r)
	if short > 15.0:                                              # the map's line starts late: follow the road itself
		var p := ub.at(from)
		var more := _along(p, ub.dir(from) + PI, short)
		more.reverse()
		for q in more: pts.append([q[0], q[1], q[2], q[4], up[1].y, q[3] + PI])
	while s < up[1].x - 1.0:
		var p := ub.at(s)
		pts.append([p.x, p.y, p.z, ub.speed(s), up[1].y, ub.dir(s)])
		s += 1.0
	var a := pts.size()
	var h0 := ub.at(up[1].x).z
	var h1 := ob.at(on[1].x).z
	for i in P.size():
		var k := float(i) / (P.size() - 1)
		pts.append([P[i].x, P[i].y, _height(lines, P[i], lerpf(h0, h1, k)), 99.0, 0.0, 0.0])
	var b := pts.size()
	s = on[1].x + 1.0
	var to := minf(ob.L, on[1].x + AFTER)
	while s < to:
		var p := ob.at(s)
		pts.append([p.x, p.y, p.z, ob.speed(s), on[1].y, ob.dir(s)])
		s += 1.0
	if to - on[1].x < AFTER - 15.0 and to > ob.L - 3.0:
		for q in _along(ob.at(ob.L), ob.dir(ob.L), AFTER - (to - on[1].x)): pts.append([q[0], q[1], q[2], q[4], on[1].y, q[3]])
	for i in range(a, b):
		var q: Array = pts[mini(i + 1, b - 1)]
		var o: Array = pts[maxi(i - 1, a)]
		pts[i][5] = atan2(q[0] - o[0], q[1] - o[1])
	# As far to the side as there is road for it. The path itself is never moved: that was traced.
	var less := PackedFloat32Array()                    # how much nearer to the line we took it from than wanted
	for i in pts.size():
		var q: Array = pts[i]
		var z: float = q[4]
		while absf(z) > 0.2 and over(Vector2(q[0] + cos(q[5]) * z, q[1] - sin(q[5]) * z), q[2]) > -1.6: z -= signf(z) * 0.3
		if i > pts.size() - 150: z *= clampf((pts.size() - 60 - i) / 90.0, 0.0, 1.0)         # back into the left lane before this line ends
		less.append(q[4] - z)
	for i in range(1, less.size()): if absf(less[i]) < absf(less[i - 1]) - 0.07: less[i] = signf(less[i - 1]) * (absf(less[i - 1]) - 0.07)
	for i in range(less.size() - 2, -1, -1): if absf(less[i]) < absf(less[i + 1]) - 0.07: less[i] = signf(less[i + 1]) * (absf(less[i + 1]) - 0.07)
	for i in less.size(): less[i] = clampf(less[i], -0.07 * maxi(0, maxi(a - i, i - b)), 0.07 * maxi(0, maxi(a - i, i - b)))
	var l := DriveLine.new()
	for i in pts.size():
		var q: Array = pts[i]
		var x: float = q[0] + cos(q[5]) * (q[4] - less[i])
		var y: float = q[1] - sin(q[5]) * (q[4] - less[i])
		if l.x.size() and Vector2(l.x[-1] - x, l.y[-1] - y).length() < 0.25: continue
		l.x.append(x); l.y.append(y); l.h.append(q[2]); l.v.append(q[3])
	l.finish()
	_heights(l)
	_speeds(l, minf(ub.speed(up[1].x - 5.0), 17.9), ob.speed(on[1].x + 5.0))
	# Lights, zebras and narrow places of the roads it joins.
	for q in ub.stops: if q.s > from + 3.0 and q.s < up[1].x: l.stops.append(_moved(l, q, ub))
	for q in ub.zebras: if q.s > from + 3.0 and q.s < up[1].x: l.zebras.append(_moved(l, q, ub))
	for q in ub.gives: if q.s > from + 3.0 and q.s < up[1].x - 5.0 and ub.at(q.s).distance_to(Vector3(c.x, c.y, ub.at(q.s).z)) > r + 40.0: l.gives.append(_moved(l, q, ub))
	for q in ob.stops: if q.s > on[1].x and q.s < to: l.stops.append(_moved(l, q, ob))
	for q in ob.zebras: if q.s > on[1].x and q.s < to: l.zebras.append(_moved(l, q, ob))
	for q in ob.gives: if q.s > on[1].x + 5.0 and q.s < to - 5.0: l.gives.append(_moved(l, q, ob))
	if world.data.get("lines", []).is_empty(): world.traffic._lights_on(l, world.data)
	var enter := _give(l, lines)
	var out := enter + 10.0
	while out < l.L - 5.0 and Vector2(l.at(out).x, l.at(out).y).distance_to(c) < r + 1.0: out += 0.5
	l.gives.append({"s": enter, "kind": "ring", "node": enter})
	l.gives.sort_custom(func(x, y): return x.s < y.s)
	l.leave = l.L
	streams.append({"line": l, "from": w[0], "to": w[1], "lane": w[2], "arrow": w[4], "rate": 0.0, "ring": enter, "out": out})


## Before the way in opens to three lanes the road has two. There the middle lane's cars come along in the nearest of the others.
func _share_lanes() -> void:
	for q in streams:
		var l: DriveLine = q.line
		var with: Dictionary = {}
		var near := 3.0
		for o in streams:
			if o.from != q.from or absi(o.lane - q.lane) != 1 or not streams.any(func(z): return z.from == q.from and z.lane == q.lane * 2 - o.lane): continue
			var p := l.at(q.ring - 100.0)
			var z: Vector3 = o.line.project(p.x, p.y)
			if z.z > 0.3 and z.z < near: near = z.z; with = o
		if with.is_empty(): continue
		var s: float = q.ring - 8.0                       # from here back they are too close to be two lanes
		while s > 0.0 and with.line.project(l.at(s).x, l.at(s).y, s, 30).z > 2.9: s -= 1.0
		var other: DriveLine = streams.filter(func(z): return z.from == q.from and z.lane == q.lane * 2 - with.lane)[0].line
		var m := l.idx(maxf(s, q.ring - 24.0)) + 1
		var to := PackedVector3Array()
		var k := PackedFloat32Array()
		for i in m + 1:
			var z: Vector3 = with.line.project(l.x[i], l.y[i], l.S[i], 30)
			var p: Vector3 = with.line.at(z.x)
			var from := Vector2(l.x[i], l.y[i])
			to.append(p)
			k.append(smoothstep(0.0, 40.0, s - l.S[i]))
			while k[i] < 1.0:                              # and never too close to the third lane
				var here := from.lerp(Vector2(p.x, p.y), k[i])
				if other.project(here.x, here.y, l.S[i], 30).z > 3.0: break
				k[i] = minf(1.0, k[i] + 0.05)
		for i in range(1, m + 1): k[i] = maxf(k[i], k[i - 1] - 0.045)
		k[m] = minf(k[m], 0.1)
		for i in range(m - 1, -1, -1): k[i] = minf(k[i], k[i + 1] + 0.06)
		var was := [l.x, l.y, l.h, l.v]
		for e in 4: l.set(["x", "y", "h", "v"][e], PackedFloat32Array())
		for i in was[0].size():
			var at := Vector2(was[0][i], was[1][i])
			if i <= m: at = at.lerp(Vector2(to[i].x, to[i].y), k[i])
			if l.x.size() and Vector2(l.x[-1], l.y[-1]).distance_to(at) < 0.5: continue
			l.x.append(at.x); l.y.append(at.y); l.h.append(was[2][i]); l.v.append(was[3][i])
		var L0 := l.L
		l.finish()
		var less := l.L - L0                               # everything that lies on it moves along
		q.ring += less; q.out += less
		for e in l.gives + l.stops + l.zebras: e.s += less


static func _moved(l: DriveLine, q: Dictionary, was: DriveLine) -> Dictionary:
	var p := was.at(q.s)
	var e: Dictionary = q.duplicate()
	e.s = l.project(p.x, p.y).x
	return e


## The line in the map that runs through this place, this way, with the most road before (or after) it.
func _base(lines: Array, p: Vector2, way: Vector2, before: bool) -> Array:
	var best: Array = []
	var score := 1e9
	var d := atan2(way.x, way.y)
	for l: DriveLine in lines:
		if l.unused: continue
		var i := 0
		while i < l.n:
			var far := maxf(absf(l.x[i] - p.x), absf(l.y[i] - p.y))
			if far > 12.0: i += maxi(1, int(far * 0.7) - 6); continue
			var z := l.project(p.x, p.y, l.S[i], 24)
			if z.z < 8.0 and absf(angle_difference(l.dir(z.x), d)) < 0.5:
				var road := minf(BEFORE, z.x) if before else minf(AFTER, l.L - z.x)
				# A line that comes off the roundabout itself just before is no use.
				if before:
					var u := z.x
					while u > z.x - road and Vector2(l.at(u).x, l.at(u).y).distance_to(c) > r + 3.0: u -= 6.0
					road = z.x - u
				var k := z.z * 2.0 - road
				if road > 40.0 and k < score: score = k; best = [l, z]
			i += 30
	return best


## Round the corners between traced points, about a metre apart.
static func _smooth(P: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in P.size() - 1:
		var n := maxi(1, roundi(P[i].distance_to(P[i + 1])))
		var a := P[i - 1] if i > 0 else P[i] * 2.0 - P[i + 1]
		var b := P[i + 2] if i + 2 < P.size() else P[i + 1] * 2.0 - P[i]
		for k in n: out.append(P[i].cubic_interpolate(P[i + 1], a, b, float(k) / n))
	out.append(P[P.size() - 1])
	return out


func _height(lines: Array, p: Vector2, about: float) -> float:
	var best := 9.0
	var h := about
	for q in _seg.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), []):
		if absf(q[3] - about) > 4.0: continue
		var d := Geometry2D.get_closest_point_to_segment(p, q[0], q[1]).distance_to(p)
		if d < best: best = d; h = q[3]
	return h


## Even out the steps between road pieces.
static func _heights(l: DriveLine) -> void:
	for again in 3:
		var was := l.h.duplicate()
		for i in l.n:
			var sum := 0.0
			var a := maxi(0, i - 4)
			var b := mini(l.n - 1, i + 4)
			for k in range(a, b + 1): sum += was[k]
			l.h[i] = sum / (b - a + 1)


## As fast as the bend allows, slowing in good time and speeding up gently.
func _speeds(l: DriveLine, before: float, after: float) -> void:
	for i in l.n:
		var s := l.S[i]
		var turn := absf(angle_difference(l.dir(s - 4.0), l.dir(s + 4.0))) / 8.0
		var bend := sqrt(SIDE_G / maxf(turn, 0.002))
		if l.v[i] > 90.0: l.v[i] = 9.0 if Vector2(l.x[i], l.y[i]).distance_to(c) < r + 2.0 else maxf(before, after)      # 20 mph at most on the ring
		l.v[i] = clampf(minf(l.v[i], bend), 3.5, 30.0)
	for i in range(l.n - 2, -1, -1): l.v[i] = minf(l.v[i], sqrt(l.v[i + 1] ** 2 + 2.0 * 1.4 * (l.S[i + 1] - l.S[i])))
	for i in range(1, l.n): l.v[i] = minf(l.v[i], sqrt(l.v[i - 1] ** 2 + 2.0 * 1.6 * (l.S[i] - l.S[i - 1])))


## The give-way line: where the map has it on this road, else the edge of the ring.
func _give(l: DriveLine, lines: Array) -> float:
	var s := 0.0
	while s < l.L and Vector2(l.at(s).x, l.at(s).y).distance_to(c) > r + 0.3: s += 0.5
	for o: DriveLine in lines:
		for g in o.gives:
			if g.kind != "ring": continue
			var p := o.at(g.s)
			if Vector2(p.x, p.y).distance_to(c) > r + 14.0: continue
			var z := l.project(p.x, p.y, s, 20)
			if z.z < 6.0 and absf(z.x - s) < 14.0 and absf(angle_difference(l.dir(z.x), o.dir(g.s))) < 0.5: return z.x
	return s


const BIG := {"a449": 17.0, "a460": 17.0, "m54": 17.0}      ## cars a minute that come in on a big road; others 11. An estimate
const SMALL := 11.0

func _rates(data: Dictionary) -> void:
	var size := func(arm: String) -> float:
		for k in BIG: if arm.contains(k): return BIG[k]
		return SMALL
	for a in arms:
		var ways := {}                                            # where they go: mostly to the big roads
		var mine := streams.filter(func(q): return q.from == a)
		for q in mine: ways[q.to] = 0.4 if q.to == a else size.call(q.to) * (1.5 if size.call(q.to) > SMALL and size.call(a) > SMALL else 0.7)
		var sum := 0.0
		for k in ways: sum += ways[k]
		arms[a].rate = size.call(a)
		for q in mine: q.rate = arms[a].rate * ways[q.to] / sum / mine.filter(func(z): return z.to == q.to).size()
	for q in streams: _winks(q)
	_who_meets()


## Which ways run side by side all along and never come together: those cars need not look out for each other.
func _who_meets() -> void:
	for q in streams:
		q.passes = {}                                              # whose way in it goes past: those have to wait for it
		for z in streams:
			if z.from == q.from or q.passes.has(z.from): continue
			var p: Vector3 = z.line.at(z.ring + 4.0)
			var y: Vector3 = q.line.project(p.x, p.y, (q.ring + q.out) * 0.5, 70)
			if y.z < 13.0 and y.x > q.ring + 6.0 and y.x < q.out - 4.0: q.passes[z.from] = true
		var o: DriveLine = q.line
		var near := {}
		for i in o.n: near.get_or_add(Vector2i(floori(o.x[i] / 4.0), floori(o.y[i] / 4.0)), PackedInt32Array()).append(i)
		q.clear_of = {}
		for z in streams:
			if z == q: continue
			var l: DriveLine = z.line
			var least := 9.0
			for i in range(0, l.n, 2):
				var k := Vector2i(floori(l.x[i] / 4.0), floori(l.y[i] / 4.0))
				for a in range(-1, 2): for b in range(-1, 2): for j in near.get(k + Vector2i(a, b), []): least = minf(least, Vector2(o.x[j] - l.x[i], o.y[j] - l.y[i]).length())
			if least > 3.2: q.clear_of[l] = true


## Indicators: right on the way in when the exit is past halfway, left after the exit before ours. First exit: left all the way.
func _winks(q: Dictionary) -> void:
	var l: DriveLine = q.line
	var bearing := func(s: float) -> float: var p := l.at(s); return atan2(p.x - c.x, p.y - c.y)
	var b0: float = bearing.call(q.ring)
	var round_to := func(a: float) -> float: return fposmod(a - b0, TAU)
	var mine: float = round_to.call(bearing.call(q.out))
	var last := 0.0                                                # the exit before ours, round the ring from where we came in
	var last_at := -1.0
	for o in streams:
		if o.to == q.to: continue
		var p: Vector3 = o.line.at(o.out)
		var a: float = round_to.call(atan2(p.x - c.x, p.y - c.y))
		if a < mine - 0.2 and a > last: last = a
	# Straight on means straight on: in at the bottom, out at the top, whatever number the exit has.
	var p0 := l.at(maxf(0.0, q.ring - 25.0))
	var p1 := l.at(minf(l.L, q.out + 25.0))
	var turn := angle_difference(atan2(c.x - p0.x, c.y - p0.y), atan2(p1.x - c.x, p1.y - c.y))      # right is more than 0
	# What is painted on the road goes first: a lane marked "ahead" gets no signal on the way in.
	var arrow: Array = q.arrow
	var right: bool = mine > PI * 1.45 or ("right" in arrow if arrow else turn > 0.6)
	var left: bool = not right and ("left" in arrow if arrow else turn < -0.6)
	if right: l.winks.append([q.ring - 45.0, q.ring + 6.0, 1])
	if last == 0.0:
		l.winks.append([q.ring - 45.0 if left else q.ring + 3.0, q.out + 4.0, -1])
	else:
		var s: float = q.ring
		while s < q.out and round_to.call(bearing.call(s)) < last or s < q.ring + 3.0: s += 0.5
		if not l.winks.is_empty(): l.winks[0][1] = s
		l.winks.append([minf(s, q.out - 12.0), q.out + 4.0, -1])
	q.signal_s = l.winks[-1][0]
