extends SceneTree
## Signalling as in a real car, with made-up sloppy hands: an open hand on the stalk, passes that must do nothing,
## fingers flicked from the rim, and the signal that clicks off as the wheel comes back.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/signal.gd -- --simvr --mute --nosave [--manual] [--seed=1] [--only=push,pass,rim,cancel]
var main; var rig; var car; var cockpit; var bad := 0
var st := {}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var rng := RandomNumberGenerator.new()
var arg := {}
var log := []
const LAP := Vector3(0.24, 0.62, -0.02)
const RIGHT_OUT := Vector3(0.72, 0.70, -0.02)
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x)); if not c: bad += 1
func frame() -> void:
	rig.sim_state = st
	for i in 2:
		var shake := Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.0004
		rig.hands[i].global_transform = car.body.global_transform * Transform3D(turn[i], at[i] + shake)
	await process_frame
func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)): await frame()
## One movement of an arm: gathers speed and slows down, bends a little.
func go_to(to: Vector3, secs: float, bend := Vector3.ZERO, tilt := Basis.IDENTITY, squeeze_at := -1.0) -> void:
	var a := at[0]; var b0 := turn[0]; var n := maxi(2, roundi(secs * 90.0))
	for k in n:
		var x := (k + 1.0) / n
		var s := x * x * x * (10.0 - 15.0 * x + 6.0 * x * x)
		at[0] = a.lerp(to, s) + bend * sin(PI * s)
		if tilt != Basis.IDENTITY: turn[0] = b0.slerp(tilt, s)
		if squeeze_at >= 0.0 and x >= squeeze_at: st.grip[0] = 1.0
		await frame()
func r(a: float, b: float) -> float: return rng.randf_range(a, b)
func jog(m: float) -> Vector3: return Vector3(r(-m, m), r(-m, m), r(-m, m))
func hand() -> Basis: return Basis.from_euler(Vector3(r(-0.35, 0.2), r(-0.3, 0.3), r(-0.4, 0.4))) * FIST
func rim(deg: float, z := 0.0) -> Vector3:
	return cockpit.pivot.transform * Vector3(sin(deg_to_rad(deg)) * 0.185, cos(deg_to_rad(deg)) * 0.185, z)
func up() -> Vector3: return cockpit.stalk_up()
## Where the hand must be for its fingers to lie `high` over the stalk.
func over(high: float, b: Basis) -> Vector3:
	return cockpit.stalk_point(r(0.75, 1.05)) - b * StalkTouch.FINGER * r(0.6, 1.0) + up() * high
func clear(ind := 0) -> void:
	if rig.controls.rest and not arg.has("alone"): at[1] = rim(60, 0.03)       # as they drive: the right hand rests on the wheel
	st.grip[0] = 0.0; at[0] = LAP + rig.low; turn[0] = FIST; car.input.indicator = ind; await wait(0.25)
	log.clear()

func go() -> void:
	await create_timer(1.0).timeout
	rng.seed = int(arg.get("seed", "1"))
	rig = main.rig; car = main.car; cockpit = main.cockpit
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [LAP, RIGHT_OUT]; turn = [FIST, FIST]; rig.sim_state = st
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	main.start_level("learn"); while main._starting or main.state != 1: await process_frame
	if main.coach: main.coach.set_physics_process(false)
	rig.controls._grip_seen[0] = true
	rig.controls.moved.connect(func(i, v): log.append([i, v]))
	print("car: ", cockpit.kind)
	car.hold = true
	var only: String = arg.get("only", "push,pass,rim,cancel,both")
	if "push" in only: await pushes(arg.has("quick"))
	if "pass" in only: await passes()
	if "rim" in only: await flicks()
	if "both" in only: await by_hand()
	if "cancel" in only: await cancels()
	print("BAD ", bad); quit(bad)

