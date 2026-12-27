extends SceneTree
## The progress bar and the praise, with the real examiner and the real routes, but no 3D world.
##   godot --headless --xr-mode off --path game -s res://player/test/progress.gd
const Sim := preload("res://coach/tests/sim.gd")
const Coach := preload("res://coach/coach.gd")
const Script_ := preload("res://coach/script.gd")
const DT := Sim.DT


class Car extends Node:
	var enabled := true

class Road extends Node:
	var route_line: DriveLine

class Game extends Node:
	var world := Road.new()
	var level := {}
	var car := Car.new()

class Coach_ extends Node:
	var examiner: RefCounted
	var detectors: RefCounted
	var ledger: RefCounted
	var car: Node
	var running := true
	var last_frame := {}

var bad := 0


func ok(name: String, yes: bool, extra: Variant = "") -> void:
	print("ok   " if yes else "FAIL ", name, "  ", extra)
	if not yes: bad += 1


func _initialize() -> void:
	for id in ["rio-10", "rio-5", "rio-8", "rio-9", "rio-6"]: route(id)
	odd()
	pops()
	moments()
	summary()
	print("BAD ", bad)
	quit(mini(bad, 1))


# --- The bar -----------------------------------------------------------------------

## A made-up drive of a real route with the real examiner. Returns everything needed to go on with it.
func rig(id: String, level := {}, saved := {}) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % id))
	var r: Dictionary = data.route.duplicate()
	r.events = Coach.with_lights(r)
	var g := Game.new()
	g.level = level
	g.world.route_line = DriveLine.from_points(data.paths[0].P, data.route.v)
	var a = Sim.new(r.events, float(level.get("from_s", 0.0)))
	var ex = Script_.new()
	ex.say = func(_x): pass
	ex.ask = func(_x): pass
	ex.setup(a.det, r, {"seed": 11, "emergency": level.get("emergency", false), "controls": ["horn"]})
	if level.has("from_s"): ex.begin_from(level.from_s)
	else:
		a.det.set_parked("left")
		ex.begin(true)
		ex.answer(ex._tell_right)
	var c := Coach_.new()
	c.examiner = ex; c.detectors = a.det; c.ledger = a.led; c.car = g.car
	var p := TestProgress.new(g)
	var news := []
	p.changed.connect(func(d): news.append(d))
	p.begin(c, saved)
	return {"a": a, "ex": ex, "c": c, "p": p, "g": g, "idle": 0.0, "off": false, "news": news, "mins": [], "back": 0.0, "secs": 0.0, "slow": level.get("slow", 1.12), "seen": {}}


func tick(k: Dictionary, s_seen: Variant = null) -> void:
	var a = k.a
	var ex = k.ex
	k.idle = k.idle + DT if absf(a.v) < 0.1 else 0.0
	var goal: float = k.g.world.route_line.speed(a.s) / k.slow / 0.44704
	var beat := int(a.t * 2.0) % 5
	var look := {"look": ["rear", "right", "left", "shoulder_r", "shoulder_l"][beat], "yaw": [0.0, 45.0, -45.0, 80.0, -80.0][beat], "kerb_gap": 0.3}
	a.brake = 2.0
	if not a.det.stopping.is_empty(): goal = 0.0
	elif a.det.parked and not k.off:
		k.off = k.idle > 4.0 and ex.out.is_empty()
		goal = 0.0
	if not a.det.parked: k.off = false
	if not a.det.estop.is_empty():
		goal = 0.0
		a.brake = 7.5
	if not ex._man.is_empty(): goal = -3.0 if ex._man.step == "go" and ex._man.far < 4.0 else 0.0
	if ex._show_state == "asked" and a.t - ex._show_t > 5.0: ex.control_used("horn")
	if a.s > ex.length - 55.0: goal = 0.0
	a.one(goal, look)
	ex.tick(a.det.f)
	var f: Dictionary = a.det.f.duplicate()
	if k.has("lead"): f.lead = k.lead
	if s_seen != null: f.s = s_seen
	k.c.last_frame = f
	k.secs += DT
	var was: float = k.p.fraction
	k.p._physics_process(DT)
	k.back = maxf(k.back, was - k.p.fraction)
	for m in k.p.marks: k.seen[m.id + ":" + m.state] = true
	if k.mins.is_empty() or k.mins[-1][1] != k.p.minutes: k.mins.append([k.secs, k.p.minutes])


