extends SceneTree
## Engine, clutch and hill numbers. godot --headless -s res://gearbox/test/numbers.gd
const D := preload("res://gearbox/drivetrain.gd")
const S := preload("res://gearbox/spec.gd")
const MPH := 2.23694
var bad := 0

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1

func make(help: int, g := 1) -> RefCounted:
	var d := D.new(); d.help = help; d.set_gear(g); return d

## Clutch comes up from the floor over `secs`; gas as given.
func launch(help: int, secs: float, gas: float, slope := 0.0, fps := 90, g := 1, hb := 0.0, wait := 0.0) -> Dictionary:
	var d := make(help, g)
	var r := {"stall": false, "back": 0.0, "v": 0.0, "x": 0.0, "low": 9999.0}
	d.stalled.connect(func(): r.stall = true)
	var v := 0.0; var dt := 1.0 / fps
	for i in int(6.0 * fps):
		var t := i * dt
		d.clutch = 1.0 - clampf((t - 0.5) / secs, 0.0, 1.0)
		if wait > 0.0:                    # to the bite, wait there, then up
			d.clutch = lerpf(1.0, d.bite(), clampf((t - 0.5) / 0.5, 0.0, 1.0)) - clampf((t - 1.0 - wait) / secs, 0.0, 1.0) * d.bite()
		d.handbrake = hb > 0.0 and not (d.grip > hb)
		v = d.step(dt, v, gas if t > 0.1 else 0.0, 0.0, slope)
		r.x += v * dt; r.back = minf(r.back, r.x)
		if t > 0.5: r.low = minf(r.low, d.rpm)
	r.v = v * MPH; r.rpm = d.rpm
	return r

func sprint(fps: int, help := D.Help.REAL) -> Array:
	var d := make(help); var v := 0.0; var t := 0.0; var dt := 1.0 / fps; var shift := 0.0; var out := [0.0, 0.0]; var next := 1
	d.clutch = 1.0
	while t < 60.0 and out[1] == 0.0:
		if help == D.Help.REAL:
			if shift > 0.0:
				shift -= dt; d.clutch = 1.0
				if shift < 0.17: d.set_gear(next)
			elif d.gear == 1 and v < 6.0: d.clutch = clampf(0.62 - t * 0.35, 0.0, 1.0)
			else: d.clutch = 0.0
		if d.rpm > S.REDLINE - 150.0 and shift <= 0.0 and d.gear < 6 and v > 6.0 and (d.clutch == 0.0 or help != D.Help.REAL): next = d.gear + 1; shift = 0.35; if help != D.Help.REAL: d.set_gear(next); shift = 0.0
		v = d.step(dt, v, 0.0 if shift > 0.0 and help == D.Help.REAL else 1.0, 0.0, 0.0)
		t += dt
		if out[0] == 0.0 and v * MPH >= 60.0: out[0] = t
		if v * MPH >= 62.14: out[1] = t
	return out

