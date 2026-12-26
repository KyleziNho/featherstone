extends SceneTree
## The first minute, with made-up hands: the whole lesson, and every way it could go wrong.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/first_minute.gd -- --simvr --mute --nosave
##   the same with --flat instead of --simvr: keys and pad
##   --pics=<folder>: only the pictures of each step (not headless)
var main; var rig; var car; var cockpit; var bad := 0; var n_ok := 0
var st := {}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # hands in the car's space
var arg := {}
var longest := 0; var longest_said := ""; var bumps := 0; var kerbs := 0; var faults := 0
var watch := true
const OUT := [Vector3(0.05, 0.78, -0.05), Vector3(0.70, 0.78, -0.05)]     # near nothing
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
const S := {"WHEEL": 0, "D": 1, "GO": 2, "BRAKE": 3, "LEFT": 4, "RIGHT": 5, "R": 6}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if c: n_ok += 1
	else: bad += 1

func set_hands() -> void:
	rig.sim_state = st
	if rig.hands.size() == 2:
		for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(FIST, at[i])

## One frame at a time. Checks the words on every one of them.
func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)):
		set_hands()
		await process_frame
		if not watch or not main.coach is FirstMinute or main.panel.visible: continue
		var said: String = main.caption.text
		for i in 2: if rig.hints: said += " " + rig.hints.text(i)
		var n := said.split(" ", false).size()
		if n > longest: longest = n; longest_said = said

func until(f: Callable, secs := 6.0) -> bool:
	for k in roundi(secs * 30.0):
		if f.call(): return true
		await wait(0.034)
	return f.call()

func move(i: int, to: Vector3, secs := 0.3) -> void:
	var a := at[i]
	var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, (k + 1.0) / n); await wait(0.01)

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func tap(k: Key) -> void:
	key(k, true); await wait(0.05); key(k, false); await wait(0.05)
func pad(b: JoyButton) -> void:
	for d in [true, false]:
		var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = d; Input.parse_input_event(e); await wait(0.05)

func rim(deg: float) -> Vector3:
	return cockpit.pivot.transform * Vector3(sin(deg_to_rad(deg)) * 0.185, cos(deg_to_rad(deg)) * 0.185, 0.0)
func place(g: int) -> Vector3: return Cockpit.SELECTOR_AT + Vector3(0, Cockpit.KNOB + 0.02, (g - 1.5) * Cockpit.PLACE)
func notch(n: int) -> Vector3: return Vector3(0, 0, n * 0.025)
func stalk() -> Vector3: return cockpit.stalk_point(0.9) - cockpit.pivot.basis.z * 0.015
func step() -> int: return main.coach.step
func words() -> String: return main.caption.text
func gap() -> bool: return main.coach._gap > 0.0
## The step has begun and is asking.
func at_step(n: int) -> bool: return await until(func(): return main.coach is FirstMinute and step() == n and not gap() and main.coach.words != "")

## The arrow is at the control itself, not only showing where to look.
func at_item(n: int) -> bool:
	var p: Vector3 = main.coach._arrow.position
	return main.coach._arrow.visible and p.distance_to(cockpit.knob() if n in [S.D, S.R] else cockpit.stalk_point(1.25)) < 0.1
func look(p: Vector3) -> void: rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(p - VRRig.EYE), VRRig.EYE)
const AHEAD := Vector3(0.24, 1.04, -0.7)
func rest() -> void:
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [OUT[0], OUT[1]]

## Start it afresh, as from the menu.
func begin() -> void:
	rest()
	main._menu(); await wait(0.2)
	main._chosen("first")
	while main._starting or main.state != 1: await wait(0.02)
	await wait(0.6)

## Start at a later step, the car as that step leaves it.
func begin_at(n: int) -> void:
	await begin()
	if n == S.BRAKE:
		main.coach._go_to(S.GO); car.reverse = false; car.hold = false; car.set_gear("D")
		main.coach._go_to(n)
	else: main.coach._go_to(n)
	await wait(0.1)

# --- What the learner does --------------------------------------------------------------------

func do_wheel() -> void:
	await move(1, rim(60)); await wait(0.1); st.grip[1] = 1.0
	await until(func(): return step() != S.WHEEL, 2.0)
func do_lever(from: int, to: int) -> void:
	st.trigger[0] = 0.7; await wait(0.2)
	await move(0, place(from)); await wait(0.1); st.grip[0] = 1.0; await wait(0.1)
	await move(0, place(from) + notch(to - from), 0.5); await wait(0.35)
	st.grip[0] = 0.0; await wait(0.1); await move(0, OUT[0])