func route(id: String) -> void:
	var k := rig(id, {"emergency": true})
	var ex = k.ex
	var first: int = k.p.minutes
	var plan: Array = ex.events.filter(func(e): return e.kind in ["normal_stop", "manoeuvre"]).map(func(e): return str(e.id))
	ok("%s: marks are the ones planned" % id, k.p.marks.map(func(m): return m.id) == ["show"] + plan + ["end"], k.p.marks.map(func(m): return [m.kind, snappedf(m.at, 0.01)]))
	ok("  whether there is an emergency stop is not given away at the start", not str(k.news).contains("emergency"))
	var full_early := false
	var n := 0
	while ex.phase != "done" and n < 120000:
		n += 1
		tick(k)
		if ex.phase != "done" and k.p.fraction >= 1.0: full_early = true
	ok("  full exactly when the examiner ends it", ex.phase == "done" and k.p.fraction == 1.0 and not full_early and k.p.words == "Finished", [k.p.fraction, k.p.words])
	ok("  never went back", k.back <= 0.0, k.back)
	ok("  every mark was reached and is ticked", k.p.marks.all(func(m): return m.state == "done"), k.p.marks.map(func(m): return [m.id, m.state]))
	ok("  each stop was shown while it was happening", plan.all(func(q): return k.seen.has(q + ":now")))
	# How far out the minutes were, over the whole drive.
	var worst := 0.0
	for m in k.mins: worst = maxf(worst, absf((k.secs - m[0]) / 60.0 - maxf(m[1], 0)))
	ok("  minutes were about right", worst < 2.6, "drive %.1f min, said %d at the start, worst %.1f min out" % [k.secs / 60.0, first, worst])
	var ups := 0
	for i in range(1, k.mins.size()): if k.mins[i][1] > k.mins[i - 1][1]: ups += 1
	ok("  minutes hardly ever went up", ups <= 2, ups)
	ok("  few updates", k.news.size() < k.secs / 2.0 and k.news[-1].at == 1.0, "%d in %d s" % [k.news.size(), k.secs])


