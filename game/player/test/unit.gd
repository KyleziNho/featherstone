extends SceneTree
var bad := 0
func ok(name: String, c: bool, extra = "") -> void:
	print(("ok   " if c else "FAIL ") + name + "  " + str(extra)); if not c: bad += 1
func rim(deg: float, r := 0.185, z := 0.0) -> Vector3: return Vector3(sin(deg_to_rad(deg)) * r, cos(deg_to_rad(deg)) * r, z)
func _init() -> void:
	var dt := 1.0 / 90.0
	var T: Array[bool] = [true, true]
	# 1 one hand, 120 deg right
	var g := WheelGrab.new()
	var a := 60.0
	g.update([rim(-60), rim(a)], [0.0, 1.0], T, dt, 0.0)
	ok("right hand takes hold", g.held[1] and not g.held[0])
	for i in 60: a += 2.0; g.update([rim(-60), rim(a)], [0.0, 1.0], T, dt, 0.0)
	ok("one hand: the wheel you see is within 2 deg of the hand", absf(g.angle - 120.0) < 2.0, g.angle)
	for i in 30: g.update([rim(-60), rim(a)], [0.0, 1.0], T, dt, 0.0)
	ok("one hand 120 deg right", absf(g.angle - 120.0) < 0.5, g.angle)
	# 2 let go at 8 m/s: returns to centre
	var n := 0
	while absf(g.angle) > 0.5 and n < 900: g.update([rim(-60), rim(a)], [0.0, 0.0], T, dt, 8.0); n += 1
	ok("centres after release at 18 mph", n < 180, "%.2f s" % (n * dt))
	g.angle = 120.0
	for i in 90: g.update([rim(-60), rim(a)], [0.0, 0.0], T, dt, 0.0)
	ok("stays put when parked", g.angle > 119.0, g.angle)
	# 3 hand over hand, right turn: right hand pulls 12->4, left takes over, repeat. target 360
	g = WheelGrab.new(); g.lock = 400.0
	var l := -30.0; var r := 0.0
	var gl := 0.0; var gr := 1.0
	g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)
	for cycle in 3:
		for i in 40: r += 2.0; g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)       # right pulls 80
		l = 0.0; gl = 0.0; g.update([rim(l, 0.25, 0.05), rim(r)], [gl, gr], T, dt, 3.0)
		gl = 1.0; g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)                 # left takes top
		gr = 0.0; g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)                 # right lets go
		for i in 20: l += 2.0; r = 0.0; g.update([rim(l), rim(r, 0.3, 0.1)], [gl, gr], T, dt, 3.0)   # left pushes 40 while right goes back over
		gr = 1.0; g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)
		gl = 0.0; g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)
	for i in 30: g.update([rim(l), rim(r)], [gl, gr], T, dt, 3.0)
	ok("hand over hand 3 x 120", absf(g.angle - 360.0) < 6.0, g.angle)
	# 4 one hand resting while the other steers
	g = WheelGrab.new(); a = 90.0
	g.update([rim(-90), rim(a)], [1.0, 1.0], T, dt, 3.0)
	for i in 30: a += 1.0; g.update([rim(-90), rim(a)], [1.0, 1.0], T, dt, 3.0)
	for i in 20: g.update([rim(-90), rim(a)], [1.0, 1.0], T, dt, 3.0)
	ok("resting hand does not halve steering", g.angle > 27.0, g.angle)
	# 5 both hands turn together 45
	g = WheelGrab.new(); a = 0.0
	g.update([rim(-90), rim(90)], [1.0, 1.0], T, dt, 3.0)
	for i in 45: a += 1.0; g.update([rim(-90 + a), rim(90 + a)], [1.0, 1.0], T, dt, 3.0)
	for i in 30: g.update([rim(-45), rim(135)], [1.0, 1.0], T, dt, 3.0)
	ok("two hands 45", absf(g.angle - 45.0) < 0.5, g.angle)
	# 6 tracking drop out for 10 frames, hand reappears 50 deg on: no jump
	g = WheelGrab.new(); g.update([rim(-90), rim(90)], [1.0, 0.0], T, dt, 3.0)
	for i in 10: g.update([Vector3.ZERO, rim(90)], [1.0, 0.0], [false, true], dt, 3.0)
	g.update([rim(-40), rim(90)], [1.0, 0.0], T, dt, 3.0)
	ok("tracking loss does not jerk wheel", absf(g.angle) < 0.1 and g.held[0], g.angle)
	# 7 grip far away does nothing; lock stops at limit
	g = WheelGrab.new(); g.update([Vector3(0, 0.6, 0), rim(90)], [1.0, 0.0], T, dt, 3.0)
	ok("grip away from the rim is ignored", not g.held[0])
	# 8 jitter 2 mm noise on held hands: wheel noise small
	g = WheelGrab.new(); seed(3); var peak := 0.0
	g.update([rim(-90), rim(90)], [1.0, 1.0], T, dt, 13.0)
	for i in 900:
		var j := func(): return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.001
		g.update([rim(-90) + j.call(), rim(90) + j.call()], [1.0, 1.0], T, dt, 13.0); peak = maxf(peak, absf(g.angle))
	ok("1 mm hand shake keeps the wheel still", peak < 2.0, "%.2f deg" % peak)
	# recentre: any head pose ends at the eye point, looking ahead, level
	var worst := 0.0
	for i in 200:
		var h := Transform3D(Basis.from_euler(Vector3(randf_range(-0.6, 0.6), randf_range(-PI, PI), randf_range(-0.2, 0.2))), Vector3(randf_range(-2, 2), randf_range(0.5, 1.9), randf_range(-2, 2)))
		var o := VRRig.recentre_transform(h, VRRig.EYE)
		var e := o * h
		var f := -e.basis.z
		worst = maxf(worst, maxf(e.origin.distance_to(VRRig.EYE), absf(atan2(f.x, -f.z)))); worst = maxf(worst, 1.0 - o.basis.y.y)
	ok("recentre from 200 random heads", worst < 0.001, worst)
	var lk := Look.new(); lk.angles = Look.TYPICAL.duplicate()
	for c in [[0, 0, ""], [0, -30, ""], [-46, -6, "left"], [-34, -5, "left"], [-20, 6, "rear"], [-14, 4, "rear"], [-6, 2, ""], [32, -9, "right"], [22, -6, "right"], [10, -3, ""], [85, 0, "shoulder_r"], [130, 0, "shoulder_r"], [-92, 0, "shoulder_l"], [-25, -40, ""]]:
		ok("look %s" % [c], lk.target(c[0], c[1]) == c[2], lk.target(c[0], c[1]))
	_wheel(dt)
	_sources(dt)
	_recorder()
	_seat(dt)
	_presence(dt)
	_gears()
	print("BAD ", bad); quit(bad)


