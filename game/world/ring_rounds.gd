class_name RingRounds
extends RefCounted
## One roundabout as a set of short drives: every way in with every way out, each a route of its own for the learner,
## the traffic, the examiner and the guide. Which lane is right comes from data/lanes.json and from nowhere else.
## Not read there, or only a guess: nobody is told a lane and nobody is marked for one.

const FROM := 200.0              ## metres before the give-way line where a go starts. Further back where words come earlier
const READ := 60.0               ## and this far before those words
const WIDE := 3.66               ## a lane
const PLACES := {"vine-island": "Vine Island"}      ## what can be practised. A scene of that name in data, then a line here
## The two that went wrong in the last lesson come first, in this order. The rest follows.
const FIRST := {"vine-island": ["n-a449>w-wobaston", "s-a449>n-a449"]}
static var file := "res://data/lanes.json"          ## tests read their own


static func ids() -> Array: return PLACES.keys().filter(func(id): return FileAccess.file_exists("res://data/%s.json" % id))


static func _lanes(rb: String) -> Dictionary:
	if not FileAccess.file_exists(file): return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return d.get(rb, {}) if d is Dictionary else {}


## [{id, from, to, lane, sure, path, route, start}], lane 0 = not known
static func build(data: Dictionary, rb: String) -> Array:
	var known := _lanes(rb)
	var out: Array = []
	for p in data.paths:
		if p.from != p.to: out.append(_round(data, p, known.get(p.from, {}), rb))
	for r in out: r.start = _start(out, r)
	var first: Array = FIRST.get(rb, [])
	var rest := out.filter(func(r): return r.id not in first)
	out = first.map(func(id): return out.filter(func(r): return r.id == id)).reduce(func(a, b): return a + b, []) + rest
	return out


static func _round(data: Dictionary, p: Dictionary, arm: Dictionary, rb: String) -> Dictionary:
	var way: Dictionary = arm.get("paths", {}).get(p.to, {})
	var lanes: Array = arm.get("lanes", [])
	var lane := int(way.get("lane", 0))
	var mine := _lane(lanes, lane)
	var sure: bool = mine.get("certain", "") == "seen" and p.to in mine.get("to", [])
	var old := DriveLine.from_points(p.P, p.v)
	var P: Array = _along(old, way.get("points", []), data.center)
	var speeds := func(pts: Array) -> Array: return pts.map(func(q): return old.speed(old.project(q[0], q[1]).x))
	var v: Array = speeds.call(P)
	var line := DriveLine.from_points(P, v)
	var at := func(s: float) -> float:
		var q := old.at(s)
		return snappedf(line.project(q.x, q.y).x, 0.01)
	var e := {"kind": "roundabout", "id": "ring", "rb": rb, "s": at.call(p.sLine), "sLine": at.call(p.sLine), "sPrev": at.call(p.sPrev), "sExit": at.call(p.sExit),
		"exitNo": int(p.exitNo), "mini": false, "signalOn": p.signalOn, "signalOff": p.signalOff, "turn": "ahead" if p.signalOn == "none" else p.signalOn,
		"exits": p.exits.map(func(x): return {"id": x.id, "s": at.call(x.s)}), "lane": "", "road": str(p.fromName), "lights": false}
	var nth: String = ["", "1st", "2nd", "3rd", "4th", "5th", "6th"][clampi(e.exitNo, 1, 6)]
	e.say = "At the roundabout, %s, %s exit." % ["go ahead" if e.turn == "ahead" else "turn " + str(e.turn), nth]      # the words of the test routes
	e.ring = {"sure": sure, "width": WIDE, "lane": lane, "n": lanes.size()}
	if sure:
		# true: this lane goes there. false: it does not. null: not read
		e.ring.allow = range(1, lanes.size() + 1).map(func(n): return (p.to in _lane(lanes, n).get("to", [])) if _lane(lanes, n).get("certain", "") == "seen" else null)
		e.ring.exit_two = e.ring.allow.count(true) >= 2      # two lanes that were read go out there side by side
		e.approach = {"from": e.sLine - 12.0, "n": lanes.size(), "width": WIDE, "mine": lane - 1, "source": "lanes.json"}
	# Another lane for the same exit is right too, and it is judged by its own line: the two are not side by side all the way.
	var also := {}
	for q in way.get("also", []):
		if sure and _lane(lanes, int(q.lane)).get("certain", "") == "seen":
			var pts := _along(old, q.points, data.center)
			also[int(q.lane)] = DriveLine.from_points(pts, speeds.call(pts))
	var stops := _lights(data, line)
	var route := {"id": rb, "name": PLACES.get(rb, rb), "L": line.L, "v": v, "limits": p.limits.map(func(q): return [at.call(q[0]), q[1]]), "events": [e],
		"gives": [{"s": e.sLine, "kind": "ring", "node": e.sLine}], "stops": stops}
	return {"id": "%s>%s" % [p.from, p.to], "road": _short(p.toName), "moves_out": sure and _moves_out(data, line, e), "from": p.from, "to": p.to, "lane": lane, "sure": sure, "painted": mine.get("painted", []), "sign": LaneSign.make(arm, p.to, lane) if sure else {}, "early": _early(arm, p.to, mine.get("painted", [])), "path": P, "line": line, "also": also, "route": route}