func do_stalk(dir: int) -> void:
	st.grip[0] = 0.0; await wait(0.05)
	var home := stalk(); await move(0, home); await wait(0.1); st.grip[0] = 1.0; await wait(0.1)
	await move(0, home + cockpit.stalk_up() * (0.06 if car.indicator == -dir else 0.03) * dir); await wait(0.35)
	st.grip[0] = 0.0; await wait(0.1); await move(0, OUT[0])


func go() -> void:
	await create_timer(1.0).timeout
	if main == null or not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	rig = main.rig; car = main.car; cockpit = main.cockpit
	rest()
	car.bumped.connect(func(_o, _v): bumps += 1)
	car.kerb.connect(func(_k): kerbs += 1)
	if rig.origin:
		rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	if arg.has("pics"): await pictures()
	elif arg.has("flat"): await flat()
	else: await hands()
	ok("never more than six words", longest <= 6 and longest > 0, "%d: %s" % [longest, longest_said])
	ok("nothing was ever hit, no kerb", bumps == 0 and kerbs == 0, [bumps, kerbs])
	ok("nothing marked, nothing saved", faults == 0 and main.report.is_empty() and not FileAccess.file_exists(main.RESUME_FILE) and not FileAccess.file_exists(main.REPORT_FILE))
	print("BAD ", bad, " of ", bad + n_ok); quit(mini(bad, 100))


# --- With hands ----------------------------------------------------------------------------

func hands() -> void:
	offered()
	ok("menu: a card for it", main.panel.cards.any(func(c): return c.id == "first"))
	await whole()
	await no_grip()
	await thumb()
	await wrong_order()
	await no_brake()
	await help()
	await no_controllers()
	await lost()
	await road()
	await skips()
	await pause_and_repeat()


func offered() -> void:
	DirAccess.remove_absolute(FirstMinute.SEEN)
	ok("offer: on the first start", FirstMinute.wanted({}))
	ok("offer: not in tests, unless asked", not FirstMinute.wanted({"nosave": "1"}) and FirstMinute.wanted({"nosave": "1", "first": "1"}))
	FirstMinute.remember()
	ok("offer: never again after an answer", not FirstMinute.wanted({}))
	DirAccess.remove_absolute(FirstMinute.SEEN)
	FirstMinute.offer(main.panel, true)
	ok("offer: two cards, Show me first", main.panel.cards.size() == 2 and main.panel.cards[0].id == "first" and main.panel.index == 0)
	main._chosen("not_now")
	ok("offer: Skip goes to the menu", main.state == 0 and main.panel.cards[0].id == "mock")


