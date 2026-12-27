extends "res://player/test/manual.gd"
## The examiner's emergency stop in the real game, on the real route, with the brake that builds up: L2 and the thumbstick,
## prompt and full, from 20, 25 and 30 mph. Prompt full braking passes; a late or feeble one is still marked.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/estop.gd -- --simvr --manual --mute --nosave
var straight := 1000.0
func go() -> void:
	await create_timer(1.0).timeout
	rig = main.rig; car = main.car; cockpit = main.cockpit; rest()
	await level("rio-10", {"from_s": 1000.0, "seed": 3})      # nobody steers here, so: the straightest 110 metres
	var line = main.world.route_line; var best := 9.0
	for q in range(300, 11000, 10):
		var bend := 0.0
		for k in range(0, 110, 5): bend = maxf(bend, absf(angle_difference(line.dir(q), line.dir(q + k))))
		if bend < best and line.gives.all(func(g): return g.s < q - 5 or g.s > q + 130) and line.stops.all(func(g): return g.s < q - 5 or g.s > q + 130): best = bend; straight = q
	print("straight at ", straight, " bend ", rad_to_deg(best))
	for by in ["L2", "stick"]:
		for mph in [20.0, 25.0, 30.0]:
			var r: Array = await one(by, mph, 0.6, 1.0)
			ok("%s from %d: prompt and full passes. %.1f m after the brake, hardest %.1f m/s2" % [by, mph, r[1], r[2]], r[0].is_empty() and r[1] > 0.0, r[0])
		var late: Array = await one(by, 30.0, 1.6, 1.0); ok(by + ": braking late is still marked", late[0].has("slow"), late[0])
		var weak: Array = await one(by, 30.0, 0.6, 0.36 if by == "L2" else 0.62); ok(by + ": a feeble brake is still marked", weak[0].has("weak"), weak[0])
	print("BAD ", bad, " of ", bad + n_ok); quit(mini(bad, 100))

## Steady speed on the right trigger until the foot moves.
func cruise(mph: float, secs: float) -> void:
	for k in roundi(secs * 90.0): st.trigger[1] = clampf(0.3 + (mph / Feel.MPH - car.speed) * 0.5, 0.0, 1.0); await wait(0.01)

func one(by: String, mph: float, wait_s: float, how: float) -> Array:
	await level("rio-10", {"from_s": straight, "seed": 3}); gb = car.gearbox; rest()
	at = [rim(-60), rim(60)]; await wait(0.6)
	var det = main.coach.detectors
	gb.lever.reset(2 if mph < 24.0 else 3); gb.drive.set_gear(gb.lever.gear if "gear" in gb.lever else 2); gb.handbrake = false; car.enabled = true; car.hold = false
	var got := []; 
	for k in 90: car.speed = mph / Feel.MPH; st.trigger[1] = 0.35; await wait(0.01)      # up to speed, engine too
	await cruise(mph, 0.7)
	det.say_stop_now(); await cruise(mph, wait_s)
	var v0: float = car.speed_mph; if absf(v0 - mph) > 2.0: got.append("not at speed: %.1f" % v0)
	var x := 0.0; var a := 0.0; var re := -9.0
	st.trigger[1] = 0.0
	if by == "L2": st.trigger[0] = how
	else: st.stick[1] = Vector2(0.05, -how)
	for k in 90 * 14:
		if not det.estop.is_empty(): a = maxf(a, det.estop.peak); re = det.estop.react
		x += car.speed / 90.0; await wait(0.01)
		if det.estop.is_empty(): break
	await wait(1.5)
	print("   %s %.0f wait %.1f how %.2f: at %.1f react %.2f peak %.2f foot %.2f waiting %s faults %s" % [by, mph, wait_s, how, v0, re, a, car.brake, main.coach.ledger._wait.map(func(q): return [q.heading, q.get("kind")]), main.coach.ledger.faults.map(func(q): return [q.heading, q.get("kind")])])
	for w in main.coach.ledger._wait + main.coach.ledger.faults: if str(w.heading) == "controlled_stop": got.append(str(w.get("kind", w.get("rule", w))))
	rest(); return [got, x, a]