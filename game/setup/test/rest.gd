extends "res://setup/test/hands.gd"
## Hands that rest on the wheel with no button, and what they do on the way to the mirror, the lever and the switch.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://setup/test/rest.gd -- --simvr --manual --mute --nosave
var most := 0.0
## Ten to two, or quarter to three on the right: at a quarter to three the left hand is at the stalk.
func rim(x: float) -> Vector3: return main.cockpit.pivot.transform * (Vector3(x, 0, 0) if x > 0.0 else Vector3(x * 0.82, -x * 0.57, 0))
func _watch() -> void: if rig: most = maxf(most, absf(rig.grab.angle))
func both_on() -> void:
	st.grip = [0.0, 0.0]; turn = [FIST, FIST]
	await move(0, rim(-0.185)); await move(1, rim(0.185)); await wait(0.6); most = 0.0

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; car = main.car; s = main.setup
	if not "resting" in rig.controls: print("REST skipped: hands do not rest in this version"); quit(); return
	process_frame.connect(_watch)
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	await main.start_level("learn"); await wait(0.5)
	if main.coach: main.coach.set_physics_process(false); main.coach.set_process(false)
	rig.controls.rest = true
	var on := func(i: int) -> bool: return rig.grab.held[i]

	await both_on(); ok("both hands rest on the wheel", on.call(0) and on.call(1) and s.held == ["", ""], [rig.grab.held, s.held])
	# To the middle mirror, with the button only there.
	await move(0, mirror_at(), 0.5); await wait(0.1); ok("left hand has let go by the mirror", not on.call(0) and on.call(1)); ok("it glows", rig.areas.lit("rear"))
	ok("nothing is held without a button", s.held[0] == "")
	st.grip[0] = 1.0; await wait(0.1); ok("L1 takes the mirror", s.held[0] == "rear")
	var a: Vector2 = s.angles("rear"); await twist(0, Vector3(0, deg_to_rad(10), 0)); await wait(0.3); ok("it turns", s.angles("rear").distance_to(a) > 3.0)
	ok("the wheel stayed still", most < 4.0, "%.1f deg" % most)
	st.grip[0] = 0.0; await wait(0.1); await both_on(); ok("back on the wheel, no button", on.call(0) and on.call(1))
	# Squeezing first, then going: the wheel keeps a firm hand, so the button must be let go. Then it works.
	st.grip[0] = 1.0; await wait(0.2); ok("a squeeze on the rim holds the wheel", on.call(0) and s.held[0] == "", s.held); st.grip[0] = 0.0; await both_on()

	if s.touch_point("Pad/TouchUp"):
		s._switch(0); var r: Vector2 = s.angles("right"); most = 0.0
		turn[1] = FIST; await move(1, at[1] + Vector3(0.0, 0.0, 0.14), 0.3)
		await press(1, "Switch/TouchRight"); ok("right hand from the wheel to the switch", s.side == 1 and not on.call(1), [s.side, rig.grab.held])
		await press(1, "Pad/TouchUp", 0.6); ok("and the pad", s.angles("right").y > r.y + 1.0)
		ok("the wheel stayed still", most < 4.0, "%.1f deg" % most)
		# Straight along the door, never lifted.
		await both_on(); s._switch(0)
		await press(1, "Switch/TouchRight"); ok("the same without lifting it first", s.side == 1, s.side); ok("the wheel stayed nearly still", most < 6.0, "%.1f deg" % most)

	if s.has_column():
		await both_on(); var c: Vector3 = s.column()
		var lever: Vector3 = car.body.global_transform.affine_inverse() * s._node("TiltLever/Grip").global_position
		await move(0, lever); await wait(0.2); ok("a hand by the lever takes nothing by itself", s.held[0] == "", s.held)
		st.grip[0] = 1.0; await wait(0.15); ok("L1 takes the lever", s.held[0] == "lever" and not on.call(0), s.held)
		await move(1, rim(0.185) + Vector3(0, 0.02, 0.02), 0.3); await wait(0.2)
		ok("a resting hand does not move the wheel", s.column() == c and s.held[1] == "", s.column())
		st.grip[1] = 1.0; await wait(0.1); ok("R1 does take it", s.held[1] == "wheel", s.held)
		await move(1, at[1] + Vector3(0, 0.02, 0.02)); await wait(0.1); ok("and moves it", s.column().x > c.x + 0.01, s.column())
		st.grip = [0.0, 0.0]; await wait(0.1); c = s.column(); await both_on()
		ok("hands rest on the wheel where it is now", on.call(0) and on.call(1) and s.column() == c and s.held == ["", ""])
		ok("and it steers", await _steers())
		# The stalk went with it.
		if "stalk_touch" in rig:
			var gap: float = main.cockpit.stalk_point(0.8).distance_to(rim(-0.185))
			ok("the stalk is still by the rim", gap < 0.16, "%.3f m" % gap)
	print("REST %s  %d ok, %d failed" % ["PASS" if bad == 0 else "FAIL", good, bad]); quit(bad)

func _steers() -> bool:
	for k in 30:
		var t := deg_to_rad(k * 1.0)
		at[0] = main.cockpit.pivot.transform * (Basis(Vector3.BACK, -t) * Vector3(-0.185, 0, 0)); at[1] = main.cockpit.pivot.transform * (Basis(Vector3.BACK, -t) * Vector3(0.185, 0, 0))
		await wait(0.01)
	await wait(0.2)
	return absf(rig.grab.angle) > 15.0
