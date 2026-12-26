extends SceneTree
## Every car control by made-up hands, keys and pad: glow, press, effect, no accidents, practice and the mock test.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/controls.gd -- --simvr --mute --nosave
##   add --plain for the built-in cockpit, --mock for show-me in a real mock test (heavy), --pics=<folder> for pictures (not headless)
##   with --flat in place of --simvr: keys and pad
var main; var rig; var car; var cockpit; var box; var bad := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var got := []                    # every control that was worked, by any means
const OUT := [Vector3(0.05, 0.78, -0.05), Vector3(0.66, 0.86, -0.02)]
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
var pics := ""
var flat := false
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
		if a == "--flat": flat = true
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x)); if not c: bad += 1
func set_hands() -> void:
	if flat: return
	rig.sim_state = st
	for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(FIST, at[i])
func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)): set_hands(); await process_frame
func move(i: int, to: Vector3, secs := 0.3) -> void:
	var a := at[i]
	var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, (k + 1.0) / n); await wait(0.01)
func tip_to(i: int, p: Vector3, secs := 0.3) -> void:
	var off: Vector3 = car.body.global_transform.affine_inverse() * rig.fingertip(i) - rig.gloves[i].position
	if rig.grab.held[i] or rig.presence._k[i] < 1.0: off = FIST * (StalkTouch.FINGER * Vector3(1 if i == 0 else -1, 1, 1))      # the glove is drawn on the rim: this is where the finger will be
	await move(i, p - off, secs)
func spot(id: String, off: float) -> Vector3: return box.spots[id].t * Vector3(0, 0, off)
func rim(deg: float, out := 0.185, z := 0.0) -> Vector3:
	return cockpit.pivot.transform * Vector3(sin(deg_to_rad(deg)) * out, cos(deg_to_rad(deg)) * out, z)
func aim(p: Vector3, fov := 70.0) -> void:
	rig.camera.fov = fov
	rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(p - VRRig.EYE - cockpit.low()), VRRig.EYE + cockpit.low())
func snap(id: String, settle := 0.25) -> void:
	if pics == "": return
	await wait(settle); await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [pics, id])
func key(k: Key) -> void:
	for d in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = d; Input.parse_input_event(e)
		await wait(0.05)
func pad(k: JoyButton, hold := 0.05) -> void:
	for d in [true, false]:
		var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = d; Input.parse_input_event(e)
		await wait(hold)
func start(mode := "") -> void:
	main.start_level("learn", {"mode": mode} if mode != "" else {})
	while main._starting or main.state != 1: await process_frame
	if main.coach is LearnCoach: main.coach.set_physics_process(false); main.coach.set_process(false)
	st.grip = [0.0, 0.0]; st.trigger = [0.0, 0.0]; at = [OUT[0], OUT[1]]
	await wait(0.4); got.clear()
func go() -> void:
	await create_timer(1.0).timeout
	if not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	rig = main.rig; car = main.car; cockpit = main.cockpit; box = cockpit.controls
	if not flat:
		rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre(); aim(Vector3(0.25, 0.86, -0.5))
	ok("cockpit as asked", (cockpit.art == null) == OS.get_cmdline_user_args().has("--plain"))
	if OS.get_cmdline_user_args().has("--mock"): await mock(); return
	watch(); await start()
	if pics != "": await look(); print("BAD ", bad); quit(bad); return
	if flat: await by_keys("keys"); await by_keys("pad"); await practice_flat()
	else:
		await each(); await washers(); await rolling(); await one_hand(); _swept = bad; await sweeps(); await accidents(); await practice(); await cards(); await swapped()
	print("BAD ", bad); quit(bad)
## Everything goes through main._control, so listen to what it writes in the log.
func watch() -> void:
	if main.dash_hands: main.dash_hands.pressed.connect(func(id): got.append(id))