## When the view is put back in the seat by itself.
func _seat(dt: float) -> void:
	var seat := Transform3D(Basis.IDENTITY, Vector3(0.1, 1.2, 0))
	var run := func(w: SeatWatch, secs: float, head: Callable, tracked: bool, focus: bool, menu: bool, off: float) -> float:
		var t := 0.0
		while t < secs:
			t += dt
			if w.update(head.call(t), tracked, focus, menu, off, dt): return t
		return -1.0
	var still := func(_t: float) -> Transform3D: return seat
	var moving := func(t: float) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, 0.5 * sin(t * 5.0)), Vector3(sin(t * 3.0) * 0.4, 1.2, 0))
	var tipped := func(_t: float) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0, 0.8, 0))
	var w := SeatWatch.new()
	ok("seat: waits while the headset is being put on", run.call(w, 5.0, moving, true, true, true, 0.9) < 0.0)
	var t: float = run.call(w, 5.0, still, true, true, true, 0.9)
	ok("seat: centres after a second of still head", t > 0.9 and t < 1.3, t)
	w = SeatWatch.new()
	ok("seat: a headset lying tipped over does not count", run.call(w, 5.0, tipped, true, true, true, 0.9) < 0.0)
	w = SeatWatch.new()
	ok("seat: no tracking does not count", run.call(w, 5.0, still, false, true, true, 0.9) < 0.0)
	ok("seat: a restless player is centred in the end", run.call(w, 12.0, moving, true, true, true, 0.9) > 0.0)
	w.done()
	ok("seat: left alone when near enough", run.call(w, 10.0, still, true, true, true, 0.2) < 0.0)
	ok("seat: far off in a menu is put right", run.call(w, 3.0, still, true, true, true, 0.8) > 0.0); w.done()
	ok("seat: never while driving, however far", run.call(w, 20.0, still, true, true, false, 0.9) < 0.0)
	run.call(w, 1.0, still, true, false, false, 0.0)
	ok("seat: never while driving, headset off and on", run.call(w, 20.0, still, true, true, false, 0.1) < 0.0)
	ok("seat: but at the next menu it is", run.call(w, 3.0, still, true, true, true, 0.1) > 0.0); w.done()
	run.call(w, 1.0, still, true, false, true, 0.0)
	ok("seat: headset off and on in a menu", run.call(w, 3.0, still, true, true, true, 0.1) > 0.0); w.done()
	ok("seat: remembers the headset was off", w.away)
	w.ask()
	ok("seat: asked, but the head still moves: waits", run.call(w, 20.0, moving, true, true, true, 0.1) < 0.0)
	t = run.call(w, 5.0, still, true, true, true, 0.1)
	ok("seat: asked, then still: centres though it is near", t > 1.4 and t < 1.8, t); w.done()
	ok("seat: asked only once", run.call(w, 10.0, still, true, true, true, 0.1) < 0.0)


