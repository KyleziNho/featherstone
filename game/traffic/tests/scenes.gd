extends "res://world/drive_test.gd"
## Set-piece situations with known cars, one after another. Each must end the right way.
## godot --path game --headless --xr-mode off --fixed-fps 90 res://traffic/tests/scenes.tscn -- [--only=queue] [--trace] [--scene=rio-9]
var plan: Array = []
var now := {}
var t0 := 0.0
var bad := 0
var stop := 1e9          ## where this learner stops, and for how long
var stop_for := 0.0
var log_t := 0.0
const CUT := 3905.0     ## before a roundabout with two lanes
var bag := {}            ## anything a scene wants to remember


func _ready() -> void:
	await super()
	w.traffic.want = 0
	var only: String = a.get("only", "")
	plan = _plan().filter(func(q): return q.get("map", "rio-10") == a.get("scene", "rio-10") and (only == "" or q.name.contains(only)))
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
		{"name": "bike: no gap for a long time, so the cyclist pulls in", "from": 9100, "to": 9900, "v": 5.0, "max": 200, "set": func(): bag.bike = _on("cyclist", 9125.0); _stream(),
			"each": func():
				if fmod(stat.t, 3.0) < 0.012 and not bag.has("in"): _stream()
				if bag.bike.kerb != 0.0 and not bag.has("in"): bag.in = snappedf(stat.t, 0.1); bag.seen = true
				if bag.has("in") and s < float(line.project(bag.bike.x, bag.bike.y, s, 120).x) + 20.0 and not w.traffic.cars.has(bag.bike): bag.seen = false,
			"ok": func(): return _nobody_hurt() and _room_ok() and bag.get("in", 0.0) > 30.0 and bag.get("in", 0.0) < 65.0 and bag.seen and bag.bike.v < 0.05 and stat.conflicts.is_empty() and stat.t < 150.0},
		{"name": "bike: a queue with a bus and a van behind a cyclist gets by too", "from": 9100, "to": 9900, "v": 5.0, "max": 200, "set": func(): bag.bike = _on("cyclist", 9160.0); _on("bus", 9143.0); _on("van", 9127.0); _on("hatchback", 9115.0); _stream(),
			"each": func(): if fmod(stat.t, 3.0) < 0.012 and bag.bike.kerb == 0.0: _stream(),
			"ok": func(): return _nobody_hurt() and _room_ok() and bag.bike.kerb != 0.0 and stat.others.stuck < 8.0 and stat.t < 150.0},
		{"name": "bike: cars go past one that stands on the pavement at a give-way line", "map": "rio-8", "from": 6530, "to": 6680, "v": 7.0, "max": 150, "set": func(): _at_line(Vector2(492.0, -1386.8)),
			"ok": func(): return _nobody_hurt() and stat.others.stuck < 12.0 and stat.t < 100.0},
		{"name": "bike: cars passing one never drive on the central reservation, 3729", "from": 3539, "to": 3959, "v": 6.0, "max": 150, "set": func(): _row(3729.0),
			"each": func(): _wheels(),
			"ok": func(): return _nobody_hurt() and _room_ok() and bag.wheels.is_empty() and _passed() > 0},
		{"name": "bike: cars passing one never drive on the central reservation, 3907", "from": 3717, "to": 4137, "v": 6.0, "max": 150, "set": func(): _row(3907.0),
			"each": func(): _wheels(),
			"ok": func(): return _nobody_hurt() and _room_ok() and bag.wheels.is_empty() and _passed() > 0},
		{"name": "a car backing out goes forward again once the narrow place is free", "from": 8060, "to": 8110, "v": 2.0, "max": 60, "set": func(): _backing(2),
			"each": func(): bag.far = maxf(bag.far, bag.s0 - bag.car.s) if bag.car.back else bag.far; bag.side = maxf(bag.side, absf(bag.car.off)),
			"ok": func(): return _nobody_hurt() and bag.far < 5.0 and bag.side < 0.7 and not bag.car.back},
		{"name": "learner waits at the narrow place just after a roundabout, the car at its line comes through", "from": 8150, "to": 8240, "v": 4.0, "max": 90, "set": func(): _at_ring(2),
			"ok": func(): return _nobody_hurt() and not _blamed() and stat.t < 55.0},
		{"name": "bike: a car whose road joins the cyclist's keeps 1.5 m or stays behind, 3,241", "from": 3200, "to": 3260, "v": 4.0, "max": 60, "set": func(): _join_rider(),
			"ok": func(): return _nobody_hurt() and _passed() < 3 and _room_ok() and stat.others.stuck < 8.0},
		{"name": "bike: two cyclists in a row never block each other's place on the pavement", "from": 9100, "to": 9900, "v": 5.0, "max": 260, "set": func(): bag.bike = _on("cyclist", 9135.0); bag.two = _on("cyclist_hivis", 9128.0); _stream(),
			"each": func(): if fmod(stat.t, 3.0) < 0.012 and (bag.bike.kerb == 0.0 or bag.two.kerb == 0.0): _stream(),
			"ok": func(): return _nobody_hurt() and _room_ok() and bag.bike.kerb != 0.0 and stat.others.stuck < 8.0 and stat.t < 200.0},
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
		{"name": "rule: tailgater, and the learner makes an emergency stop", "rule": "tailgates", "from": 9400, "to": 9800, "v": 12.0, "set": func(): _on("hatchback", 9382.0),
			"each": func():
				_watch_rule()
				if bag.get("close", 0.0) < 9.0 and w.traffic.cars.any(func(c): return c.breaking == "tailgates"): bag.close = bag.get("close", 0.0) + 1.0 / 90.0
				bag.slam = bag.get("close", 0.0) >= 9.0 and not bag.has("done")
				if bag.slam: v = maxf(0.0, v - 3.0 / 90.0)      # with the 5 below: 8 m/s2
				if bag.slam and v == 0.0: bag.done = true,
			"ok": func(): return _nobody_hurt() and bag.has("done") and bag.get("headway", 9.0) < 1.3 and stat.conflicts.all(func(q): return q[2] == "other") and stat.t < 90.0},
		{"name": "rule: the car in front stops for nothing", "rule": "stops_suddenly", "from": 9560, "to": 9800, "v": 12.0, "set": func(): _on("hatchback", 9618.0),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("stood", false) and w.traffic.broken.size() >= 1 and stat.t < 90.0},
		{"name": "rule: oncoming car over the line", "rule": "over_line", "from": 9560, "to": 9800, "v": 12.0, "set": func(): _facing("hatchback", 9730.0),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("over", 0.0) > 0.8 and _easy() and w.traffic.broken.size() >= 1 and stat.conflicts.is_empty() and stat.t < 60.0},
		{"name": "rule: switched off", "from": 9400, "to": 9800, "v": 12.0, "off": true, "set": func(): _on("hatchback", 9450.0); _facing("van", 9600.0); _on("saloon", 9375.0),
			"ok": func(): return _nobody_hurt() and w.traffic.broken.is_empty()},
		{"name": "bike: motorbike in the queue", "from": 8090, "to": 8270, "set": func(): _put(2, true, 1, 1.0, 13.0, "motorbike"); _oncoming(2, 2, 45.0),
			"ok": func(): return _nobody_hurt() and stat.t < 60.0},
		{"name": "bike: learner pulls up in front of a cyclist", "from": 9600, "to": 9800, "v": 12.0, "stop": 9700.0, "stop_for": 15.0, "set": func(): _on("cyclist", 9650.0),
			"ok": func(): return _nobody_hurt() and stat.t < 90.0},
	])
	# Every way of breaking the rules really happens, is written down as what it is, and leaves a careful learner room.
	for q in [["rio-10 5,320", 5320.0, "rio-10"], ["rio-9 4,861", 4861.0, "rio-9"], ["rio-8 3,596", 3596.0, "rio-8"]]:      # the others need -- --scene=rio-9. Only there can they see the crossing road while still driving
		out.append({"name": "rule: jumps a red light at %s, learner waiting on the other road" % q[0], "rule": "runs_red", "map": q[2], "clock": 12.0, "from": q[1] - 12.0, "to": q[1] + 45.0, "v": 3.0, "set": func(): _across(q[1]),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and _jumped() and _easy() and stat.t < 60.0})
		if q[2] == "rio-9": out.append({"name": "rule: jumps a red light at %s, learner drives up to a green" % q[0], "rule": "runs_red", "map": q[2], "clock": 12.0, "from": q[1] - 110.0, "to": q[1] + 45.0, "v": 9.0, "set": func(): _across(q[1]),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and _jumped() and _easy() and stat.t < 60.0})
		out.append({"name": "rule: switched off at the lights, %s" % q[0], "map": q[2], "clock": 12.0, "from": q[1] - 45.0, "to": q[1] + 45.0, "v": 7.0, "set": func(): _across(q[1]),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and stat.others.ran.is_empty() and w.traffic.broken.is_empty() and bag.get("waited", false) and stat.t < 60.0})
	# Side roads whose give-way line is missing from the map: they still wait for the learner's road.
	for q in [["rio-10", 5293.0], ["rio-10", 8023.0], ["rio-6", 9443.0]]:
		out.append({"name": "side road without a line waits, %s %d" % q, "map": q[0], "from": q[1] - 70.0, "to": q[1] + 40.0, "v": 9.0, "set": func(): _side_on(q[1]),
			"each": func():
				bag.slow = lerpf(bag.get("slow", 0.0), (bag.get("v", v) - v) * 90.0, 2.0 / 90.0); bag.v = v
				if s < q[1] - 6.0: bag.most = maxf(bag.get("most", 0.0), bag.slow)
				if s > q[1] - 8.0 and s < q[1] + 4.0 and bag.crosser.s + bag.crosser.hl > bag.line_at + 1.0: bag.in_front = true,
			"ok": func(): return _nobody_hurt() and not bag.has("in_front") and stat.conflicts.is_empty() and stat.t < 40.0})
	out.append({"name": "no car drives a line that turns right round in the road", "from": 9600, "to": 9640, "v": 10.0, "set": func(): pass, "ok": func(): return _round_turns() == 0})
	out.append_array([
		{"name": "rule: pulls out in front of the learner", "rule": "pulls_out", "from": 2260, "to": 2600, "v": 12.0, "set": func(): _at_side_road(),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.has("came_out") and bag.get("hard", 0.0) > 1.0 and _easy() and stat.t < 90.0},
		{"name": "rule: speeding", "rule": "speeding", "from": 9560, "to": 9800, "v": 12.0, "set": func(): _facing("hatchback", 9730.0),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("fast", 0.0) > 1.15 and _easy() and stat.t < 60.0},
		{"name": "rule: turns without a signal", "rule": "no_signal", "from": 7480, "to": 7640, "v": 7.0, "set": func(): _turner(),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("unsignalled", 0) > 5 and _easy() and stat.t < 60.0},
		{"name": "rule: signals the wrong way", "rule": "wrong_signal", "from": 7480, "to": 7640, "v": 7.0, "set": func(): _turner(),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("wrong_way", 0) > 5 and _easy() and stat.t < 60.0},
		{"name": "rule: passes a cyclist too close", "rule": "passes_close", "from": 9560, "to": 9900, "v": 5.0, "stop": 9562.0, "stop_for": 45.0, "set": func(): _on("cyclist", 9650.0); _on("hatchback", 9625.0),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and stat.get("passes", {}).values().any(func(z): return z[0] > 0.4 and z[0] < 1.35) and _broke("passes_close") and stat.t < 90.0},
		{"name": "rule: cuts across the lanes of a roundabout", "rule": "cuts_in", "from": CUT, "to": CUT + 90.0, "v": 6.0, "set": func(): _on_ring(),
			"each": _watch_rule, "ok": func(): return _nobody_hurt() and bag.get("across", 0.0) > 0.7 and _easy() and stat.t < 60.0},
	])
	return out


