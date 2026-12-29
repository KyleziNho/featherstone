extends "res://player/test/ring.gd"
## Early lane with the careful driver of ring.gd, on the real lanes: early, late, wrong lane, no signal, no mirror. The title and the ticks must say so.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/ring_early.gd -- --manual --mute --nosave --flat [--only=late]
## [how, way, [mirrors, signal, lane], what the title begins with. "" = any, ]
const GO := [["", "s-a449>n-a449", [true, true, true], "Right lane"], ["", "n-a449>w-wobaston", [true, true, true], "Nice and early"], ["at 80", "n-a449>w-wobaston", [true, true, true], "m early"], ["", "s-a449>w-wobaston", [null, true, true], "Right lane"],
	["late", "n-a449>w-wobaston", [null, null, false], "Too late"], ["never", "n-a449>w-wobaston", [null, null, false], "Another lane"],
	["no signal", "n-a449>w-wobaston", [null, false, null], "Check your signal"], ["no mirror", "n-a449>w-wobaston", [false, null, null], ""]]


func _go() -> void:
	await wait(1.5)
	for q in GO:
		if a.has("only") and a.only != (q[0] if q[0] != "" else "good"): continue
		mistake = q[0]
		await _early(q[1])
		var got: Dictionary = main.ring.judged()
		var row: Array = ["mirrors", "signals", "lane", "speed", "look"].map(func(k): return [k, got.get(k)])
		var said: String = _page()[0]
		print("PAGE ", _page(), "  since %.0f m  %s  took %.0f s" % [main.ring.since, row, t])
		check("%s, %s: the title" % [q[1], q[0] if q[0] != "" else "good"], said.ends_with(q[3]) if q[3] == "m early" else said.begins_with(q[3]), said)
		for i in 3: if q[2][i] != null: check("  %s %s" % [row[i][0], q[2][i]], row[i][1] == q[2][i], row)
		if q[0] == "": check("  speed and look were judged and right", row[3][1] == true and row[4][1] == true, row)
	print("BAD ", bad)
	quit(1 if bad else 0)


func _early(way: String) -> void:
	main.start_level("ring-" + PLACE, {"way": way, "game": "early"})
	while main._starting or main.state != 1: await process_frame
	_hook()
	var t0 := 0.0
	while not main.car.enabled and t0 < 6.0: await process_frame; t0 += 1.0 / 90.0
	t = 0.0; s = float(main.level.from_s); give = 0; still = 0.0; worst_still = 0.0; off_t = 0.0; hold_t = 0.0; wait_t = 0.0; a.lift = 0.0; step = "go"; gas_i = 0.3; clutch = 0.0
	e = main.ring.now.route.events[0]
	w.traffic.want = 0; w.traffic.bikes = 0; w.traffic.islands = []
	w.traffic.clear_all()
	going = true
	while main.state == 1 and t < 60.0: await process_frame
	going = false
	car.set_robot(null)
	check("%s: ends at the line" % way, main.state == 3 and t < 60.0, t)


## 3.3 and not a whole lane until 30 m before the line: there the kerb is nearer than the lanes say.
func _mistake() -> void:
	var d := float(e.sLine) - nose
	match mistake:
		"at 80": a.lift = -3.66 if d > 90.0 else move_toward(float(a.get("lift", 0.0)), 0.0, maxf(car.speed, 1.0) * 0.18 / 90.0)
		"late": a.lift = (-2.8 if d > 120.0 else -3.3) if d > 24.0 else move_toward(float(a.get("lift", 0.0)), 0.0, maxf(car.speed, 1.0) * 0.30 / 90.0)
		"never": a.lift = -2.8 if d > 120.0 else -3.3 if d > 30.0 else -3.66