## Lost controllers.
func _presence(dt: float) -> void:
	var p := HandPresence.new()
	var said := []
	p.fell_asleep.connect(func(x): said.append(x))
	var go := func(l: bool, r: bool, secs: float, count := true):
		for k in roundi(secs / dt):
			var s: Array[bool] = [l, r]
			p.watch(s, dt, count, true)
			for i in 2: p.place(i, Transform3D(Basis.IDENTITY, Vector3(i, 1, 0)), "", s[i], 0.0, 0.0, dt)
	go.call(false, false, 0.1)
	ok("hands: both drawn before any controller is seen", p.models[0].visible and p.models[1].visible and p.models[0].faded and p.models[0].position.is_equal_approx(HandPresence.REST[0]))
	go.call(false, false, 20.0, false)
	ok("hands: no prompt before the headset shows the game", said.is_empty())
	go.call(false, true, 3.0)
	ok("hands: a left controller that is off is named", said == ["Press PS on the left controller"] and p._sign.visible, said)
	go.call(true, true, 1.0)
	ok("hands: prompt goes when it wakes", p.prompt == "" and not p._sign.visible and not p.models[0].faded)
	for k in 5: go.call(true, false, 3.0); go.call(true, true, 0.6)
	ok("hands: three second drop-outs do not nag", said.size() == 1, said)
	go.call(true, false, 1.0)
	ok("hands: a lost hand fades where it was", p.models[1].faded and p.models[1].visible and p.models[1].position.is_equal_approx(Vector3(1, 1, 0)))
	go.call(true, false, 5.0); go.call(false, false, 6.0)
	ok("hands: then both", said.slice(1) == ["Press PS on the right controller", "Press PS on both controllers"], said)
	ok("hands: six words at most", said.all(func(x): return x.split(" ").size() <= 6))
	p.free()


## The gear rules, without a road.
func _gears() -> void:
	var c := PlayerCar.new()
	var no := [0]
	c.gear_refused.connect(func(): no[0] += 1)
	c.speed = 5.0
	ok("gear: no R or P on the move", not c.set_gear("R") and not c.set_gear("P") and c.gear == "D" and no[0] == 2)
	c.toggle_reverse()
	ok("gear: Circle refused on the move", c.gear == "D" and no[0] == 3)
	ok("gear: N on the move and back to D", c.set_gear("N") and c.set_gear("D"))
	c.speed = -2.0; c.reverse = true
	ok("gear: no D while rolling back", c.gear == "R" and not c.set_gear("D") and c.reverse)
	c.speed = 0.0
	ok("gear: P when stopped", c.set_gear("P") and c.hold and not c.reverse)
	c.hold = false
	ok("gear: hold off gives D", c.gear == "D")
	c.reverse = true; c.hold = true
	ok("gear: parked by a lesson, reverse is remembered", c.gear == "P" and c.reverse)
	c.hold = false
	ok("gear: and comes back", c.gear == "R")
	c.set_gear("N"); ok("gear: N when stopped forgets reverse", not c.reverse)
	c.hold = true; c.toggle_reverse(); ok("gear: Circle from P shows R", c.gear == "R")
	c.toggle_reverse(); ok("gear: Circle again shows D", c.gear == "D")
	c.free()