## Pictures of every control idle, near, pressed and what it does, and every card. Needs --pics.
func look() -> void:
	car.hold = true; var E := Vector3(0.30, 0.90, -0.6); aim(E, 75.0); await snap("idle")
	var ours: Array = cockpit.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree() and (m.material_override == box._mat or m.get_parent() is GlassFx))
	for show in [true, false, true]:
		for m in ours: m.visible = show
		await wait(0.4); print("COST ours ", "shown" if show else "hidden", ": draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), ", gpu ms ", snappedf(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), 0.01), ", pieces ", ours.size())
	for id in ["demist_front", "demist_rear", "hazard", "lights", "window"]:
		var i := 1 if id in ["lights", "window"] else 0; aim(box.spots[id].t.origin, 38.0)
		await tip_to(i, spot(id, 0.05)); await snap(id + "-near"); await tip_to(i, spot(id, -0.006), 0.12); await snap(id + "-pressed", 0.1); await move(i, OUT[i], 0.2); await snap(id + "-on")
	box.reset(); aim(cockpit.pivot.position + Vector3(0.05, 0, 0), 48.0); await snap("wheel")
	await tip_to(1, cockpit.pivot.transform * Vector3(0, 0, 0.06)); await snap("horn-near"); await move(1, OUT[1])
	var home := await hold_wiper(); await snap("stalk-near"); st.grip[1] = 1.0; await wait(0.1); await move(1, home + cockpit.wiper_pull() * 0.03, 0.12); await snap("stalk-pulled", 0.1); aim(Vector3(0.3, 1.1, -0.8), 75.0)
	for k in 5: await snap("wash-front-%d" % k, 0.5)
	st.grip[1] = 0.0; await move(1, OUT[1]); aim(cockpit.art.mirror_glass("Centre").position if cockpit.art else Vector3(0, 1.30, -0.405), 30.0); await wait(2.0); box.use("wash_rear")
	for k in 5: await snap("wash-rear-%d" % k, 0.5)
	await wait(2.0); box.glass.fog(1, 0.7); await snap("mist-rear"); box.use("demist_rear"); for k in 3: await snap("heat-rear-%d" % k, 0.6)
	aim(Vector3(0.3, 1.1, -0.8), 75.0); await wait(1.5); box.glass.fog(0, 0.7); await snap("mist-front"); box.use("demist_front"); for k in 3: await snap("heat-front-%d" % k, 0.6)
	aim(Vector3(0.70, 1.05, -0.35), 75.0); await snap("window-shut"); box.use("window"); await snap("window-half", 0.8); await wait(1.5); await snap("window-open")
	box.reset(); aim(E, 75.0); await practice(); await cards()
# --- by hand -----------------------------------------------------------------------
func each() -> void:
	car.hold = true; car.enabled = true
	ok("nothing on, nothing drawn on the glass", box.on.is_empty() and not box.glass.front.visible and not box.glass.back.visible and box.glass.side.visible)
	for id in ["demist_front", "demist_rear", "hazard", "lights", "window"]:
		var i := 1 if id in ["lights", "window"] else 0
		got.clear()
		await tip_to(i, spot(id, 0.09)); await wait(0.15)
		ok(id + ": glows when a hand is near", box.is_glowing(id) and got.is_empty(), got)
		await tip_to(i, spot(id, 0.03), 0.15); await wait(0.1); ok(id + ": brighter, finger out", box._state[CarControls.IDS.find(id)].y > 0.9 and rig.gloves[i].pointing)
		await tip_to(i, spot(id, -0.012), 0.12); await wait(0.2); ok(id + ": one push, one press", got == [id], [got, car.body.global_transform.affine_inverse() * rig.fingertip(i), box.spots[id].t.origin, box.touch(car.body.global_transform.affine_inverse() * rig.fingertip(i)), box.touch_z, main.dash_hands.poke[i]._ready, rig.controls.near, rig.controls.held])
		await wait(0.6); ok(id + ": resting there does nothing more", got.size() == 1, got)
		if id != "window": ok(id + ": on", box.is_on(id))
		await tip_to(i, spot(id, 0.05), 0.15); await tip_to(i, spot(id, -0.012), 0.12); await wait(0.1); ok(id + ": out and in presses again", got == [id, id], got)
		if id != "window": ok(id + ": off", not box.is_on(id))
		await tip_to(i, spot(id, 0.06), 0.15)
		# a careless finger, a bit off the button
		var h: Vector2 = box.spots[id].half
		got.clear(); await tip_to(i, box.spots[id].t * Vector3(0, -h.y - 0.009, 0.05), 0.1); await tip_to(i, box.spots[id].t * Vector3(0, -h.y - 0.009, -0.010), 0.1); await wait(0.1)
		ok(id + ": nearly on it is good enough", got == [id], got)
		await tip_to(i, spot(id, 0.08), 0.15); await move(i, OUT[i]); box.reset(); await wait(0.1); ok(id + ": glow goes with the hand", not box.is_glowing(id))
	# effects
	box.use("lights"); await wait(0.1); ok("lights: green tell-tale on, dial turned", box._state[5].x == 1.0 and absf(box._knob.rotation.z) < 1.2); await wait(0.4); ok("lights: dial points at the symbol", absf(box._knob.rotation.z) < 0.05)
	ok("lights: off is not the answer", not box.use("lights"))
	for k in 2:
		var id: String = ["demist_front", "demist_rear"][k]
		box.use(id); await wait(0.3); var pane = [box.glass.front, box.glass.back][k]
		ok(id + ": warm air on the glass", pane.visible); await wait(3.2); ok(id + ": then gone, lamp still on", not pane.visible and box.is_on(id)); ok(id + ": switching off is not the answer", not box.use(id))
	var ticks := [0]; box.hazard_tick.connect(func(_on): ticks[0] += 1)
	box.use("hazard"); await wait(1.6); ok("hazard: both arrows flash and tick", ticks[0] >= 4, ticks); ok("hazard: is no signal", car.indicator == 0); box.use("hazard"); await wait(0.1); ok("hazard: off", not box._arrows.visible)
	# the window: down, then up
	ok("window: opening is half the answer", not box.use("window")); var y0: float = box.glass.side.position.y; await wait(0.5); ok("window: the glass moves down", box.glass.side.position.y < y0 - 0.1, box.glass.side.position.y)
	await wait(1.5); ok("window: open", box.window_open == 1.0 and not box.glass.side.visible); ok("window: closing completes it", box.use("window")); await wait(2.0); ok("window: shut again", box.window_open == 0.0 and box.glass.side.visible)
	# horn
	got.clear(); await tip_to(1, cockpit.pivot.transform * Vector3(0, 0, 0.08)); await wait(0.1); ok("horn: glows", box.is_glowing("horn")); await tip_to(1, cockpit.pivot.transform * Vector3(0, 0, 0.015), 0.15); await wait(0.1); ok("horn: sounds once", got == ["horn"], got); await tip_to(1, cockpit.pivot.transform * Vector3(0, 0, 0.10), 0.1); await move(1, OUT[1]); box.reset()
func hold_wiper(i := 1) -> Vector3:
	var home: Vector3 = cockpit.wiper_point(1.25)
	await move(i, home + Vector3(0.05, 0, 0.05)); await move(i, home, 0.15); await wait(0.1)
	return home
func washers() -> void:
	await start(); car.hold = true
	var home := await hold_wiper(); ok("stalk: glows when the hand is near", cockpit.is_glowing("wiper") and box.is_glowing("wash_front"), rig.controls.near)
	st.grip[1] = 1.0; await wait(0.1); ok("stalk: taken, not the wheel", rig.controls.held[1] == "wiper" and not rig.grab.held[1])
	await move(1, home + cockpit.wiper_pull() * 0.03, 0.15); await wait(0.1); ok("stalk: pull washes the front", got == ["wash_front"] and box.glass.washing(0) and not box.glass.washing(1) and box.glass.front.visible, got)
	ok("stalk: it really moves", cockpit.wiper_at > 0.9)
	await wait(0.6); ok("stalk: holding it does it once", got.size() == 1, got)
	await move(1, home, 0.15); await move(1, home - cockpit.wiper_pull() * 0.03, 0.15); await wait(0.1); ok("stalk: push washes the rear", got == ["wash_front", "wash_rear"] and box.glass.washing(1) and box.glass.back.visible, got)
	await wait(0.2); st.grip[1] = 0.0; await wait(0.1); ok("stalk: springs back", cockpit.wiper_at == 0.0 and rig.controls.held[1] == ""); await wait(4.0); ok("spray and wipers end by themselves", not box.glass.front.visible and not box.glass.back.visible)
	ok("rear glass shows in the mirror", box.glass.back.layers & main.mirrors.camera_of("rear").cull_mask != 0)
	# no grip button in this session
	got.clear(); rig.controls._grip_seen.fill(false); rig.controls.auto = true; await move(1, OUT[1]); home = await hold_wiper(); await wait(0.5); await move(1, home + cockpit.wiper_pull() * 0.035, 0.15); await wait(0.1); ok("stalk: works without a grip button", got == ["wash_front"], [got, rig.controls.held]); await move(1, OUT[1]); await wait(0.2); rig.controls.auto = false; rig.controls._grip_seen.fill(true)
## One hand on the wheel at 25 mph, the other works each control. The car must stay in its lane.
func rolling() -> void:
	for run in CarControls.SHOW + ["demist_front right", "demist_rear right"]:       # the left hand may be busy with the gears
		var id: String = run.get_slice(" ", 0)
		await start(); car.hold = false; var i := 0 if run.begins_with("demist") and not run.ends_with("right") else 1; var j := 1 - i
		car.reset_to(main.world.spawn("")); car.speed = 9.0; car.enabled = true
		var w := rim(-75 if j == 0 else 75)
		await move(j, w, 0.1); st.grip[j] = 1.0; st.trigger[1] = 0.25; await wait(0.2)
		var x0: float = main.world.locate(car.global_position).y; var t0 := Time.get_ticks_msec(); var n := 0
		var c: Callable = func(): return got.has(id)
		await move(i, rim(75 if i == 1 else -75) + Vector3(0, 0, 0.03), 0.1); st.grip[i] = 1.0; await wait(0.1); st.grip[i] = 0.0; await wait(0.05)
		match id:
			"horn": await tip_to(i, cockpit.pivot.transform * Vector3(0, 0, 0.08), 0.25); await tip_to(i, cockpit.pivot.transform * Vector3(0, 0, 0.015), 0.12)
			"wash_front", "wash_rear":
				var home: Vector3 = await hold_wiper(i); st.grip[i] = 1.0; await wait(0.05); await move(i, home + cockpit.wiper_pull() * (0.03 if id == "wash_front" else -0.03), 0.12)
			_: await tip_to(i, spot(id, 0.05), 0.35); await tip_to(i, spot(id, -0.012), 0.12)
		await wait(0.12); st.grip[i] = 0.0
		ok("driving, %s hand on the wheel: %s" % [["left", "right"][j], id], c.call() and got.size() == 1 and rig.grab.held[j], [got, box.touch(car.body.global_transform.affine_inverse() * rig.fingertip(i)), box.touch_z, rig.controls.near, rig.controls.held])
		await move(i, OUT[i], 0.2)
		ok("   still steady in lane", absf(main.world.locate(car.global_position).y - x0) < 0.25 and car.speed_mph > (5.0 if car.gearbox else 12.0), [snappedf(main.world.locate(car.global_position).y - x0, 0.01), snappedf(car.speed_mph, 0.1)])
## The left controller has dropped out: the right hand does everything, parked and while driving.
func one_hand() -> void:
	for driving in [false, true]:
		for id in CarControls.SHOW:
			await start(); st.tracked = [false, true]; at[0] = Vector3.ZERO; car.hold = not driving; got.clear()
			if driving: car.reset_to(main.world.spawn("")); car.speed = 9.0; car.enabled = true
			await move(1, rim(75), 0.1); st.grip[1] = 1.0; st.trigger[1] = 0.25; await wait(0.3)
			var x0: float = main.world.locate(car.global_position).y; var t0: Vector3 = car.global_position; st.grip[1] = 0.0; await wait(0.05)
			await do_it(id, 1); if id == "window": await do_it(id, 1)
			var want := [id, id] if id == "window" else [id]
			ok("right hand only, %s: %s" % ["driving" if driving else "parked", id], got == want, got)
			if driving: ok("   still in lane: " + id, absf(main.world.locate(car.global_position).y - x0) < 0.4 and t0.distance_to(car.global_position) > 3.0, [snappedf(main.world.locate(car.global_position).y - x0, 0.01), snappedf(t0.distance_to(car.global_position), 0.1), snappedf(car.speed_mph, 0.1)])
			await move(1, rim(75), 0.2); st.grip[1] = 1.0; await wait(0.1); ok("   and takes the wheel again", rig.grab.held[1], rig.controls.held); st.grip[1] = 0.0; st.trigger[1] = 0.0
	st.tracked = [true, true]; at = [OUT[0], OUT[1]]; await wait(0.2)## A free hand going somewhere else, at several speeds and heights: over the wheel to the rim, the lever and the stalks,
## and over every button, dial and switch from four sides. Nothing may switch. Then a proper push still must.
func sweeps() -> void:
	await start(); car.hold = true; got.clear()
	var hub := func(x: float, y: float, z: float) -> Vector3: return cockpit.pivot.transform * Vector3(x, y, z)
	for i in 2:
		var s := 1.0 if i == 1 else -1.0
		for secs in [0.12, 0.25, 0.5]:
			for deep in [0.03, 0.0, -0.03]:
				for path in [[Vector3(0.22 * s, 0.0, 0.04), Vector3(-0.20 * s, 0.02, deep)], [Vector3(0.05 * s, -0.25, 0.10), Vector3(0.02 * s, 0.19, deep)], [Vector3(0.04 * s, -0.25, 0.12), Vector3(-0.17 * s, 0.08, deep)],
						[Vector3(0.17 * s, 0.10, 0.06), Vector3(-0.30 * s, -0.20, deep)], [Vector3(-0.17 * s, -0.10, deep), Vector3(0.18 * s, 0.06, 0.05)]]:
					for with_tip in [true, false]:
						at[i] = hub.call(path[0].x, path[0].y, path[0].z + 0.10); await wait(0.05)
						if with_tip: await tip_to(i, hub.call(path[0].x, path[0].y, path[0].z), 0.1); await tip_to(i, hub.call(path[1].x, path[1].y, path[1].z), secs)
						else: await move(i, hub.call(path[0].x, path[0].y, path[0].z), 0.1); await move(i, hub.call(path[1].x, path[1].y, path[1].z), secs)
						if not got.is_empty(): ok("sweep over the wheel", false, [got.duplicate(), i, secs, deep, path, with_tip]); got.clear()
		await move(i, OUT[i], 0.1)
	ok("sweeping over the wheel never sounds the horn", got.is_empty() and bad_sweeps() == 0)
	# to the lever and the stalks and back again, straight across the hub, and right through it
	for i in 2:
		for to in [Cockpit.SELECTOR_AT + Vector3(0, 0.15, 0), cockpit.stalk_point(1.0), cockpit.wiper_point(1.2), hub.call(0.0, 0.05, -0.20)]:
			for secs in [0.2, 0.4]:
				await move(i, hub.call(0.10 if i == 1 else -0.10, -0.12, 0.16), 0.15); await move(i, to, secs); await wait(0.05); await move(i, hub.call(0.0, 0.0, 0.14), secs); await move(i, OUT[i], 0.2)
				if not got.is_empty(): ok("reaching past the wheel", false, [got.duplicate(), i, to, secs]); got.clear()
	for id in box.spots:
		var i := 0 if id in ["demist_front", "demist_rear", "hazard"] else 1
		for secs in [0.12, 0.25, 0.45]:
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var a: Vector3 = box.spots[id].t * Vector3(-d.x * 0.10, -d.y * 0.10, 0.035); var b: Vector3 = box.spots[id].t * Vector3(d.x * 0.10, d.y * 0.10, -0.035)
				await tip_to(i, a, 0.1); await tip_to(i, b, secs)
				if not got.is_empty(): ok("brushing over " + id, false, [got.duplicate(), secs, d]); got.clear()
				await move(i, OUT[i], 0.08)
	ok("brushing past the buttons switches nothing", box.on.is_empty() and box.window_open == 0.0 and bad_sweeps() == 0)
	# the same with no grip button, when the stalk takes a hand that rests on it
	rig.controls._grip_seen.fill(false); rig.controls.auto = true
	for secs in [0.2, 0.5]: await move(1, cockpit.wiper_point(1.25) + Vector3(0.05, 0.12, 0.08), 0.2); await move(1, cockpit.wiper_point(1.25) + Vector3(-0.02, -0.12, -0.05), secs); await move(1, OUT[1], 0.2)
	ok("brushing the stalk washes nothing", got.is_empty(), got); rig.controls.auto = false; rig.controls._grip_seen.fill(true)
	# real pushes: slow, normal and quick, by finger and by palm, and in and out at once
	for secs in [0.08, 0.15, 0.5]:
		for tip in [true, false]:
			got.clear(); var far: Vector3 = hub.call(0.01, 0.0, 0.10); var near: Vector3 = hub.call(0.0, 0.01, 0.012)
			if tip: await tip_to(1, far); await tip_to(1, near, secs)
			else: await move(1, far); await move(1, near, secs)
			await wait(0.15); ok("horn: a %s push of %.2f s sounds it once" % ["finger" if tip else "palm", secs], got == ["horn"], got); await move(1, far, 0.15); await wait(0.05)
	got.clear(); await tip_to(1, hub.call(0, 0, 0.08)); await tip_to(1, hub.call(0, 0, 0.018), 0.08); await tip_to(1, hub.call(0, 0, 0.09), 0.08); await wait(0.1); ok("horn: a quick tap sounds it once", got == ["horn"], got); await move(1, OUT[1])
	# a slanting reach, as from the seat: still a press
	for id in box.spots:
		var i := 0 if id in ["demist_front", "demist_rear", "hazard"] else 1
		for slant in [Vector2(0.03, 0), Vector2(-0.03, 0), Vector2(0, -0.03)]:
			got.clear(); await tip_to(i, box.spots[id].t * Vector3(slant.x, slant.y, 0.05), 0.25); await tip_to(i, box.spots[id].t * Vector3(0, 0, -0.012), 0.2); await wait(0.1); ok("%s: pressed at a slant" % id, got == [id], got); await tip_to(i, spot(id, 0.06), 0.15)
		await move(i, OUT[i])
	box.reset(); await wait(0.1)
var _swept := 0
func bad_sweeps() -> int:
	var n := bad - _swept; _swept = bad; return n
## Ordinary driving with both hands must never touch a control.
func accidents() -> void:
	await start(); car.hold = true; var wrong := []
	# squeezing the rim anywhere takes the wheel, not a stalk, dial or switch
	for i in 2:
		for d in range(15, 170, 12):
			for z in [-0.02, 0.0, 0.03]:
				for out in [0.175, 0.185, 0.205]:
					st.grip[i] = 0.0; at[i] = OUT[i]; await wait(0.03); at[i] = rim(d if i == 1 else -d, out, z); await wait(0.03); st.grip[i] = 1.0; await wait(0.03)
					if not rig.grab.held[i]: wrong.append([i, d, z, out, rig.controls.held[i]])
	ok("the rim is always the wheel", wrong.is_empty(), wrong.slice(0, 5)); st.grip = [0.0, 0.0]; at = [OUT[0], OUT[1]]; await wait(0.1); rig.grab.reset()
	# pull-push steering: hands let go, slide round, take hold again
	got.clear()
	for k in 6:
		for way in [1, -1]:
			for i in 2:
				var s := 1 if i == 1 else -1
				await move(i, rim(s * 30), 0.12); st.grip[i] = 1.0; await wait(0.04)
				for q in 12: at[i] = rim(s * (30 + q * 9)); await wait(0.015)
				st.grip[i] = 0.0; await wait(0.03)
				for q in 12: at[i] = rim(s * (138 - q * 9), 0.20 + 0.02 * k, 0.02 - 0.02 * (k % 3)); await wait(0.012)
	ok("pull-push steering touches nothing", got.is_empty(), got); rig.grab.reset()
	# hand over hand, both free hands crossing in front of the hub at the usual height
	got.clear()
	for k in 4:
		await move(0, rim(-60), 0.15); st.grip[0] = 1.0; await wait(0.05)
		await move(1, rim(60) + Vector3(0, 0, 0.07), 0.15); await move(1, rim(-30, 0.19, 0.03), 0.3); await move(1, rim(60) + Vector3(0, 0, 0.07), 0.3); st.grip[0] = 0.0; await wait(0.05)
	ok("one hand crossing over the wheel touches nothing", got.is_empty(), got); at = [OUT[0], OUT[1]]; rig.grab.reset(); await wait(0.1)
	# gear changes, from the wheel and back
	got.clear(); st.trigger = [0.8, 0.0]
	for k in 4:
		await move(0, rim(-75), 0.2); st.grip[0] = 1.0; await wait(0.1); st.grip[0] = 0.0; await wait(0.05)
		var g: float = Cockpit.PLACE * (HandControls.GEARS.find(car.gear) - 1.5); var knob := Cockpit.SELECTOR_AT + Vector3(0, Cockpit.KNOB + 0.02, g)
		await move(0, knob, 0.3); st.grip[0] = 1.0; await wait(0.08); await move(0, knob + Vector3(0, 0, 0.075 if k % 2 == 0 else -0.075), 0.3); st.grip[0] = 0.0; await wait(0.08)
	ok("gear changes touch nothing", got.is_empty() and box.on.is_empty(), got); st.trigger = [0.0, 0.0]
	# a manual's gear stick in the same place: first to sixth and reverse, further forward, back and sideways than the lever
	got.clear()
	for x in [-0.07, -0.03, 0.01, 0.05]:
		await move(0, rim(-75), 0.2); var mid := Vector3(x, 0.68, -0.225); await move(0, Vector3(-0.01, 0.70, -0.225), 0.25); await move(0, mid, 0.1); await move(0, mid + Vector3(0, 0, -0.085), 0.15); await move(0, mid + Vector3(0, 0, 0.085), 0.2)
	ok("an H-gate gear stick would touch nothing", got.is_empty(), got)
	# signalling
	got.clear(); var home: Vector3 = cockpit.stalk_point(0.9) - cockpit.pivot.basis.z * 0.015
	for k in 4:
		await move(0, rim(-75), 0.2); await move(0, home, 0.15); st.grip[0] = 1.0; await wait(0.08); await move(0, home + cockpit.stalk_up() * (0.03 if k % 2 else -0.03), 0.15); st.grip[0] = 0.0; await wait(0.05)
	ok("signalling touches nothing", got.is_empty(), got); car.input.indicator = 0
	# resting hands, and a hand that rises from the lap
	got.clear()
	for p in [Vector3(0.20, 0.55, 0.0), Vector3(0.55, 0.55, 0.0), Vector3(0.62, 0.72, -0.05), Vector3(0.0, 0.70, 0.10)]:
		for i in 2: await move(i, p, 0.2); await wait(0.1)
	ok("hands in the lap or on the armrests touch nothing", got.is_empty(), got)
	# a lost hand
	await tip_to(0, spot("demist_front", 0.03)); st.tracked = [false, true]; await wait(0.2); at[0] = Vector3.ZERO; await wait(0.3); st.tracked = [true, true]; await wait(0.1); ok("a lost hand presses nothing", got.is_empty(), got); at = [OUT[0], OUT[1]]; await wait(0.1)
	main._pause(); await tip_to(0, spot("demist_front", 0.05)); await tip_to(0, spot("demist_front", -0.012)); await wait(0.1); ok("paused: nothing works", got.is_empty() and box.on.is_empty(), got); main._resume(); await move(0, OUT[0])
# --- practice --------------------------------------------------------------------------
func do_it(id: String, hand := -1) -> void:
	var i := hand if hand >= 0 else (0 if id.begins_with("demist") else 1)
	match id:
		"horn": await tip_to(i, cockpit.pivot.transform * Vector3(0, 0, 0.08)); await tip_to(i, cockpit.pivot.transform * Vector3(0, 0, 0.015), 0.12); await tip_to(i, cockpit.pivot.transform * Vector3(0, 0, 0.09), 0.1)
		"wash_front", "wash_rear":
			var home := await hold_wiper(); st.grip[1] = 1.0; await wait(0.05); await move(1, home + cockpit.wiper_pull() * (0.03 if id == "wash_front" else -0.03), 0.12); await wait(0.05); st.grip[1] = 0.0; await wait(0.05)
		_:
			await tip_to(i, spot(id, 0.05)); await tip_to(i, spot(id, -0.012), 0.12); await tip_to(i, spot(id, 0.06), 0.12)
	await move(i, OUT[i], 0.2)
func words_ok(c) -> bool: return c._how.text.replace(":", "").replace(".", "").split(" ", false).size() <= 6
func practice() -> void:
	main._chosen("how"); await wait(0.1); ok("How it works has the page", main.panel.cards.any(func(c): return c.id == "more")); await snap("menu-how")
	main._chosen("more"); await wait(0.1); ok("More: the switch and two practices", main.panel.cards.map(func(c): return c.id) == ["checks", "find", "tell:next", "how"]); ok("More: off unless asked for", texts(main.panel).has("Off: not in mock tests") and not main.settings.checks); await snap("menu-more")
	main._chosen("checks"); ok("More: on", main.settings.checks and texts(main.panel).has("On: asked in mock tests")); main._chosen("checks"); ok("More: off again", not main.settings.checks)
	main._chosen("find"); while main._starting or main.state != 1: await process_frame
	var c = main.coach; got.clear(); at = [OUT[0], OUT[1]]
	ok("practice starts", c is FindControls); await wait(0.7)
	st.trigger = [0.0, 0.8]; await wait(1.0); ok("parked: the pedal does nothing", car.speed_mph < 0.1); st.trigger = [0.0, 0.0]
	for id in CarControls.SHOW:
		for k in 400:
			if c.now() == id: break
			await wait(0.01)
		ok("asks: " + id, c.now() == id and c._ask.text == FindControls.ASK[id], c._ask.text); await wait(0.3)
		ok("   no glow at first", not box.is_glowing(id) and box.hint == "" and c._how.text == "", [id, box._state, box.hint, c._how.text, rig.controls.near])
		if id == "wash_front":
			await do_it("horn"); await wait(0.1); ok("wrong control: says so, still asking", c.now() == id and c._how.text == "Not that one", c._how.text)
			await snap("practice-wrong"); await wait(1.4)
		await wait(4.0); ok("   then it glows, with at most six words", box.hint == id and box.is_glowing(id) and words_ok(c), c._how.text); if id.begins_with("wash"): ok("   and the stalk too", rig.controls.hint == "wiper")
		await snap("practice-" + id)
		await do_it(id)
		if id == "window": ok("   open is half way", c.now() == id and c.opened, c._how.text); await wait(0.3); ok("   says close", c._how.text == "Press again. In real cars, lift" and words_ok(c)); await do_it(id)
		await wait(0.05); ok("   counts", c._gap > 0.0 and c._how.text == "Good", c._how.text); if id == "horn": await snap("practice-good")
	await wait(3.0)
	ok("ends with the car warning, once", main.panel.visible and main.panel.cards.map(func(c): return c.id) == ["retry", "menu"] and main.state == 3); await snap("practice-end")
	main._chosen("retry"); await wait(1.0); ok("again starts clean", main.coach.now() == "horn")
	main._act("menu"); await wait(0.2); ok("paused: board away, nothing glows", not main.coach._board.visible and box.hint == ""); main._menu(); await wait(0.2)
	await start(); ok("the next level has no board and no hint", box.hint == "" and not rig.controls.hint_only)
func cards() -> void:
	main._menu(); TellMe.at = 0; aim(Vector3(0.36, 1.13, -0.6), 62.0)
	for n in TellMe.CARDS.size():
		main._chosen("tell:next"); await wait(0.05); var id: String = TellMe.CARDS[n][0]
		if n in [2, 8]: await snap("tell-q-" + id)
		main._chosen("tell:answer"); await wait(0.05); var art = main.panel.get_node_or_null("Drawing")
		ok("tell-me %d: answer with a drawing" % (n + 1), art != null and art.mesh.get_faces().size() > 20 and not TellMe.drawing(id).is_empty(), id); await snap("tell-a-" + id)
		main._chosen(main.panel.cards[0].id); await wait(0.05)
		if (n + 1) % 3 == 0 or n == 13: ok("   a rest after three", texts(main.panel).any(func(x): return x.begins_with("Good. %d of 14" % (n + 1))), texts(main.panel))
	await snap("tell-done"); main._menu(); await wait(0.1)
# --- keys and pad ----------------------------------------------------------------------
const KEY := {"horn": KEY_H, "wash_front": KEY_4, "wash_rear": KEY_5, "lights": KEY_6, "demist_front": KEY_7, "demist_rear": KEY_8, "window": KEY_9, "hazard": KEY_0}
const PAD := {"horn": JOY_BUTTON_LEFT_STICK, "wash_front": JOY_BUTTON_DPAD_UP, "wash_rear": JOY_BUTTON_DPAD_DOWN, "lights": JOY_BUTTON_X, "demist_front": JOY_BUTTON_DPAD_LEFT, "demist_rear": JOY_BUTTON_DPAD_RIGHT, "window": JOY_BUTTON_RIGHT_STICK, "hazard": JOY_BUTTON_X}
## In a manual the pad's X, D-pad up and down and right stick belong to the gears.
func gears_have(id: String) -> bool: return main.control_keys.taken("lights" if id == "hazard" else id)
func press(id: String, by: String) -> void:
	if by == "keys" or gears_have(id): await key(KEY[id])
	else: await pad(PAD[id], 1.0 if id == "hazard" else 0.05)
func did(id: String) -> bool:
	match id:
		"wash_front": return box.glass.washing(0)
		"wash_rear": return box.glass.washing(1)
		"window": return box._window_to == 1.0
		"horn": return main.audio._one.horn.playing or DisplayServer.get_name() == "headless"
	return box.is_on(id)
func by_keys(by: String) -> void:
	if by == "pad":
		for id in PAD: if gears_have(id): box.reset(); await pad(PAD[id], 1.0 if id == "hazard" else 0.05); await wait(0.05); ok("pad: %s is left to the gears" % id, not did(id) and box.on.is_empty())
	for id in KEY:
		box.reset(); await press(id, by); await wait(0.05)
		ok("%s: %s" % [by, id], did(id)); if id == "hazard" and by == "pad": ok("   and not the headlights", not box.is_on("lights"))
	box.reset(); main._pause(); await press("lights", by); await press("demist_rear", by); ok(by + ": nothing while paused", box.on.is_empty() and main.state == 2); main._resume(); await wait(0.1)
func practice_flat() -> void:
	main._chosen("find"); while main._starting or main.state != 1: await process_frame
	var c = main.coach
	for by in ["keys", "pad"]:
		for id in CarControls.SHOW:
			for k in 500:
				if c.now() == id: break
				await wait(0.01)
			if id == "horn": await press("horn" if by == "keys" else "demist_rear", by)
			if by == "pad" or id != "horn":
				await wait(4.6); ok("%s practice: %s" % [by, id], c.now() == id and words_ok(c), c._how.text); await press(id, by); if id == "window": await wait(0.3); await press(id, by)
			await wait(0.05); ok("   counts", c._gap > 0.0)
		if by == "keys": main.retry(); c = main.coach; await wait(0.5)
## The other car and back again, as when the learner picks one in the menu: one set of controls, in the new places, working.
func swapped() -> void:
	if cockpit.art == null: return
	var first: String = cockpit.kind; var count := func() -> int: return cockpit.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_override == box._mat and not m.is_queued_for_deletion()).size()
	var n0: int = count.call(); var where: Vector3 = box.spots.lights.t.origin
	for which in ["automatic" if first == "celica" else "celica", first]:
		main._set_manual(which == "celica"); await wait(0.3); await start(); car.hold = true
		ok("swapped to %s: one set of controls" % which, cockpit.kind == which and count.call() == n0, [cockpit.kind, count.call(), n0]); ok("   in their new places", box.spots.lights.t.origin.is_equal_approx(where) == (which == first))
		for id in ["lights", "demist_front", "window", "wash_front", "horn"]: got.clear(); await do_it(id); await wait(0.1); ok("   %s works" % id, got == [id], got)
		await wait(4.0); box.reset()
