class_name ParkingPlan
extends RefCounted
## Works out a way to park from wherever the car really is, with this car's own turning circle.
## A plan is a list of parts, each driven one way without stopping: {back, segs [Vector2(metres, k)], from, len, end}.
## segs are arcs and straights, metres always positive, k as in ParkingGeo (+ is left, whichever way the car goes).
##
## quick()  bends the part being driven to where the car is now. Cheap, every time the car strays.
## begin(), work(n)  looks for a new plan, n small sums at a time, so that no frame waits for it.
## Sums are counted, not timed, so a test gives the same answer every time.

const MARGIN := 0.28               ## metres kept to cars. Kerbs: KERB less
const KERB := 0.13
const TIGHT := 1.10                ## planned circle against true full lock: something is left for putting it right
const GENTLE := 1.3
const SAMPLE := 0.30
const HL := Feel.HALF_LENGTH
const HW := Feel.HALF_WIDTH
const MID := Feel.WHEELBASE * 0.5
const REACH := 4.42                ## two cars whose middles are further apart than this cannot touch

var cars: Array = []               ## [cx, cy, ux, uy]
var low := -1e9                    ## kerbs: the body stays between these y
var high := 1e9
var wide := 30.0                   ## and within this x
var back := false                  ## which way the last part goes
var margin := MARGIN               ## less when there is no other way out
var goals: Array = []              ## [pose, cost]
var runs: Array = [0.0]            ## metres driven straight before a goal
var library: Array = []            ## [pose, segs from there to the goal, cost, goal pose]
var radii: Array = []              ## widest first
var long_run := 0.0                ## metres: a shorter straight finish than this costs
var again := false                 ## start again: go out to a good place first, however near the end is
var slides: Array = []             ## along a kerb the finish may move on by this much
var leads: Array = [0.0]           ## metres driven straight before the first turn

var found := {}                    ## the best plan so far
var _p := Vector3.ZERO
var _way := 0
var _best := 1e9
var _jobs: Array = []              ## [start pose, parts before it, cost so far, how many of the library]
var _j := 0
var _i := 0
var _stage := 0
var busy := false
var spent := 0                     ## sums used by the last search, for the tests


static func tightest() -> float: return Feel.WHEELBASE / tan(Feel.MAX_ROAD_WHEEL) * TIGHT


## leg: see ParkingGeo.lesson()
func setup(leg: Dictionary, parked: Array, y0: float, y1: float) -> void:
	cars = []
	_from = 0.0
	for q in parked:
		var c := ParkingGeo.at(q, MID, 0.0)
		cars.append([c.x, c.y, cos(q.z), sin(q.z)])
	low = y0; high = y1
	back = leg.back
	goals = leg.goals
	runs = leg.runs
	leads = leg.get("leads", [0.0])
	long_run = leg.get("long", 0.0)
	slides = [2.0, 4.0, 7.0] if leg.kind in ["right", "rejoin"] else []
	radii = leg.get("radii", [tightest()])
	_shelve(leg)


## The goals are counted from this x. Only on a road with nothing parked on it.
var _from := 0.0
func count_from(x: float) -> void:
	if x == _from: return
	var by := Vector3(x - _from, 0, 0)
	_from = x
	goals = goals.map(func(g): return [g[0] + by, g[1]])
	library = library.map(func(c): return [c[0] + by, c[1], c[2], c[3] + by, c[4], c[5]])


# --- One car, one place -------------------------------------------------------------------

## Metres free around the car here. Less than nothing = touching.
func gap(p: Vector3) -> float:
	var co := cos(p.z)
	var si := sin(p.z)
	var cx := p.x + MID * co
	var cy := p.y + MID * si
	var ry := (MID + 0.16) * absf(si) + 0.85 * absf(co)          # kerbs are for the wheels: the nose may pass over one
	var m := minf(cy - ry - low, high - cy - ry) + MARGIN - KERB
	m = minf(m, wide - absf(cx))
	for q in cars:
		var dx: float = q[0] - cx
		var dy: float = q[1] - cy
		var d2 := dx * dx + dy * dy
		if d2 > 30.0: continue
		var ux: float = q[2]
		var uy: float = q[3]
		var c := absf(co * ux + si * uy)
		var s := absf(co * uy - si * ux)
		var a := HL + HL * c + HW * s
		var b := HW + HL * s + HW * c
		var g := maxf(maxf(absf(dx * co + dy * si) - a, absf(dy * co - dx * si) - b), maxf(absf(dx * ux + dy * uy) - a, absf(dy * ux - dx * uy) - b))
		m = minf(m, maxf(g, sqrt(d2) - REACH))
	return m