## Soft lock, sticky hands, lost tracking, and what the wheel does to the road wheels.
func _wheel(dt: float) -> void:
	var T: Array[bool] = [true, true]
	var R: Array[bool] = [true, false]
	var away := rim(-90, 0.5, 0.3)
	var run := func(g: WheelGrab, p: Vector3, grip: float, secs: float, seen := T, v := 5.0) -> float:
		var step := 0.0
		for i in maxi(1, roundi(secs / dt)):
			var was := g.angle
			g.update([away, p], [0.0, grip], seen, dt, v)
			step = maxf(step, absf(g.angle - was))
		return step
	var g := WheelGrab.new()
	run.call(g, rim(60, 0.37), 0.4, 0.05)
	ok("wheel: a light squeeze 18 cm away takes hold", g.held[1])
	var jolt: float = run.call(g, rim(60, 0.6, 0.6), 0.4, 0.5)
	ok("wheel: a squeezed hand 70 cm away still holds, and nothing moved", g.held[1] and absf(g.angle) < 0.5 and jolt < 0.5, g.angle)
	for i in 60: run.call(g, rim(60 + i, 0.4, 0.3), 1.0, dt)
	ok("wheel: and it still steers from there", g.angle > 55.0, g.angle)
	ok("wheel: the drawn hand stays on its own bit of rim", absf(wrapf(g.rim_clock(1) - 60.0 - g.angle, -180, 180)) < 1.0, g.rim_clock(1))
	run.call(g, rim(119), 0.0, dt); ok("wheel: opening the hand lets go", not g.held[1])
	# early squeeze, sliding on
	g = WheelGrab.new(); run.call(g, rim(60, 0.45), 1.0, 0.3); run.call(g, rim(60, 0.3), 1.0, dt)
	ok("wheel: squeezed just before arriving still counts", g.held[1])
	# sticky
	g = WheelGrab.new(); g.sticky = true
	run.call(g, rim(60), 1.0, 0.2); run.call(g, rim(60), 0.0, 1.0); ok("sticky: holds with the hand open", g.held[1])
	for i in 40: run.call(g, rim(60 + i), 0.0, dt)
	ok("sticky: and steers", g.angle > 35.0 and g.held[1], g.angle)
	run.call(g, rim(100), 1.0, 0.2); ok("sticky: a second squeeze lets go and does not take hold again", not g.held[1])
	run.call(g, rim(100), 0.0, 0.2); run.call(g, rim(100), 1.0, 0.1); ok("sticky: a third takes hold", g.held[1])
	run.call(g, rim(100), 0.0, 0.1); run.call(g, rim(100, 0.9), 0.0, 0.1); ok("sticky: moving the hand right away lets go", not g.held[1])
	# lost tracking: the hand moves on 30 deg meanwhile
	for secs in [0.2, 1.0, 2.0, 2.9]:
		g = WheelGrab.new(); run.call(g, rim(40), 1.0, 0.1)
		for i in 40: run.call(g, rim(40 + i), 1.0, dt)
		var was := g.angle
		var a: float = run.call(g, Vector3(2, 2, 2), 1.0, secs, R)
		var b: float = run.call(g, rim(110), 1.0, 0.8)
		ok("lost %.1f s: held, still, no jump on return" % secs, g.held[1] and maxf(a, b) < 4.0 and absf(g.angle - was - (30.0 if secs < 0.3 else 0.0)) < 3.0, "step %.1f, wheel %.0f to %.0f" % [maxf(a, b), was, g.angle])
	g = WheelGrab.new(); run.call(g, rim(40), 1.0, 0.1)
	for i in 40: run.call(g, rim(40 + i), 1.0, dt)
	run.call(g, Vector3.ZERO, 1.0, 5.0, R); ok("lost 5 s: let go, wheel straight", not g.held[1] and absf(g.angle) < 1.0, g.angle)
	run.call(g, rim(80, 0.3), 1.0, 0.1); ok("lost 5 s: still squeezing on return takes hold again", g.held[1])
	# the other hand steers while one is lost for a moment: not counted twice
	g = WheelGrab.new()
	for i in 5: g.update([rim(-60), rim(60)], [1.0, 1.0], T, dt, 5.0)
	for i in 18: g.update([rim(-60 + i), rim(60)], [1.0, 1.0], R, dt, 5.0)
	for i in 60: g.update([rim(-43), rim(77)], [1.0, 1.0], T, dt, 5.0)
	ok("one of two hands lost for 0.2 s: the turn is counted once", absf(g.angle - 17.0) < 2.0, g.angle)
	# a glitch while still tracked
	g = WheelGrab.new(); run.call(g, rim(40), 1.0, 0.1); jolt = run.call(g, rim(-100), 1.0, dt); jolt = maxf(jolt, run.call(g, rim(40), 1.0, 0.2))
	ok("a one-frame tracking glitch does not turn the wheel", jolt < 0.5 and absf(g.angle) < 0.5, g.angle)
	# past the stop
	g = WheelGrab.new(); run.call(g, rim(0), 1.0, 0.05); var bz := 0
	for i in 260: run.call(g, rim(i), 1.0, dt); bz += int(g.buzz[1] != null and g.buzz[1][0] == 70.0)
	ok("full lock: stops, and buzzes a few times", is_equal_approx(g._raw, g.lock) and bz > 1 and bz < 12, [g.angle, bz])
	for i in 20: run.call(g, rim(260 - i), 1.0, dt)
	run.call(g, rim(240), 1.0, 0.3); ok("full lock: comes straight back with the hand", g.angle < g.lock - 17.0, g.angle)
	# centring
	g = WheelGrab.new(); g.follow(120.0); var last := 0.0; var acc := 0.0; var under := 0.0
	for i in 300:
		run.call(g, away, 0.0, dt, T, 9.0); acc = maxf(acc, absf(g.speed - last) / dt); last = g.speed; under = minf(under, g.angle)
	ok("let go: gathers pace gently, stops at straight, no swing past", acc < 1000.0 and under > -0.01 and absf(g.angle) < 0.5, "%.0f deg/s2" % acc)
	var worst := 0.0; var bend := 0.0
	for v in [0.0, 3.0, 6.0, 13.4, 27.0]:
		for s in range(-10, 11): worst = maxf(worst, absf(Feel.wheel_to_steer(Feel.steer_to_wheel(s / 10.0, v), v) - s / 10.0))
		bend = maxf(bend, absf(Feel.wheel_to_steer(Feel.WHEEL_LOCK_DEG, v) - 1.0))
	ok("wheel to steer and back agree; full lock is full lock at any speed", worst < 0.0005 and bend < 0.0005, worst)
	ok("thumbstick: straight up and down never steer", StickSteer.sideways(Vector2(-0.27, 0.96)) == 0.0 and StickSteer.sideways(Vector2(-0.26, 0.97)) == 0.0 and StickSteer.sideways(Vector2(0.04, -0.27)) == 0.0 and StickSteer.sideways(Vector2(0, 1)) == 0.0)
	ok("thumbstick: full sideways is full, even slightly raised", StickSteer.sideways(Vector2(1, 0)) == 1.0 and StickSteer.sideways(Vector2(0.97, 0.23)) > 0.9)