## --- an open hand
func pushes(quick := false) -> void:
	var good := 0; var n := 120; var lost := {}; var wrong := 0
	for k in n:
		var way := 1 if k % 2 else -1
		var kind: String = ["rim", "lap", "swipe", "slow"][(k / 2) % 4]
		await clear()
		var b := hand()
		if kind == "rim":            # driving, lets go of the rim, straight on to the stalk
			await go_to(rim(r(-85, -55)) + jog(0.01), 0.4, Vector3.ZERO, b, 0.9); await wait(0.2); st.grip[0] = 0.0; await wait(r(0.0, 0.1))
			await go_to(over(r(0.0, 0.03) * -way, b) + jog(0.008), r(0.18, 0.35), cockpit.pivot.basis.z * (r(0.0, 0.03) if way < 0 else r(0.03, 0.055))); await wait(r(0.0, 0.15))
		elif kind == "lap":          # up from the lap, rests there, pushes
			await go_to(over(r(0.0, 0.03) * -way, b) + jog(0.008), r(0.4, 0.7), Vector3(-0.04, 0, 0.04), b); await wait(r(0.08, 0.5))
		elif kind == "swipe":        # no stop between arriving and pushing
			await go_to(over(r(0.03, 0.05) * -way, b), r(0.3, 0.5), Vector3(-0.05, 0, 0.05), b)
		else:
			await go_to(over(r(0.0, 0.02) * -way, b), 0.5, Vector3.ZERO, b); await wait(0.2)
		var secs := r(0.35, 0.6) if kind == "slow" else r(0.12, 0.30)
		await go_to(at[0] + up() * way * r(0.03, 0.065) + jog(0.012), secs)
		var after := r(0.0, 0.5); await wait(after)
		match rng.randi_range(0, 2):
			0: await go_to(rim(r(-85, -55)), r(0.2, 0.4), Vector3.ZERO, FIST, 0.95 if rng.randf() < 0.7 else -1.0)
			1: await go_to(LAP + rig.low + jog(0.05), r(0.35, 0.6))
			2: pass
		await wait(0.35)
		if car.indicator == -way: wrong += 1
		if car.indicator == way: good += 1
		else: lost[kind] = lost.get(kind, []) + [[way, snappedf(secs, 0.01), log.duplicate()]]
	ok("sloppy pushes that signal the right way: %d of %d" % [good, n], good >= n * 0.95, lost)
	ok("of the rest, the wrong way: %d" % wrong, wrong <= 1)
	if quick: return
	# still on when the hand is gone, and once more the other way
	await clear(); await push(-1); ok("down is left", car.indicator == -1 and log == [["stalk", -1]], log); await go_to(LAP + rig.low, 0.4); await wait(1.0); ok("stays on without the hand", car.indicator == -1)
	log.clear(); await push(1); ok("a push back the other way: off", car.indicator == 0 and log == [["stalk", 0]], log)
	await go_to(LAP + rig.low, 0.4); await push(1); ok("up is right", car.indicator == 1); await go_to(LAP + rig.low, 0.4); await push(1); ok("up again: still right", car.indicator == 1)
	log.clear(); await go_to(LAP + rig.low, 0.4); await push(-1, 0.075); ok("a long push goes through the middle to the left", car.indicator == -1, log)
	# the stalk goes with the hand
	await clear(); var b := FIST; at[0] = over(0.02, b); await wait(0.3); go_to(at[0] - up() * 0.04, 0.3); await create_timer(0.0).timeout
	var least := 0.0
	for k in 40: await process_frame; least = minf(least, cockpit.stalk_at if not cockpit.stalk_free else 0.0)
	ok("the stalk goes down with the hand", least < -0.5, least); await wait(0.3); ok("and is let go of", cockpit.stalk_free)
	# every push of 40 undone
	var off := 0
	for k in 40:
		var way := 1 if k % 2 else -1
		await clear(-way); await push(way, r(0.028, 0.045)); if car.indicator == 0: off += 1
	ok("pushes back to the middle: %d of 40" % off, off >= 38)
	# right hand steering, moving
	await clear(); car.hold = false; car.speed = 6.0; at[1] = rim(60); await wait(0.1); st.grip[1] = 1.0; await wait(0.2); await push(1)
	ok("the right hand still steers", car.indicator == 1 and rig.grab.held[1], [car.indicator, rig.grab.held]); st.grip[1] = 0.0; at[1] = RIGHT_OUT; car.speed = 0.0; car.hold = true
