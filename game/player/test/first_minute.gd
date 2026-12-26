extends SceneTree
## The controls lesson, with made-up hands and head: the whole of it, and every way it could go wrong.
## Also the spare brake and the warnings when one controller is off, in any level.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/first_minute.gd -- --simvr --mute --nosave
##   the same with --hands=squeeze: L1 and R1 hold, as they did first
##   the same with --flat instead of --simvr: keys and pad
##   --pics=<folder>: only the pictures of each step (not headless)
var main; var rig; var car; var cockpit; var bad := 0; var n_ok := 0
var st := {}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # hands in the car's space
var arg := {}
var longest := 0; var longest_said := ""; var bumps := 0; var kerbs := 0; var chimes := 0
const OUT := [Vector3(0.05, 0.78, -0.05), Vector3(0.70, 0.78, -0.05)]     # near nothing
const AHEAD := Vector3(0.24, 1.04, -0.7)
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
enum { WL, WR, D, GO, BRAKE, LEFT, RIGHT, SQ, CR, R, FRONT, REAR, ML, MR, OL, OR }
const TURN := {REAR: Vector2(-22, 6), ML: Vector2(-45, -6), MR: Vector2(33, -9), OL: Vector2(-86, -3), OR: Vector2(83, -3)}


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
		if not main.coach is FirstMinute or main.panel.visible: continue
		var said: String = main.caption.text
		for i in 2: if rig.hints: said += " " + rig.hints.text(i).replace("\n", " ")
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
func glove(i: int) -> String: return rig.hints.text(i).replace("\n", " ")
func at_step(n: int) -> bool: return await until(func(): return main.coach is FirstMinute and step() == n and main.coach._gap <= 0.0 and main.coach.words != "")
func passed(n: int, secs := 3.0) -> bool: return await until(func(): return step() != n or main.coach.done, secs)

func look(p: Vector3) -> void: rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(p - VRRig.EYE), VRRig.EYE)
func face(yaw: float, pitch := 0.0) -> void:
	rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), -deg_to_rad(yaw), 0)), VRRig.EYE)
func turn_head(from: Vector2, to: Vector2, secs := 0.25) -> void:
	var n := maxi(1, roundi(secs * 90.0))
	for k in n:
		var a := from.lerp(to, (k + 1.0) / n); face(a.x, a.y); await wait(0.01)

func rest() -> void:
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [OUT[0], OUT[1]]
	if rig.origin: face(0)

func settled() -> void:
	while main._starting or main.state != 1: await wait(0.02)

## Start it afresh, as from the menu.
func begin() -> void:
	rest(); main._menu(); await wait(0.2)
	main._chosen("first"); await settled(); await wait(0.6)

## Start at a later step, the car as that step leaves it.
func begin_at(n: int) -> void:
	await begin()
	if n == BRAKE:
		main.coach._go_to(GO); car.reverse = false; car.hold = false; car.set_gear("D")
	main.coach._go_to(n); await wait(0.1)

## A controller that has been off since the start, as in the learner's first drive.
func never_on(i: int) -> void:
	st.tracked[i] = false
	rig.presence._gone[i] = 60.0; rig.presence.ever[i] = false
	await wait(0.2)
	rig.drive.thumb.braked = false          # nobody has braked with it yet
	rig.spare._silent[i] = 1e6; rig.spare._life[i] = 1e6
	await wait(0.1)


# --- What the learner does --------------------------------------------------------------------

func do_wheel(i: int) -> void:
	await move(i, rim(-60 if i == 0 else 60)); await wait(0.1); st.grip[i] = 1.0; await passed(WL + i, 2.0)
func do_lever(from: int, to: int) -> void:
	st.trigger[0] = 0.7; st.grip[0] = 0.0; await wait(0.2)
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
	if rig.origin:
		rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	rest()
	var count := func(what: String):
		print(what, " in ", main.coach.get_script().get_global_name(), ", right stick ", st.stick[1])
		if not main.coach is FirstMinute: return 0          # there the test steers about on purpose
		return 1
	car.bumped.connect(func(_o, _v): bumps += count.call("BUMP"))
	car.kerb.connect(func(_k): kerbs += count.call("KERB"))
	if arg.has("pics"): await pictures()
	elif arg.has("flat"): await flat()
	else:
		await hands()
		await one_controller()
	ok("never more than six words, labels too", longest <= 6 and longest > 0, "%d: %s" % [longest, longest_said])
	ok("in the lesson nothing was ever hit, no kerb", bumps == 0 and kerbs == 0, [bumps, kerbs])
	ok("nothing marked, nothing saved", main.report.is_empty() and not FileAccess.file_exists(main.RESUME_FILE) and not FileAccess.file_exists(main.REPORT_FILE) and not FileAccess.file_exists(Look.FILE))
	print("BAD ", bad, " of ", bad + n_ok); quit(mini(bad, 100))


func hands() -> void:
	offered()
	pages()
	await whole()
	if not by_rest(): await no_grip()
	await thumb()
	await wrong_order()
	await no_brake()
	await help()
	await looks()
	await no_controllers()
	await lost()
	await road()
	await skips()
	await pause_and_repeat()


func by_rest() -> bool: return rig.controls != null and rig.controls.rest
func wheel_words(i: int) -> String: return ["Left", "Right"][i] + (" hand on the wheel" if by_rest() else " hand: hold wheel")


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