func odd() -> void:
	var k := rig("rio-10")
	for i in 9000: tick(k)
	k.p._update()
	var at: float = k.p.fraction
	# Pause: nothing moves.
	k.g.car.enabled = false
	var spent: float = k.p._spent
	for i in 3000: k.p._physics_process(DT)
	ok("a pause changes nothing", k.p.fraction == at and k.p._spent == spent)
	k.g.car.enabled = true
	# Off the route, then back a little further on and a little further back.
	var here: float = k.a.s
	var mins: int = k.p.minutes
	for i in 600:
		k.c.last_frame = {"s": -1.0}
		k.p._physics_process(DT)
	ok("on a wrong road it holds still", k.p.fraction == at and k.p.minutes == mins)
	k.c.last_frame = {"s": here + 2500.0}
	for i in 30: k.p._physics_process(DT)
	ok("one second of the wrong place is not believed", k.p.fraction == at)
	k.c.last_frame = {"s": here - 400.0}
	for i in 90: k.p._physics_process(DT)
	ok("put back further round: the bar waits for them, the minutes tell the truth", k.p.fraction == at and k.p._s == here - 400.0)
	k.c.last_frame = {"s": here + 200.0}
	for i in 90: k.p._physics_process(DT)
	ok("  and carries on once past it", k.p.fraction > at)
	# Carried on from disk.
	var saved: Dictionary = k.p.state()
	saved.marks["m"] = "now"
	var k2 := rig("rio-10", {}, saved)
	ok("carrying on keeps the place", k2.p.fraction == k.p.fraction and k2.p._s == k.p._s and k2.p.minutes == k.p.minutes, [k2.p.fraction, k2.p.minutes, k.p.minutes])
	# A chosen retry part way round.
	var k3 := rig("rio-10", {"from_s": 8000.0})
	ok("a chosen retry shows where on the route it is", absf(k3.p.fraction - 8000.0 / k3.p.length) < 0.001 and k3.p.minutes < 8, [k3.p.fraction, k3.p.minutes])
	ok("  with what is behind it gone, not ticked", k3.p.marks.filter(func(m): return m.kind != "end").all(func(m): return m.state == "gone"), k3.p.marks.map(func(m): return [m.kind, m.state]))
	ok("  and no sat-nav part promised", k3.p.band().is_empty())
	# Driven past without the examiner asking.
	var k4 := rig("rio-10")
	k4.c.last_frame = {"s": 9000.0}
	for i in 120: k4.p._physics_process(DT)
	ok("a stop that was passed is shown as not happening", k4.p.marks.filter(func(m): return m.kind in ["normal_stop", "manoeuvre"]).all(func(m): return m.state == "gone"))
	# Ended early.
	k.ex.end()
	k.p._physics_process(DT)
	ok("ended early: never full, never 'finished'", k.p.fraction < 0.99 and k.p.words == "Ended here", [k.p.fraction, k.p.words])
	# A slow driver: the minutes learn their pace.
	var k5 := rig("rio-8", {"slow": 1.6})
	var before: int = k5.p.minutes
	while k5.a.s < k5.ex.length * 0.5: tick(k5)
	var said: int = k5.p.minutes
	var from: float = k5.secs
	var n := 0
	while k5.ex.phase != "done" and n < 120000: n += 1; tick(k5)
	ok("a slow driver: by half way it knows", absf((k5.secs - from) / 60.0 - said) < 2.5, "first said %d, at half way %d, really %.1f" % [before, said, (k5.secs - from) / 60.0])
	# Behind a bicycle for two and a half kilometres. It does not make the rest of the road slower.
	var kb := rig("rio-10")
	n = 0
	while kb.ex.phase != "done" and n < 120000:
		n += 1
		var stuck: bool = kb.a.s > 800.0 and kb.a.s < 3300.0
		kb.slow = 3.5 if stuck else 1.12
		kb.erase("lead")
		if stuck: kb.lead = {"id": 9, "gap": 8.0, "v": kb.a.v * 2.23694}
		tick(kb)
	var off_by := 0.0
	var more_by := 0
	for i in kb.mins.size():
		if kb.mins[i][0] > kb.secs * 0.6: off_by = maxf(off_by, absf((kb.secs - kb.mins[i][0]) / 60.0 - maxf(kb.mins[i][1], 0)))
		if i > 0: more_by = maxi(more_by, kb.mins[i][1] - kb.mins[i - 1][1])
	ok("behind a bicycle: right again once past it", off_by < 2.0 and more_by <= 1, "drive %.1f min, said %d at first, then %.1f out at most, up by %d" % [kb.secs / 60.0, kb.mins[0][1], off_by, more_by])
	# Crawling with nobody in front: this driver is slow. More time is told a minute at a time.
	var k6 := rig("rio-10")
	n = 0
	while k6.ex.phase != "done" and n < 120000:
		n += 1
		k6.slow = 3.5 if k6.a.s > 800.0 and k6.a.s < 3300.0 else 1.12
		tick(k6)
	var leap := 0
	var soonest := 999.0
	var up_at := -99.0
	for i in range(1, k6.mins.size()):
		var more: int = k6.mins[i][1] - k6.mins[i - 1][1]
		if more <= 0: continue
		leap = maxi(leap, more)
		if up_at >= 0.0: soonest = minf(soonest, k6.mins[i][0] - up_at)
		up_at = k6.mins[i][0]
	ok("held up: more minutes are added", leap > 0, k6.mins.size())
	ok("  never more than one at a time, nor quickly one after another", leap == 1 and soonest > 44.0, [leap, soonest])
	var late := 0.0
	for z in k6.mins: if z[0] > k6.secs * 0.85: late = maxf(late, absf((k6.secs - z[0]) / 60.0 - maxf(z[1], 0)))
	ok("  and it is right again before the end", late < 2.6, "drive %.1f min, said %d at first, worst %.1f out in the last 15%%" % [k6.secs / 60.0, k6.mins[0][1], late])


# --- Praise ------------------------------------------------------------------------

func pop(state: Dictionary, log: Array) -> PraisePop:
	var p := PraisePop.new()
	p.allowed = func(): return state.on
	p.busy = func(): return state.busy
	p.during = func(): return state.get("in", false)
	p.popped.connect(func(kind, icon, words): log.append([snappedf(p._t, 0.1), kind, icon, words]))
	p._t = 100.0
	return p


