extends SceneTree
## The reward and the marking must agree. Feeds the same head movements to reward_rules.gd and to the
## examiner's real detectors, and checks that nothing praised is then marked as missed.
## godot --headless --xr-mode off --path game -s res://player/test/rewards.gd [-- --runs=100 --seed=1]
const Runs := preload("res://coach/tests/run_tests.gd")      # only its made-up junctions
const LOOKS := ["none", "nolook", "blind", "late"]
const LOOK_HEADS := ["mirrors_signal", "mirrors_direction", "mirrors_speed", "junction_obs", "move_off_safely"]
var bad := 0


class Sheet extends "res://coach/ledger.gd":
	var raw: Array = []          ## every report, before merging
	func report(heading: String, kind: String, severity: String, event: String, root: String, at: Dictionary, why := "") -> void:
		raw.append({"heading": heading, "kind": kind, "event": event, "t": at.t})
		super(heading, kind, severity, event, root, at, why)


class Drive extends "res://coach/tests/sim.gd":
	var rules := RewardRules.new()
	var look := Look.new("user://none.json")
	var got: Array = []          ## [{side, claims, t}]
	var words: Array = []
	var head := Callable()       ## (drive) -> Vector2(yaw, pitch); unset leaves the script's own looks
	func _init(events := [], start := 0.0, mph := 0.0) -> void:
		super(events, start, mph)
		led = Sheet.new()
		det.setup(led, events)
		rules.setup(det)
		led.marked.connect(rules.on_fault)
		rules.look_good.connect(func(side, claims): got.append({"side": side, "claims": claims, "t": t}))
		rules.praise.connect(func(w, waited): words.append([w, waited]))
	func one(target := -999.0, more := {}) -> void:
		if head.is_valid():
			var h: Vector2 = head.call(self)
			more = more.duplicate()
			more.merge({"yaw": h.x, "look": look.target(h.x, h.y)}, true)
		super(target, more)
		rules.tick(det.f)
	## Rewards that the examiner went on to mark as missed.
	func broken() -> Array:
		var out := []
		for g in got: for c in g.claims: for r in led.raw:
			if r.heading == c.heading and r.event == c.event and r.kind in LOOKS and (c.at < 0.0 or (r.t >= c.at and r.t - c.at < 1.5)): out.append([c, r])
		return out
	func heads() -> Array:
		var out := []
		for g in got: for c in g.claims: out.append(c.heading)
		return out


## A head that jumps about: quick and slow looks, in random places, with real turning time.
class Head:
	var rng: RandomNumberGenerator
	var at := Vector2.ZERO
	var goal := Vector2.ZERO
	var left := 0.0
	var rest := 6.0              ## longest time looking ahead
	func next(_d) -> Vector2:
		left -= 1.0 / 30.0
		if left <= 0.0:
			if goal != Vector2.ZERO and rng.randf() < 0.7:
				goal = Vector2.ZERO
				left = rng.randf_range(0.1, rest)
			else:
				goal = Look.TYPICAL.values()[rng.randi_range(0, 4)] + Vector2(rng.randf_range(-12, 12), rng.randf_range(-8, 8))
				left = rng.randf_range(0.03, 0.6)
		at = at.move_toward(goal, rng.randf_range(4.0, 25.0))
		return at


func ok(name: String, yes: bool, extra: Variant = "") -> void:
	print("ok   " if yes else "FAIL ", name, "  ", extra)
	if not yes: bad += 1


## Straight ahead, but at one zone from a to b seconds on the drive's clock.
func glimpse(list: Array) -> Callable:
	return func(d):
		for g in list: if d.t >= g[0] and d.t < g[1]: return g[2]
		return Vector2.ZERO


func move_off(from: float, secs: float, where: Vector2 = Look.TYPICAL.shoulder_r) -> Drive:
	var d := Drive.new()
	d.x.sensible = 15.0           # so that the gentle speed here is not a fault of its own
	d.det.set_parked("left")
	d.head = glimpse([[d.t + from, d.t + from + secs, where]])
	d.go(12.0, 0.0)              # sets off at 12 s
	d.go(6.0, 15.0)
	d.done()
	return d


func _init() -> void:
	looks()
	junctions()
	angles()
	headset_check()
	fuzz()
	print("BAD ", bad)
	quit(bad)