## The words on the page against the marking rules themselves.
func pages() -> void:
	main._chosen("how"); ok("menu: How it works", main.panel.cards.map(func(c): return c.id) == ["first", "counts", "menu"])
	main._chosen("counts"); ok("menu: What counts", main.panel.visible and main.panel.cards[0].id == "learn")
	var rules := {}
	for h in JSON.parse_string(FileAccess.get_file_as_string("res://coach/marking.json")).headings: rules[h.id] = h
	var sees := {"Head turns": ["mirrors_signal", "junction_obs"], "Signals": ["signals_necessary", "signals_timed"], "Your speed": ["speed"], "Stops and give way": ["signs", "judge_crossing"], "Gaps to cars": ["clearance", "following"], "Traffic lights": ["lights"]}
	var cant := {"Handbrake": ["control_parking_brake"], "Clutch and gears": ["control_clutch", "control_gears"], "Your eyesight": ["eyesight"], "Police directing traffic": ["controllers"]}
	for w in WhatCounts.SEES: ok("the game sees: " + w, sees.has(w) and sees[w].all(func(i): return rules[i].detect in ["yes", "partly"]))
	for w in WhatCounts.CANT:
		if w == "Eyes-only glances": ok("cannot see: " + w, "eyes" in str(rules.reverse_park_obs.why).to_lower())
		else: ok("cannot see: " + w, cant.has(w) and cant[w].all(func(i): return rules[i].detect == "no"))
	ok("no row over four words", (WhatCounts.SEES + WhatCounts.CANT).all(func(w): return w.split(" ").size() <= 4))
	main._menu()


func whole() -> void:
	await begin()
	ok("starts in P, still, on the straight", car.gear == "P" and car.speed_mph < 0.1 and step() == WL)
	ok("left hand first, by name", words() == wheel_words(0) and glove(0) == ("LEFT" if by_rest() else "LEFT L1") and glove(1) == "", [words(), glove(0)])
	ok("the wheel glows", rig.controls.hint == "wheel" and await blinks("wheel"))
	ok("dash: its own face", cockpit.screen == null or cockpit.screen.face == "first")
	await wait(4.5); ok("the words stay until it is done", words() == wheel_words(0))
	await move(1, rim(60)); st.grip[1] = 1.0; await wait(1.0); ok("the right hand is not the left", step() == WL)
	st.grip[1] = 0.0; await move(1, OUT[1]); await do_wheel(0); ok("left done, says so", step() == WR and words() == "Good", words())
	await at_step(WR); ok("then the right hand", words() == wheel_words(1) and glove(1) == ("RIGHT" if by_rest() else "RIGHT R1") and glove(0) == "", [words(), glove(1)])
	await do_wheel(1); await at_step(D)
	ok("brake is asked for before the lever", words() == "Hold right stick back" and glove(1) == "RIGHT Stick" and rig.controls.hint == "", [words(), glove(0)])
	st.trigger[0] = 0.7; await wait(0.2)
	ok("then the lever: keep the brake, take it with L1", words() == "Lever back to D" and glove(0) == "LEFT L1" and await blinks("selector"), [words(), glove(0)])
	await do_lever(0, 3); ok("D done, with the brake on", step() == GO and car.gear == "D" and car.speed_mph < 0.1)
	await at_step(GO); ok("says to let go of the brake", words() == "Let go of L2", words())
	st.trigger[0] = 0.0; await wait(0.2); ok("then go, right hand", words() == "Push right stick forward" and glove(1) == "RIGHT Stick", words())
	await wait(2.0); ok("creeping alone is not enough", step() == GO, car.speed_mph)
	st.trigger[1] = 0.3; await passed(GO); ok("go done", step() == BRAKE and car.speed_mph > 3.0, car.speed_mph)
	await at_step(BRAKE); ok("brake, right thumb", words() == "Pull right stick back" and glove(1) == "RIGHT Stick", words())
	st.trigger = [0.4, 0.0]; await passed(BRAKE, 6.0)
	ok("stopped, parked in P", step() == LEFT and car.speed_mph < 0.3 and car.gear == "P" and words() == "Good. Parked in P.", words())
	st.trigger[0] = 0.0; await at_step(LEFT); var p: Vector3 = car.global_position
	ok("stalk down for left", words() == "Stalk down for left" and glove(0) == "LEFT L1" and await blinks("stalk"), words())
	await do_stalk(-1); await at_step(RIGHT); ok("then up for right, the left one is off", words() == "Stalk up for right" and car.indicator == 0, words())
	await do_stalk(1); await at_step(SQ); ok("Square, left hand", words() == "Square button: left" and glove(0) == "LEFT Square" and car.indicator == 0, [words(), glove(0)])
	rig._pressed("ax_button", 0); await wait(0.4); ok("Square signals left", step() == CR and car.indicator == -1)
	await at_step(CR); ok("Cross, right hand", words() == "Cross button: right" and glove(1) == "RIGHT Cross", [words(), glove(1)])
	rig._pressed("ax_button", 1); await wait(0.4); ok("Cross signals right", step() == R and car.indicator == 1)
	await at_step(R); ok("brake first again", words() == "Hold right stick back", words())
	st.trigger[0] = 0.7; await wait(0.2); ok("then the lever to R", words() == "Lever back to R" and await blinks("selector"), words())
	ok("the car never moved while stopped", car.global_position.distance_to(p) < 0.01 and car.gear == "P")
	await do_lever(0, 1); st.trigger[0] = 0.0; ok("R done, parked again", step() == FRONT and car.gear == "P" and words() == "Good. Parked in P.", [step(), car.gear, words()])
	await at_step(FRONT); ok("says plainly it is the head", words() == "Turn your head, not just eyes", words())
	await at_step(REAR)
	var g: float = st.grip[1]; st.grip[1] = 0.0; await move(1, rim(60)); await wait(0.1); ok("a hand at the wheel does not light it when something else is asked", (by_rest() or rig.controls.near[1] == "wheel") and not cockpit.is_glowing("wheel"), rig.controls.near); await move(1, OUT[1]); st.grip[1] = g
	for n in TURN:
		await at_step(n)
		ok("look %d: asked for, in a frame" % n, words() == FirstMinute.LOOK_WORDS.hands[n] and await until(func(): return main.coach._frame.visible, 1.0), words())
		await turn_head(Vector2.ZERO, TURN[n]); await wait(0.2)
		ok("look %d: counts at once, tick" % n, main.coach._saw >= 0.0 and main.coach._tick.visible, words())
		await wait(0.7); await turn_head(TURN[n], Vector2.ZERO); await passed(n)
	ok("that is the end", main.coach.done and main.state == 3)
	ok("the angles are kept for the marking", main.look.complete() and main.look.angles.left.distance_to(TURN[ML]) < 3.0 and main.look.angles.rear.distance_to(TURN[REAR]) < 3.0, main.look.angles)
	await wait(1.2)
	ok("leads to the headset check", main.panel.visible and main.panel.index == 0 and main.panel.cards.map(func(c): return c.id) == ["learn", "counts", "retry", "menu"])
	ok("nothing left lit or labelled", rig.controls.hint == "" and not main.coach._arrow.visible and not main.coach._frame.visible and (cockpit.screen == null or cockpit.screen.face == "status" and not cockpit.screen.strip))
	main._chosen("retry"); await wait(0.6); ok("Again starts it again, in P", step() == WL and car.gear == "P" and not main.coach.done and words() == wheel_words(0))
	main.coach.skip(); await wait(1.0)
	main._chosen("learn"); await wait(0.6); ok("the headset check follows", main.coach is LearnCoach and car.gear == "D" and car.enabled)
	main.coach.done = false; main.coach._drive_done(); ok("and does not ask for the looks twice", main.coach.done)
	await wait(1.0)
	main.look.measured.clear(); main.look.angles = Look.TYPICAL.duplicate()
	main._chosen("retry"); await wait(0.3); main.coach._drive_done(); ok("only if they were not measured", not main.coach.done and main.coach.stage == LearnCoach.LOOK_STAGE)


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
	ok("no grip: waits a moment", step() == WL)
	ok("no grip: the wheel is then held by itself", await passed(WL, 4.0) and await passed(WR) and rig.controls.auto)
	await at_step(D); st.trigger[0] = 0.7; await wait(0.1); ok("no grip: the label leaves out the dead button", glove(0) == "LEFT", glove(0))
	await move(0, place(0)); await wait(0.6); ok("no grip: a hand on the lever holds it", rig.controls.held[0] == "selector")
	await move(0, place(0) + notch(3), 0.5); await passed(D); await move(0, OUT[0]); ok("no grip: D", step() == GO and car.gear == "D", car.gear)
	st.trigger = [0.0, 0.3]; await passed(GO); st.trigger = [0.5, 0.0]; await passed(BRAKE, 6.0); st.trigger[0] = 0.0
	for d in [-1, 1]:
		await at_step(LEFT if d < 0 else RIGHT); ok("no grip: LEFT only", glove(0) == "LEFT", glove(0))
		var home := stalk(); await move(0, home); await wait(0.6); await move(0, home + cockpit.stalk_up() * 0.03 * d); await wait(0.5); await move(0, OUT[0])
	ok("no grip: both ways", step() == SQ, step())
	await begin_at(R); st.trigger[0] = 0.7; await move(0, place(0)); await wait(0.6); await move(0, place(0) + notch(1)); await wait(0.5); ok("no grip: R", step() == FRONT, step())
	await begin(); st.grip = [1.0, 1.0]; await wait(0.2); st.grip = [0.0, 0.0]; await wait(0.2); ok("grip works again", not rig.controls.auto)