## The smallest gap along these segments, or -1 when they are no good. A car that starts too close may
## leave, as long as it gets no closer.
func clear(p: Vector3, segs: Array, dir: float) -> float:
	var g0 := gap(p)
	var tight := g0 < margin
	var least := 1e9
	var gone := 0.0
	for s in segs:
		var n := maxi(1, ceili(s.x / SAMPLE))
		for i in range(1, n + 1):
			var g := gap(ParkingGeo.step(p, dir * s.x * i / n, s.y))
			var need := margin
			if tight: need = minf(margin, g0 - 0.06 + 0.12 * maxf(gone + s.x * i / n - 1.0, 0.0))
			if g < need: return -1.0
			least = minf(least, g)
		gone += s.x
		p = ParkingGeo.step(p, dir * s.x, s.y)
	return maxf(least, 0.0)


# --- From one place to another without stopping ---------------------------------------------

## The shortest arc, straight, arc from p to q: [metres, segs], or [] when there is none under `most` metres.
static func drive(p: Vector3, q: Vector3, is_back: bool, r: float, most := 60.0) -> Array:
	var dir := -1.0 if is_back else 1.0
	var turn := PI if is_back else 0.0
	var dx := q.x - p.x
	var dy := q.y - p.y
	var D := sqrt(dx * dx + dy * dy) / r
	if D * r > most: return []
	var th := atan2(dy, dx)
	var a := p.z + turn - th
	var b := q.z + turn - th
	var sa := sin(a); var sb := sin(b); var ca := cos(a); var cb := cos(b)
	var cab := 2.0 * cos(a - b)
	var best := most / r
	var out := []
	for w in 4:
		var t := 0.0; var s := 0.0; var u := 0.0
		var x := 0.0
		match w:
			0:
				x = 2.0 + D * D - cab + 2.0 * D * (sa - sb)
				if x < 0.0: continue
				var m := atan2(cb - ca, D + sa - sb)
				t = m - a; s = sqrt(x); u = b - m
			1:
				x = 2.0 + D * D - cab + 2.0 * D * (sb - sa)
				if x < 0.0: continue
				var m := atan2(ca - cb, D - sa + sb)
				t = a - m; s = sqrt(x); u = m - b
			2:
				x = D * D - 2.0 + cab + 2.0 * D * (sa + sb)
				if x < 0.0: continue
				s = sqrt(x)
				var m := atan2(-ca - cb, D + sa + sb) - atan2(-2.0, s)
				t = m - a; u = m - b
			3:
				x = D * D - 2.0 + cab - 2.0 * D * (sa + sb)
				if x < 0.0: continue
				s = sqrt(x)
				var m := atan2(ca + cb, D - sa - sb) - atan2(2.0, s)
				t = a - m; u = b - m
		t = fposmod(t, TAU); u = fposmod(u, TAU)
		if t > TAU - 0.004: t = 0.0
		if u > TAU - 0.004: u = 0.0
		if t + s + u >= best: continue
		best = t + s + u
		var k := dir / r
		out = [best * r, [Vector2(t * r, k if w == 0 or w == 2 else -k), Vector2(s * r, 0.0), Vector2(u * r, k if w == 0 or w == 3 else -k)]]
	return out


static func tidy(segs: Array) -> Array:
	var out := []
	for s in segs:
		if s.x < 0.005: continue
		if not out.is_empty() and is_equal_approx(out[-1].y, s.y): out[-1].x += s.x
		else: out.append(s)
	return out


static func part(p: Vector3, segs: Array, is_back: bool) -> Dictionary:
	segs = tidy(segs)
	var dir := -1.0 if is_back else 1.0
	var q := p
	var n := 0.0
	for s in segs:
		q = ParkingGeo.step(q, dir * s.x, s.y)
		n += s.x
	return {"back": is_back, "segs": segs, "from": p, "len": n, "end": q}


## Where the car is s metres along a part. Before and after it: straight on.
static func along(a: Dictionary, s: float) -> Vector3:
	var dir := -1.0 if a.back else 1.0
	var p: Vector3 = a.from
	if s < 0.0: return ParkingGeo.step(p, dir * s, 0.0)
	for q in a.segs:
		if s <= q.x: return ParkingGeo.step(p, dir * s, q.y)
		s -= q.x
		p = ParkingGeo.step(p, dir * q.x, q.y)
	return ParkingGeo.step(p, dir * s, 0.0)


