extends SceneTree
## Head angles, the headset check, and the examiner's praise against its own marking: random heads through
## every kind of junction, and nothing praised may then be marked as missed.
## godot --headless --xr-mode off --path game -s res://player/test/rewards.gd [-- --runs=100 --seed=1]
const Runs := preload("res://coach/tests/run_tests.gd")      # only its made-up junctions
var bad := 0


class Drive extends "res://coach/tests/sim.gd":
	var look := Look.new("user://none.json")
	var head := Callable()       ## (drive) -> Vector2(yaw, pitch)
	func one(target := -999.0, more := {}) -> void:
		if head.is_valid():
			var h: Vector2 = head.call(self)
			more = more.duplicate()
			more.merge({"yaw": h.x, "look": look.target(h.x, h.y)}, true)
		super(target, more)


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


func _init() -> void:
	angles()
	headset_check()
	fuzz()
	print("BAD ", bad)
	quit(bad)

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
	var praised := {}
	var missed := {}
	var wrong := []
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
		for x in d.done(): if x.begins_with("CONTRADICTION"): wrong.append([from + n, x])
		for q in d.goods: praised[q[0]] = praised.get(q[0], 0) + 1
		for r in d.led.faults: if r.kind in ["none", "nolook", "blind", "late"]: missed[r.heading] = missed.get(r.heading, 0) + 1
	print("%d random drives. Praised: %s. Marked as missed: %s" % [runs, praised, missed])
	for k in ["mirror", "junction", "blind_spot", "clean_junction", "clean_roundabout"]: ok("%s was praised somewhere" % k, praised.has(k))
	for h in ["mirrors_signal", "mirrors_direction", "mirrors_speed", "junction_obs", "move_off_safely"]: ok("%s was marked somewhere" % h, missed.has(h))
	ok("nothing praised was ever marked as missed", wrong.is_empty(), wrong.slice(0, 4))
