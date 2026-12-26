extends SceneTree
## The real car with the manual fitted, driven by a robot and by a pretend hand. Needs the CONNECT.md lines.
## godot --headless --fixed-fps 90 -s res://gearbox/test/drive.gd -- [--hz=30]
var car; var gb; var rig; var cockpit
var bad := 0
var log_: Array = []
var ground: StaticBody3D

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1

func secs(t: float) -> void:
	for i in maxi(1, roundi(t * Engine.physics_ticks_per_second)): await physics_frame

func fresh(help: String, hill := 0.0) -> void:
	log_.clear()
	ground.rotation.x = atan(hill)
	gb.settings.help = help; gb.apply()
	await secs(0.1)
	car.set_robot({"throttle": 0.0, "brake": 0.0, "steer": 0.0, "clutch": 0.0, "handbrake": true})
	car.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 0, 100)))
	car._pitch = atan(hill)
	await secs(0.5)

func robot(d: Dictionary) -> void:
	var r: Dictionary = car.input._robot.duplicate(); r.merge(d, true); car.set_robot(r)

func _controls(st: Dictionary) -> void:
	st.trigger = [0.0, 0.0]; await secs(0.4)
	check(gb.checking() and gb._map == "left_foot" and gb._check[0][0] == "clutch", "new controls: car held, asks for the clutch first")
	for press in [["trigger", 0], ["stick", 1], ["trigger", 1]]:
		st[press[0]][press[1]] = 1.0 if press[0] == "trigger" else Vector2(0, -1)
		await secs(0.2)
		st[press[0]][press[1]] = 0.0 if press[0] == "trigger" else Vector2.ZERO
		await secs(0.2)
	check(not gb.checking(), "clutch, brake, go pressed: ready")

func _initialize() -> void: run()