func whole() -> void:
	await begin()
	ok("starts in P, still, on the straight", car.gear == "P" and car.speed_mph < 0.1 and step() == S.WHEEL)
	ok("1 asks for the wheel, and it glows", words() == "Hold the wheel" and rig.controls.hint == "wheel" and await blinks("wheel"), words())
	ok("dash: its own face", cockpit.screen == null or cockpit.screen.face == "first")
	await wait(4.5); ok("the words stay until it is done", words() == "Hold the wheel")
	await do_wheel(); ok("1 wheel done, says so", step() == S.D and words() == "Good", words())
	await at_step(S.D)
	ok("2 brake is asked for before the lever", words() == "Hold L2 to brake" and rig.controls.hint == "", words())
	st.trigger[0] = 0.7; await wait(0.2)
	ok("2 then the lever, and it glows", words() == "Pull lever back to D" and await blinks("selector"), words())
	await do_lever(0, 3)
	ok("2 D done, with the brake on", step() == S.GO and car.gear == "D" and car.speed_mph < 0.1)
	await at_step(S.GO)
	ok("3 says to let go of the brake", words() == "Let go of L2", words())
	st.trigger[0] = 0.0; await wait(0.2)
	ok("3 then go", words() == "Squeeze R2 to go", words())
	await wait(2.0); ok("3 creeping alone is not enough", step() == S.GO, car.speed_mph)
	st.trigger[1] = 0.3; await until(func(): return step() == S.BRAKE)
	ok("3 go done", step() == S.BRAKE and car.speed_mph > 3.0, car.speed_mph)
	await at_step(S.BRAKE)
	ok("4 brake is asked for", words() == "Squeeze L2 to stop", words())
	st.trigger = [0.4, 0.0]; await until(func(): return step() == S.LEFT)
	ok("4 brake done, stopped, parked in P", step() == S.LEFT and car.speed_mph < 0.3 and car.gear == "P" and words() == "Good. Parked in P.", words())
	st.trigger[0] = 0.0
	await at_step(S.LEFT)
	ok("5 stalk down for left, and it glows", words() == "Push stalk down: left" and await blinks("stalk"), words())
	var p: Vector3 = car.global_position
	await do_stalk(-1); ok("5 left done", step() == S.RIGHT and (car.indicator == -1 or not gap()), car.indicator)
	await at_step(S.RIGHT); ok("5 then up for right, the left one is off", words() == "Push stalk up: right" and car.indicator == 0, words())
	await do_stalk(1); await at_step(S.R)
	ok("6 brake first again", words() == "Hold L2 to brake" and car.indicator == 0, words())
	st.trigger[0] = 0.7; await wait(0.2); ok("6 then the lever", words() == "Pull lever back to R" and await blinks("selector"), words())
	ok("the car never moved while stopped", car.global_position.distance_to(p) < 0.01 and car.gear == "P")
	await move(0, place(0)); st.grip[0] = 1.0; await wait(0.1); await move(0, place(0) + notch(1)); await wait(0.5); st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	ok("6 R done, and that is the end", main.coach.done and main.state == 3)
	await wait(1.2)
	ok("leads to the headset check", main.panel.visible and main.panel.index == 0 and main.panel.cards.map(func(c): return c.id) == ["learn", "retry", "menu"])
	ok("nothing left lit or labelled", rig.controls.hint == "" and not main.coach._arrow.visible and (cockpit.screen == null or cockpit.screen.face == "status" and not cockpit.screen.strip))
	main._chosen("retry"); await wait(0.6); ok("Again starts it again, in P", step() == S.WHEEL and car.gear == "P" and not main.coach.done and words() == "Hold the wheel")
	main.coach.skip(); await wait(1.0)
	main._chosen("learn"); await wait(0.6); ok("the headset check follows", main.coach is LearnCoach and car.gear == "D" and car.enabled)


func blinks(item: String) -> bool:
	var on := false; var off := false
	for k in 100:
		await wait(0.011)
		if cockpit.is_glowing(item): on = true
		else: off = true
	return on and off


## L1 and R1 are always 0, as in the learner's log.
func no_grip() -> void:
	rig.controls._grip_seen.fill(false); rig.controls.auto = false; rig.controls._at_wheel = 0.0
	await begin()
	await move(0, rim(-60)); await move(1, rim(60)); await wait(1.0)
	ok("no grip: waits a moment", step() == S.WHEEL)
	ok("no grip: the wheel is then held by itself", await until(func(): return step() == S.D, 4.0) and rig.controls.auto)
	await at_step(S.D); st.trigger[0] = 0.7
	await move(0, place(0)); await wait(0.6); ok("no grip: a hand on the lever holds it", rig.controls.held[0] == "selector")
	await move(0, place(0) + notch(3), 0.5); await until(func(): return step() == S.GO, 2.0); await move(0, OUT[0])
	ok("no grip: D", step() == S.GO and car.gear == "D", car.gear)
	st.trigger = [0.0, 0.3]; await until(func(): return step() == S.BRAKE); st.trigger = [0.5, 0.0]; await until(func(): return step() == S.LEFT); st.trigger[0] = 0.0
	await at_step(S.LEFT)
	await wait(8.5); ok("no grip: help does not name a button that is dead", main.coach.labels == ["", ""] and main.coach._arrow.visible, main.coach.labels)
	for d in [-1, 1]:
		await at_step(S.LEFT if d < 0 else S.RIGHT)
		var home := stalk(); await move(0, home); await wait(0.6); await move(0, home + cockpit.stalk_up() * 0.03 * d); await wait(0.5); await move(0, OUT[0])
	ok("no grip: both ways", step() == S.R, step())
	await at_step(S.R); st.trigger[0] = 0.7; await move(0, place(0)); await wait(0.6); await move(0, place(0) + notch(1)); await wait(0.5)
	ok("no grip: whole lesson done", main.coach.done)
	st.trigger[0] = 0.0; at = [OUT[0], OUT[1]]; st.grip = [1.0, 1.0]; main._menu(); await wait(0.1); main._chosen("first"); await wait(0.5); st.grip = [0.0, 0.0]; await wait(0.2)
	ok("grip works again", not rig.controls.auto)


