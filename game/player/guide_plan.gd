class_name GuidePlan
extends RefCounted
## What a perfect drive of a practice route needs, step by step, worked out from the same route events, the same
## sensible speeds and the same marking numbers the examiner uses (coach/detectors.gd, coach/marking.json).
## Nothing here is typed in by hand for one route. guide.gd decides, from the real speed, when each step is due.
##
## Order at every junction: mirrors, signal, speed, gear, look (gov.uk, Highway Code 159-188; see SOURCES).
## test/guide.gd writes the whole plan as plain text to player/guide_plan_<route>.txt, to be read and checked.

const ROUTES := ["rio-10"]        ## routes the plan has been driven and looked at on
const MS := 0.44704
const NOSE := 2.1
const EASY := 1.5                 ## m/s2: gentle braking on the level
const THINK := 0.9                ## seconds from seeing "slow" to slowing
const MIRROR_LEAD := 3.2          ## seconds the mirrors come before the thing they are for. The examiner accepts up to 6
const LANE_NOTE := 5.0
const ROLL := 4.6                 ## m/s, about 10 mph: slow enough at a give-way line to stop, or to roll on if it is clear
const EASED := 9.0                ## m/s, about 20 mph: ready to stop at a zebra. The game's own estimate
const FIRST := 4.0                ## mph: 1st only once nearly stopped, or the change down jerks

## What the map maker calls a guess (game/tools/fixes.json): the third lane at Hilton Cross, the extra lanes at M54 J2, and the
## stop line at the Wood Lane lights coming from Elston Hall Lane (way 857316430).
const CoachScript := preload("res://coach/coach.gd")
const GUESSED_LANES := ["a460-hilton-cross", "m54-j2-fordhouses"]
const GUESSED_LINE := "857316430"
const ASK_LANE := "Check the lane with your instructor"
const ASK_LINE := "Check the line with your instructor"

const SOURCES := {
	"mirror": "Highway Code 161, 179, 182; DVSA DT1 12: mirrors well before signalling, changing direction, stopping",
	"signal": "Highway Code 103: in plenty of time, not misleading, cancel after use",
	"round": "Highway Code 184-187: give way to the right, signal left after the exit before yours",
	"slow": "Highway Code 125, 146: slow for bends and junctions. The speed is the game's own estimate",
	"gear": "Safe Driving for Life (DVSA): brake to the speed, then change down; gears may be missed out. The gear is about right, not a rule",
	"look": "Highway Code 170, 172, 185",
	"moveoff": "Highway Code 159: all mirrors, blind spot, signal if necessary",
	"rider": "Highway Code 163: at least 1.5 m from a cyclist up to 30 mph, or wait behind (said while driving, not in this list)",
	"lane": "Lane arrow read in the aerial photo (game/data/lanes.json, game/coach/arrows.json)",
	"stop": "Highway Code 239, 243",
	"parked": "Highway Code 163: give way to oncoming before passing something parked on your side",
	"zigzag": "Highway Code 191: do not overtake the vehicle nearest a crossing",
	"cross": "Highway Code 195: look out for people waiting, be ready to stop",
}

var places: Array = []            ## [{id, name, from, to, line}] in order: each gets up to 3 stars
var steps: Array = []             ## in order of where they are due
var slows: Array = []             ## [{s, v, why, place}] where to be down to a speed
var signs: Array = []             ## [{place, at, from, sign}] where the painted lane is known: player/lane_sign.gd
var unsure: Array = []            ## [[from, to]] stretches where the lane is only the general rule
var limits: Array = []
var ask := {}                    ## place id -> what to check with the instructor, said once after it
var line: DriveLine
var _rounds := 0


## Steps: act = mirror, signal, slow, gear, look, off, note. at = what it is for, metres along the route.
## Opens this far before it: speed * lead, between lo and hi, never before floor. Due by due.
static func build(world: Node, events: Array) -> GuidePlan:
	var p := GuidePlan.new()
	p.line = world.route_line
	p.limits = world.data.route.limits
	p._find_slows(events)
	p._junctions(world, events)
	p._pins()
	p._loose_slows(events)
	p.steps.sort_custom(func(a, b): return a.due < b.due if a.due != b.due else a.n < b.n)
	p.places.sort_custom(func(a, b): return a.line < b.line)
	for i in p.steps.size(): p.steps[i].i = i
	p.places = p.places.filter(func(q): return p.steps.any(func(x): return x.place == q.id))
	for st in p.steps: if st.after != "": st.wait = p._index(st.place + "/" + st.after)
	return p