func push(way: int, far := 0.04) -> void:
	await go_to(over(-0.012 * way, FIST), 0.4, Vector3(-0.05, 0, 0.05), FIST); await wait(0.2); await go_to(at[0] + up() * way * far, 0.2); await wait(0.3)

## --- hands on their way somewhere
func passes() -> void:
	var screen: Vector3 = cockpit.to_local(cockpit.glass.global_position) if cockpit.get("glass") else Vector3(0.0, 0.80, -0.48)
	var lever: Vector3 = Vector3(0.0, 0.66, -0.20) + rig.low * 0.3
	var brake: Vector3 = Vector3(0.02, 0.58, -0.02)
	var kinds := ["lap>rim", "rim>lap", "rim>lever", "lever>rim", "rim>screen", "screen>rim", "rim>brake", "brake>rim", "shift", "past"]
	var n := 200; var wrong := {}; var count := 0
	for k in n:
		var kind: String = kinds[k % kinds.size()]
		await clear()
		var was: int = [0, 0, -1, 1][(k / 10) % 4]; car.input.indicator = was; car.indicator = was; car._ind_dir = was; log.clear()
		var places := {"lap": LAP + rig.low, "rim": rim(r(-100, -45), r(-0.01, 0.02)), "lever": lever, "screen": screen, "brake": brake}
		if kind == "past":           # across the stalk itself, any way
			var c: Vector3 = cockpit.stalk_point(r(0.6, 1.1)); var d := Vector3(r(-1, 1), r(-1, 1), r(-0.4, 0.4)).normalized() * r(0.16, 0.30)
			at[0] = c - d + jog(0.03); turn[0] = hand(); await wait(0.1); await go_to(c + d + jog(0.03), r(0.25, 0.7))
		elif kind == "shift":        # takes the rim somewhere else
			at[0] = rim(r(-100, -45)); turn[0] = hand(); await wait(0.1); st.grip[0] = 1.0; await wait(0.2); st.grip[0] = 0.0; await go_to(rim(r(-110, -40)), r(0.15, 0.35), cockpit.pivot.basis.z * r(0.0, 0.03)); await wait(r(0.0, 0.08)); st.grip[0] = 1.0
		else:
			var ab := kind.split(">"); var a: Vector3 = places[ab[0]] + jog(0.02); var z: Vector3 = places[ab[1]] + jog(0.02)
			at[0] = a; turn[0] = hand(); await wait(0.12)
			if ab[0] == "rim": st.grip[0] = 1.0; await wait(0.2); st.grip[0] = 0.0; await wait([0.0, 0.0, 0.1, 0.4][rng.randi_range(0, 3)])
			await go_to(z, r(0.3, 0.8), Vector3(r(-0.03, 0.03), r(-0.02, 0.05), r(0.0, 0.06)), hand())
			if rng.randf() < 0.5: await go_to(at[0] + jog(0.022), r(0.1, 0.25))         # finds its place
			if ab[1] == "rim" and rng.randf() < 0.8: await wait(r(0.0, 0.3)); st.grip[0] = 1.0
		await wait(0.45)
		if not log.is_empty() or car.indicator != was: count += 1; wrong[kind] = wrong.get(kind, []) + [log.duplicate()]
	ok("passing hands that signalled: %d of %d" % [count, n], count == 0, wrong)
	# turning the wheel past the stalk with the hand on it
	var before := log.size()
	for k in 60:
		rig.grab.let_go(); rig.grab.reset(); rig.controls.resting.reset()
		await clear(); at[0] = rim(r(-95, -60)); turn[0] = hand(); await wait(0.1); st.grip[0] = 1.0; await wait(0.15)
		var a := rad_to_deg(atan2((cockpit.pivot.transform.affine_inverse() * at[0]).x, (cockpit.pivot.transform.affine_inverse() * at[0]).y)); var d: float = [-40.0, -15.0, -8.0, 8.0, 15.0, 40.0][k % 6]
		var tilt := r(-0.21, 0.21)
		for q in 25: at[0] = rim(a + d * (q + 1) / 25.0); turn[0] = Basis(Vector3.RIGHT, tilt / 25.0) * Basis(cockpit.pivot.basis.z, deg_to_rad(-d / 25.0)) * turn[0]; await frame()
		await wait(0.3); if not log.is_empty(): before += 100; print("   steering ", k, " d ", d, " ", log, " held ", rig.grab.held, " wheel ", rig.grab.angle)
		st.grip[0] = 0.0; rig.grab.reset()
	ok("steering with the hand by the stalk never signals", before < 100, before)

