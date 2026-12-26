extends SceneTree
## Tall and short people, seat near and far, hands that come down up to 15 cm from the knob: does the grab work, which gear
## goes in, and is the wheel or the handbrake ever robbed?  Real cabin and rig.
## godot --headless --xr-mode off --fixed-fps 90 -s res://gearbox/test/people.gd -- --simvr --manual --mute --nosave
var main; var gb; var rig; var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
var rng := RandomNumberGenerator.new(); var bad := 0; var right_home: Transform3D
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
var at := Vector3.ZERO                ## left hand, from the knob's rest
func step(n := 1) -> void:
	for i in n:
		rig.sim_state = st
		rig.hands[0].global_position = gb._root.global_transform * (Vector3(0, 0.24, 0) + at)
		rig.hands[1].global_position = main.car.body.global_transform * Vector3(0.65, 0.95, 0.2)
		await process_frame
func to(p: Vector3, secs: float) -> void:
	var a := at; var n := maxi(1, roundi(secs * 90))
	for i in n: at = a.lerp(p, smoothstep(0.0, 1.0, (i + 1.0) / n)); await step()
func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; gb = main.car.gearbox; rng.seed = 3
	if "rest" in rig.controls: rig.controls.rest = false
	await main.start_level("learn"); if main.coach: main.coach.process_mode = Node.PROCESS_MODE_DISABLED
	gb = main.car.gearbox; gb.drill = true; gb.settings.help = "gears"; gb.settings.picture = false; gb.apply()
	var home: Vector3 = gb._stick.global_position - main.car.global_position
	for taught in [false, true]:
		var took := 0; var n := 0; var right := 0; var changes := 0; var rev := 0; var lost := {}
		for who in [["short, seat near", Vector3(0, 0.05, -0.12)], ["short, seat far", Vector3(0, 0.05, 0.05)], ["tall, seat near", Vector3(0, -0.08, -0.12)], ["tall, seat far", Vector3(0, -0.08, 0.08)]]:
			rig.seat = who[1]
			for person in 6:
				# This person's own error, the same way each time, up to 15 cm, and a little scatter.
				var way := Vector3(rng.randf_range(-1, 0.6), rng.randf_range(-0.2, 0.8), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.05, 0.15)
				gb.settings.land = [0.0, 0.0, 0.0]; gb._land_for = Vector3.INF; gb.lever.lean = 0.10
				if taught: gb._keep_land(way)
				for go_ in 6:
					var to_g: int = [1, 2, 3, 4, 3, 2][go_]
					var from: int = [0, 1, 2, 3, 4, 3][go_]
					gb.lever.reset(from); gb.drive.set_gear(from)
					var s: Vector2 = gb.lever.slot(from); var e: Vector2 = gb.lever.slot(to_g)
					var land := way + Vector3(s.x, 0.02, s.y) + Vector3(rng.randfn(0, 0.012), rng.randfn(0, 0.012), rng.randfn(0, 0.012))
					at = land + Vector3(0.1, 0.18, -0.1); st.grip[0] = 0.0; await step(12)
					await to(land, 0.25); st.grip[0] = 1.0; await step(3)
					n += 1
					if not gb.lever.held:
						var k: String = "handbrake" if gb._hb_hold else "wheel" if rig.grab.held[0] else "nothing"
						lost[k] = lost.get(k, 0) + 1
						continue
					took += 1; changes += 1
					var yaw := rng.randf_range(0.0, 0.3)
					var a := at
					for q in [Vector2(s.x, 0), Vector2(e.x, 0), Vector2(e.x, e.y * 1.15)]: await to(a + Vector3(q.x - s.x + yaw * (q.y - s.y), 0, q.y - s.y), 0.13)
					st.grip[0] = 0.0; await step(12)
					if gb.gear == to_g: right += 1
					if gb.gear == -1: rev += 1
		print("  %s: grab works %d of %d (else %s), right gear %d of %d" % ["with the set-up" if taught else "without", took, n, lost, right, changes])
		if taught: check(took >= n * 0.97, "after the set-up at least 97% of grabs work")
		check(right >= changes * 0.95 and rev == 0, "right gear at least 95%, never reverse")
	# The worst learnt places must not rob the others.
	rig.seat = Vector3.ZERO
	var robbed := {"wheel": 0, "handbrake": 0}
	for x in [-0.2, 0.0, 0.2]: for y in [-0.1, 0.1, 0.2]: for z in [-0.2, 0.0, 0.2]:
		gb.lever.reset(0); gb.drive.set_gear(0); gb._keep_land(Vector3(x, y, z))
		var inv: Transform3D = gb._root.global_transform.affine_inverse()
		for deg in [150, 180, 210, 240]:
			at = inv * (main.cockpit.pivot.global_transform * (Vector3(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)), 0.0) * 0.185)) - Vector3(0, 0.24, 0)
			st.grip[0] = 0.0; await step(3); st.grip[0] = 1.0; await step(3)
			if gb.holds(0): robbed.wheel += 1
			st.grip[0] = 0.0; await step(2)
		at = inv * gb._brake_node.get_node("GripHandbrake").global_position - Vector3(0, 0.24, 0) + Vector3(0, 0.02, 0)
		await step(3); st.grip[0] = 1.0; await step(3)
		if not gb._hb_hold: robbed.handbrake += 1
		st.grip[0] = 0.0; await step(2)
	check(robbed.wheel == 0 and robbed.handbrake == 0, "a hand on the rim gets the wheel, on the handbrake the handbrake, whatever was learnt: robbed %s of 108 and 27" % robbed)
	check((gb._stick.global_position - main.car.global_position).distance_to(home) < 0.001, "the stick has not moved")
	# No jump of the drawn hand
	gb.lever.reset(0); gb.settings.land = [0.0, 0.0, 0.0]; gb._land_for = Vector3.INF
	at = Vector3(-0.08, 0.08, 0.08); st.grip[0] = 0.0; await step(20); st.grip[0] = 1.0
	var most := 0.0; var was := Vector3.INF; var frames := 0
	for i in 40:
		if i == 20: st.grip[0] = 0.0
		await step()
		if not gb.shown.hand.visible: continue
		frames += 1
		var p: Vector3 = main.car.body.global_transform.affine_inverse() * (gb.shown.hand.global_transform * gb.shown.PALM)
		if was != Vector3.INF: most = maxf(most, p.distance_to(was))
		was = p
	check(most < 0.03 and frames > 20, "drawn hand glides to the knob and back: %.0f mm a frame at most, over a 14 cm gap" % (most * 1000.0))
	print("PEOPLE ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