func _index(id: String) -> int:
	for i in steps.size(): if steps[i].id == id: return i
	return -1


func limit_at(s: float) -> int:
	var m := 0
	for q in limits: if float(q[0]) <= s: m = int(q[1])
	return m


## Metres it takes to come gently from v to u. up = climb per metre: a hill helps, going down hill needs longer.
static func brake_room(v: float, u: float, up := 0.0) -> float:
	return maxf(0.0, v * v - u * u) / (2.0 * clampf(EASY + up * 6.0, 0.9, 2.0)) + v * THINK


## The gear that suits a speed, about. Matches the examiner's own sensible() band; a little later uphill.
static func gear_for(mph: float, now: int, up := 0.0) -> int:
	var more := clampf(up * 80.0, 0.0, 5.0)
	var g := 1
	var at := [0.0, 11.0, 19.0, 29.0, 40.0]
	for i in range(1, 5): if mph > at[i] + more - (5.0 if now > i else 0.0): g = i + 1
	return g


## Which gear to arrive in when slowing to a speed. 2nd for a rolling give way, 1st only once nearly stopped.
static func gear_down(mph: float) -> int: return maxi(2, gear_for(mph, 9)) if mph > FIRST else 1


static func round_speed(v: float) -> int: return maxi(10, int(roundf(v / MS / 5.0) * 5.0))


func _step(place: String, act: String, tag: String, at: float, due: float, d: Dictionary) -> void:
	var st := {"n": steps.size(), "i": 0, "id": place + "/" + tag, "place": place, "act": act, "tag": tag, "at": at, "due": due, "lead": 4.0, "lo": 0.0, "hi": 300.0, "floor": 0.0,
		"zones": [], "side": 0, "v": 0.0, "words": "", "after": "", "wait": -1, "src": "mirror", "scored": true}
	st.merge(d, true)
	steps.append(st)


func _place(id: String, name: String, from: float, at: float, to: float) -> void:
	places.append({"id": id, "name": name, "from": from, "line": at, "to": to})


# --- Speed -----------------------------------------------------------------------

## Where the route's own sensible speed drops: the first place it is down to the new speed.
func _find_slows(events: Array) -> void:
	var hi := line.speed(6.0)
	var lo := hi
	var lo_s := 6.0
	var hi_s := 6.0
	var u := 6.0
	while u < line.L - 60.0:
		u += 1.0
		var v := line.speed(u)
		if v < lo - 0.15:
			lo = v
			lo_s = u
		if v > lo + 1.2:
			if hi - lo > maxf(2.4, hi * 0.16): slows.append({"s": lo_s, "v": lo, "hi": hi, "from": hi_s, "place": ""})
			hi = v
			lo = v
			lo_s = u
			hi_s = u
		elif lo == hi and v >= hi - 0.05: hi = maxf(v, hi); lo = hi; hi_s = u
	# A lower limit is a place to be down to it, even where the road has already slowed you to about that.
	for i in range(1, limits.size()):
		var at := float(limits[i][0])
		if int(limits[i][1]) < int(limits[i - 1][1]) and not slows.any(func(q): return q.s > at - 80.0 and q.s < at + 5.0 and q.v < float(limits[i][1]) * MS + 0.5):
			slows.append({"s": at - 2.0, "v": float(limits[i][1]) * MS * 0.95, "hi": line.speed(at - 90.0), "from": at - 90.0, "place": ""})
	# At a give-way line you must still be able to stop, whatever the road beyond allows.
	for e in events:
		if e.kind != "roundabout" and not str(e.get("control", "")) in ["giveway", "stop"]: continue
		var at := float(e.sLine)
		if not slows.any(func(q): return q.s > at - 12.0 and q.s < at + 3.0 and q.v < ROLL + 0.5): slows.append({"s": at - 3.0, "v": ROLL, "hi": line.speed(at - 60.0), "from": at - 60.0, "place": ""})
	slows.sort_custom(func(a, b): return a.s < b.s)


func _slow_step(q: Dictionary, place: String, words: String, after := "") -> void:
	q.place = place
	_step(place, "slow", "slow" if _index(place + "/slow") < 0 else "slow%d" % int(q.s), q.s, q.s, {"v": q.v, "was": q.hi, "from": q.from, "words": words if words != "" else "Slow to about %d" % round_speed(q.v), "src": "slow", "after": after})
	_step(place, "gear", "gear" if _index(place + "/gear") < 0 else "gear%d" % int(q.s), q.s, q.s + 5.0, {"v": q.v, "gear": gear_down(q.v / MS), "src": "gear"})


# --- Junctions ----------------------------------------------------------------------

