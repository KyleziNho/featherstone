extends "res://player/test/manual.gd"
## The same made-up person drives with the right thumb and with the triggers: holding 20 and 30 mph, a gentle stop at a
## line, moving off. They see their speed late, correct now and then, and their finger or thumb is never quite still.
## They correct by feel, so by the same amount of pedal with either. A thumb is shakier than a finger on a sprung trigger. Each gets the best of four ways of correcting.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/thumb.gd -- --simvr [--manual] --mute --nosave
const SHAKE := {"thumb": 0.030, "trigger": 0.018}      ## of the whole travel. Estimates
var rng := RandomNumberGenerator.new()
var wob := 0.0

func go() -> void:
	await create_timer(1.0).timeout
	rig = main.rig; car = main.car; cockpit = main.cockpit; gb = car.gearbox
	rest(); await wait(0.2)
	await level("learn"); if main.coach: main.coach.set_physics_process(false)
	var all := {}
	for by in ["trigger", "thumb"]:
		var r := {}
		for mph in [20.0, 30.0]:
			var best := [99.0, 99.0]
			for gain in [0.012, 0.02, 0.032, 0.05]:
				var x: Array = await hold(by, mph, gain)
				if x[0] < best[0]: best = x
			r["hold %d" % mph] = best
		var s := [0.0, 0.0, 0.0]
		for k in 6:
			var y: Array = await stop(by, 40 + k)
			for j in 3: s[j] += y[j] / 6.0
		r.stop = s
		r.off = await move_off(by)
		all[by] = r
		print("%-8s  20 mph: off by %.2f (worst %.2f)  30 mph: %.2f (%.2f)  stop: %.2f m from the line, hardest %.1f m/s2, last jolt %.1f  moving off: hardest %.1f m/s2, 0 to 15 in %.1f s" % [by, r["hold 20"][0], r["hold 20"][1], r["hold 30"][0], r["hold 30"][1], s[0], s[1], s[2], r.off[0], r.off[1]])
	var a: Dictionary = all.thumb; var b: Dictionary = all.trigger
	# Known difference in the automatic, whose speed answers a small movement more: allowed, and printed above.
	var more := 0.0 if gb else 0.6
	for q in ["hold 20", "hold 30"]: ok(q + ": the thumb is as steady", a[q][0] < b[q][0] * 1.15 + 0.1 + more, [a[q][0], b[q][0]])
	ok("stops as near the line and as gently", a.stop[0] < b.stop[0] + 0.25 and a.stop[1] < b.stop[1] + 0.4 and a.stop[2] < b.stop[2] + 0.4, [a.stop, b.stop])
	ok("moves off as gently", a.off[0] < b.off[0] * 1.2 and a.off[1] < b.off[1] * 1.25, [a.off, b.off])
	# To the end stop: a short press is ordinary braking, holding it is an emergency stop.
	for by in ["trigger", "thumb"]:
		for mph in [30.0, 40.0]:
			await ready(mph); var x := 0.0; var over := 0.0; var harsh := 0.0; var was: float = car.speed; var k := 0
			while car.speed > 0.0 and k < 900:
				put(); await press(by, -1.0); x += car.speed / 90.0; var acc: float = (was - car.speed) * 90.0; was = car.speed; k += 1
				if k <= 45: over = over + 1.0 / 90.0 if acc > 6.0 else 0.0; harsh = maxf(harsh, over)
			ok("%s: flat out from %d mph stops within the Highway Code's braking distance" % [by, mph], x < (14.6 if mph < 35.0 else 24.6), snappedf(x, 0.1))
			ok("%s: half a second on the end stop is not harsh yet" % by, harsh < 0.25, harsh)
	print("BAD ", bad); quit(mini(bad, 100))

## Signed travel: + go, - brake.
func press(by: String, x: float) -> void:
	wob += -wob * 0.011 / 0.3 + rng.randfn() * SHAKE[by] * sqrt(2.0 * 0.011 / 0.3)
	var at_rest := absf(x) < 0.01
	var y := clampf(x + (0.0 if at_rest else wob), -1.0, 1.0)
	if not at_rest and signf(y) != signf(x): y = 0.0
	if by == "thumb": st.stick[1] = Vector2(0.06, y)
	else: st.trigger = [maxf(-y, 0.0), maxf(y, 0.0)]
	await wait(0.01)

func ready(mph: float) -> void:
	rest(); main.retry(); if main.coach: main.coach.set_physics_process(false)
	car.enabled = true; await wait(0.1)
	if gb: gb.lever.reset(1 if mph < 1.0 else 2 if mph < 25.0 else 3); gb.handbrake = false; gb.tips = false
	else: car.set_gear("D"); car.hold = false
	car.speed = mph / Feel.MPH; wob = 0.0; put()
func put() -> void:
	car.global_position = Vector3(-1.85, 0, 40); car._yaw = 0.0

func hold(by: String, mph: float, gain: float) -> Array:
	rng.seed = 5; await ready(mph)
	var reach := 1.0 / ThumbPedals.GO_FLAT if by == "thumb" else 1.0; gain *= reach
	var x := 0.3 * reach; var seen: Array[float] = []; var err := 0.0; var n := 0; var worst := 0.0; var last := 0.0
	for k in 90 * 30:
		put(); seen.append(car.speed_mph)
		if k % 32 == 0 and seen.size() > 25:
			var e: float = mph - seen[-25]
			x = clampf(x + gain * e + gain * 2.0 * (e - last), 0.02, 1.0); last = e
		await press(by, x)
		if k > 90 * 12: err += pow(car.speed_mph - mph, 2.0); n += 1; worst = maxf(worst, absf(car.speed_mph - mph))
	return [sqrt(err / n), worst]

## From 30, brake for a line 45 m ahead.
func stop(by: String, s: int) -> Array:
	rng.seed = s; await ready(30.0)
	var reach := 1.0 / ThumbPedals.STOP_FLAT if by == "thumb" else 1.0; var left := 45.0; var x := -0.05 * reach; var hard := 0.0; var jolt := 0.0; var was: float = car.speed; var a0 := 0.0; var seen: Array[float] = [car.speed]
	for k in 90 * 14:
		put(); var v: float = car.speed; left -= v / 90.0; seen.append(v)
		if k % 18 == 0:
			var need := v * v / (2.0 * maxf(left - 0.2, 0.3)); var now := (seen[maxi(0, seen.size() - 28)] - v) / (27.0 / 90.0) if seen.size() > 28 else 0.0
			x = clampf(x - 0.035 * reach * (need - now), -0.95, -0.03)
		await press(by, x)
		var acc: float = (was - car.speed) * 90.0; was = car.speed; a0 = lerpf(a0, acc, 0.15)
		if car.speed > 0.0: hard = maxf(hard, a0); jolt = a0
		else: break
	return [absf(left), hard, jolt]

func move_off(by: String) -> Array:
	rng.seed = 9; await ready(0.0); await wait(0.3)
	# Both press until the pedal is half down: the thumb has further to go.
	var far := 0.5
	if by == "thumb": while ThumbPedals.curve(ThumbPedals.push(Vector2(0.06, far)), ThumbPedals.GO_FLAT) < HandDrive.pedal(0.5): far += 0.01
	var hard := 0.0; var was: float = car.speed; var a := 0.0
	for k in 90 * 12:
		put(); await press(by, minf(far, far * k / 90.0)); a = lerpf(a, (car.speed - was) * 90.0, 0.15); was = car.speed; hard = maxf(hard, a)
		if car.speed_mph > 15.0: return [hard, k / 90.0]
	return [hard, 99.0]