func thumb() -> void:
	await begin(); st.stick[0] = Vector2(0.7, 0.0)
	ok("thumbstick: counts as steering", await until(func(): return step() == S.D, 2.0))
	rig.stick_only = true; await begin()
	ok("thumbstick option: the right words", words() == "Steer with a thumbstick", words())
	st.stick[1] = Vector2(-0.7, 0.0); ok("thumbstick option: done", await until(func(): return step() == S.D, 2.0))
	rig.stick_only = false


func wrong_order() -> void:
	await begin(); var p: Vector3 = car.global_position
	st.trigger[1] = 1.0; await wait(3.5); ok("R2 too early: the car stays, in P, same step", car.gear == "P" and car.global_position.distance_to(p) < 0.01 and step() == S.WHEEL and words() == "Hold the wheel", words())
	st.trigger[1] = 0.0
	await do_stalk(-1); ok("stalk too early: nothing breaks", step() == S.WHEEL and car.indicator == -1)
	await do_lever(0, 3); ok("lever too early: still, same step", step() == S.WHEEL and car.global_position.distance_to(p) < 0.01, car.gear)
	st.trigger[0] = 0.0; await wait(0.2); ok("foot off: back in P by itself", car.gear == "P")
	await do_wheel(); await at_step(S.D); ok("carries on as normal", words() == "Hold L2 to brake", words())
	# too far, or not far enough
	await do_lever(0, 2); ok("only as far as N: still asks", step() == S.D and car.gear == "N" and words() == "Pull lever back to D", [car.gear, words()])
	await do_lever(2, 3); ok("then D", step() == S.GO)
	# out of D while asked to go
	await at_step(S.GO); await do_lever(3, 1); await wait(0.1); ok("R when asked to go: D is asked for again", step() == S.D and car.speed_mph < 0.1, [step(), car.gear])
	# the wrong way on the stalk
	await begin_at(S.LEFT); await do_stalk(1); ok("up when asked for down: told which is which", step() == S.LEFT and words() == "Up is right. Push down", words())
	await do_stalk(-1); ok("then down is right", step() == S.RIGHT)
	await at_step(S.RIGHT); await do_stalk(-1); ok("down when asked for up", step() == S.RIGHT and words() == "Down is left. Push up", words())
	rig._pressed("ax_button", 1); await wait(0.5); ok("the Cross button counts too", step() == S.R, step())
	# past R
	await at_step(S.R); await do_lever(0, 3); ok("past R to D: still asks for R, the other way", step() == S.R and not main.coach.done and words() == "Push lever forward to R", [car.gear, words()])
	await do_lever(3, 1); ok("back to R: done", main.coach.done)
	# rolling
	await begin_at(S.D); await do_lever(0, 3); st.trigger = [0.0, 0.3]; await at_step(S.BRAKE); st.trigger[1] = 0.0
	car.set_gear("N"); await wait(0.3); ok("N on the move: still the brake", step() == S.BRAKE and words() == "Squeeze L2 to stop")
	st.trigger[0] = 0.5; ok("and it stops", await until(func(): return step() == S.LEFT))


## The lever without the brake: never praised, always put back.
func no_brake() -> void:
	for n in [S.D, S.R]:
		await begin_at(n); st.trigger = [0.0, 0.0]
		await move(0, place(0)); await wait(0.1); st.grip[0] = 1.0; await wait(0.1); await move(0, place(0) + notch(3 if n == S.D else 1), 0.5); await wait(0.6)
		ok("no brake: the lever goes back to P", step() == n and car.gear == "P" and not main.coach.done, car.gear)
		ok("no brake: says why", words() == "Brake first: hold L2", words())
		st.grip[0] = 0.0; await wait(0.2); await move(0, OUT[0]); await do_lever(0, 3 if n == S.D else 1)
		ok("no brake: with it, it works", main.coach.done if n == S.R else step() == S.GO, step())
	await begin_at(S.R); rig._pressed("by_button", 1); await wait(0.5); ok("Circle without the brake: not yet", step() == S.R and car.gear == "P" and not main.coach.done)
	st.trigger[0] = 0.7; await wait(0.2); rig._pressed("by_button", 1); await wait(0.5); ok("Circle with it: R", main.coach.done and car.gear == "R", car.gear)
	await begin_at(S.D); st.trigger[0] = 0.7; await wait(0.2); rig._pressed("by_button", 1); await wait(0.5); ok("Circle once: R is not D", step() == S.D and car.gear == "R"); rig._pressed("by_button", 1); await wait(0.5); ok("Circle until D", step() == S.GO, car.gear)