## --- fingers from the rim, L1 still holding
func flicks() -> void:
	var good := 0; var n := 40; var lost := []; var moved := 0.0
	for k in n:
		var way := 1 if k % 2 else -1
		await clear(); at[0] = rim(r(-88, -70)) - up() * (0.035 if way > 0 else 0.0); turn[0] = Basis(Vector3.RIGHT, r(0.0, 0.15) - 0.25 * way) * FIST; await wait(0.1); st.grip[0] = 1.0; await wait(0.3)
		var a: float = rig.grab.angle
		await go_to(at[0] + jog(0.003), r(0.15, 0.3), Vector3.ZERO, Basis(Vector3.RIGHT, 0.55 * way) * turn[0]); await wait(0.3)
		moved = maxf(moved, absf(rig.grab.angle - a)); if car.indicator == way and rig.grab.held[0]: good += 1
		else: lost.append([way, log.duplicate(), rig.grab.held[0]])
		st.grip[0] = 0.0; rig.grab.reset()
	ok("fingers flicked from the rim: %d of %d, wheel moved %.1f deg at most" % [good, n, moved], good >= 34, lost)

## --- the old ways still work
func by_hand() -> void:
	await clear(); var home: Vector3 = cockpit.stalk_point(0.9) - cockpit.pivot.basis.z * 0.015
	at[0] = home; await wait(0.2); st.grip[0] = 1.0; await wait(0.1); ok("squeeze takes the stalk", rig.controls.held[0] == "stalk"); await go_to(home - up() * 0.035, 0.3); st.grip[0] = 0.0; await wait(0.2)
	ok("squeezed and pushed down: left", car.indicator == -1, log); await go_to(LAP + rig.low, 0.4); await wait(0.2); ok("still left with the hand gone", car.indicator == -1, log)
	rig._pressed("ax_button", 1); await wait(0.1); ok("Cross: right", car.indicator == 1); rig._pressed("ax_button", 0); await wait(0.1); ok("Square: left", car.indicator == -1); rig._pressed("ax_button", 0); await wait(0.1); ok("Square again: off", car.indicator == 0)
	st.tracked = [false, true]; at[0] = over(0.02, FIST); await wait(0.2); await go_to(at[0] - up() * 0.05, 0.2); ok("a hand that cannot be seen does nothing", car.indicator == 0); st.tracked = [true, true]

## --- the wheel switches it off
var went := []
## Drives with the wheel at these [degrees, seconds], in turn. Returns what the signal did: [wheel angle, was at its furthest].
func drive(ind: int, mph: float, legs: Array, source := "vr") -> Dictionary:
	main.retry(); await wait(0.1); 
	if main.coach: main.coach.set_physics_process(false)
	car.hold = false; car.set_gear("D"); car.input.indicator = 0; st.grip[0] = 0.0; at[0] = LAP + rig.low; await wait(0.1)
	car.input.indicator = ind; var res := {"off": -1.0, "t": -1.0, "leg": -1, "said": 0}; var on := func(): res.said += 1
	car.indicator_cancelled.connect(on)
	var d := 0.0; var t := 0.0
	for l in legs.size():
		if legs[l][1] is String:         # the driver signals
			if car.indicator != 0 and int(legs[l][0]) != 0: res.off = -2.0
			car.input.indicator = int(legs[l][0]); await wait(0.03); continue
		var from := d
		for k in roundi(legs[l][1] * 90.0):
			d = lerpf(from, legs[l][0], (k + 1.0) / roundf(legs[l][1] * 90.0)); t += 1.0 / 90.0
			car.speed = mph / Feel.MPH; car.input.source = source; car.set_physics_process(source == "vr")
			var was: int = res.said
			if source == "vr": rig.grab.follow(d); await physics_frame
			else: car.steer = Feel.wheel_to_steer(d, car.speed); car.yaw_rate = -car.speed * tan(car.steer * Feel.MAX_ROAD_WHEEL) / Feel.WHEELBASE; car._self_cancel(1.0 / 90.0)
			if res.said > was: res.off = d; res.t = t; res.leg = l
	car.set_physics_process(true); car.indicator_cancelled.disconnect(on); res.end = car.indicator; car.speed = 0.0
	return res
