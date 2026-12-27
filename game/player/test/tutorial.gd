extends SceneTree
## The whole tutorial, done by a made-up person who only knows what it shows: words, lit areas, labels and the bead.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/tutorial.gd -- --simvr --manual --mute --nosave
##   --who=good | clumsy | noleft | noright | lazy (does nothing: only Skip)   --help=gears | helped | real   without --manual: the automatic
##   --fit: only Get comfortable     --pics=<folder>: a picture of every cue (needs a window)
## Tells: seconds for each step, when they first drive, the longest time without a cue, jumps of the car, words that are too long.
var main; var rig; var car; var s; var c; var arg := {}; var bad := 0; var good := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
const REST := [Vector3(0.05, 0.86, 0.10), Vector3(0.62, 0.84, 0.06)]
var at: Array[Vector3] = [REST[0], REST[1]]
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
var head := Vector2.ZERO
var rng := RandomNumberGenerator.new()
var clock := 0.0; var silent := 0.0; var longest := 0.0; var jumps := 0; var was := Vector3.INF; var drove := -1.0; var long_words := {}; var cues := {}; var slow := {}; var slips := 0
var clumsy := false; var watching := false; var speech := 0.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func ok(n: String, yes: bool, x = "") -> void:
	print(("ok   " if yes else "FAIL ") + n + "  " + str(x))
	if yes: good += 1
	else: bad += 1

func frame() -> void:
	rig.sim_state = st
	rig.camera.basis = Basis.from_euler(Vector3(deg_to_rad(head.y), -deg_to_rad(head.x), 0))
	for i in rig.hands.size(): rig.hands[i].global_transform = car.body.global_transform * Transform3D(FIST, at[i])
	await process_frame
	if not watching or not is_instance_valid(c) or c.done: return
	clock += 1.0 / 90.0
	var told: Dictionary = c._told
	silent = 0.0 if not told.is_empty() and told.main != "" else silent + 1.0 / 90.0
	longest = maxf(longest, silent)
	if was != Vector3.INF and car.global_position.distance_to(was) > 0.3: jumps += 1
	was = car.global_position
	if drove < 0.0 and car.speed_mph > 3.0: drove = clock
	if not told.is_empty():
		cues[told.main] = cues.get(told.main, 0) + 1
		if DashScreen.wrong(told) != "": long_words[DashScreen.wrong(told)] = true

func wait(secs: float) -> void: for k in maxi(1, roundi(secs * 90.0)): await frame()
func hand(i: int, to: Vector3, secs := 0.35) -> void:
	var a := at[i]; var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, smoothstep(0.0, 1.0, (k + 1.0) / n)); await frame()
func look_to(to: Vector2, secs := 0.4) -> void:
	var a := head; var n := maxi(1, roundi(secs * 90.0))
	for k in n: head = a.lerp(to, smoothstep(0.0, 1.0, (k + 1.0) / n)); await frame()
func id() -> String: return str(c._shown.get("id", "")) if is_instance_valid(c) and not c.done and c._gap <= 0.0 else ""
func body() -> Transform3D: return car.body.global_transform.affine_inverse()
func off(cm := 8.0) -> Vector3: return Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.0, cm * 0.01) if clumsy else Vector3.ZERO
func aim(name_: String, i: int) -> Vector3:
	if name_ == "wheel": return main.cockpit.pivot.transform * (Vector3(0.185 if i == 1 else -0.152, 0 if i == 1 else 0.105, 0.0))
	var l: Array = c.areas.line(name_)
	return (l[0] + l[1]) * 0.5 if l.size() > 1 else l[0] if l.size() == 1 else at[i]
func open(i: int) -> void: st.grip[i] = 0.0; await wait(0.06)

## A squeeze where the shape is. A clumsy one may miss by up to 8 cm and then tries again.
func take(name_: String, i: int) -> void:
	await open(i)
	await hand(i, aim(name_, i) + off()); st.grip[i] = 1.0 if st.tracked[i] else 0.0; await wait(0.12)

func fingertip(i: int, to: Vector3) -> void:      # car space
	for k in 3: at[i] += to - body() * rig.fingertip(i); await wait(0.05)

func home(i: int) -> void:
	st.grip[i] = 0.0; await wait(0.05)
	if at[i].distance_to(REST[i]) > 0.02: await hand(i, REST[i], 0.3)