func looks() -> void:
	var d := move_off(11.0, 0.2)
	ok("quick blind spot check before moving is rewarded", d.heads() == ["move_off_safely"] and d.got[0].side == "right", d.got)
	ok("  and not marked", d.led.raw.is_empty(), d.led.raw)
	ok("0.1 s is too short", move_off(11.0, 0.1).got.is_empty())
	d = move_off(13.0, 0.4)
	ok("the same glimpse after moving is not rewarded", d.got.is_empty() and d.led.raw.size() == 1, d.led.raw)
	d = move_off(1.0, 0.5)
	ok("a look 11 s early is not rewarded", d.got.is_empty() and d.led.raw.size() == 1, d.led.raw)
	ok("wrong shoulder is not rewarded", move_off(11.0, 0.4, Look.TYPICAL.shoulder_l).got.is_empty())
	d = Drive.new([], 0.0, 28.0)
	d.head = func(x): return Look.TYPICAL.rear if fmod(x.t, 2.0) < 0.5 else Look.TYPICAL.left if fmod(x.t, 2.0) < 1.2 else Vector2.ZERO
	d.go(60.0)
	ok("looking round for its own sake earns nothing", d.got.is_empty(), d.got.size())
	d = Drive.new([], 0.0, 28.0)
	d.head = glimpse([[d.t + 3.0, d.t + 3.2, Look.TYPICAL.rear]])
	d.go(4.0); d.go(4.0, 15.0); d.go(5.0, 28.0); d.go(8.0, 15.0)
	ok("middle mirror then brake: once, not for the next braking", d.heads() == ["mirrors_speed"], [d.heads(), d.led.raw])
	ok("  the unchecked braking is marked", d.led.raw.size() == 1)
	d = Drive.new([], 0.0, 28.0)
	d.x.look_ok = false
	d.head = glimpse([[d.t + 3.0, d.t + 3.4, Look.TYPICAL.rear]])
	d.go(4.0); d.go(4.0, 15.0)
	ok("nothing while the head is not known", d.got.is_empty())
	d = Drive.new([], 0.0, 28.0)
	d.x.merge({"lanes": 2, "lane": "left"}, true)
	d.head = glimpse([[d.t + 1.5, d.t + 1.7, Look.TYPICAL.right], [d.t + 2.5, d.t + 2.7, Look.TYPICAL.shoulder_r]])
	d.go(2.0); d.x.ind = 1; d.go(2.0); d.x.lane = "right"; d.go(2.0)
	ok("quick check before changing lane", d.heads() == ["mirrors_direction"] and d.broken().is_empty(), d.heads())


func junctions() -> void:
	var one: Dictionary = Runs.RB.duplicate()
	one.lane = "single"
	for c in [["emerge left", Runs.TURN_L], ["emerge right", Runs.TURN_R], ["side left", Runs.SIDE_L], ["roundabout", one]]:
		var d := Drive.new([c[1]])
		d.junction(c[1]); d.go(8.0, 25.0)
		ok("%s done properly" % c[0], d.rules.clean == 1 and d.words.size() == 1 and d.led.raw.is_empty(), [d.words, d.heads(), d.led.raw])
	var r := Drive.new([Runs.RB])
	r.junction(Runs.RB); r.go(8.0, 25.0)
	ok("roundabout with its lane not judged: no general praise", r.words.size() == 1 and not str(r.words[0][0]).ends_with("roundabout"), r.words)
	r = Drive.new([Runs.TURN_L])
	r.junction(Runs.TURN_L, {"stop": 4.0, "stop_with": {"gap": {"clear": false}}}); r.go(8.0, 25.0)
	ok("waiting for a gap is praised", r.rules.waits == 1 and r.words.size() == 1 and r.words[0][1], r.words)
	r = Drive.new([Runs.TURN_L])
	r.x.gap = {"clear": false}
	r.junction(Runs.TURN_L); r.go(8.0, 25.0)
	ok("going when it was not clear is not praised", r.rules.clean == 0 and r.words.is_empty(), r.led.raw)
	for m in [{"no_look": true}, {"signal": "none"}, {"slow_at": 12.0, "roll": 20.0}, {"each": func(a, d, _k): a.x.conflicts = [{"id": 1, "kind": "emerge", "by": "player", "decel": 2.2}] if d < 0.0 and d > -8.0 else []}, {"each": func(a, d, _k): if d < 0.0: a.x.ind = -1}]:
		r = Drive.new([Runs.TURN_L])
		r.junction(Runs.TURN_L, m); r.go(9.0, 25.0)
		ok("fault at the junction: not praised, streak paused %s" % [m.keys()], r.rules.clean == 0 and r.words.is_empty() and r.rules.paused, r.led.raw)
	var far: Dictionary = Runs.TURN_L.duplicate()
	far.merge({"id": "k", "s": 900.0, "sLine": 900.0, "sExit": 912.0}, true)
	var last: Dictionary = far.duplicate()
	last.merge({"id": "l", "s": 1500.0, "sLine": 1500.0, "sExit": 1512.0}, true)
	r = Drive.new([Runs.TURN_L, far, last])
	r.junction(Runs.TURN_L); r.go(8.0, 25.0)
	r.junction(far, {"signal": "none"}); r.go(8.0, 25.0)
	ok("a fault pauses the streak and keeps it", r.rules.clean == 1 and r.rules.paused, r.rules.summary())
	r.junction(last); r.go(8.0, 25.0)
	ok("the next clean one carries on", r.rules.clean == 2 and not r.rules.paused and r.rules.junctions == 3, r.rules.summary())
	var z := Drive.new([Runs.ZEBRA], 200.0, 20.0)
	z.x.peds = {"z": "waiting"}
	z.to(280.0, 10.0); z.to(296.0, 5.0); z.go(4.0, 0.0)
	z.x.peds = {"z": "none"}
	z.go(12.0, 20.0)
	ok("letting someone cross is praised", z.rules.waits == 1 and z.words.size() == 1, [z.words, z.led.raw])