func thumb() -> void:
	await begin(); st.stick[0] = Vector2(0.7, 0.0); ok("thumbstick: counts as steering", await passed(WL) and await until(func(): return step() == D))
	rig.stick_only = true; await begin(); ok("thumbstick option: the right words", words() == "Steer with left stick" and glove(0) == "", words())
	st.stick[0] = Vector2(-0.7, 0.0); ok("thumbstick option: done, once", await until(func(): return step() == D, 2.0)); rig.stick_only = false


func wrong_order() -> void:
	await begin(); var p: Vector3 = car.global_position
	st.trigger[1] = 1.0; await wait(3.5); ok("R2 too early: the car stays, in P, same step", car.gear == "P" and car.global_position.distance_to(p) < 0.01 and step() == WL and words() == wheel_words(0), words())
	st.trigger[1] = 0.0; await do_stalk(-1); ok("stalk too early: nothing breaks", step() == WL and car.indicator == -1)
	await do_lever(0, 3); ok("lever too early: still, same step", step() == WL and car.global_position.distance_to(p) < 0.01, car.gear)
	st.trigger[0] = 0.0; await wait(0.2); ok("foot off: back in P by itself", car.gear == "P")
	face(-60); await wait(0.5); ok("looking too early: nothing breaks", step() == WL); face(0)
	await do_wheel(0); await at_step(WR); await do_wheel(1); await at_step(D); ok("carries on as normal", words() == "Hold right stick back", words())
	await do_lever(0, 2); ok("only as far as N: still asks", step() == D and car.gear == "N" and words() == "Lever back to D", [car.gear, words()])
	await do_lever(2, 3); ok("then D", step() == GO)
	await at_step(GO); await do_lever(3, 1); await wait(0.1); ok("R when asked to go: D is asked for again", step() == D and car.speed_mph < 0.1, [step(), car.gear])
	await begin_at(LEFT); await do_stalk(1); ok("up when asked for down: told", step() == LEFT and words() == "Wrong way. Push down", words())
	await do_stalk(-1); ok("then down is right", step() == RIGHT)
	await at_step(RIGHT); await do_stalk(-1); ok("down when asked for up", step() == RIGHT and words() == "Wrong way. Push up", words())
	rig._pressed("ax_button", 1); await wait(0.5); ok("the Cross button counts too", step() == SQ, step())
	await at_step(SQ); rig._pressed("ax_button", 1); await wait(0.5); ok("Cross when asked for Square: still asks", step() == SQ and words() == "Square button: left")
	await begin_at(R); await do_lever(0, 3); ok("past R to D: still asks for R, the other way", step() == R and words() == "Lever forward to R", [car.gear, words()])
	await do_lever(3, 1); ok("back to R: done", step() == FRONT)
	await begin_at(D); await do_lever(0, 3); st.trigger = [0.0, 0.3]; await at_step(BRAKE); st.trigger[1] = 0.0
	car.set_gear("N"); await wait(0.3); ok("N on the move: still the brake", step() == BRAKE and words() == "Pull right stick back")
	st.trigger[0] = 0.5; ok("and it stops", await passed(BRAKE, 6.0))