func _junctions(world: Node, events: Array) -> void:
	var out := 20.0                          # where the last junction was behind us
	for e in events:
		var id := str(e.id)
		var at := float(e.get("sLine", e.s))
		var end := float(e.get("sExit", at + 8.0))
		match str(e.kind):
			"turn", "roundabout", "signals":
				var round: bool = e.kind == "roundabout"
				var turn := str(e.get("turn", "ahead"))
				var lights := str(e.get("control", "")) == "signals"
				if turn == "ahead" and not round and not lights: continue
				_junction(world, e, id, at, end, round, turn, lights, out)
				out = end
			"crossing":
				if str(e.type) == "unmarked": continue
				var zebra := str(e.type) == "zebra"
				_place(id, "Zebra crossing" if zebra else "Traffic lights", at - 80.0, at, at + 6.0)
				if at - out > 18.0: _step(id, "mirror", "mirror", at, at - 6.0, {"zones": ["rear"], "lead": 5.0, "lo": 35.0, "floor": out, "words": "Mirror: zebra ahead" if zebra else "Mirror: lights ahead", "src": "cross"})
				for q in slows: if q.place == "" and q.s > at - 25.0 and q.s < at + 4.0: _slow_step(q, id, "")
				if not zebra: continue
				if _index(id + "/slow") < 0 and line.speed(at - 20.0) > EASED + 0.5: _slow_step({"s": at - 8.0, "v": EASED, "hi": line.speed(at - 50.0), "from": at - 50.0, "place": ""}, id, "Zebra: ease off", "mirror")
				_step(id, "look", "look", at, at - 3.0, {"zones": ["R", "L"], "lead": 0.0, "lo": 29.0, "words": "Look both sides", "src": "cross"})
				_step(id, "note", "zigzag", at, at - 5.0, {"lead": 0.0, "lo": 28.0, "words": "Zig-zags: don't overtake", "src": "zigzag", "scored": false})
			"limit":
				var was := limit_at(at - 5.0)
				var now := limit_at(at + 1.0)
				if now >= was or places.any(func(p): return p.line < at + 5.0 and p.to > at - 15.0): continue
				_place(id, "%d limit" % now, at - 150.0, at, at + 10.0)
				for q in slows:
					if q.place == "" and q.s > at - 80.0 and q.s < at + 30.0:
						_step(id, "mirror", "mirror", q.s, q.s - 12.0, {"zones": ["rear"], "brake": q.v, "words": "Mirror: %d ahead" % now})
						_slow_step(q, id, "Slow: %d ahead" % now, "mirror")
						break


func _junction(world: Node, e: Dictionary, id: String, at: float, end: float, round: bool, turn: String, lights: bool, out: float) -> void:
	var on := str(e.get("signalOn", "none")) if round else turn if turn != "ahead" else "none"
	var side: int = {"left": -1, "right": 1}.get(on, 0)
	var title := "Lights, " + turn if lights else "Turn " + turn
	if round:
		_rounds += 1
		title = "%s %d, exit %d" % ["Mini roundabout" if e.get("mini", false) else "Roundabout", _rounds, int(e.get("exitNo", 1))]
	elif str(e.get("name", "")) != "": title += ", " + str(e.name)
	_place(id, title, at - 110.0, at, end)
	var zones := ["rear"] if side == 0 else ["rear", "left" if side < 0 else "right"]
	var ahead := "roundabout" if round else "lights" if lights else ""
	if side != 0:
		# Not before a side road on the same side: that would tell people you are going in there (rule 103).
		var floor_s := maxf(out + 3.0, _misleads(world, at, side))
		var tight := floor_s > at - 45.0         # just past that side road there is less room, so it may come a little later
		floor_s = minf(floor_s, at - 34.0)
		_step(id, "mirror", "mirror", at, at - 30.0, {"zones": zones, "lead": 5.6, "lo": 48.0, "hi": 125.0, "floor": floor_s, "ahead": MIRROR_LEAD, "words": "Mirrors: %s" % ("left" if side < 0 else "right")})
		_step(id, "signal", "signal", at, at - (20.0 if tight else 27.0), {"side": side, "lead": 5.6, "lo": 48.0, "hi": 125.0, "floor": floor_s, "after": "mirror", "words": "Signal left" if side < 0 else "Signal right", "src": "signal"})
	else: _step(id, "mirror", "mirror", at, at - 25.0, {"zones": zones, "lead": 7.0, "lo": 60.0, "floor": out, "words": "Mirror: %s" % ahead})
	for q in slows: if q.place == "" and q.s > at - 45.0 and q.s < end + 4.0: _slow_step(q, id, "")
	var gives: bool = round or str(e.get("control", "")) in ["giveway", "stop"] or e.get("emerge", false)
	if gives and not lights:
		# The examiner counts looks from 30 m before the line.
		_step(id, "look", "look_r", at, at, {"zones": ["R"], "lead": 0.0, "lo": 27.0, "words": "Look right", "src": "look"})
		if not round: _step(id, "look", "look_l", at, at, {"zones": ["L"], "lead": 0.0, "lo": 27.0, "after": "look_r", "words": "Look left", "src": "look"})
	elif turn == "right": _step(id, "note", "oncoming", at, at, {"lead": 0.0, "lo": 24.0, "words": "Give way: oncoming", "src": "look", "scored": false})
	if round and on != "left" and str(e.get("signalOff", "left")) == "left":
		var prev := float(e.get("sPrev", at))
		var mini: bool = e.get("mini", false)
		_step(id, "mirror", "mirror_out", prev, end - 6.0, {"zones": ["left"], "lead": 0.0, "lo": 13.0, "floor": at + 0.5, "words": "Left mirror, then signal left", "src": "round", "scored": not mini})
		_step(id, "signal", "signal_out", prev, end - 3.5, {"side": -1, "lead": 0.0, "lo": 1.0, "floor": at + 1.0, "after": "mirror_out", "words": "Signal left", "src": "round", "scored": not mini})
	if side != 0 or round: _step(id, "off", "off", end + 12.0, end + 70.0, {"lead": 0.0, "words": "Signal off", "src": "signal", "scored": false})
	_lane(world, e, id, at, end)