## Hands, thumbstick and keys take over from each other: the steering must never jerk.
func _sources(dt: float) -> void:
	var c := PlayerCar.new()
	var d := HandDrive.new()
	c.input.vr_on = true
	c.speed = 9.0
	var worst := [0.0]
	var none := func(_a, _b, _c, _d): pass
	var step := func(p: Vector3, grip: float, stick: Vector2, seen: bool, secs: float, auto := false) -> void:
		for i in maxi(1, roundi(secs / dt)):
			var P: Array[Vector3] = [rim(-90, 0.5, 0.3), p]
			var G: Array[float] = [0.0, grip]
			var N: Array[float] = [0.0, 0.0]
			var S: Array[Vector2] = [stick, Vector2.ZERO]
			var K: Array[bool] = [true, seen]
			d.update(P, G, G, N, S, K, dt, c, false, none, false, auto)
			c.input.sample(dt)
			var was := c.steer
			c.steer = move_toward(c.steer, c.input.steer, (Feel.STEER_RATE_WHEEL if c.input.vr_wheel_live else Feel.STEER_RATE) * dt)
			worst[0] = maxf(worst[0], absf(c.steer - was) / dt)
	step.call(rim(20), 1.0, Vector2.ZERO, true, 0.2)
	for i in 60: step.call(rim(20 + i), 1.0, Vector2.ZERO, true, dt)
	step.call(rim(80), 1.0, Vector2.ZERO, true, 0.3)
	var held := c.steer
	step.call(rim(80), 1.0, Vector2(-0.8, 0), false, 0.4)
	ok("sources: hand lost 0.4 s, the thumb must wait", absf(c.steer - held) < 0.02 and d.grab.held[1], c.steer)
	worst[0] = 0.0
	step.call(rim(80), 1.0, Vector2(-0.8, 0), false, 0.8)
	ok("sources: then the thumb steers, smoothly", c.steer < 0.0 and not d.grab.held[1] and worst[0] < 1.3, "%.2f locks/s" % worst[0])
	var by_thumb := c.steer
	worst[0] = 0.0
	step.call(rim(80), 1.0, Vector2(-0.8, 0), true, 0.3)
	ok("sources: the hand comes back, still squeezing: it takes over with no jerk", d.grab.held[1] and absf(c.steer - by_thumb) < 0.03 and worst[0] < 0.4, "%.3f to %.3f" % [by_thumb, c.steer])
	worst[0] = 0.0
	step.call(rim(80), 0.0, Vector2.ZERO, true, 1.5)
	ok("sources: let go, it straightens smoothly", absf(c.steer) < 0.02 and worst[0] < 1.5, "%.2f locks/s" % worst[0])
	d.stick_only = true; step.call(rim(80), 1.0, Vector2(0.9, 0), true, 0.6)
	ok("sources: thumbstick only ignores the grips", c.steer > 0.05 and not d.grab.any_held()); d.stick_only = false
	d.sticky = true; step.call(rim(80), 0.0, Vector2.ZERO, true, 0.5); step.call(rim(80), 1.0, Vector2.ZERO, true, 0.1, true); step.call(rim(80), 0.0, Vector2.ZERO, true, 0.1, true)
	ok("sources: sticky is ignored when holding by itself", not d.grab.held[1])
	c.free()


