extends SceneTree
var main; var car; var phase := 0; var t := 0.0; var p0 := Vector3.ZERO; var hits := 0; var maxr := 0.0; var maxd := 0.0; var pts: Array = []; var ymin := 9.0; var ymax := -9.0; var lasty := 0.0; var maxstep := 0.0; var steermax := 0.0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); physics_frame.connect(tick)
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.pressed = on; Input.parse_input_event(e)
func go(n: int, robot = null, at := Transform3D(Basis.IDENTITY, Vector3(-1.85, 0, 48))) -> void:
	phase = n; t = 0.0; car.reset_to(at); car.set_robot(robot); p0 = car.global_position; hits = 0; ymin = 9.0; ymax = -9.0; maxstep = 0.0; lasty = car.global_position.y; steermax = 0.0; pts = []
var waited := 0.0
func tick() -> void:
	# Without --level=learn it used to sit in the menu for ever; a phase that never ended hung it too.
	waited += 1.0 / Engine.physics_ticks_per_second
	if waited > 120.0: print("HANDLING STUCK in phase ", phase, " (it needs --level=learn)"); quit(1); return
	car = main.car
	if not main.coach: return
	main.coach.set_physics_process(false); car.enabled = true
	if phase == 0: car.kerb.connect(func(_k): hits += 1); go(1, {"throttle": 1.0}); return
	t += 1.0 / Engine.physics_ticks_per_second
	var y: float = car.global_position.y; maxstep = maxf(maxstep, absf(y - lasty)); lasty = y; ymin = minf(ymin, y); ymax = maxf(ymax, y)
	match phase:
		1:
			if car.speed_mph >= 30.0: print("0-30 mph full go %.1f s" % t); phase = 2; t = 0; p0 = car.global_position; car.set_robot({"brake": 1.0})
		2:
			if car.speed_mph < 0.05: print("30-0 full brake %.1f m (Highway Code braking 14 m)" % car.global_position.distance_to(p0)); go(3, {})
		3:
			if t > 8: print("creep settles at %.1f mph; 8 s covers %.1f m" % [car.speed_mph, car.global_position.distance_to(p0)]); go(4, {"brake": 0.12, "throttle": 0.0})
		4:
			if t > 4: print("light brake holds: moved %.2f m" % car.global_position.distance_to(p0)); go(5, {"steer": 1.0}, Transform3D(Basis.IDENTITY, Vector3(60, 0, -20)))
		5:
			pts.append(car.global_position)
			if t > 25:
				var a := Vector3(1e9, 0, 1e9); var b := -a
				for p in pts.slice(400): a = a.min(p); b = b.max(p)
				var dia: float = b.x - a.x; print("full lock at %.1f mph: centre circle %.1f m, about %.1f m kerb to kerb" % [car.speed_mph, dia, 2.0 * (Vector2(sqrt(pow(dia / 2, 2) - pow(1.275, 2)) + 0.75, 2.55).length())]); go(6, {"steer": -0.12, "throttle": 0.25})
		6:
			if t > 5: print("over the kerb at %.0f mph: kerb events %d, height %.2f to %.2f m, biggest rise per tick %.1f mm, tilt %.3f rad" % [car.speed_mph, hits, ymin, ymax, maxstep * 1000, car._roll]); go(7); key(KEY_W, true)
		7:
			if t > 4 and t < 6: key(KEY_D, true); steermax = maxf(steermax, absf(car.lateral_accel))
			elif t >= 6 and t < 7: key(KEY_D, false)
			elif t >= 7 and t < 7.02: print("keyboard D held 2 s at %.0f mph: peak sideways %.1f m/s2, steer after release %.3f" % [car.speed_mph, steermax, car.steer]); key(KEY_W, false); key(KEY_SPACE, true)
			elif t > 11: key(KEY_SPACE, false); print("Space stops it: %.1f mph" % car.speed_mph); go(8, {"throttle": 1.0, "steer": 1.0})
		8:
			maxr = maxf(maxr, absf(car.lateral_accel)); maxd = maxf(maxd, absf(car._body.y))
			if t > 8: print("flat out, full lock: sideways peak %.1f m/s2, lean %.1f deg, upright %s" % [maxr, rad_to_deg(maxd), car.global_basis.y.y > 0.98]); quit()