## What the car that breaks the rule really does, measured from outside.
func _watch_rule() -> void:
	var t: DriveTraffic = w.traffic
	# The other road stays green until its car is about 4 s from the line, so it always meets the change at the same moment.
	if bag.has("crosser") and not bag.has("changed"):
		var far: float = bag.line_at - bag.crosser.s - bag.crosser.hl
		if far > bag.crosser.v * 3.8 + 0.5: w.clock = bag.hold
		else: bag.changed = true
	if bag.has("v") and w.clock > 0.0: bag.slow = lerpf(bag.get("slow", 0.0), (bag.v - v) * 90.0, 2.0 / 90.0)
	bag.v = v
	if t.cars.any(func(c): return c.breaking != ""): bag.hard = maxf(bag.get("hard", 0.0), bag.slow)
	if a.has("trace") and fmod(stat.t, 0.4) < 0.012:
		for c in t.cars: print("  RULE %.1f %s id%d v%.1f %dm sees %s breaks%s cheek%s staged%s | me v%.1f | gives %s stops %s" % [w.clock, t._rule, c.id, c.v, Vector2(c.x - t.px, c.y - t.py).length(), t._sees(c.id), c.breaking, c.cheek, c.staged, v, c.line.gives.map(func(g): return int(g.s - c.s)).filter(func(g): return absi(g) < 60), c.line.stops.filter(func(g): return absf(g.s - c.s) < 80.0).map(func(g): return [snappedf(g.s - c.s - c.hl, 0.1), w.signal_state(g.id)])])
	for c in t.cars:
		for q in c.line.stops:
			if now.has("clock") and c.v < 0.2 and absf(q.s - c.s - c.hl) < 4.0 and w.signal_state(q.id) == "red": bag.waited = true
		if c.breaking == "": continue
		var winks: bool = c.line.winks.any(func(z): return c.s > z[0] + 1.0 and c.s < z[1])
		match c.breaking:
			"stops_suddenly": if c.v < 0.3: bag.stood = true
			"over_line": bag.over = maxf(bag.get("over", 0.0), c.off)
			"tailgates": if v > 6.0: bag.headway = minf(bag.get("headway", 9.0), (Vector2(c.x - t.px, c.y - t.py).length() - c.hl - Feel.HALF_LENGTH) / v)
			"speeding": bag.fast = maxf(bag.get("fast", 0.0), c.v / c.line.speed(c.s))
			"no_signal": if winks and c.ind == 0: bag.unsignalled = bag.get("unsignalled", 0) + 1
			"wrong_signal": if c.line.winks.any(func(z): return c.s > z[0] + 1.0 and c.s < z[1] and c.ind == -int(z[2])): bag.wrong_way = bag.get("wrong_way", 0) + 1
			"cuts_in": bag.across = maxf(bag.get("across", 0.0), absf(c.off))
			"pulls_out":
				for g in c.line.gives: if not bag.has("came_out") and c.s + c.hl > g.s + 1.0 and c.s + c.hl < g.s + 4.0: bag.came_out = t.gap(c.line, c.s + c.hl, c.v, c.id, c.s).need