func run(p: PraisePop, secs: float) -> void: for i in int(secs * 60.0): p.tick(1.0 / 60.0)


func pops() -> void:
	var st := {"on": true, "busy": false}
	var log := []
	var p := pop(st, log)
	for k in PraisePop.KINDS: for w in PraisePop.KINDS[k][2]: if w.split(" ").size() > 3: ok("three words at most: " + w, false)
	p.offer("clean_roundabout", "a"); p.offer("lane", "a"); p.offer("slowed", "a")
	run(p, 10.0)
	ok("one event, one pop, the best one", log.size() == 1 and log[0][1] == "lane", log)
	ok("  and it goes away", p._left <= 0.0)
	log.clear()
	st.busy = true
	p.offer("clean_junction", "b"); run(p, 5.0); st.busy = false; run(p, 5.0)
	ok("while a direction or a hazard is on: said late is not said", log.is_empty(), log)
	st.busy = true
	p.offer("clean_junction", "b"); run(p, 2.0); st.busy = false; run(p, 1.0)
	ok("  a short wait is fine", log.size() == 1, log)
	log.clear(); run(p, 60.0)
	st["in"] = true
	p.offer("mirror", "b"); run(p, 20.0)
	ok("in the junction: not yet", log.is_empty(), log)
	st["in"] = false; run(p, 2.5)
	ok("  just out of it: wait for the verdict on the whole junction", log.is_empty(), log)
	p.offer("clean_junction", "b"); run(p, 0.5)
	ok("    and say that instead", log.size() == 1 and log[0][1] == "clean_junction", log)
	log.clear(); run(p, 60.0)
	st["in"] = true
	p.offer("mirror", "b2"); run(p, 5.0); st["in"] = false; run(p, 3.5)
	ok("  no verdict: the mirrors, then", log.size() == 1 and log[0][1] == "mirror", log)
	for k in ["hazard", "rider", "hill_start", "gear_change"]:
		log.clear(); run(p, 60.0)
		p.offer(k, "x"); run(p, 0.5)
		ok("  %s from the examiner is said" % k, log.size() == 1 and log[0][1] == k, log)
	log.clear(); run(p, 60.0)
	st["in"] = true
	p.offer("mirror", "b"); run(p, 5.0); p.fault(); st["in"] = false; run(p, 10.0)
	ok("  a fault in it: not at all", log.is_empty(), log)
	p.offer("clean_junction", "b"); st["in"] = true; run(p, 20.0); st["in"] = false; run(p, 5.0)
	ok("  never carried into the next junction", log.is_empty(), log)
	log.clear(); run(p, 60.0)
	p.offer("clean_junction", "c"); p.fault(); run(p, 10.0)
	ok("a fault stops the praise that was waiting", log.is_empty(), log)
	p.offer("hazard", "c"); run(p, 0.5)
	ok("  and one that is up", log.size() == 1 and p._left > 0.0)
	p.fault()
	ok("    goes at once", p._left <= 0.0)
	log.clear(); run(p, 60.0)
	for i in 300: p.offer("mirror", "m%d" % i); run(p, 1.0)
	ok("mirrors all the time: said now and then", log.size() >= 5 and log.size() <= 7, log.size())
	log.clear(); run(p, 60.0)
	var kinds := PraisePop.KINDS.keys()
	for i in 600: p.offer(kinds[i % kinds.size()], "x%d" % i); run(p, 1.0)
	var same := 0
	var close := 0
	for i in range(1, log.size()):
		if log[i][3] == log[i - 1][3]: same += 1
		if log[i][0] - log[i - 1][0] < PraisePop.GAP - 0.1: close += 1
	ok("never the same words twice running, never too close", same == 0 and close == 0 and log.size() > 20, [log.size(), same, close])
	log.clear(); run(p, 60.0)
	p.offer("gave_way", "wait:7"); run(p, 1.0)
	ok("waiting for an oncoming car is a meeting", log.size() == 1 and log[0][1] == "meeting", log)
	log.clear(); run(p, 60.0)
	st.on = false
	for k in PraisePop.KINDS: p.offer(k, "e"); run(p, 8.0)
	ok("exam conditions: nothing", log.is_empty(), log)


