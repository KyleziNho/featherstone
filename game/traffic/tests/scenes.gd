extends "res://world/drive_test.gd"
## Set-piece situations with known cars, one after another. Each must end the right way.
## godot --path game --headless --xr-mode off --fixed-fps 90 res://traffic/tests/scenes.tscn -- [--only=queue] [--trace]
var plan: Array = []
var now := {}
var t0 := 0.0
var bad := 0
var stop := 1e9          ## where this learner stops, and for how long
var stop_for := 0.0
var log_t := 0.0
var bag := {}            ## anything a scene wants to remember


func _ready() -> void:
	await super()
	w.traffic.want = 0
	var only: String = a.get("only", "")
	plan = _plan().filter(func(q): return only == "" or q.name.contains(only))
	if a.has("part"): plan = range(plan.size()).filter(func(i): return i % 3 == int(a.part)).map(func(i): return plan[i])      # to run three at once
	n = 1
	_next()


func _plan() -> Array:
	var out := [
		{"name": "good learner meets a queue", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 3, 45.0),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player") and stat.t < 60.0},
		{"name": "good learner, road clear for long enough", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 2, 260.0),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.held_s < 0.5) and stat.t < 32.0},
		{"name": "pushy learner drives out into a queue", "mode": "pushy", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 3, 45.0),
			"ok": func(): return _nobody_hurt() and stat.t < 80.0},
		{"name": "pushy learner stops nose to nose at Hammond Avenue", "mode": "pushy", "from": 8150, "to": 8260, "stop": 8199.0, "stop_for": 25.0, "set": func(): _oncoming(2, 3, 20.0),
			"ok": func(): return _nobody_hurt() and _meets().any(func(m): return m.held_s > 3.0) and stat.t < 80.0},
		{"name": "went when clear, then stopped in the gap", "mode": "pushy", "from": 7880, "to": 8010, "stop": 7950.0, "stop_for": 40.0, "set": func(): _oncoming(1, 2, 230.0),
			"ok": func(): return _nobody_hurt() and _meets().any(func(m): return m.by == "player" and m.why == "stopped") and stat.t < 90.0},
		{"name": "went when clear and kept going: not their fault", "mode": "pushy", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 1, 170.0),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player")},
		{"name": "long stream: somebody kind waits", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 14, 30.0, 26.0),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player") and stat.t < 75.0},
		{"name": "guilty: pulls out and stops, 7,952", "mode": "pushy", "from": 7900, "to": 8010, "stop": 7950.0, "stop_for": 8.0, "set": func(): _oncoming(1, 3, 95.0),
			"ok": func(): return _nobody_hurt() and _blamed()},
		{"name": "guilty: pulls out and stops, 8,199", "mode": "pushy", "from": 8150, "to": 8270, "stop": 8199.0, "stop_for": 8.0, "set": func(): _oncoming(2, 3, 60.0),
			"ok": func(): return _nobody_hurt() and _blamed()},
		{"name": "learner waits just past the mini roundabout", "mode": "pushy", "from": 8090, "to": 8270, "stop": 8171.5, "stop_for": 22.0, "set": func(): _oncoming(2, 4, 45.0),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player") and stat.t < 90.0},
		{"name": "traffic meets traffic", "from": 8010, "to": 8260, "stop": 8040.0, "stop_for": 45.0, "set": func(): _oncoming(2, 3, 40.0); _same(2, 2, 20.0),
			"ok": func(): return _nobody_hurt() and w.traffic.cars.all(func(c): return c.stuck < 5.0) and stat.t < 110.0},
	]
	# Waiting properly must always end in a turn, at both places, whatever the traffic.
	for i in 10:
		var pin := 1 + i % 2
		var from: int = [7880, 8090][i % 2]
		var count: int = [1, 2, 3, 4, 6][i / 2]
		var dist: float = [20.0, 70.0, 45.0, 110.0, 30.0][i / 2]
		out.append({"name": "waits properly, then gets a turn %d" % i, "from": from, "to": [8010, 8270][i % 2], "set": func(): _oncoming(pin, count, dist, 13.0 + 5.0 * (i % 3)),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player" and m.held_s < 1.5) and stat.t < 70.0})
	# In their own lane behind the parked car for 30 s, closer or further, with cars closer or further apart. Never blamed.
	for i in 8:
		var pin := 1 + i % 2
		var at: float = w.traffic.pins[pin].s
		var back: float = [12.0, 15.0, 18.0, 21.0][i / 2]
		var apart: float = [9.0, 22.0, 13.0, 17.0][i / 2]
		out.append({"name": "waits 30 s in lane, %d m behind, pin %d" % [back, pin], "mode": "pushy", "from": at - 95.0 if pin == 2 else at - 50.0, "to": at + 60.0, "stop": at - back - 2.1, "stop_for": 30.0, "tuck": 1.0, "set": func(): _oncoming(pin, 4, 50.0, apart),
			"ok": func(): return _nobody_hurt() and not _blamed() and stat.t < 80.0})
		# The same places, but half across the road: that does hold people up.
		if i > 5: continue
		out.append({"name": "blocks the road %d m behind, pin %d" % [back - 6.0, pin], "mode": "pushy", "from": at - 95.0 if pin == 2 else at - 50.0, "to": at + 60.0, "stop": at - back + 3.9, "stop_for": 12.0, "set": func(): _oncoming(pin, 3, 85.0, apart),
			"ok": func(): return _nobody_hurt() and _blamed()})
	# Cyclists and motorbikes. Nobody passes a cyclist with under 1.5 m, or near a junction; nobody waits for ever.
	out.append_array([
		{"name": "bike: learner passes on a clear road", "from": 9600, "to": 9800, "v": 12.0, "set": func(): _on("cyclist", 9650.0),
			"ok": func(): return _nobody_hurt() and _room_ok() and _passed() == 1 and stat.t < 45.0},
		{"name": "bike: cars coming, so wait behind", "from": 9600, "to": 9900, "v": 12.0, "set": func(): _on("cyclist", 9650.0); for i in 8: _facing("hatchback", 9760.0 + i * 24.0),
			"ok": func(): return _nobody_hurt() and _room_ok() and stat.t < 80.0},
		{"name": "bike: two of them", "from": 9600, "to": 9900, "v": 12.0, "set": func(): _on("cyclist", 9650.0); _on("cyclist_hivis", 9662.0),
			"ok": func(): return _nobody_hurt() and _room_ok() and stat.t < 80.0},
		{"name": "bike: traffic passes it", "from": 9560, "to": 9900, "v": 5.0, "stop": 9562.0, "stop_for": 45.0, "set": func(): _on("cyclist", 9650.0); _on("van", 9625.0); _on("hatchback", 9605.0),
			"ok": func(): return _nobody_hurt() and _room_ok() and _passed() >= 2},
		{"name": "bike: through the mini roundabout and past the parked car", "from": 7840, "to": 8010, "v": 8.0, "set": func(): _on("cyclist", 7870.0); _oncoming(1, 3, 60.0),
			"ok": func(): return _nobody_hurt() and _room_ok() and _meets().all(func(m): return m.by != "player") and stat.t < 90.0},
		{"name": "bike: cyclist coming the other way at the parked car", "from": 7880, "to": 8010, "set": func(): _oncoming(1, 1, 45.0, 13.0, "cyclist"),
			"ok": func(): return _nobody_hurt() and _meets().all(func(m): return m.by != "player" and m.held_s < 1.0) and stat.t < 60.0},
		{"name": "bike: a car turns up halfway through passing", "from": 9560, "to": 9900, "v": 5.0, "stop": 9562.0, "stop_for": 40.0, "set": func(): _on("cyclist", 9650.0); bag.passer = _on("hatchback", 9635.0),
			"each": func():
				if not bag.has("late") and bag.passer.off > 1.2: bag.late = _facing("van", 9745.0),
			"ok": func(): return _nobody_hurt() and bag.has("late") and _room_ok() and stat.others.stuck < 6.0 and stat.t < 90.0},
		{"name": "rule: tailgater, and the learner makes an emergency stop", "rule": "tailgates", "from": 9400, "to": 9800, "v": 12.0, "set": func(): _on("hatchback", 9375.0),
			"each": func():
				if bag.get("close", 0.0) < 5.0 and w.traffic.cars.any(func(c): return c.breaking == "tailgates"): bag.close = bag.get("close", 0.0) + 1.0 / 90.0
				bag.slam = bag.get("close", 0.0) >= 5.0 and not bag.has("done")
				if bag.slam: v = maxf(0.0, v - 3.0 / 90.0)      # with the 5 below: 8 m/s2
				if bag.slam and v == 0.0: bag.done = true,
			"ok": func(): return _nobody_hurt() and bag.has("done") and stat.conflicts.all(func(q): return q[2] == "other") and stat.t < 90.0},
		{"name": "rule: the car in front stops for nothing", "rule": "stops_suddenly", "from": 9560, "to": 9800, "v": 12.0, "set": func(): _on("hatchback", 9618.0),
			"ok": func(): return _nobody_hurt() and w.traffic.broken.size() >= 1 and stat.t < 90.0},
		{"name": "rule: oncoming car over the line", "rule": "over_line", "from": 9560, "to": 9800, "v": 12.0, "set": func(): _facing("hatchback", 9730.0),
			"ok": func(): return _nobody_hurt() and w.traffic.broken.size() >= 1 and stat.conflicts.is_empty() and stat.t < 60.0},
		{"name": "rule: switched off", "from": 9400, "to": 9800, "v": 12.0, "off": true, "set": func(): _on("hatchback", 9450.0); _facing("van", 9600.0); _on("saloon", 9375.0),
			"ok": func(): return _nobody_hurt() and w.traffic.broken.is_empty()},
		{"name": "bike: motorbike in the queue", "from": 8090, "to": 8270, "set": func(): _put(2, true, 1, 1.0, 13.0, "motorbike"); _oncoming(2, 2, 45.0),
			"ok": func(): return _nobody_hurt() and stat.t < 60.0},
		{"name": "bike: learner pulls up in front of a cyclist", "from": 9600, "to": 9800, "v": 12.0, "stop": 9700.0, "stop_for": 15.0, "set": func(): _on("cyclist", 9650.0),
			"ok": func(): return _nobody_hurt() and stat.t < 90.0},
	])
	return out


## A vehicle on the learner's own road at this place.
func _on(kind: String, at: float) -> DriveTraffic.Car: return _place(kind, at, 1.0)
func _facing(kind: String, at: float) -> DriveTraffic.Car: return _place(kind, at, -1.0)

func _place(kind: String, at: float, way: float) -> DriveTraffic.Car:
	var p := line.at(at)
	var best: DriveLine
	var bs := 0.0
	for l in w.traffic.lines:
		var z: Vector3 = l.project(p.x, p.y)
		if z.z > (0.8 if way > 0.0 else 5.0) or z.x < 5.0 or absf(l.at(z.x).z - p.z) > 2.0 or cos(angle_difference(l.dir(z.x), line.dir(at))) * way < 0.9: continue
		if best == null or l.L - z.x > best.L - bs: best = l; bs = z.x
	if best == null: push_error("no line for %s at %d" % [kind, at]); return null
	return w.traffic.put(kind, best, bs, minf(best.speed(bs), 11.0))

func _room_ok() -> bool: return stat.get("passes", {}).values().all(func(q): return q[0] >= 1.5)
func _passed() -> int: return stat.get("passes", {}).size()


func _meets() -> Array: return stat.meets + ([w.traffic.meeting] if w.traffic.meeting else [])
func _blamed() -> bool: return _meets().any(func(m): return m.by == "player" and m.held_s > 0.5)
func _nobody_hurt() -> bool: return stat.hits.is_empty() and stat.others.touch.is_empty()


## n cars coming the other way, the first this far before the narrow place.
func _oncoming(pin: int, count: int, dist: float, apart := 13.0, kind := "") -> void: _put(pin, false, count, dist, apart, kind)
func _same(pin: int, count: int, dist: float, apart := 13.0) -> void: _put(pin, true, count, dist, apart)

func _put(pin: int, own: bool, count: int, dist: float, apart: float, kind := "") -> void:
	var t: DriveTraffic = w.traffic
	var best := {}
	var l: DriveLine
	for q in t.lines:
		for e in q.pins:
			if e.pin == pin and e.own == own and (best.is_empty() or e.a > best.a): best = e; l = q
	for i in count:
		var s1: float = best.a - dist - i * apart
		if s1 > 5.0: t.put(kind if kind else ["hatchback", "van", "saloon"][i % 3], l, s1, minf(l.speed(s1), 9.0))


func _next() -> void:
	if plan.is_empty():
		print("DONE ", "all good" if bad == 0 else "%d BAD" % bad)
		get_tree().quit(bad)
		n = 0
		return
	now = plan.pop_front()
	stat = {"t": 0.0, "hits": [], "conflicts": [], "waits": [], "worst_ms": 0.0, "reds": 0, "clear_then_blame": 0, "peds": 0, "left": 0, "back": 0, "said": [], "frame_us": 0.0, "others": {"red": 0, "ran": [], "gave": 0, "stopped": 0, "touch": {}, "stuck": 0.0}, "meets": []}
	seen = {}; bag = {}
	last_hit = -9.0; v = float(now.get("v", 6.0)); held = 0.0; log_t = 0.0
	s = float(now.from)
	a.mode = now.get("mode", "good")
	a.to = str(now.to)
	a.max = str(now.get("max", 150))
	stop = float(now.get("stop", 1e9)); stop_for = float(now.get("stop_for", 0.0))
	give = 0
	while give < line.gives.size() and line.gives[give].s < s + 2.1: give += 1
	w.people.set_physics_process(false)
	me.global_transform = w.spawn_at(s)
	w.car_moved(s)
	# The same start every time, whichever scenes ran before.
	w.clock = 0.0
	w.traffic.still = 0.0; w.traffic._id = 0; w.traffic._rng.seed = 7
	w.traffic._tick = 100
	w.traffic._physics_process(0.0)
	w.traffic.only_rule = now.get("rule", ""); w.traffic._rule = ""
	w.traffic.rule_breakers = now.has("rule")
	w.traffic.rule_every = Vector2(200, 200); w.traffic._rule_t = 1.0; w.traffic._breaker = null; w.traffic.broken.clear()
	now.set.call()


## Keeps to its own lane until it goes, instead of starting to move out early.
func _side() -> float:
	if not now.has("tuck"): return 0.0
	# Their lane is 2.75 m from the line oncoming cars drive on.
	var p := line.at(s)
	var k: int = w.traffic.meeting.get("pin", 1 if s < 8060.0 else 2)
	var home := 0.0
	for l in w.traffic.lines:
		for q in l.pins:
			if q.pin != k or q.own: continue
			var z: Vector3 = l.project(p.x, p.y, q.at + w.traffic.pins[k].s - s, 40)
			home = minf(0.0, z.z - 2.75)
			bag.along = angle_difference(line.dir(s), l.dir(z.x) + PI)
	bag.off = move_toward(bag.get("off", 0.0), maxf(home, -2.0) if stop_for > 0.0 and s > stop - 16.0 else 0.0, 0.35 * v / 90.0)
	bag.yaw = move_toward(bag.get("yaw", 0.0), bag.get("along", 0.0) if bag.off < -0.05 else 0.0, 0.1 * v / 90.0)
	return bag.off


func _yaw() -> float: return bag.get("yaw", 0.0)      # straight along the road, not still turning out of the roundabout


func _hook() -> float:
	if now.has("each"): now.each.call()
	if bag.get("slam", false): return 0.0
	if a.has("trace") and stat.t > log_t:
		log_t += 1.0
		print("  TR ", _who())
	if stop_for > 0.0 and s > stop - 14.0:
		if v < 0.05: stop_for -= 1.0 / 90.0
		if now.has("tuck") and stop_for <= 0.0 and not w.traffic.meeting.get("clear", true) and not w.traffic.meeting.get("invited", false): stop_for = 0.1     # then goes when it can
		return maxf(0.0, stop - s + 0.5)
	return 1e9


func _done() -> void:
	var good: bool = now.ok.call() and not stat.has("stuck") and s > float(now.to)
	if not good: bad += 1
	print("%s  %s  (%.0f s, at %d, hits %s, touch %s, stuck %.0f)" % ["ok " if good else "BAD", now.name, stat.t, s, stat.hits, stat.others.touch, stat.others.stuck])
	if not good or a.has("trace"): print("     ", _meets().map(func(m): return {"by": m.by, "why": m.why, "held": snappedf(m.held_s, 0.1), "clear_in": m.clear_in, "could": m.could_wait, "stopped": snappedf(m.stopped_s, 0.1)}), " ", stat.get("stuck", ""), " ", bag)
	_next.call_deferred()