## The lever without the brake: never praised, always put back.
func no_brake() -> void:
	for n in [D, R]:
		await begin_at(n)
		await move(0, place(0)); await wait(0.1); st.grip[0] = 1.0; await wait(0.1); await move(0, place(0) + notch(3 if n == D else 1), 0.5); await wait(0.6)
		ok("no brake: the lever goes back to P", step() == n and car.gear == "P", car.gear)
		ok("no brake: says why", words() == "Brake: right stick back", words())
		st.grip[0] = 0.0; await wait(0.2); await move(0, OUT[0]); await do_lever(0, 3 if n == D else 1); ok("no brake: with it, it works", step() == n + 1, step())
	await begin_at(R); rig._pressed("by_button", 1); await wait(0.5); ok("Circle without the brake: not yet", step() == R and car.gear == "P")
	st.trigger[0] = 0.7; await wait(0.2); rig._pressed("by_button", 1); await wait(0.5); ok("Circle with it: R", step() == FRONT)
	await begin_at(D); st.trigger[0] = 0.7; await wait(0.2); rig._pressed("by_button", 1); await wait(0.5); ok("Circle once: R is not D", step() == D and car.gear == "R"); rig._pressed("by_button", 1); await wait(0.5); ok("Circle until D", step() == GO, car.gear)


func at_item(n: int) -> bool:
	var p: Vector3 = main.coach._arrow.position
	return main.coach._arrow.visible and p.distance_to(cockpit.knob() if n in [D, R] else cockpit.stalk_point(1.25)) < 0.1


## Stuck: an arrow after 8 s, another way after 16 s. It never gives up and never moves on by itself.
func help() -> void:
	var want := {WL: [wheel_words(0), "Or steer with left stick"], WR: [wheel_words(1), "Or steer with left stick"], BRAKE: ["Pull right stick back", "Pull right stick back"], LEFT: ["Stalk down for left", "Or press Square"], RIGHT: ["Stalk up for right", "Or press Cross"], SQ: ["Square button: left", "Square button: left"], CR: ["Cross button: right", "Cross button: right"], D: ["Lever back to D", "Or press Circle until D"], R: ["Lever back to R", "Or press Circle"]}
	for n in want:
		await begin_at(n)
		if n in [D, R]:
			st.trigger[0] = 0.7; look(AHEAD); await wait(0.2); ok("help %d: looking ahead, an arrow to the lever at once" % n, main.coach._arrow.visible and not at_item(n))
			look(cockpit.knob()); await wait(0.1); ok("help %d: gone once you look at it" % n, not main.coach._arrow.visible)
		await wait(6.0); ok("help %d: not yet" % n, not at_item(n))
		await wait(3.0); ok("help %d: an arrow for the lever and stalk" % n, words() == want[n][0] and at_item(n) == (n in [D, LEFT, RIGHT, R]), words())
		await wait(9.0); ok("help %d: another way" % n, words() == want[n][1], words())
		await wait(20.0); ok("help %d: still waiting" % n, step() == n and not main.coach.done, step())
	await begin_at(D); st.trigger[0] = 0.7; await wait(9.0); await move(0, place(0)); st.grip[0] = 1.0; await wait(0.2); ok("the arrow goes once the lever is taken", not main.coach._arrow.visible)


## Quick looks, odd necks, the wrong mirror, eyes only.
func looks() -> void:
	await begin_at(ML); await wait(20.0); ok("eyes only: never counts, says why now and then", step() == ML and main.coach._saw < 0.0)
	ok("says it is the head", await until(func(): return words() == "Turn your head, not just eyes", 14.0)); ok("and asks again", await until(func(): return words() == "Look at left mirror", 14.0))
	await turn_head(Vector2.ZERO, TURN[MR]); await wait(1.0); ok("the wrong mirror does not count", step() == ML and main.coach._saw < 0.0)
	await turn_head(TURN[MR], TURN[ML], 0.3); await wait(0.17); ok("a quick look counts at once", main.coach._saw >= 0.0); face(0); ok("and is enough", await passed(ML))
	await at_step(MR); ok("next one", words() == "Look at right mirror"); face(0)
	await begin_at(OL); await wait(0.2); ok("shoulder: out of sight, so an arrow points left", main.coach._arrow.visible and main.coach._arrow.basis.y.x < -0.8, main.coach._arrow.basis.y)
	await begin_at(OR); await wait(0.2); ok("shoulder: and right", main.coach._arrow.visible and main.coach._arrow.basis.y.x > 0.8)
	# sitting askew
	await begin_at(FRONT); face(40); await wait(4.0 + 9.0); ok("not facing ahead: which button puts it right", words() == "Look ahead, press Triangle" and glove(0) == "LEFT Triangle", [words(), glove(0)])
	rig._pressed("by_button", 0); await wait(1.0); ok("Triangle: faces ahead again", step() == REAR, step())
	await begin_at(FRONT); face(40); ok("never stuck there", await passed(FRONT, 30.0)); main.look.measured.clear()
	main.coach._go_to(OR); await at_step(OR); await turn_head(Vector2(40, 0), TURN[OR]); await passed(OR); ok("but then no angle is kept", main.coach.done and main.look.measured.is_empty())