## Stuck: the button after 8 s, another way after 16 s. It never gives up and never moves on by itself.
func help() -> void:
	var want := {S.WHEEL: ["Hands on the wheel", ["L1", "R1"], "Or steer with a thumbstick"], S.GO: ["Squeeze R2 to go", ["", "R2"], "Squeeze R2 to go"], S.BRAKE: ["Squeeze L2 to stop", ["L2", ""], "Squeeze L2 to stop"], S.LEFT: ["Push stalk down: left", ["L1", ""], "Or press Square"], S.RIGHT: ["Push stalk up: right", ["L1", ""], "Or press Cross"], S.D: ["Pull lever back to D", ["L1", ""], "Or press Circle until D"], S.R: ["Pull lever back to R", ["L1", ""], "Or press Circle"]}
	for n in want:
		if n == S.GO: await begin_at(S.D); await do_lever(0, 3); await at_step(S.GO); st.trigger[0] = 0.0; await wait(0.2)
		elif n == S.BRAKE: await begin_at(n)
		else: await begin_at(n)
		if n in [S.D, S.R]:
			st.trigger[0] = 0.7; look(AHEAD); await wait(0.2); ok("help %d: looking ahead, an arrow to the lever at once" % n, main.coach._arrow.visible and not at_item(n))
			look(cockpit.knob()); await wait(0.1); ok("help %d: gone once you look at it" % n, not main.coach._arrow.visible)
		await wait(6.0); ok("help %d: not yet" % n, main.coach.labels == ["", ""] and not at_item(n))
		await wait(3.0); ok("help %d: the button" % n, words() == want[n][0] and main.coach.labels == want[n][1] and [rig.hints.text(0), rig.hints.text(1)] == want[n][1], [words(), main.coach.labels])
		ok("help %d: an arrow for the lever and stalk" % n, at_item(n) == (n in [S.D, S.LEFT, S.RIGHT, S.R]))
		await wait(9.0); ok("help %d: another way" % n, words() == want[n][2], words())
		await wait(20.0); ok("help %d: still waiting" % n, step() == n and not main.coach.done, step())
	await begin_at(S.D); st.trigger[0] = 0.7; await wait(9.0); await move(0, place(0)); st.grip[0] = 1.0; await wait(0.2); ok("help goes once the lever is taken", main.coach.labels == ["", ""] and not main.coach._arrow.visible); st.grip[0] = 0.0
	await begin_at(S.LEFT); await wait(17.0); rig._pressed("ax_button", 0); await wait(0.5); ok("Square does what it says: left", step() == S.RIGHT)
	await begin_at(S.D); await wait(9.0); ok("help for the brake", words() == "Hold L2 to brake" and main.coach.labels == ["L2", ""], main.coach.labels)


## A headset, but only a keyboard.
func no_controllers() -> void:
	await begin(); st.tracked = [false, false]; await wait(6.0)
	ok("no controllers: names the keys", words() == "A and D steer" and main.coach.device() == "keys", words())
	await keys_through("no controllers")


func keys_through(who: String) -> void:
	key(KEY_D, true); await wait(0.8); key(KEY_D, false); ok(who + ": steered", step() == S.D)
	await at_step(S.D); ok(who + ": brake first", words() == "Hold S to brake", words())
	await tap(KEY_R); await wait(0.2); ok(who + ": R without the brake goes back", car.gear == "P" and words() == "Brake first: hold S", words())
	key(KEY_S, true); await wait(0.3); ok(who + ": then the key", words() == "Press R until D", words())
	await tap(KEY_R); await wait(0.1); await tap(KEY_R); await wait(0.4); ok(who + ": D", step() == S.GO and car.gear == "D", car.gear)
	await at_step(S.GO); ok(who + ": off the brake", words() == "Let go of S", words()); key(KEY_S, false); await wait(0.4)
	ok(who + ": go", words() == "Hold W to go", words()); key(KEY_W, true); ok(who + ": went", await until(func(): return step() == S.BRAKE)); key(KEY_W, false)
	await at_step(S.BRAKE); ok(who + ": stop", words() == "Hold S to stop", words()); key(KEY_S, true); ok(who + ": stopped", await until(func(): return step() == S.LEFT)); key(KEY_S, false)
	await at_step(S.LEFT); ok(who + ": left", words() == "Q to indicate left", words()); await tap(KEY_E); await wait(0.1); ok(who + ": wrong side", words() == "Wrong side. Press Q", words()); await tap(KEY_Q); await wait(0.4)
	await at_step(S.RIGHT); ok(who + ": right", words() == "E to indicate right", words()); await tap(KEY_E); await wait(0.4)
	await at_step(S.R); key(KEY_S, true); await wait(0.4); ok(who + ": reverse", words() == "Press R for reverse", words()); await tap(KEY_R); await wait(0.4); key(KEY_S, false)
	ok(who + ": done", main.coach.done and car.gear == "R", car.gear)


