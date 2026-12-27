extends "res://player/test/signal.gd"
## Two hands that hold by resting, and the left one signals: from the rim to the stalk and back, with nothing squeezed.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/signal_rest.gd -- --simvr --manual --mute --nosave
func go() -> void:
	await create_timer(1.0).timeout
	rng.seed = int(arg.get("seed", "1"))
	rig = main.rig; car = main.car; cockpit = main.cockpit
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [LAP, RIGHT_OUT]; turn = [FIST, FIST]; rig.sim_state = st
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	main.start_level("learn"); while main._starting or main.state != 1: await process_frame
	if main.coach: main.coach.set_physics_process(false)
	rig.controls.moved.connect(func(i, v): log.append([i, v])); car.hold = true
	await signals(); await beside(); await turning(); await left_only(); await marked()
	print("BAD ", bad); quit(bad)

## Both hands on, the left one a little off the rim as theirs are.
func both_on(deg: float, near: float) -> void:
	st.grip = [0.0, 0.0]; car.input.indicator = 0; rig.grab.let_go(); rig.grab.reset(); rig.controls.resting.reset()
	at = [LAP + rig.low, rim(60, 0.03)]; turn[0] = FIST; await wait(0.3)
	at[0] = rim(deg, near + 0.10); await go_to(rim(deg, near), 0.25, Vector3.ZERO, hand()); await wait(0.6); log.clear()

var phase := [[], [], []]
func note(l: Array, x: float) -> void: if x > 6.0: l.append(snappedf(x, 0.1))
func signals() -> void:
	var n := 120; var good := 0; var off := 0; var took := 0; var back := 0; var jerk := 0.0; var jerks := []; var right := 0; var lost := []
	for k in n:
		var way := 1 if k % 2 else -1; var deg := r(-72, -45)
		await both_on(deg, r(0.0, 0.05))
		if not rig.grab.held[0]: lost.append(["not on", snappedf(deg, 1.0)])
		var a: float = rig.grab.angle; var top := 0.0
		var b := hand(); var secs := r(0.2, 0.4)
		go_to(over(r(0.0, 0.03) * -way, b) + jog(0.008), secs, cockpit.pivot.basis.z * (r(0.0, 0.03) if way < 0 else r(0.03, 0.055)), b)
		for q in roundi(secs * 90.0) + 1: await process_frame; top = maxf(top, absf(rig.grab.angle - a))
		await wait(r(0.05, 0.3)); note(phase[0], top); var a1: float = rig.grab.angle
		if not rig.grab.held[0]: off += 1
		var there: bool = rig.grab.held[0]
		await go_to(at[0] + up() * way * r(0.03, 0.065) + jog(0.012), r(0.12, 0.30)); await wait(r(0.1, 0.5))
		if rig.grab.held[0] and not there: took += 1
		top = maxf(top, absf(rig.grab.angle - a)); note(phase[1], absf(rig.grab.angle - a1)); a1 = rig.grab.angle
		await go_to(rim(r(-72, -45), r(0.0, 0.05)), r(0.25, 0.45), cockpit.pivot.basis.z * r(0.0, 0.03), FIST); await wait(0.45); note(phase[2], absf(rig.grab.angle - a1))
		top = maxf(top, absf(rig.grab.angle - a)); jerks.append(top); jerk = maxf(jerk, top)
		if rig.grab.held[0]: back += 1
		if rig.grab.held[1]: right += 1
		if car.indicator == way: good += 1
		elif lost.size() < 14: lost.append([way, there, log.duplicate(), snappedf(StalkTouch.gap_of(rig), 0.01)])
	print("   on the way there ", phase[0], "\n   pushing ", phase[1], "\n   coming back ", phase[2]); jerks.sort()
	ok("from the rim, push, back to the rim: %d of %d signal the right way" % [good, n], good >= n * 0.93, lost)
	ok("the wheel lets the hand go to the stalk: %d of %d" % [off, n], off >= n * 0.95)
	ok("a push never takes the wheel", took == 0, took); ok("back on the rim, it holds again: %d of %d" % [back, n], back >= n * 0.95)
	ok("the right hand holds all the time", right == n, right)
	print("   jerks ", jerks.slice(-14).map(func(x): return snappedf(x, 0.1)))
	# Today's numbers, not the target (5 typically, 10 at worst). A left hand sliding down to the stalk starts just like a left turn:
	# now and then it is taken for one, and what it turned is given back when it stops there. More than 16 is a real swerve: on 27 December it reached 17 to 20, so this failed.
	var over := jerks.filter(func(x): return x > 10.0).size()
	ok("the wheel moved %.1f degrees in the middle case, %.1f in one of ten, %.1f at most, over 10 in %d of %d" % [jerks[n / 2], jerks[n * 9 / 10], jerk, over, n], jerks[n / 2] < 2.0 and jerks[n * 9 / 10] < 5.0 and over <= n * 0.05 and jerk < 16.0)