func no_controllers() -> void:
	await begin(); st.tracked = [false, false]; await wait(6.0)
	ok("no controllers: names the keys", words() == "A and D steer" and main.coach.device() == "keys", words())
	await keys_through("no controllers")
	await at_step(FRONT); ok("no controllers: the head still works", words() == "Turn your head, not just eyes", words())
	await at_step(REAR); ok("no controllers: looks by head", words() == "Look at middle mirror", words()); face(TURN[REAR].x, TURN[REAR].y); ok("and count", await passed(REAR)); face(0)


func keys_through(who: String) -> void:
	key(KEY_D, true); await wait(0.8); key(KEY_D, false); await at_step(D); ok(who + ": steered once, brake first", words() == "Hold S to brake", words())
	await tap(KEY_R); await wait(0.2); ok(who + ": R without the brake goes back", car.gear == "P" and words() == "Brake first: hold S", words())
	key(KEY_S, true); await wait(0.3); ok(who + ": then the key", words() == "Press R until D", words())
	await tap(KEY_R); await wait(0.1); await tap(KEY_R); await wait(0.4); ok(who + ": D", step() == GO and car.gear == "D", car.gear)
	await at_step(GO); ok(who + ": off the brake", words() == "Let go of S", words()); key(KEY_S, false); await wait(0.4)
	ok(who + ": go", words() == "Hold W to go", words()); key(KEY_W, true); ok(who + ": went", await passed(GO, 6.0)); key(KEY_W, false)
	await at_step(BRAKE); ok(who + ": stop", words() == "Hold S to stop", words()); key(KEY_S, true); ok(who + ": stopped", await passed(BRAKE, 6.0)); key(KEY_S, false)
	await at_step(LEFT); ok(who + ": left", words() == "Q to indicate left", words()); await tap(KEY_E); await wait(0.1); ok(who + ": wrong side", words() == "Wrong side. Press Q", words()); await tap(KEY_Q); await wait(0.4)
	await at_step(RIGHT); ok(who + ": right", words() == "E to indicate right", words()); await tap(KEY_E); await wait(0.4)
	await at_step(R); ok(who + ": no step for buttons it has not got", step() == R); key(KEY_S, true); await wait(0.4); ok(who + ": reverse", words() == "Press R for reverse", words()); await tap(KEY_R); await wait(0.4); key(KEY_S, false)
	ok(who + ": R done", step() > R, car.gear)


func lost() -> void:
	# the right one, when it is needed
	await begin_at(D); await do_lever(0, 3); await at_step(GO); st.trigger = [0.0, 0.0]; st.tracked = [true, false]; await wait(4.0)
	ok("right one lost: a short loss changes nothing", words() == "Push right stick forward", words())
	await wait(3.0); ok("right one off: says so", words() == "Right controller off. Press PS", words()); ok("not on the wheel as well", not rig.presence._sign.visible)
	st.tracked = [true, true]; await wait(1.0); ok("back again: carries on", step() == GO and words() == "Push right stick forward", words())
	# the left one, on the move: the spare brake
	st.trigger[1] = 0.3; await passed(GO); st.trigger[1] = 0.0; await at_step(BRAKE); st.tracked = [false, true]; await wait(8.0)
	ok("left one off on the move: how to stop without it", words() == "Pull right stick back" and step() == BRAKE, words())
	st.stick[1] = Vector2(0.1, -0.9); ok("and it stops", await passed(BRAKE, 6.0)); st.stick[1] = Vector2.ZERO
	await at_step(LEFT); ok("then the other hand is named", glove(1) == "RIGHT R1" and words() == "Stalk down for left", [words(), glove(1)])
	await begin_at(SQ); st.tracked = [false, true]; await wait(8.0); ok("Square with the left one off: says so", words() == "Left controller off. Press PS", words())
	# lost with the lever in hand
	await begin_at(D); st.trigger[0] = 0.7; await wait(0.2); await move(0, place(0)); st.grip[0] = 1.0; await wait(0.1); await move(0, place(0) + notch(1)); st.tracked = [false, true]; await wait(1.5)
	ok("lost with the lever in hand: let go, still, same step", rig.controls.held[0] == "" and step() == D and car.speed_mph < 0.1, car.gear)
	st.trigger[0] = 0.0; st.grip[0] = 0.0; await wait(0.2); ok("no foot on the brake: back in P", car.gear == "P")
	st.tracked = [true, true]; await wait(0.6); await do_lever(0, 3); ok("found again: D", step() == GO)
	await begin(); st.tracked = [false, false]; await wait(9.0); ok("both lost: the keys", words() == "A and D steer", words()); st.tracked = [true, true]; await wait(1.0); ok("both back: the hands", words() == wheel_words(0), words())
	# the left one off from the very start, as in the learner's first drive
	await begin(); await never_on(0); ok("left never on: says so first", words() == "Left controller off. Press PS", words())
	await move(1, rim(60)); st.grip[1] = 1.0; await wait(3.0); ok("left never on: time to read it", step() == WL); ok("left never on: the right hand will do", await until(func(): return step() == D, 9.0))
	await at_step(D); ok("left never on: the brake it can have", words() == "Hold right stick back", words())
	st.trigger[1] = 1.0; await wait(2.0); ok("left never on: go does nothing", car.speed_mph < 0.1 and car.gear == "P"); st.trigger[1] = 0.0
	await wait(16.0); ok("left never on: the other brake", words() == "Hold right stick back", words())
	st.stick[1] = Vector2(0, -0.8); await wait(0.4); ok("with it, the lever", words() in ["Lever back to D", "Or press Circle until D"], words())
	rig._pressed("by_button", 1); await wait(0.1); rig._pressed("by_button", 1); await wait(0.5); ok("D with one hand", step() == GO, car.gear)
	await at_step(GO); ok("and the right words to let go", words() == "Let the stick go", words()); st.stick[1] = Vector2.ZERO; await wait(0.3); st.trigger[1] = 0.3; await passed(GO); st.trigger[1] = 0.0; await at_step(BRAKE)
	st.stick[1] = Vector2(0, -0.9); ok("stops with one hand", await passed(BRAKE, 6.0)); st.stick[1] = Vector2.ZERO


