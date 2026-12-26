extends "res://world/drive_test.gd"
## A careful stand-in learner drives the real route with real traffic, and the examiner marks it. It should get no faults.
## -- --scene=rio-10 --from=0 --to=2000 [--do=redlight|nolook|nosignal|fast]
## [--seat=usual|high|low|close|back|across --glass=usual|good|bad|old --car=celica|automatic]: looks with a real head from
## that seat, with the game's own setup.gd, mirrors.gd and look.gd (needs game/setup/connect.patch). usual: "Set them for me";
## good: a little off; bad: no use; old: set, then the seat moved. --fiddle turns them in the yard. --stuck leaves place() out.
class Learner extends Stand:
	var accel := 0.0
	var lateral_accel := 0.0
	var steer := 0.0
	var brake := 0.0
	var throttle := 0.0
	var indicator := 0
	var look_target := ""
	var head_yaw := 0.0
	var head_pitch := -5.0
	var look_ok := true
	var hands := 2
	var mirrors_bad := {}
	var adjusting := false
	var hold := false
	var body: Node3D
	var speed_mph: float:
		get: return absf(speed) * 2.23694
	var enabled := true
	var gearbox: Object

## A careful manual driver's gears and pedals, for --manual. The real gearbox is tested in gear_run.gd.
class Hands:
	extends RefCounted
	const TOP := [0.0, 4.5, 8.5, 12.5, 17.0, 99.0]     # m/s where the next gear goes in
	const RATE := [0.0, 560.0, 300.0, 205.0, 150.0, 122.0]  # rpm for each m/s
	var me: Object
	var gear := 0
	var busy := 0.0
	var still := 0.0
	func tick(dt: float) -> void:
		busy -= dt
		still = still + dt if me.speed < 0.1 else 0.0
		me.throttle = 0.0 if me.accel < -0.2 or still > 0.0 else 0.35
		var want := gear
		if still > 1.0: want = 0
		elif me.speed > 0.05 or still > 0.0:
			if gear == 0: want = 1
			elif me.speed > TOP[gear]: want = gear + 1
			elif gear > 1 and me.speed < TOP[gear - 1] * 0.8 and not (me.accel < -0.5 and me.speed > 3.0): want = gear - 1 if me.speed > 3.0 else 1
		if want != gear and busy <= 0.0:
			gear = want
			busy = 0.7
	func coach_frame() -> Dictionary:
		var down: bool = busy > 0.0 or (me.speed < 2.5 and me.accel < -0.1)
		return {"help": "real", "learner": {"clutch": true, "gears": true, "handbrake": true, "start": true}, "gear": gear, "gears": 6, "rpm": maxf(800.0, RATE[gear] * me.speed), "clutch": 1.0 if down else 0.0, "handbrake": still > 1.0, "running": true, "hill_hold": false, "lug_rpm": 1100.0, "high_rpm": 5500.0, "sensible": [1, 6]}

## Just enough of main.gd and the headset for the real game/setup/setup.gd to run without a headset.
class Rig:
	extends Node3D
	var seat := Vector3.ZERO
	var first := Vector3.ZERO
	var camera := Camera3D.new()
	var menu_open := false
	var origin: Node3D
	func eye() -> Vector3: return first + seat
	func move_seat(d: Vector3) -> void: seat = (seat + d).clamp(Vector3(-0.12, -0.2, -0.3), Vector3(0.12, 0.12, 0.08))      # vr_rig.gd, with the Celica's roof

class Dash:
	extends Node
	var art: Node3D
	var pivot := Node3D.new()
	func _init() -> void: add_child(pivot)

class Main:
	extends Node
	const State := {"DRIVE": 1}
	var state := 1
	var car: Node3D
	var rig: Node3D
	var mirrors: Node3D
	var cockpit := Dash.new()
	var args := {}
	func _testing() -> bool: return true

