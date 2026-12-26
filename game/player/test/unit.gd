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
	ok("one hand 120 deg right", absf(g.angle - 120.0) < 0.5, g.angle)
	# 2 let go at 8 m/s: returns to centre
	var n := 0
	while absf(g.angle) > 0.5 and n < 900: g.update([rim(-60), rim(a)], [0.0, 0.0], T, dt, 8.0); n += 1
	ok("centres after release at 18 mph", n < 180, "%.2f s" % (n * dt))
	g.angle = 120.0
	for i in 90: g.update([rim(-60), rim(a)], [0.0, 0.0], T, dt, 0.0)
	ok("stays put when parked", g.angle > 119.0, g.angle)
	# 3 hand over hand, right turn: right hand pulls 12->4, left takes over, repeat. target 360
	g = WheelGrab.new()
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
	ok("hand over hand 3 x 120", absf(g.angle - 360.0) < 1.0, g.angle)
	# 4 one hand resting while the other steers
	g = WheelGrab.new(); a = 90.0
	g.update([rim(-90), rim(a)], [1.0, 1.0], T, dt, 3.0)
	for i in 30: a += 1.0; g.update([rim(-90), rim(a)], [1.0, 1.0], T, dt, 3.0)
	ok("resting hand does not halve steering", g.angle > 27.0, g.angle)
	# 5 both hands turn together 45
	g = WheelGrab.new(); a = 0.0
	g.update([rim(-90), rim(90)], [1.0, 1.0], T, dt, 3.0)
	for i in 45: a += 1.0; g.update([rim(-90 + a), rim(90 + a)], [1.0, 1.0], T, dt, 3.0)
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
	ok("seat: headset off and on in a menu", run.call(w, 3.0, still, true, true, true, 0.1) > 0.0)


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