## Runs a made-up drive with the extra judgements listening.
func drive(events: Array, mph: float, script: Callable) -> Array:
	var a = Sim.new(events, 0.0, mph)
	var g := Car.new()
	var c := Coach_.new()
	c.examiner = Script_.new()
	c.examiner.phase = "drive"
	c.detectors = a.det; c.ledger = a.led; c.car = g
	var m := GoodMoments.new()
	m.begin(c)
	var each := func(): m.step(a.det.f, DT)
	a.x["_"] = 0
	var hook := Hook.new()
	hook.a = a
	hook.each = each
	script.call(hook)
	a.led.finish()
	return a.goods.map(func(q): return q[0]).filter(func(k): return k in ["corner", "slowed", "lane"])


class Hook extends RefCounted:
	var a
	var each: Callable
	func go(secs: float, mph: float, more := {}) -> void:
		for i in int(secs / DT):
			a.one(mph, more)
			each.call()
	## One junction: slowing from this far out, at this rate.
	func junction(e: Dictionary, slow_at: float, brake: float, roll: float, more := {}) -> void:
		a.brake = brake
		var on := {"left": -1, "right": 1}.get(str(e.get("signalOn", e.get("turn", ""))) , 0) as int
		var n := 0
		while a.s < float(e.sExit) + 60.0 and n < 6000:
			n += 1
			var d: float = float(e.sLine) - a.s
			var beat := int(a.t * 3.0) % 3
			var f := {"look": ["rear", "right", "left"][beat], "yaw": [0.0, 45.0, -45.0][beat]}
			a.x.ind = on if d < 60.0 and a.s < float(e.get("sPrev", e.sExit)) else -1 if e.kind == "roundabout" and a.s < float(e.sExit) + 2.0 and d < 0.0 else 0
			f.merge(more, true)
			a.one(roll if d < slow_at and a.s < float(e.sExit) else 28.0, f)
			each.call()


func moments() -> void:
	var bend := func(lat: float, mph: float, more := {}) -> Callable: return func(h):
		var f := {"lat_accel": lat, "sensible": 24.0}
		f.merge(more, true)
		h.go(3.0, mph)
		h.go(3.0, mph, f)
		h.go(8.0, mph)
	ok("bend at a good speed", drive([], 22.0, bend.call(2.4, 22.0)) == ["corner"])
	ok("  too fast: nothing", drive([], 33.0, bend.call(5.0, 33.0)) == [])
	ok("  near the limit of what is marked: nothing", drive([], 24.0, bend.call(3.4, 24.0)) == [])
	ok("  over the middle of the road: nothing", drive([], 22.0, bend.call(2.4, 22.0, {"wrong_side": 0.8})) == [])
	ok("  crawling round: nothing", drive([], 13.5, bend.call(2.0, 13.5)) == [])
	ok("  speed could not be judged: nothing", drive([], 22.0, bend.call(2.4, 22.0, {"s": -1.0})) == [])
	var turn := {"id": "j", "kind": "turn", "s": 300.0, "sLine": 300.0, "sExit": 312.0, "turn": "left", "control": "giveway", "emerge": true}
	ok("slowed in good time for a turn", drive([turn], 28.0, func(h): h.junction(turn, 45.0, 1.9, 10.0)) == ["slowed"], drive([turn], 28.0, func(h): h.junction(turn, 45.0, 1.9, 10.0)))
	var open := turn.duplicate()
	open.control = "none"
	ok("  a side road where the examiner does not judge speed: nothing", drive([open], 28.0, func(h): h.junction(open, 45.0, 1.9, 10.0)) == [])
	ok("  braked hard and late: nothing", drive([turn], 28.0, func(h): h.junction(turn, 13.0, 6.0, 10.0)) == [])
	var ring := {"id": "r", "kind": "roundabout", "s": 300.0, "sLine": 300.0, "sPrev": 330.0, "sExit": 352.0, "turn": "right", "exitNo": 3, "signalOn": "right", "signalOff": "left", "lane": "right", "lanes": 2, "laneSource": "markings seen in imagery", "arrows": [["left", "ahead"], ["ahead", "right"]]}
	var round := func(e: Dictionary, lane: String) -> Array: return drive([e], 28.0, func(h): h.junction(e, 45.0, 1.9, 12.0, {"lane": lane, "lanes": 2}))
	ok("right lane at a roundabout", "lane" in round.call(ring, "right"), round.call(ring, "right"))
	ok("  wrong lane: nothing at all", round.call(ring, "left") == [], round.call(ring, "left"))
	var guess := ring.duplicate()
	guess.laneSource = "general rule"
	guess.arrows = []
	ok("  arrows not seen: nothing about the lane", "lane" not in round.call(guess, "right"))