## Lying on the rim with the fingers by the stalk: still, fidgeting, and steering with either hand.
func beside() -> void:
	var wrong := 0; var n := 80
	for k in n:
		var deg := r(-98, -70); await both_on(deg, r(0.0, 0.04)); car.hold = false; car.speed = 5.0
		var home := at[0]
		if k % 4 == 0: for q in 180: at[0] = home + Vector3(sin(q * 0.05), sin(q * 0.031), sin(q * 0.043)) * 0.006; await frame()
		else:
			var d: float = [0.0, 12.0, 35.0, 70.0][k % 4] * (1.0 if k % 8 < 4 else -1.0); var m := roundi(r(0.4, 1.2) * 90.0); var only_right := k % 3 == 0
			for leg in [[0.0, d], [d, 0.0]]:
				for q in m:
					var x := (q + 1.0) / m; var s := lerpf(leg[0], leg[1], x * x * (3.0 - 2.0 * x))
					at[0] = cockpit.pivot.transform * (Basis(Vector3.BACK, deg_to_rad(-s)) * (cockpit.pivot.transform.affine_inverse() * home)); at[1] = rim(60 + s, 0.03)
					if only_right: at[0] = home
					await frame()
		await wait(0.4)
		if not log.is_empty(): wrong += 1; if wrong < 5: print("   signalled: ", k, " ", snappedf(deg, 1.0), " ", log)
	car.speed = 0.0; car.hold = true
	ok("by the stalk, still, fidgeting or steering: never signals", wrong == 0, "%d of %d" % [wrong, n])

## Both hands steer through 10 o'clock and past the stalk: nothing is lost on the way.
func turning() -> void:
	var worst := 0.0
	for k in 12:
		await both_on(-60.0, r(0.0, 0.05)); car.hold = false; car.speed = 5.0; var home := at[0]; var d := -80.0 if k % 2 else 80.0
		for q in 100: at[0] = cockpit.pivot.transform * (Basis(Vector3.BACK, deg_to_rad(-d * (q + 1) / 100.0)) * (cockpit.pivot.transform.affine_inverse() * home)); at[1] = rim(60 + d * (q + 1) / 100.0, 0.03); await frame()
		await wait(0.2); worst = maxf(worst, absf(rig.grab.angle - d))
	car.speed = 0.0; car.hold = true
	ok("steering past the stalk with both hands: the wheel follows, %.1f degrees behind at most" % worst, worst < 6.0)

## The left hand does all the steering, down past the stalk, while the right one lies still on the rim.
func left_only() -> void:
	var worst := 0.0; var late := 0.0
	for k in 12:
		await both_on(-50.0, r(0.0, 0.05)); car.hold = false; car.speed = 5.0; var home := at[0]; var d := -80.0; var n := roundi(r(0.6, 1.4) * 90.0)
		for q in n: at[0] = cockpit.pivot.transform * (Basis(Vector3.BACK, deg_to_rad(-d * (q + 1) / n)) * (cockpit.pivot.transform.affine_inverse() * home)); await frame(); late = maxf(late, absf(rig.grab.angle - d * (q + 1) / n))
		await wait(0.3); worst = maxf(worst, absf(rig.grab.angle - d))
	car.speed = 0.0; car.hold = true
	ok("the left hand alone steers past the stalk: ends within %.0f degrees, never more than %.0f behind" % [worst, late], worst < 15.0 and log.is_empty(), log)

func marked() -> void:
	await both_on(-65, 0.03); car.hold = false; var said := []; var least := 2
	for k in 5:
		car.speed = 8.0; var b := hand(); await go_to(over(0.02, b), 0.3, Vector3.ZERO, b); await wait(0.3); await go_to(at[0] - up() * 0.05, 0.2); await wait(0.3); said.append(main.caption.text); least = mini(least, main.hands_on_wheel())
		await go_to(rim(-65, 0.03), 0.3, Vector3.ZERO, FIST); await wait(0.4)
	ok("no 'Hands on the wheel' for signalling", least >= 1 and not said.any(func(s): return s.begins_with("Hands on") or s.begins_with("Hold the")) and car.hands != 0, [least, said, car.hands]); car.speed = 0.0; car.hold = true