## A lane is only called right where its own arrow was read (coach/arrows.json). Else the general rule, said as "Usually",
## or "Follow the signs" where nobody can tell. The choice of lane never counts for stars.
func _lane(world: Node, e: Dictionary, id: String, at: float, end: float) -> void:
	if str(e.get("stop_id", "")).contains(GUESSED_LINE): ask[id] = ASK_LINE
	var a: Dictionary = e.get("approach", {})
	var many: bool = int(e.get("lanes", a.get("n", 1))) > 1
	var lane := str(e.get("lane", "single"))
	if not e.has("lane") and not many or lane == "single" and not many: return
	var arrows: Array = e.get("arrows", CoachScript._arrows(e))
	var mine := int(a.get("mine", -1))
	var way: String = {"left": "left", "right": "right"}.get(str(e.get("signalOn", "none")), "ahead")
	var seen: bool = lane != "" and mine >= 0 and mine < arrows.size() and arrows.size() == int(a.get("n", 0)) and arrows[mine] != null and way in arrows[mine]
	var sign: Dictionary = LaneSign.for_event(world, e) if round else {}
	if sign.is_empty() and seen and round: sign = {"icon": LaneSign.arrow({"certain": "seen", "arrow": arrows[mine]}), "main": LaneSign._main("", LaneSign.lane(mine + 1, arrows.size()))[0], "full": LaneSign._main("", LaneSign.lane(mine + 1, arrows.size()))[1], "early": {}}
	if not sign.is_empty():
		seen = true
		signs.append({"place": id, "at": at, "from": at - maxf(110.0, float(sign.early.get("at", 0.0)) + RingRounds.READ), "sign": sign})
	if not seen: unsure.append([at - 90.0, end + 5.0])
	if not seen and lane != "" or GUESSED_LANES.has(str(e.get("rb", ""))): ask[id] = ASK_LANE
	if not sign.is_empty():
		_step(id, "note", "lane", at - 45.0, at - 28.0, {"lead": LANE_NOTE, "lo": maxf(40.0, at - 53.0 - float(a.get("from", at))), "words": sign.full, "icon": sign.icon, "src": "lane", "scored": false})
		return
	_step(id, "note", "lane", at - 45.0, at - 28.0, {"lead": LANE_NOTE, "lo": maxf(40.0, at - 53.0 - float(a.get("from", at))) if seen else 40.0, "words": {"left": "Left-hand lane", "middle": "Middle lane", "right": "Right-hand lane"}[lane] if seen else "Usually %s lane" % lane if lane in ["left", "middle", "right"] else "Follow the signs", "src": "lane" if seen else "round", "scored": false})