func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--hz="): Engine.physics_ticks_per_second = int(a.get_slice("=", 1))
	ground = StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); ground.add_child(cs); root.add_child(ground)
	car = load("res://player/player_car.gd").new(); root.add_child(car)
	rig = load("res://player/vr_rig.gd").new(); car.body.add_child(rig); rig.setup(car, true, true)
	cockpit = load("res://player/cockpit.gd").new(); cockpit.kind = "celica"; car.body.add_child(cockpit); await process_frame; cockpit.setup(); rig.wheel_pivot = cockpit.pivot
	gb = load("res://gearbox/gearbox.gd").new(); gb.attach(car, rig, cockpit, false)
	for s in ["stalled", "rolled_back", "restarted", "grind", "handbrake_drive", "hint"]: gb.connect(s, func(x): log_.append([s, x]))
	gb.wrong_gear.connect(func(k, g): log_.append(["wrong_gear", k, g]))
	gb.gear_changed.connect(func(a, b): log_.append(["gear", a, b]))
	await secs(0.3)

	await fresh("gears")
	check(car.speed == 0.0 and gb.running and gb.gear == 0, "starts in neutral, engine on, handbrake on")
	robot({"gear": 1}); await secs(0.6)
	robot({"handbrake": false, "throttle": 0.35}); await secs(3.0)
	check(car.speed_mph > 8.0, "gears only: moves off, %.1f mph" % car.speed_mph)
	for g in [2, 3, 4]:
		robot({"gear": g}); await secs(2.5)
	check(gb.gear == 4 and gb.running, "1 2 3 4: %.0f mph, %.0f rpm" % [car.speed_mph, gb.rpm])
	robot({"throttle": 0.0, "brake": 0.5}); await secs(6.0)
	check(car.speed == 0.0 and gb.running, "brakes to a stop in 4th, does not stall")
	robot({"gear": -1, "brake": 0.0, "throttle": 0.2}); await secs(2.5)
	check(car.speed < -0.5 and car.reverse, "reverse: %.1f mph backwards" % car.speed_mph)
	print("  ", log_)

	await fresh("real")
	robot({"gear": 1, "clutch": 0.0}); await secs(0.6)
	check(gb.gear == 0 and log_.any(func(x): return x[0] == "grind"), "clutch up: grinds, stays out")
	robot({"gear": 1, "clutch": 1.0}); await secs(0.6)
	check(gb.gear == 1, "clutch down: 1st goes in")
	robot({"handbrake": false, "clutch": 0.0}); await secs(1.0)
	check(not gb.running and log_.any(func(x): return x[0] == "stalled" and x[1].moving_off), "clutch let go with no gas: stalls, moving off")
	await secs(0.5)
	var was: float = car.global_position.z
	gb.start(); await secs(1.2)
	check(not gb.running and log_.any(func(x): return x[0] == "restarted" and x[1].in_gear and not x[1].clutch_down) and was - car.global_position.z > 0.03, "started in gear, clutch up: lurches %.2f m and stalls again" % (was - car.global_position.z))
	robot({"clutch": 1.0}); await secs(0.1); gb.start(); await secs(0.8); check(gb.running, "clutch down: starts")
	print("  ", log_)

	await fresh("real", 0.10)
	robot({"gear": 1, "clutch": 1.0}); await secs(0.6)
	robot({"handbrake": false}); await secs(1.0)
	robot({"brake": 1.0}); await secs(1.0)
	var back := 0.0
	for x in log_: if x[0] == "rolled_back": back = x[1]
	check(back > 0.3 and back < 1.2, "hill, brake off for 1 s: rolls back %.2f m" % back)
	robot({"brake": 0.0, "handbrake": true}); await secs(0.4)
	var z: float = car.global_position.z
	robot({"throttle": 0.4}); await secs(0.4)
	for i in 30: robot({"clutch": lerpf(1.0, 0.56, i / 29.0)}); await secs(0.04)
	robot({"handbrake": false}); await secs(0.5)
	for i in 30: robot({"clutch": lerpf(0.56, 0.0, i / 29.0)}); await secs(0.04)
	check(gb.running and car.global_position.z < z - 0.5, "hill start on the bite: forward %.1f m, %.1f mph" % [z - car.global_position.z, car.speed_mph])
	print("  ", log_)

	# A pretend left hand works the lever, the clutch trigger and the brake thumbstick.
	await fresh("real")
	car.set_robot(null)
	var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	rig.sim_state = st
	rig.origin.position = Vector3.ZERO
	gb.handbrake = false
	var gate: Node3D = gb._root
	var home: Transform3D = rig.origin.global_transform.affine_inverse() * gate.global_transform
	var put := func(p: Vector3): rig.hands[0].position = home * (p + Vector3(0, 0.24, 0))
	rig.hands[1].position = Vector3(5, 5, 5)
	# "real" moves the clutch to L2, so the game must stop, explain, and wait for each press.
	put.call(Vector3(-0.5, 0.5, 0.0))
	await _controls(st)
	gb.handbrake = false
	put.call(Vector3(0.02, 0.02, 0.01)); await secs(0.2)
	check(gb.lever.glow, "hand near the lever: it glows")
	st.grip[0] = 1.0; st.trigger[0] = 1.0; await secs(0.2)
	check(gb.lever.held and not rig.grab.held[0], "grip takes the lever, not the wheel")
	for i in 30: put.call(Vector3(0.02 - 0.042 * minf(i / 14.0, 1), 0.02, 0.01 - 0.055 * clampf((i - 14) / 14.0, 0, 1))); await secs(0.012)
	check(gb.gear == 1, "hand puts it in 1st")
	check(rig.gloves[0].global_position.distance_to(gb._stick.global_transform * Vector3(0, 0.25, 0)) < 0.05, "glove stays on the knob")
	st.trigger[1] = 0.6; await secs(0.3)
	for i in 40: st.trigger[0] = 1.0 - i / 39.0; await secs(0.035)
	await secs(1.0)
	check(gb.running and car.speed_mph > 6.0, "pulls away: %.1f mph" % car.speed_mph)
	st.trigger[1] = 0.0; st.trigger[0] = 1.0; await secs(0.2)
	for i in 30: put.call(Vector3(-0.022, 0.02, -0.045 + 0.11 * i / 29.0)); await secs(0.01)
	check(gb.gear == 2, "straight back: 2nd")
	st.grip[0] = 0.0; await secs(0.2)
	check(gb.gear == 2 and not gb.lever.held, "let go: stays in 2nd")
	st.stick[1] = Vector2(0.1, -0.7); await secs(3.0)
	check(car.speed == 0.0 and gb.running, "thumbstick back brakes to a stop, clutch down, still running")
	# Changing level on the move: stops first, L2 stays the clutch until then, nothing drives until every press.
	st.stick[1] = Vector2.ZERO; st.trigger = [0.0, 0.0]; gb.reset(); gb.handbrake = false
	car.speed = 8.0; gb.settings.help = "gears"; gb.apply(); await secs(0.3)
	check(car.speed > 5.0 and gb._map == "left_foot", "level changed at speed: still slowing, controls not swapped yet")
	st.trigger[0] = 1.0; await secs(3.0)
	check(car.speed == 0.0 and gb._map == "l2_brake" and gb.handbrake, "stopped, then L2 became the brake, handbrake on")
	st.trigger[1] = 1.0; await secs(1.0)
	check(car.speed == 0.0 and gb._check.size() == 2, "still holding L2 from before does not count, and R2 does nothing")
	st.trigger = [0.0, 0.0]; await secs(0.2); st.trigger[0] = 1.0; await secs(0.2); st.trigger[0] = 0.0; await secs(0.2)
	check(gb.checking(), "L2 pressed: now waits for R2")
	st.trigger[1] = 1.0; await secs(0.2)
	check(not gb.checking(), "R2 pressed: ready to drive")
	print("DRIVE ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