func texts(n: Node) -> Array:
	var out := []
	for l in n.find_children("*", "Label3D", true, false): if l.is_visible_in_tree() and l.text != "": out.append(l.text)
	return out
# --- the examiner's question in a real mock test -------------------------------------------
func mock() -> void:
	watch(); main.start_level("rio-10"); while main._starting or main.state != 1: await process_frame
	at = [OUT[0], OUT[1]]; await wait(1.0)
	# as it comes: switched off
	var ex = main.coach.examiner
	ok("off: no question card, straight to the drive", main.card_open.is_empty() and not main.panel.visible and ex.phase == "drive")
	ok("off: the examiner will never ask", ex._show_state == "skip" and ex.controls.is_empty())
	for id in CarControls.SHOW: main._control(id)
	box.reset(); var kept: Dictionary = main.coach.save_state(); car.enabled = true; main.coach.finish_now(); await wait(7.0)
	ok("off: report made", main.state == 3 and not main.report.is_empty())
	ok("off: nothing marked or counted", not main.coach.ledger.chances.has("vehicle_checks") and not main.coach.ledger.misses.has("vehicle_checks") and not main.report.headings.any(func(h): return h.id == "vehicle_checks"))
	main._report_page(0); await wait(0.1); ok("off: the report says so", texts(main.panel).has("Show me, tell me: not included"), texts(main.panel))
	main._untested(); await wait(0.1); ok("off: and once under Not tested here", texts(main.panel).count("Show me, tell me") == 1 and texts(main.panel).has("not included"), texts(main.panel))
	# a test saved while a question was still to come
	kept.examiner.show = "horn"; kept.examiner.show_state = "todo"; kept.examiner.wrong = 1
	main.start_level("rio-10", {"resume": kept}); while main._starting or main.state != 1: await process_frame
	ok("off: a saved test does not ask either", main.coach.examiner._show_state == "skip" and main.coach.examiner._wrong == 0)
	# switched on
	main.settings.checks = true; main.start_level("rio-10"); while main._starting or main.state != 1: await process_frame
	at = [OUT[0], OUT[1]]; await wait(1.0); ok("on: a tell me first", not main.card_open.is_empty()); main._chosen("answer:0"); await wait(0.5)
	ex = main.coach.examiner; car.enabled = true
	ok("examiner can ask for all seven", ex.controls == CarControls.SHOW, ex.controls)
	ok("no touch strip", DashScreen.button_at(0.5, 0.95) == "" or cockpit.screen == null or cockpit.screen.face == "test")
	for id in CarControls.SHOW:
		var wrong: String = "demist_rear" if id != "demist_rear" else "demist_front"
		box.reset(); ex._show = id; ex._show_state = "asked"; ex._show_t = main.coach.examiner.det.t; ex._tries = 1; ex._wrong = 0
		await do_it(wrong); ok("mock, %s: another control is not the answer" % id, ex._show_state == "asked" and box.is_on(wrong))
		await do_it(id); ok("mock, %s: no quiz card" % id, main.card_open.is_empty() and not main.panel.visible)
		if id == "window": ok("mock, window: open is not enough", ex._show_state == "asked"); await do_it(id)
		await wait(0.05); ok("mock, %s: answered by hand" % id, ex._show_state == "done", ex._show_state)
	# lights left on earlier: off does not count, on again does
	ex._show = "lights"; ex._show_state = "asked"; box.on["lights"] = true; await do_it("lights"); ok("mock: switching lights off is not the answer", ex._show_state == "asked"); await do_it("lights"); ok("mock: on again is", ex._show_state == "done")
	aim(Vector3(0.1, 0.92, -0.5), 60.0); await snap("mock-dash")
	main.retry(); await wait(0.1); ok("a new test starts with everything off", box.on.is_empty() and not box._opened)
	print("BAD ", bad); quit(bad)