## The last side road before s on the side we are going to turn: how far along it is. A signal before it would mislead.
func _misleads(world: Node, s: float, side: int) -> float:
	var worst := 0.0
	var here := line.at(s - 60.0)
	for r in world.data.roads:
		if r.service: continue
		var P: Array = r.pts
		for k in P.size():
			if absf(P[k][0] - here.x) > 90.0 or absf(P[k][1] - here.y) > 90.0: continue
			var p := line.project(P[k][0], P[k][1], s - 60.0, 75)
			if p.z > 5.0 or p.x < s - 120.0 or p.x > s - 16.0: continue
			for j in [k - 1, k + 1]:
				if j < 0 or j >= P.size(): continue
				var turn := angle_difference(line.dir(p.x), atan2(P[j][0] - P[k][0], P[j][1] - P[k][1]))
				if absf(turn) > 0.7 and absf(turn) < 2.44 and signf(turn) == side: worst = maxf(worst, p.x)
	return worst


# --- Parked cars, bends and the rest ---------------------------------------------------

func _pins() -> void:
	for q in line.pins:
		if not q.own: continue
		var at := float(q.a)
		if places.any(func(p): return at > p.line - 12.0 and at < p.to + 4.0): continue
		var id := "parked@%d" % int(q.at)
		_place(id, "Parked car", at - 60.0, at, float(q.b))
		if at - _out_before(at) > 20.0: _step(id, "mirror", "mirror", at, at - 6.0, {"zones": ["rear", "right"], "lead": 5.0, "lo": 32.0, "floor": _out_before(at), "words": "Mirrors: parked car", "src": "parked"})
		for w in slows: if w.place == "" and w.s > at - 20.0 and w.s < float(q.b): _slow_step(w, id, "", "mirror")


func _out_before(s: float) -> float:
	var out := 0.0
	for p in places: if p.to < s: out = maxf(out, p.to)
	return out


## What is left: bends, and places the road itself slows you for.
func _loose_slows(events: Array) -> void:
	for q in slows:
		if q.place != "": continue
		var near := {}
		for p in places: if q.s > p.line - 30.0 and q.s < p.to + 20.0: near = p
		if not near.is_empty() and q.s < near.line + 1.0:
			_slow_step(q, near.id, "")
			continue
		var bend := 0.0
		for d in range(-10, 26, 4): bend = maxf(bend, absf(angle_difference(line.dir(q.s + d - 8.0), line.dir(q.s + d + 8.0))))
		var named: bool = events.any(func(e): return e.kind == "bend" and absf(float(e.s) - q.s) < 60.0)
		var is_bend: bool = bend > 0.22 or named
		var id := ("bend@%d" if is_bend else "slow@%d") % int(q.s)
		_place(id, "Bend" if is_bend else "Slow place", q.s - 70.0, q.s, q.s + 12.0)
		if q.s - _out_before(q.s) > 30.0: _step(id, "mirror", "mirror", q.s, q.s - 10.0, {"zones": ["rear"], "brake": q.v, "floor": _out_before(q.s), "words": "Mirror: bend ahead" if is_bend else "Mirror"})
		_slow_step(q, id, "Bend: about %d" % round_speed(q.v) if is_bend else "", "mirror")


# --- To be read ---------------------------------------------------------------------------

## The whole plan as text: at the speed the route itself calls sensible, where each step would open and close.
func text(route: String) -> String:
	var t := "Coached drive of %s. Made by player/guide_plan.gd from the route data and the marking rules: do not edit.\n" % route
	t += "Speeds and gears are about right, not rules. Lanes are the general rule unless marked as seen. Unofficial route.\n"
	t += "Metres along the route: opens > due, at the usual speed.\n"
	for p in places:
		t += "\n%6d  %s  [%s]\n" % [int(p.line), p.name, p.id]
		for st in steps:
			if st.place != p.id: continue
			var o := opens(st, line.speed(maxf(st.at - 40.0, 0.0)), 0.0)
			var what: String = st.words
			if st.act == "gear": what = "Gear about %d" % st.gear
			t += "    %6d > %6d  %-7s %-24s %s\n" % [int(o), int(st.due), st.act, what, SOURCES.get(st.src, "")]
	t += "\nLane not checked, shown as unsure:"
	for u in unsure: t += " %d-%d" % [int(u[0]), int(u[1])]
	t += "\nTo check with your instructor:"
	for k in ask: t += " %s (%s)" % [k, ask[k]]
	return t + "\n"


## Where the front of the car is when this step opens, at this speed.
func opens(st: Dictionary, v: float, up: float) -> float:
	var far := clampf(v * st.lead, st.lo, st.hi)
	if st.act == "slow": far = brake_room(v, st.v, up)
	elif st.has("brake"): far = brake_room(v, st.brake, up) + v * MIRROR_LEAD
	elif st.act == "gear": far = 12.0
	return maxf(st.at - far, st.floor) - v * st.get("ahead", 0.0)