func _broke(rule: String) -> bool: return w.traffic.broken.any(func(q): return q.rule == rule)
func _easy() -> bool: return bag.get("hard", 0.0) < 2.8 and stat.conflicts.all(func(q): return q[2] == "other")
## Somebody crossed a red light, and it is the one that was written down.
func _jumped() -> bool: return stat.others.ran.size() == 1 and _broke("runs_red") and w.traffic.broken.any(func(q): return q.id == stat.others.ran[0][1])


## A car on the crossing road, timed to reach its line about a second after its light turns red.
func _across(at: float) -> void:
	var p := line.at(at)
	var best := {}
	var mine := "A"
	for q in line.stops: if absf(q.s - at) < 3.0: for z in w.data.signals: if str(z.id) == str(q.id): mine = z.phase
	var other := "B" if mine == "A" else "A"
	bag.hold = 12.5 if other == "A" else 29.5             # half a second before the other road's amber
	for l in w.traffic.lines:
		for q in l.stops:
			var o: Vector3 = l.at(q.s)
			if absf(o.x - p.x) > 45.0 or absf(o.y - p.y) > 45.0 or w.data.signals.all(func(z): return str(z.id) != str(q.id) or z.phase != other) or l.stops.any(func(z): return z.s < q.s and z.s > q.s - 120.0) or q.s < 100.0 or l.L < q.s + 60.0: continue
			var bend := absf(angle_difference(l.dir(q.s - 15.0), l.dir(q.s + 25.0)))
			if best.is_empty() or bend < best.bend - 0.05: best = {"bend": bend, "l": l, "s": q.s}
	if best.is_empty(): push_error("no crossing road at %d" % at); return
	var l: DriveLine = best.l
	var s1: float = maxf(8.0, best.s - 85.0)
	bag.crosser = w.traffic.put("hatchback", l, s1, l.speed(s1)); bag.line_at = best.s