func _recorder() -> void:
	var c := PlayerCar.new()
	var r := DriveRecorder.new()
	r.path = "user://test-trace.csv"; r.old = "user://test-trace-old.csv"; r.max_bytes = 20000
	var g := WheelGrab.new()
	var Z: Array[float] = [0.0, 0.0]
	var S: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var P: Array[Vector3] = [rim(-60), rim(60)]
	var T: Array[bool] = [true, false]
	for i in 90 * 100:
		var G: Array[float] = [0.0, 0.8 if i % 100 == 4 else 0.0]
		r.update(1.0 / 90.0, c, g, G, Z, S, P, T)
	r._f.flush()
	var now := FileAccess.get_file_as_string(r.path)
	var old := FileAccess.get_file_as_string(r.old)
	ok("recorder: two files, both kept small", now.length() > 100 and now.length() < 21000 and old.length() > 15000 and old.length() < 21000, [now.length(), old.length()])
	var rows := old.split("\n", false)
	ok("recorder: about ten lines a second, all columns", rows[2].split(",").size() == DriveRecorder.HEAD.split(",").size() and absf(float(rows[30].split(",")[0]) - float(rows[20].split(",")[0]) - 1.0) < 0.15, rows[2])
	ok("recorder: a one-frame squeeze is still in the file", old.contains(",0.80,"))
	c.free()