## A head in a seat, with the game's own setup.gd, mirrors.gd and look.gd. It turns to where each mirror really is from
## there, as far as this person turns it and not very exactly.
class Head:
	extends Node3D
	const SEATS := {"usual": Vector3.ZERO, "high": Vector3(0, 0.1, 0), "low": Vector3(0, -0.2, 0), "close": Vector3(0, 0, -0.3), "back": Vector3(0, 0, 0.08), "across": Vector3(-0.12, 0, -0.1)}
	const SHARE := {"left": 0.8, "rear": 0.6, "right": 0.75}
	var look: Object
	var main := Main.new()
	var set_up: Node
	var stuck := false
	var fiddle := false
	var clock := 0.0
	var busy := 0.0
	func setup(me: Node3D, car: String, seat: String, glass: String) -> void:
		me.body = self
		main.car = me
		main.rig = Rig.new()
		main.rig.add_child(main.rig.camera)
		main.cockpit.art = load("res://art/cockpit.gd").new(car)
		main.mirrors = load("res://player/mirrors.gd").new()
		main.mirrors.set_process(false)
		add_child(main); add_child(main.cockpit); add_child(main.rig); add_child(main.cockpit.art); add_child(main.mirrors)
		main.rig.first = main.cockpit.art.eye().origin
		main.mirrors.setup(main.rig.camera, main.cockpit.art)
		look = load("res://player/look.gd").new("user://none.json")
		look.keep = false
		var first: Dictionary = main.mirrors.where(main.rig.eye())
		for id in first: look.learn(id, first[id].x * SHARE[id], first[id].y * SHARE[id])      # the headset check, in the usual seat
		look.learn("shoulder_l", -88.0, -4.0); look.learn("shoulder_r", 82.0, -4.0)
		look.place(first)
		set_up = load("res://setup/setup.gd").new()
		add_child(set_up)
		set_up.attach(main)
		var was := {}
		if glass == "old": put({"left": Vector2.ZERO, "rear": Vector2.ZERO, "right": Vector2.ZERO})        # set in the usual seat, then the seat moves
		main.rig.move_seat(SEATS[seat])
		set_up._process(0.01)
		if glass == "good": put({"left": Vector2(1.5, -1), "rear": Vector2(-2, 1.5), "right": Vector2(-1.5, 1)})
		if glass == "bad": put({"left": Vector2(0, 99), "rear": Vector2(20, 12), "right": Vector2(0, -99)})
		for id in ["left", "rear", "right"]: was[id] = [set_up.angles(id), "good" if set_up.good(id) else set_up.why(id)]
		print("  GLASS seat ", main.rig.seat, " ", was)
	## Turned by the driver, so and so many degrees from just right.
	func put(by: Dictionary) -> void:
		for id in by: set_up._put(id, set_up.best(id) + by[id])
		set_up.all[set_up.kind].own = true
	func turn(me: Object, to: String, dt: float) -> void:
		clock += dt
		if fiddle and clock < 3.5: set_up.nudge("left" if clock < 2.0 else "rear", Vector2(sin(clock * 3.0), 0.0) if clock < 3.0 else Vector2.ZERO, dt)       # still setting them in the yard
		if fiddle and clock < 6.0 and me.adjusting: busy += dt
		var there: Dictionary = main.mirrors.where(main.rig.eye())
		if not stuck: look.place(there)
		var goal := Vector2(6.0 * sin(clock * 0.9), 3.0 * sin(clock * 0.6))                          # watching the road is never quite still
		if there.has(to): goal = there[to] * SHARE[to] * (1.0 + 0.1 * sin(clock * 1.7)) + Vector2(0, 2.0 * sin(clock * 2.3))
		elif to != "": goal = Vector2(-88 if to == "shoulder_l" else 82, -4)
		var now := Vector2(me.head_yaw, me.head_pitch).lerp(goal, 1.0 - exp(-dt * 16.0))
		me.head_yaw = now.x; me.head_pitch = now.y
		me.look_target = look.target(now.x, now.y)
		if to != "" and me.look_target == to: hits[to] = hits.get(to, 0) + 1
		tries[to] = tries.get(to, 0) + 1
	var hits := {}
	var tries := {}

var head: Head
var coach: Node
var faults := []
var lines := []
var goods := []
var old_v := 0.0
var old_dir := 0.0
var clock := 0.0
var halt := 0.0
var bad := ""
var over := false

func _init() -> void: me = Learner.new()