static func turning(segs: Array) -> float:
	var a := 0.0
	for s in segs: a += s.x * absf(s.y)
	return a


func _price(segs: Array, g: float) -> float:
	var n := 0.0
	for s in segs: n += s.x
	return n + 0.8 * turning(segs) + 6.0 * maxf(0.0, 0.55 - g)


# --- Places to change direction, worked out once for each lesson --------------------------------

static var _kept := {}

## Drives out of every goal the way a car would leave it. Turned round, each of those is a way in.
func _shelve(leg: Dictionary) -> void:
	var key := str(leg.name)
	if _kept.has(key):
		library = _kept[key]
		return
	library = []
	var out := 1.0 if back else -1.0
	# The tightest circle, and a gentle one with room to be late: that is for starting again.
	for r in [radii[-1], radii[-1] * GENTLE]:
		for g in goals:
			if g[1] > (3.0 if r > radii[-1] and leg.has("beside") else 1.0): continue
			for run in runs:
				var a := ParkingGeo.step(g[0], out * run, 0.0)
				if run > 0.0 and clear(g[0], [Vector2(run, 0.0)], out) < 0.0: continue
				for side in [-1.0, 1.0]:
					for deg in range(20, 100, 8 if not leg.get("both", false) else 5):
						var arc := Vector2(deg_to_rad(deg) * r, side / r)
						if clear(a, [arc], out) < 0.0: break
						var b := ParkingGeo.step(a, out * arc.x, arc.y)
						for on in [0.0, 0.5, 1.0, 1.6, 2.3, 3.2, 4.2]:
							if on > 0.0 and clear(b, [Vector2(on, 0.0)], out) < 0.0: break
							var c := ParkingGeo.step(b, out * on, 0.0)
							var segs := [Vector2(on, 0.0), arc, Vector2(run, 0.0)]
							for share in ([1.0, 0.6, 0.0] if leg.get("both", false) else [0.0]):      # and turned straight again
								var e := c
								var way := segs
								if share > 0.0:
									var arc2 := Vector2(arc.x * share, -arc.y)
									if clear(c, [arc2], out) < 0.0: continue
									e = ParkingGeo.step(c, out * arc2.x, arc2.y)
									way = [arc2] + segs
								var least := clear(e, way, -out)
								if least < 0.0: continue
								var odd: float = absf(deg - 45.0) / 45.0 * 2.0 + 2.0 * maxf(0.0, long_run - run)
								if leg.has("beside"): odd += absf(e.y - float(leg.beside)) * 3.0 + (1.0 - share) * 4.0
								library.append([e, way, _price(way, least) + float(g[1]) + odd, g[0], odd, r > radii[-1]])
								if r == radii[-1] or share == 0.0: continue
								for lead in [2.0, 4.0, 6.0, 8.0]:          # further on, so there is road to get straight on first
									if clear(e, [Vector2(lead, 0.0)], out) < 0.0: break
									library.append([ParkingGeo.step(e, out * lead, 0.0), [Vector2(lead, 0.0)] + way, _price(way, least) + lead + float(g[1]) + odd, g[0], odd, true])
	library.sort_custom(func(x, y): return x[2] < y[2])
	_kept[key] = library


# --- The part being driven, bent to where the car is now -----------------------------------------

## The last part from here. {} when it cannot be done in one go. near: the run it has now, tried first.
func home(p: Vector3, most := 1e9) -> Dictionary:
	var best := most
	var out := {}
	var dir := -1.0 if back else 1.0
	for r in radii:
		for lead in leads:
			var from := ParkingGeo.step(p, dir * lead, 0.0)
			if lead > 0.0 and clear(p, [Vector2(lead, 0.0)], dir) < 0.0: break
			for g in goals:
				if Vector2(g[0].x - from.x, g[0].y - from.y).length() + lead + g[1] >= best: continue
				for run in runs:
					spent += 1
					var d := drive(from, ParkingGeo.step(g[0], -dir * run, 0.0), back, r, minf(best, 45.0))
					if d.is_empty(): continue
					var cost: float = lead + d[0] + run + 0.8 * turning(d[1]) + g[1] + 2.0 * maxf(0.0, long_run - run)
					if cost >= best: continue
					var segs: Array = [Vector2(lead, 0.0)] + d[1] + [Vector2(run, 0.0)]
					var least := clear(p, segs, dir)
					if least < 0.0: continue
					cost += 6.0 * maxf(0.0, 0.55 - least)
					if cost >= best: continue
					best = cost
					out = part(p, segs, back)
					out.cost = cost
		if not out.is_empty(): return out      # the gentlest circle that does it
	return out


