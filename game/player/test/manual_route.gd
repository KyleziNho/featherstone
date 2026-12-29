extends "res://tests/full_mock.gd"
## The careful driver of tests/full_mock.gd, on the real route with real traffic and marking, in the MANUAL car.
## It takes over the pedals and the lever; steering, looks, signals and giving way are unchanged.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/manual_route.gd -- --manual --mute --nosave --flat --from=700 --to=1900 [--help_level=gears|helped|real]
var gas_i := 0.0; var waited := 0.0; var clutch := 0.0; var want_gear := 1; var step := "stand"; var step_t := 0.0; var changes := 0; var stalls := 0; var linked = null; var was_gear := 0
var off_in := 1                  ## the gear it moves off in. 3 is a mistake on purpose


func _tick() -> void:
	if going and main.manual.on() and car.gearbox != linked:
		linked = car.gearbox
		linked.settings.help = a.get("help_level", "gears"); linked.apply()
		linked.stalled.connect(func(i): stalls += 1; print("STALLED s=%d %s step %s" % [s, i, step]))
		linked.hint.connect(func(x): print("HINT s=%d %s" % [s, x]))
	super()
	if car == null: return
	var r: Variant = car.input._robot
	if r == null or r.has("gear") or car.gearbox == null: return
	_pedals(r, 1.0 / Engine.physics_ticks_per_second)
	car.set_robot(r)


func _done(how: String) -> void:
	print("MANUAL level ", car.gearbox.settings.help if car.gearbox else "none", ", gear changes ", changes, ", stalls ", stalls)
	super(how)


## Another driver may pick gears its own way (test/guide.gd does as it is told).
func _gear(mph: float, now: int) -> int: return gear_for(mph, now)


## The manual's menu starts on its lessons, so the mock test is chosen by name.
func press(k: Key) -> void:
	if k == KEY_ENTER and main.state == 0 and not main._starting: main._chosen("mock"); await process_frame
	else: await super(k)


static func gear_for(mph: float, now: int) -> int:
	var up := [0.0, 11.0, 19.0, 29.0, 40.0]
	var g := 1
	for i in range(1, 5): if mph > up[i] - (4.0 if now > i else 0.0): g = i + 1
	return g


func _pedals(r: Dictionary, dt: float) -> void:
	var gb = car.gearbox
	var v: float = absf(car.speed)
	var back: bool = r.get("reverse", false)
	var brake: float = r.brake
	var err: float = -1.0 if brake > 0.0 else (r.throttle - _hold(v)) / 0.35
	var need_go: bool = brake <= 0.0 and r.throttle > 0.0
	r.erase("reverse")
	if gb.gear != was_gear:
		was_gear = gb.gear
		if gb.gear != 0: changes += 1
	# gas: a steady foot that adds a little until the speed is right
	gas_i = clampf(gas_i + err * dt * 0.25, 0.0, 0.7) if need_go else 0.0
	var gas := clampf(gas_i + err * 0.16, 0.0, 0.8) if need_go else 0.0
	var easy: bool = gb.settings.help == "gears"
	waited = waited + dt if v < 0.05 and not need_go else 0.0
	step_t += dt
	if v < 0.3 and step in ["go", "change", "pull", "bite"] and not need_go: _to("stand")
	match step:
		"stand":
			clutch = 0.0 if easy or gb.gear == 0 else 1.0
			gas = 0.0
			want_gear = -1 if back else off_in
			if waited > 3.0: r.handbrake = true
			if waited > 3.5 and not easy: want_gear = 0
			if need_go: _to("ready")
		"ready":                       # clutch down, 1st, then up to the bite with the handbrake still on
			want_gear = -1 if back else off_in
			gas = 0.0
			if not easy: clutch = 1.0
			if gb.gear == want_gear and step_t > 0.4: _to("bite")
		"bite":
			gas = 0.38 if not easy else 0.3
			if not easy: clutch = move_toward(clutch, gb.drive.bite() - 0.03, dt / (0.5 if clutch > 0.75 else 1.6))
			if easy or clutch <= gb.drive.bite() - 0.02:
				r.handbrake = false
				_to("pull")
		"pull":
			gas = 0.40 if not easy else maxf(gas, 0.25)
			clutch = move_toward(clutch, 0.0, dt / 1.8) if need_go or easy else 1.0      # changed our mind: clutch down again
			if clutch <= 0.0 and v > 1.0: _to("go")
			if not need_go and v > 1.0: _to("go")
		"go":
			clutch = 0.0
			want_gear = gb.gear if gb.gear != 0 else _gear(v * 2.237, 1)
			if back: want_gear = -1
			elif step_t > 1.2 and _gear(v * 2.237, gb.gear) != gb.gear and v > 1.5: _to("change"); want_gear = _gear(v * 2.237, gb.gear)
			if not easy and (brake > 0.0 and v < 2.6 or v < (1.2 if gb.gear == 1 else 2.0)): clutch = 1.0
			if not easy and need_go and v < 0.3 and step_t > 1.0: _to("ready")      # nearly stopped, then clear again: find the bite again
		"change":
			gas = 0.0
			if not easy: clutch = move_toward(clutch, 1.0 if gb.gear != want_gear else 0.0, dt / (0.12 if gb.gear != want_gear else 0.7))
			if gb.gear == want_gear and clutch <= 0.0 and step_t > 0.4: _to("go")
			elif step_t > 3.0: _to("go")
	if not gb.running:                 # stalled: handbrake, clutch right down, start it, then move off again
		r.handbrake = true
		gas = 0.0
		clutch = 1.0
		if gb.settings.help == "real" and gb.clutch > 0.9 and step_t > 0.0: gb.start()
		_to("ready")
	r.gear = want_gear if easy or clutch > 0.9 or step == "stand" else gb.gear
	r.clutch = clutch
	r.throttle = gas
	if not r.has("handbrake"): r.handbrake = gb.handbrake and step in ["stand", "ready", "bite"]


func _to(n: String) -> void:
	step = n
	step_t = 0.0
