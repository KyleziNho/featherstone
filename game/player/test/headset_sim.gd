extends SceneTree
## Plays the headset check with fake controllers and head through the same code a headset uses.
var main: Node
var n := 0
var rig; var car; var pad
var hand := 0.0      # right hand angle on rim
var yaw := 0.0; var pitch := 0.0
var clicked := false
var lever := 0
var shots := {}
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	physics_frame.connect(_tick)
func shot(id: String) -> void:
	if shots.has(id) or not OS.get_cmdline_user_args().has("--pics"): return
	shots[id] = 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://test-sim-%s.png" % id)
func _tick() -> void:
	n += 1
	if not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	rig = main.rig; car = main.car
	if not main.coach or not main.world is TestPad: return
	pad = main.world
	var dt := 1.0 / Engine.physics_ticks_per_second
	var c = main.coach
	if n == 20: rig.camera.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.4, 1.1, -0.3)); rig.recentre()
	if n < 30: return
	var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	var base := Basis(Vector3.UP, 0.7)
	var goal := Vector2.ZERO
	if c.stage >= 10 and c.stage < 16: goal = [Vector2(0, 0), Vector2(-41, -5), Vector2(-24, 7), Vector2(29, -10), Vector2(-79, 0), Vector2(75, -3)][c.stage - 10]
	yaw = lerpf(yaw, goal.x, 0.06); pitch = lerpf(pitch, goal.y, 0.06)
	rig.camera.basis = base * Basis.from_euler(Vector3(deg_to_rad(pitch), -deg_to_rad(yaw), 0))
	var gas := 0.0; var stop := 0.0; var want := 0.0
	if c.stage >= 0: st.grip = [0.0 if n < 120 else 1.0, 0.0 if n < 120 else 1.0]
	var here = pad.locate(car.global_position)
	if c.stage >= 1 and c.stage < 10:
		var ld := clampf(3.0 + 0.6 * car.speed, 4.0, 11.0)
		var aim = pad.point(here.x + ld, pad.LANE)
		var lp: Vector3 = car.global_transform.affine_inverse() * aim
		var k := 2.0 * lp.x / lp.length_squared()
		want = Feel.steer_to_wheel(atan(k * Feel.WHEELBASE * (1.0 + Feel.UNDERSTEER * car.speed * car.speed)) / Feel.MAX_ROAD_WHEEL, car.speed)
		var vt := 20.0 / Feel.MPH
		if c.stage == 4: vt = sqrt(maxf(0.0, 2 * 1.4 * (pad.length - 8.5 - 2.0 - c.progress)))
		vt = minf(vt, 20.0 / Feel.MPH)
		if c.stage == 5:
			want = 0.0
			if not car.reverse:
				stop = 0.6
				if car.speed_mph < 0.1 and c.t > 1.0: lever += 1       # let go, reach, squeeze, push from D to R
			if car.reverse and lever > 0: lever = 0; print("REVERSE by the lever, gear ", car.gear)
			elif c._back_from - c.progress > 4.2: stop = 0.5
		elif vt < 0.4: stop = 0.35
		elif car.speed < vt: gas = clampf((vt - car.speed) * 0.5, 0, 0.6)
		else: stop = clampf((car.speed - vt) * 0.35, 0, 0.7)
	st.trigger = [stop, gas]
	rig.sim_state = st
	if not main.panel.visible: hand += clampf(want - (hand), -8.0, 8.0)
	# both hands on the rim, 90 deg apart, moving with it
	for i in 2:
		var a := deg_to_rad(hand + (-50.0 if i == 0 else 50.0))
		var p := Vector3(sin(a) * 0.185, cos(a) * 0.185, 0.0) if n > 60 else Vector3(-0.3 + i * 0.6, -0.1, 0.25)
		rig.hands[i].global_position = main.cockpit.pivot.global_transform * p
	if lever > 0:
		st.grip[0] = 0.0 if lever < 20 else 1.0
		var home: Vector3 = Cockpit.SELECTOR_AT + Vector3(0, Cockpit.KNOB, 1.5 * Cockpit.PLACE)
		rig.hands[0].global_position = car.body.global_transform * (home + Vector3(0, 0.02, -0.0015 * maxi(lever - 30, 0)))
	if c.stage == 11 and c.t > 1.1: shot("left")
	if c.stage == 13 and c.t > 1.1: shot("right")
	if c.stage == 2 and c.t > 6: shot("bend")
	if c.stage == 4 and c.t > 6: shot("cones")
	if c.stage == 5 and car.reverse and c.t > 3: shot("reverse")
	if main.panel.visible and main.state == 3:
		# point the right controller at "Again" and press
		var pn = main.panel
		var again: Vector2 = pn.cards[pn.cards.find_custom(func(q): return q.id == "retry")].rect.get_center()
		var t0: Vector3 = pn.global_transform * Vector3(again.x, again.y, 0)
		var from: Vector3 = car.body.global_transform * Vector3(0.6, 0.8, -0.2)
		rig.aims[1].global_position = from
		rig.aims[1].look_at(t0)
		st.trigger = [0.0, 0.0]
		if not has_meta("tt"): set_meta("tt", n)
		var e: int = n - int(get_meta("tt"))
		if e > 60: shot("result")
		if e == 90: pn.index = 2; pn._paint()
		if e > 150: st.trigger = [0.0, 1.0]
	elif has_meta("tt") and not has_meta("again"):
		set_meta("again", 1); print("AGAIN pressed by pointer, stage ", c.stage, " at ", car.global_position); 
		create_timer(1.0).timeout.connect(func(): main._report(); quit())
	if n > 90 * 170: print("SIM TIMEOUT stage ", c.stage); quit(1)