## This part, from here to the same end. {} when that needs more than a small bend. gentle: wide curves if they will do,
## so that a small correction starts early and is a small one.
func bend(p: Vector3, a: Dictionary, left: float, gentle := false) -> Dictionary:
	var dir := -1.0 if a.back else 1.0
	for r in ([tightest() * 3.0, tightest() * 1.8] + radii if gentle else radii):
		var d := drive(p, a.end, a.back, r, left + 1.2)
		if d.is_empty() or clear(p, d[1], dir) < 0.0: continue
		return part(p, d[1], a.back)
	return {}


# --- A new plan -----------------------------------------------------------------------------------

## way: -1 the car is rolling back, 1 forward, 0 standing. Going on the same way is a little cheaper.
func begin(p: Vector3, way := 0, p_again := false) -> void:
	again = p_again
	_p = p; _way = way; _best = 1e9; found = {}; spent = 0; busy = true; _stage = 0
	_jobs = [[p, [], 0.0, 100000]]; _j = 0; _i = 0
	var straight := home(p) if not again else {}
	if not straight.is_empty(): _keep([straight], straight.cost + (0.0 if way == 0 or (way < 0) == back else 2.5))


func _keep(parts: Array, cost: float) -> void:
	_best = cost
	found = {"parts": parts, "cost": cost}


## True when the answer is there. found = {} then means there is no way from here.
func work(n: int) -> bool:
	if not busy: return true
	while n > 0:
		if _j >= _jobs.size():
			if not found.is_empty() or _stage >= 2:
				busy = false
				return true
			_stage += 1
			_more()
			n -= 5
			continue
		var job: Array = _jobs[_j]
		var end := mini(library.size(), int(job[3]))
		var p: Vector3 = job[0]
		if _i == 0 and _stage > 0 and not again:                 # straight in from here?
			var h := home(p, _best - float(job[2]) - 2.5)
			n -= 4
			if not h.is_empty() and _join(job[1], h).size() > job[1].size(): _keep(_join(job[1], h), float(job[2]) + h.cost + 2.5)
		while _i < end and n > 0:
			var c: Array = library[_i]
			_i += 1
			if again and (float(c[4]) > 2.0 or not c[5]): continue
			var q: Vector3 = c[0]
			var least := float(job[2]) + float(c[2]) + 2.5
			if least >= _best:
				_i = end
				break
			if least + Vector2(q.x - p.x, q.y - p.y).length() >= _best: continue
			n -= 1
			spent += 1
			var d := drive(p, q, not back, radii[-1], minf(_best - least, 22.0))
			if d.is_empty() or least + d[0] >= _best: continue
			var g := clear(p, d[1], 1.0 if back else -1.0)
			n -= 6
			if g < 0.0: continue
			var cost: float = least + _price(d[1], g) + 2.0 * turning(d[1]) + (0.0 if _way == 0 or (_way < 0) != back or _stage > 0 else 1.5)
			if cost >= _best: continue
			_keep(_join(job[1], part(p, d[1], not back)) + [part(q, c[1], back)], cost)
		if _i >= end:
			_j += 1
			_i = 0
	return false


## Two parts the same way are one part.
static func _join(before: Array, next: Dictionary) -> Array:
	if before.is_empty() or before[-1].back != next.back: return before + [next]
	var a: Dictionary = before[-1]
	return before.slice(0, -1) + [part(a.from, a.segs + next.segs, a.back)]


## No way in with one change of direction: first a short move to make room, then two.
func _more() -> void:
	var r: float = radii[-1]
	var from := _jobs if _stage == 2 else [[_p, [], 0.0, 0]]
	var few := maxi(1, from.size() / 36)
	var out := []
	for i in range(0, from.size(), few):
		var job: Array = from[i]
		for dir in [-1.0, 1.0]:
			for k in [0.0, 1.0 / r, -1.0 / r]:
				for l in [0.7, 1.5, 2.6, 4.0]:
					var s := Vector2(l, k)
					if clear(job[0], [s], dir) < 0.0: break
					var me := part(job[0], [s], dir < 0.0)
					if not job[1].is_empty() and job[1][-1].back == me.back: continue
					out.append([me.end, job[1] + [me], float(job[2]) + l + 2.5, 200])
	out.sort_custom(func(x, y): return x[2] < y[2])
	_jobs = out; _j = 0; _i = 0
