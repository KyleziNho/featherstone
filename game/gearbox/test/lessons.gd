extends SceneTree
## Runs every lesson in the whole game with a robot learner. Needs the patch.
## godot --headless --fixed-fps 90 -s res://gearbox/test/lessons.gd -- --level=gears-move --flat --mute --nosave --help=real [--clumsy]
var main; var car; var gb; var n := 0; var last := ""; var d := {"throttle": 0.0, "brake": 0.0, "clutch": 0.0, "steer": 0.0, "handbrake": true, "gear": 0}
var help := "gears"; var clumsy := false; var t0 := 0; var wait := 0.0; var over := false; var stall_t := 0.0; var long_words := []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--help="): help = a.get_slice("=", 1)
		if a == "--clumsy": clumsy = true
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	physics_frame.connect(_tick)

func _done(r: Dictionary) -> void:
	over = true
	print("RESULT %s %s: %s | %s | clean %d of %d, stalls %d, %d s" % [r.lesson, help, r.good, r.fix, r.clean, r.turns, r.stalls, (n - t0) / 90])
	quit(0 if long_words.is_empty() and (clumsy or r.clean == r.turns) else 1)

func _tick() -> void:
	n += 1
	if main.step.get("main", "") != "" and DashScreen.wrong(main.step) != "" and not DashScreen.wrong(main.step) in long_words: long_words.append(DashScreen.wrong(main.step)); print("FAIL words: ", long_words[-1])
	if over: return
	if n > 90 * 400: print("TIMEOUT at ", last); quit(2); return
	if n == 1: return
	car = main.car; gb = car.gearbox
	if gb == null:
		if n > 5: main.manual.set_on(true)
		return
	if main.coach == null or not main.coach.has_method("own_clutch"): return
	var c = main.coach
	if gb.settings.help != help: gb.settings.help = help; gb.apply(); car.set_robot(d); main.retry(); return
	if t0 > 0 and n % 450 == 0 and OS.get_cmdline_user_args().has("--why"): print("    ", d, " rpm %.0f grip %.2f gear %d hb %s v %.1f run %s en %s pos %s" % [gb.rpm, gb.drive.grip, gb.gear, gb.handbrake, car.speed, gb.running, car.enabled, car.global_position])
	if t0 == 0: t0 = n; c.finished.connect(_done)
	if c._done or c.k < 0 or c.k >= c.steps.size(): return
	var dt := 1.0 / 90
	var s: String = c.steps[c.k].do
	if s != last: last = s; wait = 0.0; print("  %5.1f s  %-34s %4.1f mph gear %s" % [(n - t0) / 90.0, s, car.speed_mph, gb.gear_text()])
	wait += dt
	var own: bool = c.own_clutch()
	var mph: float = car.speed_mph
	var look := ""
	var cl := func(to: float, rate: float): d.clutch = move_toward(d.clutch, to, rate * dt)
	var hold := func(v: float): d.throttle = clampf((v - mph) * 0.08 + 0.12, 0.0, 0.6); d.brake = 0.0
	if not gb.running and not s.begins_with("Handbrake on") and s != "Clutch down" and s != "Neutral" and not s.begins_with("Click") and not s.begins_with("G:"):
		d.handbrake = true; d.clutch = 1.0; d.throttle = 0.0; d.brake = 0.4; stall_t += dt
		if stall_t > 1.0: gb.start(); stall_t = 0.0
	elif s == "First gear":
		if mph < 0.5: d.handbrake = true
		cl.call(1.0, 5.0); d.gear = 1 if d.clutch > 0.95 or not own else 0; d.throttle = 0.0
	elif s.begins_with("A little gas") or s.begins_with("A bit more"): d.throttle = 0.26 if s.begins_with("A bit") else 0.16
	elif s.begins_with("Clutch up slowly"):
		if clumsy and c.turn == 0 and c.stalls == 0: d.clutch = 0.0
		elif gb.drive.grip < (0.13 if c.id == "hill" else 0.08): cl.call(0.0, 0.5)
	elif s.begins_with("Look all"): look = "shoulder_r" if wait > 0.5 else "rear"
	elif s.begins_with("Hold some gas"): d.throttle = 0.35
	elif s.begins_with("Handbrake off"):
		d.handbrake = false
		if not own: d.throttle = 0.35
	elif s.begins_with("Clutch slowly up"): cl.call(0.0, 0.35); d.throttle = 0.3; d.brake = 0.0
	elif " gear at " in s or s in ["Clutch, second gear", "Clutch, third gear"]:
		var g := 2 if "econd" in s else 3
		if gb.gear != g:
			if mph < (9.0 if g == 2 else 19.0) and d.gear != g: d.throttle = 0.4; d.clutch = 0.0
			else:
				d.throttle = 0.0; cl.call(1.0, 6.0)
				if d.clutch > 0.9 or not own: d.gear = g
		else: cl.call(0.0, 2.5); d.throttle = 0.35
	elif s.begins_with("Up to"): d.throttle = 0.4
	elif s.begins_with("Hold about"): hold.call(29.0)
	elif s.begins_with("Check mirrors") or s == "Brake gently": look = "rear"; d.throttle = 0.0; d.brake = 0.3
	elif s.begins_with("Clutch, then stop") or s.begins_with("Brake to a stop"):
		d.brake = 0.3; d.throttle = 0.0
		if mph < 7.0: cl.call(1.0, 6.0)
	elif s == "Neutral": d.gear = 0; d.brake = 0.2
	elif s == "Clutch down": d.throttle = 0.0; cl.call(1.0, 5.0)
	elif s.begins_with("Mirrors, then") or s.begins_with("Brake "):
		look = "rear"
		d.throttle = 0.0
		if not (clumsy and c.turn == 0): d.brake = 0.35
	elif s.begins_with("Second"):
		if gb.gear != 2:
			d.brake = 0.0; cl.call(1.0, 6.0)
			if d.clutch > 0.9 or not own: d.gear = 2
		else: cl.call(0.0, 2.5); hold.call(14.0)
	elif s.begins_with("Look right"):
		look = "right"
		var go: bool = not main.world.other_near() and not (c._other and not c._sent)
		var left: float = main.world.to_line(car)
		if go or clumsy or left < -0.5:
			if gb.gear == 2 and mph > 5.0: d.clutch = 0.0; hold.call(13.0)
			elif gb.gear != 1:
				d.brake = 0.3; d.clutch = 1.0
				if mph < 1.0: d.gear = 1
			else: d.brake = 0.0; d.throttle = 0.3; cl.call(0.0, 0.45)
		else:
			d.throttle = 0.0; d.brake = clampf(mph * mph / maxf(left - 1.0, 0.3) * 0.05, 0.0, 0.8) if left < 12.0 else 0.0
			if mph < 5.0: d.clutch = 1.0
			if mph < 1.0: d.gear = 1; d.brake = 0.4
	elif s.begins_with("Gear in"):
		hold.call(20.0)
		if gb.gear != 2 and mph < 24.0:
			cl.call(1.0, 6.0); d.throttle = 0.0
			if d.clutch > 0.9 or not own: d.gear = 2
		else: cl.call(0.0, 2.5)
	elif s == "Gentle gas": d.throttle = 0.35
	elif s.begins_with("Gentle"): hold.call(20.0)
	elif s.begins_with("Keep going"): d.throttle = 0.35
	elif s.begins_with("Clutch down again"): cl.call(1.0, 3.0)
	elif s.begins_with("Let the"): d.handbrake = false; d.clutch = 0.0
	elif s.begins_with("Handbrake on"): d.handbrake = true; d.brake = 0.2
	elif s.begins_with("Click") or s.begins_with("G:"):
		if wait > 0.5 and wait < 0.52: gb.start()
	car.look_ok = true; car.look_target = look
	# Keep to the left lane.
	var aim := Vector3(-1.85, 0, car.global_position.z - 8.0)
	if c.id == "bend": aim = main.world.point(main.world.locate(car.global_position).x + 8.0, -1.85)
	if c.id == "roundabout" and main.world.to_line(car) < 0.0: aim = car.global_position + Vector3(-3, 0, -8)
	var p: Vector3 = car.global_transform.affine_inverse() * aim
	d.steer = clampf(atan(2.0 * p.x / p.length_squared() * 2.55) / 0.6, -1, 1)
	car.set_robot(d.duplicate())
