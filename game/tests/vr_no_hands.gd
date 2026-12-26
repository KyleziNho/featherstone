extends SceneTree
## Headset logic with NO controllers: drives a piece of the mock test with real key events, as the learner would.
## No headset is used or started. Shows that the keys work, and what gets marked. (A pad needs a real pad.)
##   godot --headless --xr-mode off --fixed-fps 90 --path game -s res://tests/vr_no_hands.gd -- --simvr --mute --nosave
var main; var n := 0; var going := false; var down := {}; var t := 0.0; var faults := []

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	physics_frame.connect(_tick)
	_go()

func _key(k: Key, on: bool) -> void:
	if down.get(k, false) == on: return
	down[k] = on
	var e := InputEventKey.new()
	e.physical_keycode = k; e.pressed = on
	Input.parse_input_event(e)

func _go() -> void:
	await create_timer(1.0).timeout
	main.rig.sim_state = {"tracked": [false, false]}
	print("menu visible ", main.panel.visible, " hands drawn ", main.rig.gloves.map(func(g): return g.visible))
	# the menu, by keyboard alone
	var at: int = main.panel.index
	_key(KEY_DOWN, true)
	await create_timer(0.2).timeout
	_key(KEY_DOWN, false)
	print("arrow key moves the menu: ", at, " -> ", main.panel.index)
	main.start_level("rio-10", {"from_s": 700.0, "seed": 3})
	while main._starting or main.state != 1: await process_frame
	main.coach.fault.connect(func(f): faults.append(f); print("FAULT s=%d t=%.0f %s %s/%s: %s" % [f.s, f.t, f.severity, f.heading, f.kind, f.show]))
	going = true

func _tick() -> void:
	if not going: return
	t += 1.0 / Engine.physics_ticks_per_second
	var car = main.car
	var w = main.world
	var line = w.route_line
	var s: float = w.track.s
	if s < 0.0: s = w.track.last_s
	var v: float = car.speed
	var aim: Vector3 = line.at(s + 4.0 + v)
	var e := angle_difference(-car._yaw, atan2(aim.x - car.global_position.x, aim.y + car.global_position.z))
	_key(KEY_W, v < 11.5)
	_key(KEY_D, e > 0.02)
	_key(KEY_A, e < -0.02)
	n += 1
	if n % 900 == 0: print("t=%.0f s=%.0f mph=%.0f steer=%.2f source=%s hands=%d drawn wheel=%.0f deg look_ok=%s" % [t, s, car.speed_mph, car.steer, car.input.source, car.hands, main.rig.grab.angle, car.look_ok])
	if s > 1440.0 or t > 90.0:
		going = false
		main.coach.ledger.finish()
		print("END s=%.0f counters %s passed=%s" % [s, main.coach.ledger.counters(), main.coach.ledger.passed()])
		for f in main.coach.ledger.faults: print("MARKED %s %s: %s %s" % [f.severity, f.heading, f.show, f.why])
		quit()