func _initialize() -> void:
	var R := D.Help.REAL; var H := D.Help.HELPED; var G := D.Help.GEARS
	print("mph per 1000 rpm: ", range(1, 7).map(func(g): return snappedf(1000.0 / S.rpm_at(g, 1.0 / MPH), 0.1)))
	for x in [[4, 15.7], [5, 18.7], [6, 22.3]]: check(absf(1000.0 / S.rpm_at(x[0], 1.0 / MPH) - x[1]) < 0.15, "gear %d matches the AA speed %.1f" % x)
	var s := sprint(90); print("0-60 %.2f s, 0-62 %.2f s" % s)
	check(s[1] > 11.0 and s[1] < 17.0, "0-62 like a small learner car, 11 to 17 s")
	for g in range(1, 7):
		var d := make(R, g); d.clutch = 0.0; var v: float = 2500.0 / S.rpm_at(g, 1.0)
		d._we = 2500.0 * TAU / 60.0
		for i in 90 * 90: v = d.step(1.0 / 90, v, 1.0, 0.0, 0.0)
		print("top speed in %d: %.0f mph at %.0f rpm" % [g, v * MPH, d.rpm])
		if g == 1: check(v * MPH < 33.0, "1st runs out of revs by 33 mph")
		if g == 5: check(v * MPH > 90.0 and v * MPH < 112.0, "top speed in 5 like a small car")
	print("-- starts [stall, mph after 6 s, lowest rpm]")
	for c in [["real, 1.5 s clutch, light gas", R, 1.5, 0.3, false], ["real, clutch dumped, no gas", R, 0.05, 0.0, true],
			["real, quick clutch 0.4 s, no gas", R, 0.4, 0.0, true], ["helped, 0.7 s clutch, no gas", H, 0.7, 0.0, false], ["helped, dumped, no gas", H, 0.03, 0.0, true], ["helped, 0.4 s, light gas", H, 0.4, 0.25, false], ["gears only, gas", G, 0.05, 0.3, false], ["gears only, no gas", G, 0.05, 0.0, false]]:
		var r := launch(c[1], c[2], c[3])
		check(r.stall == c[4], "%s -> stall %s, %.1f mph, low %.0f rpm" % [c[0], r.stall, r.v, r.low])
	var w := launch(R, 0.6, 0.0, 0.0, 90, 1, 0.0, 2.0)
	check(not w.stall, "real, wait at the bite 2 s, no gas -> %.1f mph, low %.0f rpm" % [w.v, w.low])
	check(launch(R, 1.5, 0.3, 0.0, 90, 3).stall, "real, third gear start with light gas stalls")
	check(not launch(G, 1.0, 0.4, 0.0, 90, 3).stall, "gears only, third gear start never stalls")
	# Hills: 1 in 10
	var hill := -9.81 * sin(atan(0.10))
	var roll := make(R, 0); var v0 := 0.0
	for i in 180: v0 = roll.step(1.0 / 90, v0, 0.0, 0.0, hill)
	check(v0 < -1.4, "no brake on 1 in 10: rolls back at %.1f mph after 2 s" % (-v0 * MPH))
	roll.handbrake = true
	for i in 180: v0 = roll.step(1.0 / 90, v0, 0.0, 0.0, hill)
	check(v0 == 0.0, "handbrake stops and holds it")
	var a := launch(R, 2.5, 0.35, hill); check(not a.stall and a.back < -0.3, "hill start with no handbrake rolls back %.2f m" % -a.back)
	a = launch(R, 2.5, 0.4, hill, 90, 1, 0.16); check(not a.stall and a.back > -0.02 and a.v > 3.0, "hill start with handbrake to the bite: back %.2f m, %.1f mph" % [-a.back, a.v])
	a = launch(H, 1.5, 0.3, hill, 90, 1, 0.16); check(not a.stall and a.back > -0.02, "helped hill start: back %.2f m" % -a.back)
	a = launch(G, 1.0, 0.3, hill); check(a.back > -0.01 and a.v > 3.0, "gears only hill start: back %.2f m, %.1f mph" % [-a.back, a.v])
	a = launch(G, 1.0, 0.0, hill); check(a.back > -0.01, "gears only, waiting on a hill: back %.2f m" % -a.back)
	for x in [[5, false], [4, false], [3, true], [2, true]]:      # 1 in 10, flat out from 30: too high a gear must lose speed
		var e := make(G, x[0]); e._since = 9.0; var u := 30.0 / MPH; e._we = S.rpm_at(x[0], u) * TAU / 60.0
		for i in 900: u = e.step(1.0 / 90, u, 1.0, 0.0, hill)
		check((u * MPH > 30.0) == x[1], "1 in 10 in gear %d: 30 mph becomes %.0f" % [x[0], u * MPH])
	# Creep, engine braking, stopping with the clutch up
	var d := make(R); d.clutch = 0.0; var v := 1.8
	for i in 900: v = d.step(1.0 / 90, v, 0.0, 0.0, 0.0)
	check(d.running and v * MPH > 3.0 and v * MPH < 4.6, "walks along in 1st at idle: %.1f mph" % (v * MPH))
	for g in [2, 4]:
		d = make(R, g); d.clutch = 0.0; v = 30.0 / MPH; d._we = S.rpm_at(g, v) * TAU / 60.0
		for i in 90: v = d.step(1.0 / 90, v, 0.0, 0.0, 0.0)
		print("engine braking from 30 in gear %d: %.2f m/s2" % [g, 30.0 / MPH - v])
	d = make(R, 0); v = 30.0 / MPH
	for i in 90: v = d.step(1.0 / 90, v, 0.0, 0.0, 0.0)
	print("coasting in neutral: %.2f m/s2" % (30.0 / MPH - v))
	for h in [R, H, G]:
		d = make(h, 2); d.clutch = 0.0; v = 20.0 / MPH; d._we = S.rpm_at(2, v) * TAU / 60.0
		for i in 540: v = d.step(1.0 / 90, v, 0.0, 2.5, 0.0)
		check(d.running == (h == G) and v == 0.0, "brake to a stop without the clutch, help %d: running %s" % [h, d.running])
	d = make(R, 2); d.clutch = 0.0; v = 66.0 / MPH; d._we = 2000.0 * TAU / 60
	var top := 0.0
	for i in 90: v = d.step(1.0 / 90, v, 0.0, 0.0, 0.0); top = maxf(top, d.rpm)
	check(top > 6800.0, "4th to 2nd at 66 over-revs to %.0f rpm" % top)
	d = make(R, 0)
	for p in [0.1, 0.2, 0.3, 1.0]:
		for i in 300: d.step(1.0 / 90, 0.0, p, 1.0, 0.0)
		print("free revs at pedal %.1f: %.0f" % [p, d.rpm])
	# Frame rates
	var runs := [30, 72, 90].map(func(f): return [sprint(f)[1], launch(R, 1.5, 0.3, 0.0, f).v, launch(R, 2.5, 0.35, hill, f).x, launch(H, 0.7, 0.1, hill, f).x])
	print("30, 72, 90 fps: ", runs)
	for i in 4:
		var c := runs.map(func(r): return r[i])
		check(absf(c.max() - c.min()) < 0.03 * maxf(absf(c[2]), 1.0), "same result at 30, 72, 90 fps, case %d" % i)
	d = make(R); d.clutch = 0.5
	var t0 := Time.get_ticks_usec()
	for i in 5000: d.step(1.0 / 90, 3.0, 0.3, 0.0, 0.0)
	print("cost %.1f microseconds a tick at 90 fps" % ((Time.get_ticks_usec() - t0) / 5000.0))
	print("NUMBERS ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