func lost() -> void:
	# the hand it needs
	await begin_at(S.D); await do_lever(0, 3); await at_step(S.GO); st.trigger = [0.0, 0.0]; st.tracked = [true, false]; await wait(4.0)
	ok("right one lost: a short loss changes nothing", words() == "Squeeze R2 to go", words())
	await wait(6.5); ok("right one lost: says which to wake", words() == "Press PS on the right controller", words())
	ok("said once, not on the wheel as well", not rig.presence._sign.visible)
	await wait(5.0); ok("and it stays", words() == "Press PS on the right controller", words())
	st.tracked = [true, true]; await wait(1.0); ok("back again: carries on", step() == S.GO and words() == "Squeeze R2 to go", words())
	st.trigger[1] = 0.3; ok("and finishes the step", await until(func(): return step() == S.BRAKE))
	st.trigger[1] = 0.0; await at_step(S.BRAKE); st.tracked = [false, true]; await wait(12.0); ok("left one lost on the move: says so, the car stays on the straight", words() == "Press PS on the left controller" and step() == S.BRAKE and main.world.locate(car.global_position).x < 119.0, words())
	key(KEY_S, true); ok("the keyboard can brake meanwhile", await until(func(): return step() == S.LEFT)); key(KEY_S, false)
	# the other hand will do
	await at_step(S.LEFT); await wait(9.0); ok("left one lost: the other hand is named", words() == "Push stalk down: left" and main.coach.labels == ["", "R1"], [words(), main.coach.labels])
	st.tracked = [true, true]; await wait(1.0)
	# lost while it holds the lever, half way
	await begin_at(S.D); st.trigger[0] = 0.7; await wait(0.2); await move(0, place(0)); st.grip[0] = 1.0; await wait(0.1); await move(0, place(0) + notch(1)); st.tracked = [false, true]; await wait(1.5)
	ok("lost with the lever in hand: let go, still, same step", rig.controls.held[0] == "" and step() == S.D and car.speed_mph < 0.1, car.gear)
	st.trigger[0] = 0.0; st.grip[0] = 0.0; await wait(0.2); ok("no foot on the brake: back in P", car.gear == "P")
	st.tracked = [true, true]; await wait(0.6); await do_lever(0, 3); ok("found again: D", step() == S.GO)
	# both, then found
	await begin(); st.tracked = [false, false]; await wait(9.0); ok("both lost: the keys", words() == "A and D steer", words()); st.tracked = [true, true]; await wait(1.0); ok("both back: the hands", words() == "Hold the wheel", words())


## Foot to the floor, for as long as you like.
func road() -> void:
	bumps = 0; kerbs = 0
	await begin_at(S.D); await do_lever(0, 3); st.trigger = [0.0, 1.0]; await at_step(S.BRAKE)
	var top := 0.0
	for k in 300: await wait(0.1); top = maxf(top, car.speed_mph)
	var here: Vector2 = main.world.locate(car.global_position)
	ok("full pedal for 30 s: slow, stops by itself on the straight", top < 12.5 and here.x < 119.0 and here.y + Feel.HALF_WIDTH < -0.1 and here.y - Feel.HALF_WIDTH > -TestPad.HALF and car.speed_mph < 0.5, [top, here])
	ok("still only asks for the brake", words() == "Squeeze L2 to stop" and step() == S.BRAKE)
	st.trigger = [0.5, 0.0]; ok("and the brake ends it", await until(func(): return step() == S.LEFT))
	main.coach._go_to(S.D); st.trigger = [0.0, 0.0]; await wait(0.2); await do_lever(0, 3); await wait(0.2)
	ok("D again at the end of the straight: put back with room ahead", main.world.locate(car.global_position).x < 20.0 and car.gear == "D" and step() == S.GO)
	st.trigger = [0.0, 0.3]; ok("and can go", await until(func(): return step() == S.BRAKE))