func _physics_process(dt: float) -> void:
	if n == 0 or line == null or not w.track or w.track.s < 0.0 and clock == 0.0: return
	if coach == null:
		bad = a.get("do", "")
		coach = load("res://coach/coach.gd").new()
		add_child(coach)
		coach.set_physics_process(false)
		coach.say.connect(func(x): lines.append("%d %s" % [s, x]))
		coach.fault.connect(func(q): faults.append("%d %s %s/%s %s %s" % [q.s, q.severity, q.heading, q.kind, q.place, q.why]))
		coach.good.connect(func(k, id): goods.append("%d %s %s" % [s, k, id]))
		coach.finished.connect(func(r): over = true; print("RESULT ", r.passed, " ", r.why, " chances ", JSON.stringify(r.headings.map(func(h): return [h.id, h.chances, h.missed, h.unsure] if h is Dictionary else h))))
		var lv := {"seed": 3, "emergency": a.has("em"), "controls": [], "exam": a.has("exam")}
		if s > 50.0: lv.from_s = s
		coach.start(lv, me, w)
		if a.has("seat") or a.has("glass"):
			head = Head.new()
			add_child(head)
			head.global_position = Vector3(0, -500, 0)
			head.stuck = a.has("stuck")
			head.fiddle = a.has("fiddle")
			head.setup(me, a.get("car", "celica"), a.get("seat", "usual"), a.get("glass", "usual"))
		if a.has("rule"):          # --rule=pulls_out: other drivers break this one often. --rule=none: nobody does
			w.traffic.rule_breakers = a.rule != "none"
			w.traffic.only_rule = str(a.rule)
			w.traffic.rule_every = Vector2(6, 12)
			w.traffic._rule_t = 3.0
	clock += dt
	_act()
	if a.has("manual"):
		if me.gearbox == null: me.gearbox = Hands.new(); me.gearbox.me = me
		me.gearbox.tick(dt)
	coach.last_frame = coach.adapter.frame(dt)
	coach.step(coach.last_frame)
	if a.has("watch") and int(clock * 90) % 15 == 0:
		var z: Dictionary = coach.last_frame
		print("  W s=%.1f mph=%.1f lat=%.2f ind=%d wrong=%s lane=%s/%s lim=%s sens=%s gap=%s sig=%s cut=%s" % [z.get("s", -1), z.v * 2.237, z.get("lat", 9), z.ind, z.get("wrong_side"), z.get("lane"), z.get("lanes"), z.get("limit"), z.get("sensible"), z.get("gap"), z.get("signals"), z.get("hazards")])
	if a.has("trace"):
		var q: Dictionary = coach.last_frame
		if q.get("wheels_up", 0) > 0 and int(clock * 90) % 30 == 0: print("  UP ", s, " wheels ", q.wheels_up, " lat ", q.get("lat"), " kerb ", q.get("kerb_gap"), " ", q.get("kerb_gap_r"), " road ", w.track.road)
		for c in q.get("conflicts", []): print("  CONF ", s, " ", c, " lat ", q.get("lat"), " wrong ", q.get("wrong_side"), " entry ", w.traffic.last_entry)
		if int(clock * 90) % 900 == 0: print("  AT t=%d s=%d v=%.1f halt=%.1f parked=%s stop=%s em=%s man=%s blocked=%s lead=%s track=%.1f" % [clock, s, v, halt, coach.detectors.parked, coach.detectors.stopping, coach.examiner._em.get("step", ""), coach.examiner._man.get("step", ""), q.get("blocked"), q.get("lead"), w.track.s])
	var stopping: bool = coach.running and (not coach.detectors.stopping.is_empty() or (not coach.examiner._man.is_empty() and bad != "leave") or clock < 4.0 or s > line.L - 45.0 or not coach.detectors.estop.is_empty())
	if stopping: halt = 4.0
	else: halt -= dt
	if halt > 0.0:
		if v < 0.1 and coach.examiner._man.has("step") and coach.examiner._man.step == "go": coach.examiner._man = {}; coach.detectors.man = {}   # parking is tested on its own
		v = move_toward(v, 0.0, (7.5 if not coach.detectors.estop.is_empty() else 2.0) * dt)
		s += v * dt
		me.speed = v
		var p := line.at(s)
		me.global_transform = DriveWorld.pose(p.x, p.y, p.z, line.dir(s))
	else: super(dt)
	var d := line.dir(s)
	me.accel = lerpf(me.accel, (v - old_v) / dt, 0.1)
	me.brake = 0.3 if v < old_v - 0.001 else 0.0
	me.lateral_accel = lerpf(me.lateral_accel, angle_difference(old_dir, d) / dt * v, 0.03) if clock > 0.5 else 0.0
	old_v = v
	old_dir = d
	if over or (n == 0) or s > float(a.get("to", 1e9)) - 13.0:
		print("MARKED s=%d t=%d counters=%s" % [s, clock, coach.ledger.counters()])
		for q in faults: print("  FAULT ", q)
		for q in lines: print("  SAID ", q)
		for q in goods: print("  GOOD ", q)
		if head: print("  HEAD ", head.hits, " of ", head.tries, " bad ", me.mirrors_bad, " adjusting for ", snappedf(head.busy, 0.1), " s")
		print("  NOTES ", coach.ledger.result().notes.map(func(q): return q.text))
		print("  BROKEN ", w.traffic.broken.map(func(q): return "%s@%d" % [q.rule, q.s]))
		print("  SPOTS ", coach.hotspots.spots.map(func(h): return "%s@%d" % [h.id, h.s]))
		for q in coach.ledger.faults: if q.has("fix"): print("  FIX ", q.show, " -> ", q.fix)
		var un := {}
		for q in coach.ledger.result().couldnt_tell: un[str(q)] = 1
		print("  UNSURE ", un.keys().filter(func(k): return not k.contains("did not come up")))
		get_tree().quit()
		n = 0

## Head and indicator of someone careful.
func _act() -> void:
	var beat := int(clock * 1.6) % 5
	me.look_target = ["rear", "right", "left", "shoulder_r", "shoulder_l"][beat]
	if bad == "nolook": me.look_target = ""
	if head: head.turn(me, me.look_target, 1.0 / Engine.physics_ticks_per_second)
	else: me.head_yaw = [0.0, 45.0, -45.0, 80.0, -85.0][beat] if bad != "nolook" else 0.0
	me.indicator = 1 if coach.detectors.parked else 0
	var nose: float = s + 2.1
	for e in coach.detectors.events:
		if e.kind not in ["turn", "roundabout"]: continue
		var at := float(e.sLine)
		var out := float(e.sExit)
		if nose < at - 65.0: break
		if nose > out: continue
		var on := str(e.get("signalOn", "none"))
		if e.kind == "roundabout" and on != "left" and nose > float(e.sPrev) + (0.0 if out - float(e.sPrev) > 12.0 else -6.0): on = "left"
		me.indicator = {"left": -1, "right": 1}.get(on, 0)
		break
	if bad == "nosignal": me.indicator = 0
	if bad == "wrongsignal" and me.indicator == 1: me.indicator = -1