## Foot to the floor, for as long as you like.
func road() -> void:
	await begin_at(D); await do_lever(0, 3); st.trigger = [0.0, 1.0]; await at_step(BRAKE)
	var top := 0.0
	for k in 300: await wait(0.1); top = maxf(top, car.speed_mph)
	var here: Vector2 = main.world.locate(car.global_position)
	ok("full pedal for 30 s: slow, stops by itself on the straight", top < 12.5 and here.x < 119.0 and here.y + Feel.HALF_WIDTH < -0.1 and here.y - Feel.HALF_WIDTH > -TestPad.HALF and car.speed_mph < 0.5, [top, here])
	st.trigger = [0.5, 0.0]; ok("and the brake ends it", await passed(BRAKE, 6.0))
	main.coach._go_to(D); st.trigger = [0.0, 0.0]; await wait(0.2); await do_lever(0, 3); await wait(0.2)
	ok("D again at the end of the straight: put back with room ahead", main.world.locate(car.global_position).x < 20.0 and car.gear == "D" and step() == GO)
	st.trigger = [0.0, 0.3]; ok("and can go", await passed(GO, 6.0))


func skips() -> void:
	var fine := true
	for n in 16:
		await begin_at(n); main.coach.skip(); await wait(1.0)
		fine = fine and main.panel.visible and main.panel.cards[0].id == "learn" and rig.controls.hint == "" and not main.coach._frame.visible
	ok("skip works at every step", fine)
	if cockpit.screen:
		await begin(); cockpit.on_screen(Vector3.ZERO)
		var spot := func(off: float) -> Vector3: return car.body.global_transform.affine_inverse() * (cockpit.glass.global_transform * (cockpit._face * Vector3(5.5 / 7.0, 1.0 - 41.0 / 432.0, off)))
		await tip_to(0, spot.call(0.05)); await wait(0.15); ok("skip: a finger near it lights it", cockpit.screen.near == "demist_rear" and not main.coach.done, cockpit.screen.near)
		await tip_to(0, spot.call(-0.02), 0.15); await wait(0.2); ok("skip: touching it on the dash", main.coach.done); await wait(1.0)
	await begin(); await tap(KEY_TAB); ok("skip: Tab", main.coach.done); await wait(1.0)
	await begin(); main._act("menu"); await wait(0.2); ok("skip: a card in the pause menu", main.panel.cards.any(func(c): return c.id == "skip")); main._chosen("skip"); await wait(1.0)
	ok("skip: from there", main.coach.done and main.panel.visible and main.panel.cards[0].id == "learn")
	main._chosen("counts"); ok("end: What counts opens", main.panel.visible and main.panel.cards[0].id == "learn"); main._chosen("menu"); await wait(0.2); ok("and to the menu", main.state == 0)


func tip_to(i: int, p: Vector3, secs := 0.3) -> void:
	var off: Vector3 = car.body.global_transform.affine_inverse() * rig.fingertip(i) - rig.gloves[i].position
	await move(i, p - off, secs)


func pause_and_repeat() -> void:
	await begin_at(LEFT); main._act("menu"); await wait(12.0); ok("paused: nothing glows or points", rig.controls.hint == "" and not main.coach._arrow.visible)
	main._act("menu"); await wait(0.3); ok("carries on at the same step, and pausing was not being stuck", step() == LEFT and words() == "Stalk down for left" and not at_item(LEFT), words())
	await begin_at(D); await do_lever(0, 3); await at_step(GO); st.trigger[0] = 0.0; main._act("menu"); await wait(0.3); main._act("menu"); await wait(0.3)
	ok("paused in D: it is in P now, so D again", car.gear == "P" and step() == D and car.speed_mph < 0.1, [car.gear, step()])
	for k in 3:
		await begin(); await do_wheel(0); await at_step(WR); main._menu(); await wait(0.2)
	ok("from the menu, again and again", main.state == 0 and rig.controls.hint == "")
	await begin(); ok("and it starts clean", step() == WL and car.gear == "P" and car.indicator == 0 and words() == wheel_words(0))
	main.start_level("learn"); await wait(0.5); ok("other levels keep their usual hand labels", rig.hints.only.is_empty() and main.coach is LearnCoach)


# --- One controller off, in an ordinary level ---------------------------------------------------

func learn_level() -> void:
	rest(); main._menu(); await wait(0.2); main.start_level("learn"); await settled(); main.coach.set_physics_process(false); await wait(0.6)