func skips() -> void:
	for n in 7:
		await begin_at(n); main.coach.skip(); await wait(1.0)
		if not (main.panel.visible and main.panel.cards[0].id == "learn" and rig.controls.hint == ""): ok("skip at step %d" % n, false)
	ok("skip works at every step", true)
	if cockpit.screen:
		await begin(); cockpit.on_screen(Vector3.ZERO)
		var spot := func(off: float) -> Vector3: return car.body.global_transform.affine_inverse() * (cockpit.glass.global_transform * (cockpit._face * Vector3(5.5 / 7.0, 1.0 - 41.0 / 432.0, off)))
		await tip_to(0, spot.call(0.05)); await wait(0.15); ok("skip: a finger near it lights it", cockpit.screen.near == "demist_rear" and not main.coach.done, cockpit.screen.near)
		await tip_to(0, spot.call(-0.02), 0.15); await wait(0.2); ok("skip: touching it on the dash", main.coach.done)
		await wait(1.0)
	await begin(); await tap(KEY_TAB); ok("skip: Tab", main.coach.done); await wait(1.0)
	await begin(); main._act("menu"); await wait(0.2); ok("skip: a card in the pause menu", main.panel.cards.any(func(c): return c.id == "skip")); main._chosen("skip"); await wait(1.0)
	ok("skip: from there", main.coach.done and main.panel.visible and main.panel.cards[0].id == "learn")
	main._chosen("menu"); await wait(0.2); ok("and to the menu", main.state == 0)


func tip_to(i: int, p: Vector3, secs := 0.3) -> void:
	var off: Vector3 = car.body.global_transform.affine_inverse() * rig.fingertip(i) - rig.gloves[i].position
	await move(i, p - off, secs)


func pause_and_repeat() -> void:
	await begin_at(S.LEFT); main._act("menu"); await wait(12.0); ok("paused: nothing glows or points", rig.controls.hint == "" and not main.coach._arrow.visible)
	main._act("menu"); await wait(0.3); ok("carries on at the same step, and pausing was not being stuck", step() == S.LEFT and words() == "Push stalk down: left" and main.coach.labels == ["", ""], words())
	await begin_at(S.D); await do_lever(0, 3); await at_step(S.GO); st.trigger[0] = 0.0; main._act("menu"); await wait(0.3); main._act("menu"); await wait(0.3)
	ok("paused in D: it is in P now, so D again", car.gear == "P" and step() == S.D and car.speed_mph < 0.1, [car.gear, step()])
	for k in 3:
		await begin(); await do_wheel(); await at_step(S.D); main._menu(); await wait(0.2)
	ok("from the menu, again and again", main.state == 0 and rig.controls.hint == "")
	await begin(); ok("and it starts clean", step() == S.WHEEL and car.gear == "P" and car.indicator == 0 and words() == "Hold the wheel")
	main.start_level("learn"); await wait(0.5); ok("other levels keep their usual hand labels", rig.hints.only.is_empty() and main.coach is LearnCoach)


# --- Flat screen ------------------------------------------------------------------------------

func flat() -> void:
	FirstMinute.offer(main.panel, false); await tap(KEY_ENTER); await wait(0.5)
	while main._starting or main.state != 1: await wait(0.02)
	ok("flat: Enter starts it", main.coach is FirstMinute and car.gear == "P")
	await wait(0.3); ok("flat: keys named, the wheel glows", words() == "A and D steer" and await blinks("wheel"), words())
	await keys_through("flat keys")
	await wait(1.0); ok("flat: then the headset check card", main.panel.visible and main.panel.cards[0].id == "learn")
	# No pad can be plugged in from code, so its buttons are real events and its axes are set by hand.
	await begin(); await pad(JOY_BUTTON_DPAD_UP); ok("pad: named once used", words() == "Left stick steers", words())
	for k in 60: car.input._pad_steer = 0.5; await wait(0.011)
	ok("pad: steered", step() == S.D); await at_step(S.D); ok("pad: brake", words() == "Hold LT to brake", words())
	car.set_robot({"brake": 0.6}); await wait(0.2); ok("pad: lever", words() == "Press B until D", words())
	await pad(JOY_BUTTON_B); await pad(JOY_BUTTON_B); await wait(0.4); ok("pad: D", step() == S.GO, car.gear)
	car.set_robot(null); await at_step(S.GO); await wait(0.2); ok("pad: go", words() == "Hold RT to go", words())
	car.set_robot({"throttle": 0.4}); await until(func(): return step() == S.BRAKE); await at_step(S.BRAKE); ok("pad: stop", words() == "Hold LT to stop", words())
	car.set_robot({"brake": 0.5}); await until(func(): return step() == S.LEFT); car.set_robot(null)
	await at_step(S.LEFT); ok("pad: left", words() == "LB to indicate left", words()); await pad(JOY_BUTTON_LEFT_SHOULDER); await at_step(S.RIGHT); ok("pad: right", words() == "RB to indicate right", words()); await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await at_step(S.R); car.set_robot({"brake": 0.6}); await wait(0.2); ok("pad: reverse", words() == "Press B for reverse", words()); await pad(JOY_BUTTON_B); await wait(0.4); ok("pad: done", main.coach.done); car.set_robot(null)
	await wait(1.0); await begin(); await tap(KEY_TAB); ok("flat: Tab skips", main.coach.done)