## A car on the road that crosses ours here, timed to get there just when the learner does.
func _side_on(at: float) -> void:
	var best := {}
	for l in w.traffic.lines:
		for k in range(-6, 7):
			var p := line.at(at + k)
			var z: Vector3 = l.project(p.x, p.y)
			if z.z < 2.5 and z.x > 80.0 and l.L > z.x + 40.0 and absf(l.at(z.x).z - p.z) < 2.6 and absf(cos(angle_difference(l.dir(z.x), line.dir(at + k)))) < 0.5 and (best.is_empty() or z.z < best.z): best = {"l": l, "s": z.x, "z": z.z}
	if best.is_empty(): push_error("nobody crosses at %d" % at); return
	var secs := (at - s) / 10.0
	var s1: float = best.s
	while secs > 0.0 and s1 > 10.0: s1 -= best.l.speed(s1) * 0.1; secs -= 0.1
	bag.crosser = w.traffic.put("hatchback", best.l, s1, best.l.speed(s1)); bag.line_at = best.s - 3.0


## How many lines that traffic is put on swing round by more than 125 degrees in 12 m, not on a roundabout.
func _round_turns() -> int:
	var used := {}
	for k in w.traffic._cells: for q in w.traffic._cells[k]: used[q[0]] = 1
	var found := 0
	for i in used:
		var l: DriveLine = w.traffic.lines[i]
		var u := 14.0
		while u < l.L - 14.0:
			var turn := 0.0
			for k in 12: turn += angle_difference(l.dir(u - 6.0 + k), l.dir(u - 5.0 + k))
			var p := l.at(u)
			if absf(turn) > 2.2 and not w.road_at(p.x, p.y, p.z).get("ring", false): found += 1; break
			u += 2.0
	return found