func press(button: String, i: int) -> void: rig._pressed(button, i); await wait(0.1)
func off_hand(i: int) -> bool: return not st.tracked[i]

func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = on; Input.parse_input_event(e)

func hold_key(k: Key, secs: float) -> void: key(k, true); await wait(secs); key(k, false); await wait(0.05)

## --who=keys --flat: no headset. Does what the words on the screen say, nothing else.
func act_keys() -> void:
	var now := id(); var w: String = c._told.get("main", "")
	await wait(0.4)
	if now == "" or id() != now: return
	if w.begins_with("Arrows"):
		if c.step() == "wheel": await hold_key(KEY_UP, 0.3); key(KEY_TAB, true); await wait(0.1); key(KEY_TAB, false); return
		var v := stick_for(c.step())
		var k: Key = KEY_LEFT if v.x < 0 else KEY_RIGHT if v.x > 0 else KEY_UP if v.y > 0 else KEY_DOWN
		var a: String = s.advice(c.step()); key(k, true)
		for n in 60: if s.advice(c.step()) == a and id() == now: await wait(0.05)
		key(k, false); return
	var m := {"Full": KEY_PERIOD, "W": KEY_W, "S": KEY_S, "Shift": KEY_SHIFT}
	var shifted := w.begins_with("Shift ")
	if shifted: key(KEY_SHIFT, true)
	var first := w.trim_prefix("Hold ").trim_prefix("Shift ").get_slice(":", 0).get_slice(" ", 0)
	var k: Key = m.get(first, OS.find_keycode_from_string(first))
	var long: bool = w.begins_with("Hold ") or shifted
	key(k, true); await wait(0.05)
	if long: for n in 60: if id() == now: await wait(0.05)
	key(k, false)
	if shifted: key(KEY_SHIFT, false)
	await wait(0.05)