func one_controller() -> void:
	var said := []
	var hear := func(): if said.is_empty() or said[-1] != main.caption.text: said.append(main.caption.text)
	# never on: this is how the learner reached 72 mph
	await learn_level(); await never_on(0); car.reset_to(main.world.spawn("")); await wait(0.3); st.trigger[1] = 1.0
	for k in 110: await wait(0.1); hear.call()
	ok("left never on: the car does not set off, or creep", car.speed_mph < 0.1 and rig.spare.waiting, car.speed_mph)
	ok("left never on: told which, and the other brake", said.has("Left controller off. Press PS") and said.has("Pull right stick back to brake"), said)
	st.trigger[1] = 0.0; st.stick[1] = Vector2(0, -0.9); await wait(0.4); st.stick[1] = Vector2.ZERO; await wait(0.2)
	ok("once that brake has been tried, it may go", rig.spare.known and not rig.spare.waiting)
	st.trigger[1] = 0.6; await wait(5.0); ok("and goes", car.speed_mph > 15.0, car.speed_mph); st.trigger[1] = 0.3
	# never by accident
	for s in [Vector2(0, 1), Vector2(-0.44, 0.9), Vector2(1, 0), Vector2(-1, 0), Vector2(0.75, -0.65), Vector2(-0.75, -0.65), Vector2(0, -0.45), Vector2(0.1, -0.55)]:
		st.stick[1] = s; await wait(0.5); if rig.spare.pull > 0.0: ok("stick %s must not brake" % s, false)
	ok("stick up, aside, diagonal or a little back: no brake", rig.spare.pull == 0.0)
	st.stick[1] = Vector2.ZERO; await wait(0.2); st.stick[1] = Vector2(0, -0.8); await wait(0.06); st.stick[1] = Vector2.ZERO; await wait(0.1); ok("a flick: hardly a brake, and gone", car.input.vr_brake < 0.25, car.input.vr_brake); await wait(0.3); ok("all gone", car.input.vr_brake < 0.01, car.input.vr_brake)
	st.trigger[1] = 0.0; car.reset_to(main.world.spawn("")); await wait(0.2); st.trigger[1] = 0.6; await wait(4.0); st.trigger[1] = 0.0
	var v: float = car.speed_mph; var said_now := main.caption.text as String
	st.stick[1] = Vector2(0.1, -0.95); var t := 0.0
	while car.speed_mph > 0.3 and t < 8.0: await wait(0.1); t += 0.1
	ok("stick back stops the car", car.speed_mph < 0.3 and t < 5.0, "%.0f mph in %.1f s, %s" % [v, t, said_now])
	ok("and does not steer it", absf(car.steer) < 0.05, car.steer)
	st.stick[1] = Vector2(0, -0.5); await wait(0.3); var light: float = car.input.vr_brake; st.stick[1] = Vector2(0, -1.0); await wait(0.3); ok("further back is harder", car.input.vr_brake > light + 0.2 and light > 0.0, [light, car.input.vr_brake])
	# back again
	st.stick[1] = Vector2.ZERO; st.tracked = [true, true]; await wait(1.0); st.stick[1] = Vector2(0, -1.0); await wait(0.5)
	ok("left one back: the stick is no brake", rig.spare.pull == 0.0 and not rig.spare.off[0] and not rig.spare.known); st.tracked = [false, true]; await wait(3.0); ok("a stick held back since before does not start it", rig.spare.pull == 0.0)
	# out of sight but in use
	st.stick[1] = Vector2.ZERO; st.tracked = [true, true]; await wait(1.0); st.grip[0] = 1.0; await wait(0.1); st.tracked = [false, true]; st.trigger[1] = 0.3; await wait(12.0)
	ok("out of sight with L1 held: it is on, no warning, no stop", not rig.spare.off[0] and not rig.spare.waiting and rig.spare.pull == 0.0, main.caption.text)
	st.trigger[1] = 0.0; st.trigger[0] = 0.8; await wait(3.0); ok("and L2 still brakes", car.speed_mph < 0.3)
	# lost while driving
	await learn_level(); st.trigger[1] = 0.4; await wait(3.0); st.tracked = [false, true]; said.clear()
	for k in 170: await wait(0.1); hear.call()
	ok("lost on the move: the brake first, then the controller", said.find("Pull right stick back to brake") >= 0 and said.find("Pull right stick back to brake") < said.find("Left controller off. Press PS"), said)
	st.trigger[1] = 0.0; main._menu(); await wait(0.2); st.stick[1] = Vector2(0, -1); await wait(1.0); ok("in a menu the stick is no brake", rig.spare.pull == 0.0); st.stick[1] = Vector2.ZERO
	# the right one
	await learn_level(); st.trigger[1] = 0.4; await wait(3.0); st.trigger[1] = 0.0; st.tracked = [true, false]; said.clear()
	for k in 120: await wait(0.1); hear.call()
	ok("right one off: says so", said.has("Right controller off. Press PS") and not said.has("Pull right stick back to brake"), said)
	st.trigger[0] = 0.7; await wait(4.0); ok("L2 still stops it", car.speed_mph < 0.3)
	# keys with the left one off
	await learn_level(); await never_on(0); car.reset_to(main.world.spawn("")); key(KEY_W, true); await wait(3.0); ok("a keyboard may drive: it has a brake", car.speed_mph > 3.0, car.speed_mph); key(KEY_W, false); key(KEY_S, true); await wait(4.0); ok("and it works", car.speed_mph < 0.3); key(KEY_S, false)
	rest(); await wait(0.5)


# --- Flat screen ------------------------------------------------------------------------------

