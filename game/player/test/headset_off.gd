extends "res://player/test/manual.gd"
## Taking the headset off: driving, stopped, in a lesson, in a menu; back after 5 seconds and after 5 minutes; and a
## blink of lost tracking, which must change nothing.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/headset_off.gd -- --simvr --manual --mute --nosave
const SEAT := Vector3(0, 1.1, 0)
var watch: Node

func go() -> void:
	await create_timer(1.0).timeout
	rig = main.rig; car = main.car; cockpit = main.cockpit
	rig.camera.transform = Transform3D(Basis.IDENTITY, SEAT); rig.recentre()
	watch = main.get_children().filter(func(n): return n is HeadsetOff)[0]
	on_head(); await wait(0.2); gb = car.gearbox
	main._menu(); take_off(); await wait(2.0); ok("in the menu: nothing happens", main.state == main.State.MENU and not watch.off); on_head(); await wait(2.0); ok("and still the menu", main.state == main.State.MENU)
	for id in ["learn", "rio-10", "park-parallel", "gears-move"]:
		await level(id, {"from_s": 1200.0, "seed": 3} if id == "rio-10" else {}); gb = car.gearbox; on_head(); await wait(0.5)
		await off_and_on(id, id in ["learn", "rio-10"])
	print("BAD ", bad, " of ", bad + n_ok); quit(mini(bad, 100))

func on_head() -> void:
	rest(); st.worn = true; st.head = true; rig.camera.position = SEAT
## As logged: down by 60 cm and back by 90, then the session waits for the headset, and both controllers sleep.
func take_off(waits := true) -> void:
	rig.camera.position = SEAT + Vector3(0.15, -0.6, 0.85)
	if waits: st.worn = false; st.tracked = [false, false]

func away(secs: float) -> Array:
	var p: Vector3 = car.global_position; await wait(secs); return [p.distance_to(car.global_position), car.speed_mph]
func faults_now() -> int:
	return main.coach.ledger.faults.size() + main.coach.ledger._wait.size() if "ledger" in main.coach and main.coach.ledger else 0

func off_and_on(id: String, moving: bool) -> void:
	for secs in [5.0, 300.0]:
		if secs > 10.0 and id != "rio-10": continue
		if moving: gb.lever.reset(2); gb.handbrake = false; car.enabled = true; car.hold = false; car.speed = 9.0; await wait(0.3)
		var v: float = car.speed; var n := faults_now()
		for how in ["blind", "worn"]:            # under a second without tracking, and a flicker of the session
			if how == "blind": st.head = false
			else: st.worn = false
			await wait(0.8 if how == "blind" else 0.15); st.head = true; st.worn = true; await wait(0.1)
		ok("%s: a blink changes nothing" % id, main.state == main.State.DRIVE and not watch.off)
		take_off(); var gone: Array = await away(0.45); var kept: float = car.speed
		ok("%s: paused at once, %.1f m on" % [id, gone[0]], main.state == main.State.PAUSE and watch.off and gone[0] < maxf(5.0, v * 0.5), gone)
		gone = await away(secs - 0.45)
		ok("%s: %d s off: the car has not moved, nothing marked" % [id, secs], gone[0] < 0.01 and faults_now() <= n and main.state == main.State.PAUSE, [gone, faults_now(), n])
		on_head(); await wait(0.6); ok("%s: not yet, they are still settling" % id, main.state == main.State.PAUSE)
		await wait(1.0); ok("%s: sat down: counts them in" % id, main.state == main.State.DRIVE and main._count > 1.5 and (main.caption.text.begins_with("Hands on the wheel") or main.is_lesson()), [main.state, main._count, main.caption.text])
		gone = await away(1.0); ok("%s: nothing moves while it counts" % id, gone[0] < 0.01 and not car.is_physics_processing(), gone)
		while main._count > 0.0: await wait(0.01)
		ok("%s: then it is theirs again, at the speed it had" % id, car.enabled and car.is_physics_processing() and not watch.off and absf(car.speed - kept) < 0.4, [car.speed, kept]); await wait(0.5)
		ok("%s: nothing marked on the way" % id, faults_now() <= n, faults_now())
	# the head goes but the session does not say so; and a table is not a seat
	take_off(false); await wait(0.7); ok("%s: a head far from the seat pauses too" % id, main.state == main.State.PAUSE)
	await wait(6.0); ok("%s: lying still somewhere else does not start it" % id, main.state == main.State.PAUSE and watch.off)
	on_head(); await wait(1.5); ok("%s: back" % id, main.state == main.State.DRIVE and main._count > 0.0)
	take_off(); await wait(0.6); ok("%s: off again during the count: paused again" % id, main.state == main.State.PAUSE); on_head(); await wait(0.3)
	main._chosen("resume"); await wait(0.3); ok("%s: Carry on by hand works too" % id, main.state == main.State.DRIVE and not watch.off)
	main._pause(); take_off(); await wait(2.0); on_head(); await wait(3.0); ok("%s: their own pause stays a pause" % id, main.state == main.State.PAUSE); main._resume(); await wait(3.5)