## One go at what is shown now.
func act() -> void:
	if arg.get("who", "") == "keys": await act_keys(); return
	var now := id()
	if now == "": await wait(0.05); return
	if clumsy: await wait(rng.randf_range(0.6, 1.6))
	else: await wait(0.35)
	if id() != now: return
	if not st.tracked[0]: st.trigger[0] = 0.0
	var cue: Dictionary = c._shown
	if cue.get("squeeze", -1) != 1 and not "Keep gas" in str(cue.get("right", "")) and now != "second" and now != "take": st.trigger[1] = 0.0
	if now != "brake" and not "Keep back" in str(cue.get("right", "")): st.stick[1] = Vector2.ZERO
	if clumsy and rng.randf() < 0.12 and now in ["up", "down", "off", "take"]:     # the wrong thing first
		slips += 1
		if now in ["up", "down"]: await press("ax_button", 0 if now == "up" else 1)
		elif now == "off": await press("ax_button", 1)
		else: await take("brake", 0); await open(0)
	match now:
		"seat": await wait(0.3)
		"centre": await press("by_button", 0)
		"off0": await wait(0.5)
		"off1":
			await wait(3.0)
			if id() == now and c.step() not in ["wheel"]: st.tracked[1] = true       # nobody can press go without it: they wake it, as asked
		"wheel":
			for i in 2: if not off_hand(i) and s.held[i] != "wheel" and not rig.grab.held[i]: await take("wheel", i)
		"fit":
			for i in 2: if st.grip[i] > 0.5: await hand(i, at[i] + Vector3(0, 0.008, 0.006), 0.3)
			for i in 2: st.grip[i] = 0.0
			await wait(0.1)
			for i in 2: await home(i)
		"rear":
			var i := 0 if cue.get("left", "") != "" else 1
			await look_to(Vector2(-20, 4)); await take("rear", i)
		"turn":
			var i := 0 if s.held[0] == "rear" else 1
			for n in 12:
				var a: String = s.advice("rear")
				if a == "" or id() != now: break
				var big := 0.010 if not "bit" in a else 0.004
				await hand(i, at[i] + Vector3(-1 if a.ends_with("left") else 1 if a.ends_with("right") else 0, 1 if "up" in a.to_lower() else -1 if "down" in a.to_lower() else 0, 0) * big, 0.1)
				if clumsy: await wait(0.1)
		"left", "right", "pad":
			if not cue.has("touch"):
				st.stick[0] = stick_for(c.step()); await wait(0.1); st.stick[0] = Vector2.ZERO; return
			await home(0)
			var i := 1 if not off_hand(1) else 0
			var t: Node3D = c.areas.touch
			var to: Transform3D = body() * t.global_transform.orthonormalized()
			var miss := Vector3(rng.randf_range(-0.012, 0.012), rng.randf_range(-0.012, 0.012), 0) if clumsy else Vector3.ZERO
			await open(i)
			if absf(head.x) < 30.0: await look_to(Look.TYPICAL[c.step()])
			await fingertip(i, to * (miss + Vector3(0, 0, 0.05))); await fingertip(i, to * (miss + Vector3(0, 0, 0.02))); await fingertip(i, to * (miss + Vector3(0, 0, -0.004)))
			for n in 100:
				if id() != now or c.areas.touch != t: break
				await wait(0.05)
			if clumsy: await wait(0.25)
			await fingertip(i, to * Vector3(0, 0, 0.05))
		"look":
			await home(1)
			if clumsy and rng.randf() < 0.4: await look_to(Look.TYPICAL[cue.key] * 0.5); await wait(1.0)
			await look_to(Look.TYPICAL[cue.key] + (Vector2(rng.randf_range(-5, 5), rng.randf_range(-4, 4)) if clumsy else Vector2.ZERO))
			for n in 30: if id() == now: await wait(0.05)
			await look_to(Vector2.ZERO)
		"behind": await home(0); await look_to(Vector2(-115, -4)); await wait(0.2)
		"lift": st.trigger[0] = 0.0 if not "Keep down" in str(cue.get("left", "")) else 1.0; await wait(0.1)
		"hold": await take("wheel", 1)
		"circle": await press("by_button", 1)
		"foot": st.trigger[0] = 0.6; await wait(0.1)
		"clutch":
			for n in 10: st.trigger[0] = (n + 1) * 0.1; await frame()
		"gas": st.trigger[1] = 0.30; await wait(0.2)
		"bite", "up2":
			for n in 60: if id() == now: st.trigger[0] = maxf(st.trigger[0] - 0.012, 0.0); await wait(0.03)
		"up" when cue.get("squeeze", -1) == 0:
			for n in 60: if id() == now: st.trigger[0] = maxf(st.trigger[0] - 0.012, 0.0); st.trigger[1] = 0.32; await wait(0.04)
		"take":
			await look_to(Vector2(-20, -15), 0.2); await take("lever" if car.gearbox else "selector", 0)
		"first", "second", "reverse", "neutral":
			if not cue.has("way"): return
			var way: PackedVector3Array = cue.way
			if clumsy and rng.randf() < 0.25: slips += 1; await open(0); return              # lets go too early
			var a := at[0]
			for k in range(1, way.size()): await hand(0, a + (way[k] - way[0]) * 1.12, 0.16)
			await wait(0.08); await home(0); await look_to(Vector2.ZERO, 0.2)
		"off", "on": await press("by_button", 1)
		"back": st.trigger[1] = 0.35; await wait(0.4)          # the head stays round
		"go": await home(0); st.trigger[1] = 0.35; await wait(0.4)
		"brake":
			st.trigger[1] = 0.0
			if cue.get("right", "") != "": st.stick[1] = Vector2(0, -0.9)
			else: st.trigger[0] = 0.6
			for n in 60: if id() == now: await wait(0.05)
			if not "Keep back" in str(c._shown.get("right", "")): st.stick[1] = Vector2.ZERO
		"up", "down":
			if cue.get("ask", []).is_empty():
				await press("ax_button", 0 if "Square" in str(cue.get("left", "")) else 1); return
			var i := 0 if st.tracked[0] else 1
			await take("stalk", i)
			if rig.controls.held[i] == "stalk":
				await hand(i, at[i] + main.cockpit.stalk_up() * 0.03 * (1 if now == "up" else -1), 0.15); await wait(0.05)
			await home(i)
		"spare" when "Click" in cue.main: rig.action.emit("repeat"); await wait(0.3)
		"spare": st.stick[1] = Vector2(0, 1); await wait(0.3); st.stick[1] = Vector2.ZERO; await wait(0.2)
		"start": rig.action.emit("repeat"); await wait(0.3)
		_: await wait(0.1)
	if id() != "" and not "L2" in str(c._shown.get("left", "")) and not now in ["go", "gas"]: st.trigger[0] = 0.0      # L2 stays down while the label says so