## A car waiting at a side road ahead, put there in the way _stage() does it.
func _at_side_road() -> void:
	w.traffic.route = line
	for l in w.traffic.lines:
		for g in l.gives:
			if g.kind != "giveway" or g.s < 20.0 or l.L < g.s + 80.0: continue
			var on: Array = w.traffic._side_roads().filter(func(q): return q.line == l and q.give == float(g.s) and q.at > s + 100.0 and q.at < s + 210.0)
			if on.is_empty(): continue
			var c: DriveTraffic.Car = w.traffic.put("hatchback", l, g.s - 7.0, 1.0)
			c.staged = true; c.out_at = on[0].at; w.traffic._rule = "pulls_out"; w.traffic._rule_t = w.traffic.clock
			return
	push_error("no side road near %d: %s" % [s, w.traffic._side_roads().map(func(q): return int(q.at))])


## A car in front that is about to signal, with nothing to give way to first.
func _turner() -> void:
	var p := line.at(s)
	var best: DriveLine
	var bs := 0.0
	for l in w.traffic.lines:
		for q in l.winks:
			var o: Vector3 = l.at(q[0] - 22.0)
			var r := Vector2(o.x - p.x, o.y - p.y)
			if q[0] < 40.0 or r.length() > 62.0 or r.length() < 14.0 or r.dot(Vector2(sin(line.dir(s)), cos(line.dir(s)))) < 8.0: continue
			if best == null or l.L - q[0] > best.L - bs: best = l; bs = q[0] - 22.0
	if best == null: push_error("nobody turns near %d" % s); return
	w.traffic.put("hatchback", best, bs, best.speed(bs) * 0.8)


## A car just coming onto the roundabout ahead.
func _on_ring() -> void:
	var p := line.at(s)
	var best: DriveLine
	var bs := 0.0
	for l in w.traffic.lines:
		for g in l.gives:
			if g.kind != "ring": continue
			var o: Vector3 = l.at(g.s + 2.0)
			var r := Vector2(o.x - p.x, o.y - p.y)
			if r.length() > 60.0 or r.length() < 15.0 or l.L < g.s + 80.0: continue
			var road: Dictionary = w.road_at(l.at(g.s + 9.0).x, l.at(g.s + 9.0).y, o.z)
			if a.has("trace"): print("ring line ", w.traffic.lines.find(l), " ", g.s, " ", road)
			if not road.get("ring", false) or int(road.lanes) < 2 or float(road.over) > -1.9: continue
			if best == null or l.L - g.s > best.L - bs: best = l; bs = g.s + 2.0
	if best == null: push_error("no two-lane ring near %d" % s); return
	w.traffic.put("hatchback", best, bs, 5.0)