func angles() -> void:
	var l := Look.new("user://none.json")
	for a in [["", 3.7, -40.2], ["left", -8.3, -26.6], ["rear", -29.0, -44.6], ["right", 5.7, -28.1], ["shoulder_l", -11.5, -15.4], ["shoulder_r", -83.4, -24.2]]:
		ok("first headset run, %s is refused" % ("ahead" if a[0] == "" else a[0]), not Look.plausible(a[0], a[1], a[2]))
	l.learn_all({"left": Vector2(-8.3, -26.6), "rear": Vector2(-29.0, -44.6)})
	ok("  so the typical angles stay", l.angles == Look.TYPICAL and not l.complete())
	for k in Look.TYPICAL: ok("typical %s can be learned" % k, Look.plausible(k, Look.TYPICAL[k].x, Look.TYPICAL[k].y))
	ok("mirrors too close together are refused", Look.odd({"left": Vector2(-24, 0), "rear": Vector2(-22, 5)}).size() == 2)
	var f := "user://rewards-test-look-%d.json" % OS.get_process_id()
	for c in [['{"left":[-8.3,-26.6],"rear":[-29.0,-44.6]}', 0], ['{"version":2,"left":[-8.3,-26.6],"rear":[-29,-44.6],"right":[30,-9]}', 1], ['{"version":2,"left":"x","rear":[1]}', 0], ["[]", 0], ['{"left":[-41,-5],"rear":[-24,7],"right":[29,-10],"shoulder_l":[-79,0],"shoulder_r":[75,-3]}', 0]]:
		var w := FileAccess.open(f, FileAccess.WRITE)
		w.store_string(c[0])
		w.close()
		l = Look.new(f)
		ok("saved file keeps only what can be right", l.measured.size() == c[1] and not l.complete() and FileAccess.get_file_as_string(f) == c[0], [l.measured, l.ignored])
	l = Look.new("user://none.json")
	l.learn_all({"left": Vector2(-41, -5), "rear": Vector2(-24, 7), "right": Vector2(29, -10), "shoulder_l": Vector2(-79, 0), "shoulder_r": Vector2(75, -3)})
	l.file = f
	l.save()
	ok("good angles are saved and read back", l.complete() and Look.new(f).complete() and Look.new(f).angles.left == Vector2(-41, -5))
	var before := FileAccess.get_file_as_string(f)
	l.keep = false
	l.learn("left", -50, -5); l.save()
	ok("tests never write the player's file", FileAccess.get_file_as_string(f) == before)
	DirAccess.remove_absolute(f)


## The headset check itself, fed head angles for each step: [ahead, left, rear, right, shoulder_l, shoulder_r].
func check(heads: Array) -> Array:
	var c := LearnCoach.new()
	var said := []
	c.car = PlayerCar.new()
	c.in_vr = true
	c.look = Look.new("user://none.json")
	c.look.keep = false
	c.say.connect(func(x): said.append(x))
	c.finished.connect(func(r): said.append(r.fix))
	c._next(LearnCoach.LOOK_STAGE)
	for i in 90 * 120:
		if c.done: break
		var h: Vector2 = heads[c.stage - LearnCoach.LOOK_STAGE]
		c.car.head_yaw = h.x
		c.car.head_pitch = h.y
		c.t += 1.0 / 90.0
		c._glance(1.0 / 90.0)
	var out := [c.done, c.look, said]
	c.car.free()
	c.free()
	return out