func stick_for(m: String) -> Vector2:
	var a: String = s.advice(m)
	return Vector2(-1 if a.ends_with("left") else 1 if a.ends_with("right") else 0, 1 if "up" in a.to_lower() else -1 if "down" in a.to_lower() else 0)

## --pics=<folder>: what the driver sees at each new cue. Needs a window.
var _shot := {}
func shoot() -> void:
	if not arg.has("pics") or id() == "": return
	var key: String = "%s-%s" % [c.step(), id()]
	if _shot.has(key): return
	_shot[key] = true
	await wait(0.35)
	if not is_instance_valid(c) or c.done: return
	var asks: Array = c._shown.get("ask", [])
	var look := head
	if not asks.is_empty() or c._shown.has("touch"):          # as a head does when it looks for the thing
		var to: Vector3 = (c.areas.touch.global_position if c._shown.has("touch") else car.body.global_transform * aim(asks[0][0], 0) if asks[0][0] != "wheel" else rig.wheel_pivot.global_position)
		var d: Vector3 = rig.camera.global_transform.affine_inverse() * to
		look = head + Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))) * 0.6
	var was := head
	await look_to(look, 0.25)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%02d-%s.png" % [arg.pics, _shot.size(), key])
	await look_to(was, 0.1)

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; car = main.car; s = main.setup; rng.seed = int(arg.get("seed", "5"))
	var who: String = arg.get("who", "good")
	clumsy = who == "clumsy"
	if car.gearbox and arg.has("help"): car.gearbox.set_help(arg.help)
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.02, 1.14, 0.03))
	if who == "noleft": st.tracked[0] = false
	if who == "noright": st.tracked[1] = false
	if not st.tracked[0] or not st.tracked[1]: await wait(6.0)
	main.start_level("learn", {"mode": "comfort"} if arg.has("fit") else {"mode": "first"}); await wait(1.0)
	c = main.coach; watching = true
	ok("it starts, no card in between", c is FirstMinute and main.state == main.State.DRIVE and not main.panel.visible)
	var left := 700.0
	var stuck := 0.0; var on := ""
	while is_instance_valid(c) and not c.done and clock < left:
		var before: String = c.step()
		await shoot()
		if who == "lazy": await wait(1.0); c.skip(); await wait(0.1)
		else: await act()
		if not is_instance_valid(c) or c.done: break
		await shoot()
		stuck = 0.0 if c.step() != on else stuck + 1
		on = c.step()
		if arg.has("fit") and s.session == c and (not c.step() in c.MIRRORS or s.good(c.step())) and c._t > 2.0 and c._gap <= 0.0: c.skip()
		if clock > left - 5.0: print("  stuck at %s, cue %s | %.1f mph go %.2f brake %.2f on %s gear %s hb %s road %.0f" % [c.step(), c._shown, car.speed_mph, car.input.throttle, car.input.brake, car.enabled, car.gearbox.gear if car.gearbox else car.gear, car.gearbox.handbrake if car.gearbox else "-", c._road_left()])
	ok("finished", is_instance_valid(c) and c.done, "%.0f s of game time" % clock)
	var sum := ""
	for q in c.log_: sum += "%s %.1f  " % q
	print("     " + sum)
	print("     first drove at %.0f s; longest without a cue %.2f s; slips made on purpose %d" % [drove, longest, slips])
	print("     cues: ", ", ".join(cues.keys()))
	ok("driving within 90 seconds", arg.has("fit") or who in ["noright", "lazy"] or drove > 0.0 and drove < 90.0, drove)
	ok("a cue all the time", longest < 1.0, longest)
	ok("the car is never moved", jumps == 0, jumps)
	ok("at most four words, never twice the same", long_words.is_empty(), long_words.keys())
	await wait(1.5)
	ok("mirrors all good, nothing left lit", ["left", "rear", "right"].all(func(x): return s.good(x)) and c.areas.asked.is_empty() and s.session == null and s.asking == "")
	if not arg.has("fit") and st.tracked[0] and st.tracked[1] and not who in ["lazy", "keys"]: ok("looks measured, no headset check needed", main.look.measured.size() == 5, [main.look.measured, c.meter.found, Look.odd(c.meter.found)])
	ok("the end card is up", main.panel.visible and main.state == main.State.RESULT, main.panel.cards.map(func(x): return x.id))
	print("TUTORIAL %s  %s  %d ok, %d failed" % ["PASS" if bad == 0 else "FAIL", who, good, bad]); quit(bad)