## One more car coming the other way, 100 m or so ahead, if there is room for it.
func _stream() -> void:
	var p := line.at(minf(line.L, s + 130.0))
	if w.traffic.cars.all(func(c): return Vector2(c.x - p.x, c.y - p.y).length() > 16.0): _facing("hatchback", s + 130.0)


## A cyclist some way before this place and four cars behind it, all ahead of the learner.
func _row(at: float) -> void:
	bag.wheels = []
	_on("cyclist", at - 75.0)
	for i in 4: _on("hatchback", at - 95.0 - i * 16.0)


## Every car that is moved over: is there road under its right-hand wheels?
func _wheels() -> void:
	for c in w.traffic.cars:
		if c.kind == "cycle" or c.off < 0.3: continue
		var x: float = c.x + cos(c.dir) * c.hw
		var y: float = c.y - sin(c.dir) * c.hw
		var road: Dictionary = w.road_at(x, y, c.h)
		if (road.is_empty() or road.over > 0.05) and bag.wheels.size() < 5: bag.wheels.append([c.id, snappedf(c.off, 0.1), int(line.project(c.x, c.y).x)]); print("OFF ROAD ", bag.wheels[-1])


## A car just before this narrow place, backing out a little to one side, with nobody coming any more.
func _backing(pin: int) -> void:
	for l in w.traffic.lines:
		for e in l.pins:
			if e.pin != pin or not e.own or e.back < 20.0: continue
			bag.car = w.traffic.put("hatchback", l, e.a - 6.0, 0.0)
			bag.car.back = true; bag.car.off = -0.6; bag.s0 = bag.car.s; bag.far = 0.0; bag.side = 0.0
			return
	push_error("no such narrow place")


## A car coming the other way that has just come through this narrow place's far side, up to the roundabout.
func _at_ring(pin: int) -> void:
	for l in w.traffic.lines:
		for e in l.pins:
			if e.pin == pin and not e.own and l.leave > e.b: w.traffic.put("hatchback", l, e.a + 6.0, 6.0); return
	push_error("no such narrow place")


## Off the roundabout at 3,241 m two ways come together: a cyclist on one, a car a little behind it on the other.
func _join_rider() -> void:
	bag.car = _heading("hatchback", Vector2(-314.5, 81.0), deg_to_rad(-159.0), Vector2(-324.8, 12.5), 7.7)
	bag.bike = _heading("cyclist", Vector2(-338.4, 60.6), deg_to_rad(108.0), Vector2(-323.2, 27.0), 5.4)
	bag.bike.cruise = 5.4


## A vehicle at this place and in this direction, on a line that also goes through the second place.
func _heading(kind: String, p: Vector2, d: float, via: Vector2, v0: float) -> DriveTraffic.Car:
	for l in w.traffic.lines:
		var z: Vector3 = l.project(p.x, p.y)
		var y: Vector3 = l.project(via.x, via.y)
		if z.z < 1.0 and y.z < 1.5 and y.x > z.x and y.x < z.x + 120.0 and cos(angle_difference(l.dir(z.x), d)) > 0.9: return w.traffic.put(kind, l, z.x, v0)
	push_error("no such line")
	return null


## A cyclist standing on the pavement just before a give-way line, and a car beside it waiting at that line.
func _at_line(p: Vector2) -> void:
	for l in w.traffic.lines:
		var z: Vector3 = l.project(p.x, p.y)
		if l.leave < 0.0 or z.z > 4.0 or not l.gives.any(func(g): return g.s > z.x and g.s < z.x + 6.0): continue
		bag.bike = w.traffic.put("cyclist", l, z.x, 0.0)
		bag.bike.kerb = -3.0; bag.bike.ride = -3.0; bag.bike.off = -2.9
		w.traffic.put("hatchback", l, z.x - 0.3, 0.0)
		return
	push_error("no give-way line there")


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
	w.clock = float(now.get("clock", 0.0))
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