# --- Pictures -----------------------------------------------------------------------------------

func snap(id: String) -> void:
	for k in 90:                     # when the glow is on
		await wait(0.011)
		if not main.coach is FirstMinute or (main.coach._blink > 0.15 and main.coach._blink < 0.35): break
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [arg.pics, id])

func pictures() -> void:
	var pre := "flat-" if arg.has("flat") else ""
	if rig.origin:
		rig.camera.fov = 78.0
		rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(AHEAD - VRRig.EYE), VRRig.EYE)
	rest(); at = [Vector3(0.16, 0.90, -0.15), Vector3(0.56, 0.90, -0.15)]
	FirstMinute.offer(main.panel, rig.origin != null); await wait(0.3); await snap(pre + "0-offer")
	main._menu(); await wait(0.3); await snap(pre + "0-menu")
	await begin()
	if arg.has("flat"):
		await wait(0.5); await snap("flat-1-wheel"); key(KEY_D, true); await wait(0.8); key(KEY_D, false); await at_step(S.D); await snap("flat-2a-brake"); key(KEY_S, true); await wait(0.4); await snap("flat-2b-lever")
		key(KEY_S, false); await begin_at(S.LEFT); await wait(0.3); await snap("flat-5-left"); return
	var rests := [Vector3(0.18, 0.92, -0.20), Vector3(0.56, 0.92, -0.20)]
	at = [rests[0], rests[1]]; await wait(0.5); await snap("1-wheel"); await wait(8.5); await snap("1-wheel-help")
	await do_wheel(); await at_step(S.D); at[0] = rests[0]; await wait(0.3); await snap("2a-brake")
	st.trigger[0] = 0.7; await wait(0.3); await snap("2b-lever"); look(cockpit.knob() + Vector3(0.12, 0.12, -0.05)); await wait(0.2); await snap("2b-lever-look"); await wait(8.5); await snap("2b-lever-help")
	await move(0, place(0)); st.grip[0] = 1.0; await wait(0.2); await snap("2c-lever-held"); look(AHEAD); await move(0, place(0) + notch(3), 0.5); await wait(0.15); await snap("2d-good"); await wait(0.3); st.grip[0] = 0.0; await wait(0.1)
	at[0] = rests[0]; await at_step(S.GO); await snap("3a-off-brake"); st.trigger[0] = 0.0; await wait(0.3); await snap("3b-go"); await wait(8.5); await snap("3b-go-help")
	st.trigger[1] = 0.3; await at_step(S.BRAKE); st.trigger[1] = 0.0; await wait(0.2); await snap("4-brake")
	st.trigger[0] = 0.5; await until(func(): return step() == S.LEFT); await wait(0.3); await snap("4b-parked"); st.trigger[0] = 0.0
	await at_step(S.LEFT); await wait(0.2); await snap("5a-left"); await wait(8.5); await snap("5a-left-help"); await do_stalk(1); at[0] = rests[0]; await wait(0.2); await snap("5a-left-wrong")
	await do_stalk(-1); at[0] = rests[0]; await at_step(S.RIGHT); await wait(0.2); await snap("5b-right"); await wait(8.5); await snap("5b-right-help")
	await do_stalk(1); at[0] = rests[0]; await at_step(S.R); st.trigger[0] = 0.7; await wait(0.3); await snap("6-reverse")
	st.trigger[0] = 0.0; await wait(0.2); rig._pressed("by_button", 1); await wait(0.3); await snap("6-brake-first")
	st.tracked = [false, true]; await wait(6.5); await snap("6-controller-lost"); st.tracked = [true, true]; await wait(0.6)
	main._act("menu"); await wait(0.3); await snap("7-pause"); main._act("menu"); await wait(0.2)
	await do_lever(0, 1); await wait(1.2); await snap("7-end")
