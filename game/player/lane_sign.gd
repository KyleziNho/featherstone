class_name LaneSign
extends RefCounted
## What the learner is shown about lanes: the arrow painted on the road in the lane to be in, and the word painted there.
## Both come from data/lanes.json, which the paint is made from too, so the screen and the road cannot say different things.
## Nothing painted, or not readable: no arrow. A lane that is only a guess: no lane either.
##   a sign: {icon, main, full, early: {at, icon, main, full} or {}}, or {} when no lane is known

const NONE := "road"             ## the picture where there is no arrow to show
const STAY := 30.0               ## metres before the line: the lane is chosen, now keep it


## The picture of a painted arrow, "" = none was read.
static func arrow(q: Dictionary) -> String:
	if q.get("certain", "") != "seen" or q.get("arrowCertain", "seen") != "seen": return ""
	var on := ["left", "ahead", "right"].filter(func(w): return w in q.get("arrow", []))
	return "" if on.is_empty() else "lane-" + "-".join(on)


## The picture of the mirrors to look in, with those lit.
static func mirrors(zones: Array) -> String:
	var lit := ""
	for q in [["left", "l"], ["rear", "m"], ["right", "r"]]: if q[0] in zones: lit += q[1]
	return "mirror-" + lit if CardIcon.has("mirror-" + lit) else "mirror"


static func lane(n: int, of: int) -> String:
	if of < 2: return ""
	return "left lane" if n == 1 else "right lane" if n == of else "middle lane" if of == 3 else ""


## "A449(N): middle lane", or without the word where nobody could read one. [on the small screen, where it may have to be shorter; whole]
static func _main(word: String, which: String) -> Array:
	if which == "": return ["Follow the arrows", "Follow the arrows"]
	var short := which[0].to_upper() + which.substr(1)
	if word == "": return [short, short]
	var full := "%s: %s" % [word, which]
	for s in [full, full.trim_suffix(" lane"), short]: if DashScreen.wrong({"icon": NONE, "main": s}) == "": return [s, full]
	return [short, full]


## arm = that way in, in lanes.json.
static func make(arm: Dictionary, to: String, n: int) -> Dictionary:
	var lanes: Array = arm.get("lanes", [])
	var mine := RingRounds._lane(lanes, n)
	if mine.get("certain", "") != "seen" or not to in mine.get("to", []): return {}
	var painted: Array = mine.get("painted", [])
	var m := _main(str(painted[0]) if not painted.is_empty() else "", lane(n, lanes.size()))
	var out := {"icon": arrow(mine), "main": m[0], "full": m[1], "early": {}}
	if out.icon == "": out.icon = NONE
	var first: Array = arm.get("early", [])
	for q in first:
		if not to in q.get("to", []) or q.has("lanes") and not q.lanes.any(func(k): return int(k) == n): continue
		var e := RingRounds._early({"early": [q]}, to, painted)
		if e.is_empty(): continue
		m = _main(e.word, lane(int(q.n), first.size()))
		out.early = {"at": e.at, "icon": arrow(q) if arrow(q) != "" else NONE, "main": m[0], "full": m[1]}
		break
	return out


## The small screen, d metres before the give-way line.
static func words(sign: Dictionary, d: float) -> Dictionary:
	if not sign.early.is_empty() and d > float(sign.early.at) - 5.0: return {"icon": sign.early.icon, "main": sign.early.main, "next": "read the road"}
	if d > STAY: return {"icon": sign.icon, "main": sign.main, "next": "stay in it"}
	return {"icon": sign.icon, "main": "Stay in this lane", "next": "look right"}


## The same on the windscreen, where there is room for all of it: [words, picture]
static func bar(sign: Dictionary, d: float) -> Array:
	if not sign.early.is_empty() and d > float(sign.early.at) - 5.0: return [sign.early.full, sign.early.icon]
	return [sign.full if d > STAY else "Stay in this lane", sign.icon]


## The sign for a roundabout on a long route: the painted lane the route's own line really runs in, found by where it is.
static func for_event(world: Node, e: Dictionary) -> Dictionary:
	var known := RingRounds._lanes(str(e.get("rb", "")))
	var c: Array = world.data.get("center", [])
	if known.is_empty() or c.size() < 2: return {}
	var kx := 111320.0 * cos(deg_to_rad(float(c[0])))
	var line: DriveLine = world.route_line
	var at := [line.at(float(e.sLine) - 8.0), line.at(float(e.sLine)), line.at((float(e.sLine) + float(e.sExit)) * 0.5), line.at(float(e.sExit))]
	for from in known:
		var arm: Dictionary = known[from]
		for to in arm.get("paths", {}):
			var way: Dictionary = arm.paths[to]
			for q in [way] + way.get("also", []):
				var P := PackedVector2Array(q.points.map(func(z): return Vector2((float(z[1]) - float(c[1])) * kx, (float(z[0]) - float(c[0])) * 111132.0)))
				if at.all(func(p): return _off(P, Vector2(p.x, p.y)) < 1.2): return make(arm, to, int(q.lane))
	return {}


static func _off(P: PackedVector2Array, p: Vector2) -> float:
	var best := 1e9
	for i in P.size() - 1: best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, P[i], P[i + 1])))
	return best