## The first words on this road, long before the lanes for the roundabout begin: {at: metres before the line, word}. {} = none known.
static func _early(arm: Dictionary, to: String, painted: Array) -> Dictionary:
	for q in arm.get("early", []):
		if q.get("certain", "") != "seen" or not to in q.get("to", []) or q.get("painted", []).is_empty(): continue
		var both: Array = q.painted.filter(func(w): return w in painted)
		return {"at": float(q.at), "word": str(both[0] if not both.is_empty() else q.painted[0])}
	return {}


## "A449 Stafford Road north" -> "A449 north"
static func _short(road: String) -> String:
	var w := road.split(" ", false)
	return "%s %s" % [w[0], w[-1]] if w[-1] in ["north", "south", "east", "west"] else road


## Past an exit that is not ours the lane goes further from the middle of the island: the traced line says so.
static func _moves_out(data: Dictionary, line: DriveLine, e: Dictionary) -> bool:
	if e.exitNo < 2 or not data.has("rings"): return false
	var c: Array = data.rings[0].c
	var near := 1e9
	for s in range(int(e.sLine) + 8, int(e.sExit) - 8):
		var q := line.at(s)
		var far := Vector2(q.x - c[0], q.y - c[1]).length()
		near = minf(near, far)
		if far > near + 2.0: return true
	return false


static func _lane(lanes: Array, n: int) -> Dictionary:
	for q in lanes: if int(q.get("n", 0)) == n: return q
	return {}


## The driving line through the traced points, joined softly to the road before and after them.
static func _along(old: DriveLine, points: Array, center: Array) -> Array:
	var P: Array = range(old.n).map(func(i): return [old.x[i], old.y[i], old.h[i]])
	if points.size() < 2: return P
	var kx := 111320.0 * cos(deg_to_rad(float(center[0])))
	var c := Curve2D.new()
	var Q: Array = points.map(func(q): return Vector2((float(q[1]) - float(center[1])) * kx, (float(q[0]) - float(center[0])) * 111132.0))
	for i in Q.size():
		var way: Vector2 = (Q[mini(i + 1, Q.size() - 1)] - Q[maxi(i - 1, 0)]).normalized()
		c.add_point(Q[i], -way * Q[i].distance_to(Q[maxi(i - 1, 0)]) / 3.0, way * Q[i].distance_to(Q[mini(i + 1, Q.size() - 1)]) / 3.0)
	c.bake_interval = 1.0
	var a := old.project(Q[0].x, Q[0].y)
	var b := old.project(Q[-1].x, Q[-1].y)
	var out: Array = []
	var move := func(from: float, to: float, side: float, lead: bool) -> void:
		var soft := maxf(10.0, absf(side) * 9.0)
		for i in old.n:
			var s := old.S[i]
			if s < from or s > to: continue
			var k := smoothstep(0.0, 1.0, 1.0 - clampf((to - s if lead else s - from) / soft, 0.0, 1.0)) * side
			var d := old.dir(s)
			out.append([old.x[i] + cos(d) * k, old.y[i] - sin(d) * k, old.h[i]])
	move.call(0.0, a.x - 1.0, a.y, true)
	for q in c.get_baked_points():
		var s := old.project(q.x, q.y).x
		out.append([q.x, q.y, old.at(s).z])
	move.call(b.x + 1.0, old.L, b.y, false)
	return out


## Lights at a crossing on this road. The export leaves them out of these short lines. The stop line is a little before the post,
## as far as on the big maps (traffic.gd, _lights_on).
static func _lights(data: Dictionary, line: DriveLine) -> Array:
	var out: Array = []
	for q in data.get("signals", []):
		var z := line.project(q.x, q.y)
		if z.z < 3.8 and cos(angle_difference(line.dir(z.x), float(q.dir))) > 0.7: out.append({"id": q.id, "s": snappedf(z.x - (3.2 if q.get("cross", false) else 2.6), 0.01), "cross": q.get("cross", false)})
	out.sort_custom(func(a, b): return a.s < b.s)
	return out


## Everybody starts in the left lane, as on any road: choosing the lane is part of the go. [metres, sideways of the line]
static func _start(all: Array, r: Dictionary) -> Transform3D:
	var s: float = maxf(r.route.events[0].sLine - maxf(FROM, float(r.early.get("at", 0.0)) + READ), 4.0)
	var p: Vector3 = r.line.at(s)
	var best: DriveLine = r.line
	var most := 0.5
	for o in all:
		if o.from != r.from: continue
		var z: Vector3 = o.line.project(p.x, p.y)
		if z.z < 9.0 and z.y > most: most = z.y; best = o.line      # we are to the right of it
	var at := best.project(p.x, p.y).x
	var q := best.at(at)
	return DriveWorld.pose(q.x, q.y, q.z, best.dir(at))