func flat() -> void:
	FirstMinute.offer(main.panel, false); await tap(KEY_ENTER); await wait(0.5); await settled()
	ok("flat: Enter starts it", main.coach is FirstMinute and car.gear == "P")
	await wait(0.3); ok("flat: keys named, the wheel glows", words() == "A and D steer" and await blinks("wheel"), words())
	await keys_through("flat keys")
	for x in [[REAR, KEY_2, false], [ML, KEY_1, false], [MR, KEY_3, false], [OL, KEY_1, true], [OR, KEY_3, true]]:
		await at_step(x[0]); ok("flat look %d: the key" % x[0], words() == FirstMinute.LOOK_WORDS.keys[x[0]], words())
		if x[2]: key(KEY_SHIFT, true)
		key(x[1], true); ok("flat look %d: counts" % x[0], await passed(x[0])); key(x[1], false); key(KEY_SHIFT, false); await wait(0.5)
	ok("flat: done, and no head angles learnt from keys", main.coach.done and main.look.measured.is_empty())
	await wait(1.0); ok("flat: then the headset check card", main.panel.visible and main.panel.cards[0].id == "learn")
	# No pad can be plugged in from code, so its buttons are real events and its axes are set by hand.
	await begin(); await pad(JOY_BUTTON_DPAD_UP); ok("pad: named once used", words() == "Left stick steers", words())
	for k in 60: car.input._pad_steer = 0.5; await wait(0.011)
	await at_step(D); ok("pad: brake", words() == "Hold LT to brake", words())
	car.set_robot({"brake": 0.6}); await wait(0.2); ok("pad: lever", words() == "Press B until D", words())
	await pad(JOY_BUTTON_B); await pad(JOY_BUTTON_B); await wait(0.4); ok("pad: D", step() == GO, car.gear)
	car.set_robot(null); await at_step(GO); await wait(0.2); ok("pad: go", words() == "Hold RT to go", words())
	car.set_robot({"throttle": 0.4}); await passed(GO, 6.0); await at_step(BRAKE); ok("pad: stop", words() == "Hold LT to stop", words())
	car.set_robot({"brake": 0.5}); await passed(BRAKE, 6.0); car.set_robot(null)
	await at_step(LEFT); ok("pad: left", words() == "LB to indicate left", words()); await pad(JOY_BUTTON_LEFT_SHOULDER); await at_step(RIGHT); ok("pad: right", words() == "RB to indicate right", words()); await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await at_step(R); car.set_robot({"brake": 0.6}); await wait(0.2); ok("pad: reverse", words() == "Press B for reverse", words()); await pad(JOY_BUTTON_B); await wait(0.4); car.set_robot(null)
	await at_step(REAR); ok("pad: looks", words() == "Right stick: middle mirror", words())
	await begin(); await tap(KEY_TAB); ok("flat: Tab skips", main.coach.done)


# --- Pictures -----------------------------------------------------------------------------------

func snap(id: String) -> void:
	for k in 90:                     # when the glow is on
		await wait(0.011)
		if not main.coach is FirstMinute or (main.coach._blink > 0.15 and main.coach._blink < 0.35): break
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [arg.pics, id])

func pictures() -> void:
	if arg.has("flat"):
		FirstMinute.offer(main.panel, false); await wait(0.3); await snap("flat-00-offer")
		for n in [WL, D, LEFT, REAR, OL]: await begin_at(n); await wait(0.4); await snap("flat-%02d" % n)
		return
	rig.camera.fov = 78.0
	var rests := [Vector3(0.18, 0.92, -0.20), Vector3(0.56, 0.92, -0.20)]
	rest(); at = [rests[0], rests[1]]; look(AHEAD)
	FirstMinute.offer(main.panel, true); await wait(0.3); await snap("00-offer")
	main._menu(); await wait(0.3); await snap("00-menu"); main._chosen("how"); await wait(0.3); await snap("00-how"); main._chosen("counts"); await wait(0.3); await snap("00-what-counts")
	for n in [WL, WR, D, GO, BRAKE, LEFT, RIGHT, SQ, CR, R]:
		await begin_at(n); at = [rests[0], rests[1]]; look(AHEAD); await wait(0.4); await snap("%02d" % n)
		if n in [D, R]:
			st.trigger[0] = 0.7; await wait(0.3); await snap("%02d-lever" % n); look(cockpit.knob() + Vector3(0.12, 0.12, -0.05)); at[0] = OUT[0]; await wait(8.6); await snap("%02d-lever-help" % n)
		if n in [LEFT, RIGHT]: await wait(8.6); await snap("%02d-help" % n)
	await begin_at(LEFT); await do_stalk(1); at = [rests[0], rests[1]]; look(AHEAD); await wait(0.2); await snap("05-wrong-way")
	await begin_at(R); rig._pressed("by_button", 1); at = [rests[0], rests[1]]; look(AHEAD); await wait(0.3); await snap("09-brake-first")
	for n in [FRONT, REAR, ML, MR, OL, OR]:
		await begin_at(n); at = [rests[0], rests[1]]; await wait(0.4); await snap("%02d-asked" % n)
		if n == FRONT: continue
		await turn_head(Vector2.ZERO, TURN[n]); await wait(0.25); await snap("%02d-counted" % n)
	await begin(); at = [rests[0], rests[1]]; look(AHEAD); await never_on(0); await wait(0.3); await snap("20-left-off")
	await begin_at(BRAKE); at = [rests[0], rests[1]]; look(AHEAD); await never_on(0); await wait(0.3); await snap("21-left-off-moving")
	await begin(); look(AHEAD); main._act("menu"); await wait(0.3); await snap("22-pause"); main._chosen("skip"); await wait(1.2); await snap("23-end")