func headset_check() -> void:
	var bad_run := [Vector2(3.7, -40.2), Vector2(-8.3, -26.6), Vector2(-29.0, -44.6), Vector2(5.7, -28.1), Vector2(-11.5, -15.4), Vector2(-83.4, -24.2)]
	var r := check(bad_run)
	ok("the first headset run again: nothing is kept", r[0] and r[1].measured.is_empty() and r[1].angles == Look.TYPICAL, r[2])
	bad_run[0] = Vector2(1.0, -5.0)
	r = check(bad_run)
	ok("same looks after a good straight ahead: still nothing", r[0] and r[1].measured.is_empty(), r[1].measured)
	r = check([Vector2(1, -6), Vector2(-40, -8), Vector2(-22, 4), Vector2(30, -12), Vector2(-80, -5), Vector2(78, -5)])
	ok("a good run is kept", r[0] and r[1].complete(), r[2])
	ok("head, not eyes, is said once", r[2].filter(func(x): return "eyes" in x).size() == 1)


## Random heads, signals, speeds, stops and tracking losses through every kind of junction.
func fuzz() -> void:
	var runs := 100
	var from := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="): runs = int(a.substr(7))
		if a.begins_with("--seed="): from = int(a.substr(7))
	var rewarded := {}
	var missed := {}
	var wrong := []
	for h in LOOK_HEADS:
		rewarded[h] = 0
		missed[h] = 0
	for n in runs:
		var rng := RandomNumberGenerator.new()
		rng.seed = from + n
		var kinds := [Runs.TURN_L, Runs.TURN_R, Runs.SIDE_R, Runs.SIDE_L, Runs.RB]
		for m in [{"turn": "right", "signalOn": "right"}, {"turn": "left", "signalOn": "left", "sPrev": 300.0, "sExit": 318.0}, {"mini": true, "sPrev": 304.0, "sExit": 312.0}]:
			var x: Dictionary = Runs.RB.duplicate()
			x.merge(m, true)
			kinds.append(x)
		var events := []
		for i in 3:
			var e: Dictionary = kinds[rng.randi_range(0, kinds.size() - 1)].duplicate()
			e.id = "j%d" % i
			for k in ["s", "sLine", "sPrev", "sExit"]: if e.has(k): e[k] += i * 420.0
			events.append(e)
		var d := Drive.new(events)
		var h := Head.new()
		h.rng = rng
		h.rest = [4.0, 12.0, 40.0][n % 3]
		if n % 3 == 2: h.left = 12.0
		d.head = h.next
		var each := func(a, _dist, _k):
			if rng.randf() < 0.01: a.x.ind = rng.randi_range(-1, 1)
			if rng.randf() < 0.002: a.x.look_ok = false
			elif rng.randf() < 0.05: a.x.look_ok = true
		for e in events:
			d.det.set_parked("left" if rng.randf() < 0.7 else "right")
			d.go(rng.randf_range(0.5, 10.0), 0.0)
			d.go(3.0, 15.0)
			d.x.merge({"lanes": 2, "lane": "left"}, true)
			for i in 3:
				d.x.ind = rng.randi_range(-1, 1)
				d.go(rng.randf_range(0.5, 4.0), rng.randf_range(12.0, 40.0))
				d.x.lane = ["left", "right"][rng.randi_range(0, 1)]
				if rng.randf() < 0.3: d.det.ask_stop("n%d" % i)
			d.x.erase("lane")
			d.det.stopping = {}
			var m := {"mph": rng.randf_range(18.0, 40.0), "signal_at": rng.randf_range(10.0, 90.0), "each": each}
			if rng.randf() < 0.3: m.stop = rng.randf_range(1.0, 9.0)
			d.junction(e, m)
		d.done()
		for x in d.heads(): rewarded[x] += 1
		for r in d.led.raw: if r.heading in missed and r.kind in LOOKS: missed[r.heading] += 1
		for b in d.broken(): wrong.append([from + n, b])
	print("%d random drives. Rewarded: %s. Marked as missed: %s" % [runs, rewarded, missed])
	for h in LOOK_HEADS: ok("%s was both rewarded and marked somewhere" % h, rewarded[h] > 0 and missed[h] > 0)
	ok("no rewarded look was ever marked as missed", wrong.is_empty(), wrong.slice(0, 4))