# --- The end --------------------------------------------------------------------------

func summary() -> void:
	var before := {"route": "rio-10", "reached_end": true, "goods": {"clean_junction": 4, "mirror": 30, "corner": 5}}
	var r := {"route": "rio-10", "reached_end": true, "goods": {"clean_junction": 7, "mirror": 21, "corner": 5, "lane": 2}}
	r.last = WentWell.keep(r, before)
	var rows := WentWell.rows(r)
	ok("compared with last time, gently", rows.has(["7   Clean junctions", "up from 4"]) and rows.has(["21   Mirror checks in time", "last time 30"]) and rows.has(["5   Bends at a good speed", "same as last time"]) and rows.has(["2   Right lane at a roundabout", "up from 0"]), rows)
	for q in [{"route": "rio-5"}, {"reached_end": false}, {"reached_end": null}]:
		var other := before.duplicate()
		other.merge(q, true)
		if q.values()[0] == null: other.erase("reached_end")
		ok("  not with %s" % [q], WentWell.keep(r, other).is_empty())
	# The pass card
	var pass_ := {"passed": true, "verdict": "pass", "why": "Pass: no serious faults, 3 driving faults.", "drove": "Manual car, with help", "car_note": "Not judged: clutch and stalling."}
	pass_.driving = 3
	var text := func(x: Dictionary) -> String: return " ".join(Rewards.lines(x, {}))
	ok("a pass without the clutch says so, right beside the count", Rewards.passed(pass_) and text.call(pass_).begins_with("3 driving faults. Clutch not marked") and Rewards.left_out(pass_).contains("Not marked: clutch and stalling."), text.call(pass_))
	ok("  a fail does not", Rewards.lines(pass_.merged({"passed": false, "verdict": "fail", "serious": 1}, true), {"show": "No look right"}) == ["1 serious, 3 driving faults", "Work on: no look right"])
	for gone in ["drove", "car_note"]:
		var x := pass_.duplicate()
		x.erase(gone)
		ok("  without %s it is not shown as a pass" % gone, not Rewards.passed(x) and Rewards.verdict(x) == "Not a full result" and not text.call(x).contains("Pass"), text.call(x))
	var full := pass_.duplicate()
	full.merge({"drove": "Manual car, no help", "car_note": ""}, true)
	ok("  a full manual pass has nothing left out", Rewards.passed(full) and Rewards.verdict(full) == "Pass" and Rewards.changes(full) == "")
	ok("  a fail stays a fail", Rewards.verdict({"passed": false, "verdict": "fail"}) == "Fail" and Rewards.verdict({"passed": false, "verdict": "unsure"}) == "Not sure")
	# Not checked is not a fault
	var led = preload("res://coach/ledger.gd").new()
	led.note("Lane not checked here: we cannot read the arrows. Ask your instructor.", "Cannock Road", "a")
	led.note("Lane not checked here: we cannot read the arrows. Ask your instructor.", "Cannock Road", "b")
	led.note("Lane not checked here: we cannot read the arrows. Ask your instructor.", "Stafford Road", "c")
	var res: Dictionary = led.result()
	var said: String = Rewards.left_out(res)
	ok("a lane that could not be checked is told, once, on the page of faults", said.count("not checked") == 1, said)
	ok("  and is no fault", res.faults.is_empty() and res.driving + res.serious + res.dangerous == 0)
	ok("  nothing to tell: nothing said", Rewards.left_out({}) == "Not every fault is checked.")
	r.erase("last")
	ok("  first time: just the numbers", WentWell.rows(r).all(func(x): return x[1] == ""))