func cancels() -> void:
	car.set_physics_process(true)
	for way in [-1, 1]:
		var side: String = "left" if way < 0 else "right"
		var c: Dictionary = await drive(way, 12, [[0, 0.5], [90 * way, 0.8], [90 * way, 1.2], [0, 0.9], [0, 0.3]])
		ok("%s turn: off as the wheel comes back, not before" % side, c.end == 0 and c.said == 1 and c.leg == 3 and absf(c.off) > 30 and absf(c.off) < 60, c)
		c = await drive(way, 12, [[90 * way, 0.8], [90 * way, 1.0], [65 * way, 0.3], [90 * way, 0.3], [90 * way, 0.4]]); ok("   a wobble in the turn: stays on", c.end == way, c)
		c = await drive(way, 26, [[62 * way, 0.6], [62 * way, 0.6], [8 * way, 0.6], [8 * way, 0.5]]); ok("   faster, and never quite straight after: off", c.end == 0, c)
		c = await drive(way, 30, [[18 * way, 0.8], [-18 * way, 1.2], [0, 0.6], [0, 0.5]]); ok("   a lane change: stays on, you cancel it", c.end == way, c)
		c = await drive(way, 28, [[24 * way, 1.0], [24 * way, 2.0], [0, 0.8], [0, 0.3]]); ok("   a bend in the road: stays on", c.end == way, c)
		c = await drive(way, 28, [[-24 * way, 1.0], [-24 * way, 2.0], [0, 0.8], [0, 0.3]]); ok("   a bend the other way: stays on", c.end == way, c)
		c = await drive(way, 0, [[25 * way, 0.5], [0, 0.5]]); ok("   fidgeting while waiting: stays on", c.end == way, c)
	var c: Dictionary = await drive(1, 12, [[0, 0.3], [-35, 0.5], [90, 1.0], [90, 1.0], [0, 0.8]]); ok("mini-roundabout, right: on through the first left, off at the end", c.end == 0 and c.leg == 4, c)
	c = await drive(-1, 12, [[0, 0.3], [-85, 0.7], [-85, 0.8], [0, 0.7]]); ok("mini-roundabout, left", c.end == 0 and c.leg == 3, c)
	c = await drive(1, 15, [[0, 0.3], [-40, 0.6], [50, 1.0], [50, 2.5], [-1, "signal"], [-45, 1.0], [-45, 1.2], [0, 0.8], [0, 0.3]]); ok("roundabout: right, then left past the exit before, off after leaving", c.end == 0 and c.leg == 7, c)
	c = await drive(1, 15, [[0, 0.3], [-40, 0.6], [50, 1.0], [50, 2.5], [-1, "signal"], [30, 0.4], [15, 0.4], [0, 0.4]]); ok("roundabout: the left signal is not knocked off by the wheel coming back from the right", c.end == -1, c)
	c = await drive(-1, 12, [[60, 0.6], [60, 1.0], [0, 0.6]]); ok("the wrong way round: stays on", c.end == -1, c)
	c = await drive(1, 12, [[90, 0.8], [90, 1.0], [40, 0.3], [70, 0.2], [70, 0.4], [0, 0.6]], "keyboard"); ok("keys: taps in the turn do not knock it off", c.end == 0 and c.leg == 5, c)
