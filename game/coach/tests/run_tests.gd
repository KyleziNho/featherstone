extends SceneTree
## godot --headless --path game --script res://coach/tests/run_tests.gd [-- only=<text>]
const Sim := preload("res://coach/tests/sim.gd")
var bad := 0
var total := 0
var covered := {}
var only := ""

const TURN_L := {"id": "j", "kind": "turn", "s": 300.0, "sLine": 300.0, "sExit": 312.0, "turn": "left", "control": "giveway", "emerge": true}
const TURN_R := {"id": "j", "kind": "turn", "s": 300.0, "sLine": 300.0, "sExit": 316.0, "turn": "right", "control": "giveway", "emerge": true}
const SIDE_R := {"id": "j", "kind": "turn", "s": 300.0, "sLine": 300.0, "sExit": 314.0, "turn": "right", "control": "none"}
const SIDE_L := {"id": "j", "kind": "turn", "s": 300.0, "sLine": 300.0, "sExit": 310.0, "turn": "left", "control": "none"}
const RB := {"id": "j", "kind": "roundabout", "s": 300.0, "sLine": 300.0, "sPrev": 330.0, "sExit": 352.0, "turn": "ahead", "exitNo": 2, "signalOn": "none", "signalOff": "left", "lane": "left", "lanes": 2, "laneSource": "markings seen in imagery", "arrows": [["left", "ahead"], ["right"]]}
const LIGHTS := {"id": "j", "kind": "signals", "s": 300.0, "sLine": 300.0, "sExit": 320.0, "turn": "ahead", "control": "signals", "stop_id": "7"}
const ZEBRA := {"id": "z", "kind": "crossing", "type": "zebra", "s": 300.0, "sLine": 300.0, "sExit": 304.0}


func with(e: Dictionary, more: Dictionary) -> Dictionary:
	var c := e.duplicate()
	c.merge(more, true)
	return c

func check(name: String, got: Array, want: Array) -> void:
	total += 1
	want = want.duplicate()
	want.sort()
	got = got.duplicate()
	got.sort()
	for w in want: covered[str(w).get_slice("/", 0) + "/" + str(w).get_slice("/", 1)] = true
	if got != want:
		bad += 1
		print("FAIL  ", name, "\n   want ", want, "\n   got  ", got)

func j(name: String, e: Dictionary, m: Dictionary, want: Array, extra := {}) -> void:
	if only != "" and not name.contains(only): return
	var a = Sim.new([e])
	a.x.merge(extra, true)
	a.junction(e, m)
	check(name, a.done(), want)

func c(name: String, want: Array, run: Callable, events := [], mph := 28.0) -> void:
	if only != "" and not name.contains(only): return
	var a = Sim.new(events, 0.0, mph)
	run.call(a)
	check(name, a.done(), want)


func _init() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("only="): only = a.substr(5)
	praise()
	junctions()
	rings()
	lights_and_crossings()
	others()
	meeting()
	riders()
	alone()
	breakers()
	manual()
	speed_and_place()
	asked_for()
	manoeuvres()
	sheet()
	script_run()
	var miss := []
	var led = Sim.Ledger.new()
	for h in led.marking.headings: for k in h.kinds: if not covered.has(h.id + "/" + k): miss.append(h.id + "/" + k)
	if only == "": print("fault kinds never provoked: ", miss)
	var src := FileAccess.get_file_as_string("res://coach/detectors.gd") + FileAccess.get_file_as_string("res://coach/ledger.gd") + FileAccess.get_file_as_string("res://coach/manual.gd")
	print("unused thresholds: ", led.th.keys().filter(func(k): return not src.contains("th." + k)))
	print("%d cases, %d failed" % [total, bad])
	quit(1 if bad or (only == "" and miss) else 0)


## Lanes at a roundabout, where they were read. lat: metres to the right of the middle of the right lane.
## The ticks for a results page: wrong = the ones with a fault, gone = the ones that must not be there at all.
func ticks(name: String, e: Dictionary, m: Dictionary, extra: Dictionary, wrong: Array, gone := []) -> void:
	if only != "" and not name.contains(only): return
	var a = Sim.new([e])
	a.x.merge(extra, true)
	a.junction(e, m)
	a.done()
	var got: Array = a.led.checks("j")
	check(name, got.filter(func(q): return not q.ok).map(func(q): return q.id), wrong)
	check(name + ", what is in it", ["mirrors", "signals", "look", "lane"].filter(func(k): return got.any(func(q): return q.id == k)), ["mirrors", "signals", "look", "lane"].filter(func(k): return k not in gone))


func rings() -> void:
	var R := with(RB, {"sPrev": 350.0, "sExit": 372.0, "ring": {"sure": true, "width": 3.66, "lane": 2, "n": 3, "allow": [false, true, true], "exit_two": true}})
	var one_out: Dictionary = R.duplicate(true)
	one_out.ring.exit_two = false
	var guess := with(RB, {"sPrev": 350.0, "sExit": 372.0, "ring": {"sure": false, "width": 3.66, "lane": 0, "n": 0}})
	var x := {"lane_no": 2, "lanes": 3}
	# Metres past the line (below 0: before it), between which the car is this far out.
	var off := func(from: float, to: float, far: float, more := {}) -> Dictionary: return {"each": func(a, d, k):
		a.x.lat = move_toward(a.x.lat, far if -d > from and -d < to else 0.0, 0.08)
		if not more.is_empty() and -d > from - 8.0 and -d < to + 4.0: k.merge(more, true)}
	j("ring: in the lane all the way", R, {}, [], x)
	j("ring: a little off the middle", R, off.call(8.0, 60.0, 0.9), [], x)
	j("ring: a wheel over the line, then back at once", R, off.call(10.0, 13.0, 1.3), [], x)
	j("ring: drifts over the line", R, off.call(8.0, 45.0, 1.4), ["position_lane/drift/driving"], x)
	j("ring: drifts, somebody on that side", R, off.call(8.0, 45.0, 1.4, {"beside_r": true}), ["position_lane/drift/serious"], x)
	j("ring: drifts, somebody on the other side", R, off.call(8.0, 45.0, 1.4, {"beside_l": true}), ["position_lane/drift/driving"], x)
	j("ring: changes lane", R, off.call(8.0, 60.0, 3.5), ["position_lane/ring/driving"], x)
	j("ring: changes lane beside a car", R, off.call(8.0, 60.0, 3.5, {"beside_r": true}), ["position_lane/ring/serious"], x)
	j("ring: changes lane and a car has to brake", R, off.call(8.0, 60.0, 3.5, {"conflicts": [{"id": 7, "kind": "lane", "decel": 4.0, "swerve": false, "hit": false, "by": "player"}]}), ["position_lane/ring/serious"], x)
	j("ring: between two lanes at the line", R, off.call(-25.0, 0.0, 1.83), ["position_lane/straddle/driving"], x)
	j("ring: leaves its lane on the way out", R, off.call(74.0, 110.0, 1.5), ["position_lane/exit/driving"], x)
	j("ring: the same where one lane goes out", one_out, off.call(74.0, 110.0, 1.5), [], x)
	j("ring: a lane that does not go there", R, {}, ["position_lane/choice/driving"], {"lane": "left", "lane_no": 1, "lanes": 3, "lat": -3.66})
	j("ring: another lane that goes there too", R, {}, [], {"lane": "right", "lane_no": 3, "lanes": 3, "lat": 3.66})
	j("ring: lanes only a guess", guess, off.call(8.0, 60.0, 3.5), [], {"lane_no": 2, "lanes": 3})
	ticks("ring ticks: a good go", R, {}, x, [])
	ticks("ring ticks: changes lane", R, off.call(8.0, 60.0, 3.5), x, ["lane"])
	ticks("ring ticks: a guessed lane is not in the list", guess, off.call(8.0, 60.0, 3.5), {"lane_no": 2, "lanes": 3}, [], ["lane"])
	# Signal, look, clear: moving over is allowed. On the ring the left signal is the one for leaving and does not say so.
	j("ring: to the left lane after the exit, with a look and a signal", R, {"each": func(a, d, k):
		if d < -73.0:
			a.x.ind = -1 if d > -92.0 else 0
			a.x.lat = move_toward(a.x.lat, -3.5, 0.08)
			k.look = "left"}, [], x)
	j("ring: leaves from the middle lane with a left look and a signal", R, {"no_exit_mirror": true, "each": func(a, d, k):
		if d < -48.0:
			a.x.ind = -1 if d > -72.0 else 0
			k.look = "left"
		if d < -54.0: a.x.lat = move_toward(a.x.lat, -3.5, 0.08)}, [], x)
	j("ring: a car beyond the new lane, later", R, {"each": func(a, d, k):
		if d < -8.0: a.x.lat = move_toward(a.x.lat, 3.66, 0.08)
		if d < -45.0 and d > -60.0: k.beside_r = true}, ["position_lane/ring/driving"], x)
	j("ring: begins to move, then signals and looks", R, {"each": func(a, d, k):
		if d < -8.0 and d > -14.0: a.x.lat = move_toward(a.x.lat, 1.3, 0.08)
		if d < -18.0 and d > -44.0:
			a.x.ind = 1
			k.look = "right"
		if d < -30.0: a.x.lat = move_toward(a.x.lat, 3.66, 0.08)}, [], x)
	c("ring: moves over with a look and a signal just before the line", [], func(a):
		a.x.merge(x, true)
		a.x.lat = 3.66
		a.x.look = "left"
		a.to(265.0, 20.0)
		a.x.ind = -1
		a.to(286.0, 10.0)
		while a.s < 298.0:
			a.x.lat = move_toward(a.x.lat, 0.0, 0.04)
			a.one(10.0, {"look": "right", "yaw": 45.0} if a.s > 292.0 else {}), [R])
	c("ring: on the line all the way in, the signal on, a little to and fro", ["position_lane/straddle/driving"], func(a):
		a.x.merge(x, true)
		a.x.sensible = 12.0
		a.x.look = "right"; a.x.yaw = 45.0; a.x.ind = 1
		a.to(280.0, 10.0)
		while a.s < 299.5:
			a.x.lat = 1.83 + 0.02 * sin(a.t * 12.0)
			a.one(8.0)
		a.x.ind = 0
		a.x.lat = 0.0
		a.x.look = "left"; a.x.yaw = -45.0
		while a.s < 372.0:
			if a.s > 350.0: a.x.ind = -1
			a.one(12.0)
		a.x.ind = 0, [R])
	j("ring: moves over properly, then stays on the line", R, {"roll": 9.0, "each": func(a, d, k):
		if d < -4.0 and d > -24.0:
			a.x.ind = 1
			k.look = "right"
		if d < -10.0: a.x.lat = move_toward(a.x.lat, 2.0, 0.08)}, ["position_lane/drift/driving"], x)
	c("ring: asked to pull up, stands 25 m before the line", [], func(a):
		a.x.merge(x, true)
		a.to(230.0, 28.0)
		a.det.ask_stop("st")
		a.to(262.0, 9.0, {"look": "rear", "ind": -1})
		a.go(12.0, 0.0, {"ind": -1, "kerb_gap": 0.2}), [R])
	for q in [["and a car brakes", {"conflicts": [{"id": 7, "kind": "lane", "decel": 5.0, "swerve": false, "hit": false, "by": "player"}]}, ["position_lane/ring/serious"]], ["nobody there", {}, []]]:
		c("ring: changes lane, %s, then leaves by another exit" % q[0], q[2], func(a):
			a.x.merge(x, true)
			a.x.sensible = 12.0
			a.x.look = "right"; a.x.yaw = 45.0
			a.to(302.0, 14.0)
			a.x.look = "left"
			a.x.lat = 3.6
			a.go(1.0, 12.0, q[1])
			a.go(0.3 if q[1].is_empty() else 1.2, 12.0)
			a.go(4.0, 12.0, {"s": -1.0}), [R])
	c("ring: nobody drove across the line", [], func(a):
		a.x.merge(x, true)
		a.x.sensible = 12.0
		a.to(304.0, 14.0, {"look": "right", "yaw": 45.0})
		a.det.nobody_drove()
		a.go(1.5, 12.0)
		a.x.lat = 3.6
		a.go(2.0, 12.0), [R])
	j("ring: another lane that goes there, its line not traced", R, {"each": func(a, d, _k): a.x.lat = 3.66 if d > -20.0 else 5.6}, [], {"lane": "right", "lane_no": 3, "lanes": 3, "lat": 3.66})
	j("ring: cuts across a lane to its exit, no look", R, {"no_exit_mirror": true, "each": func(a, d, k): if d < -52.0: a.x.lat = move_toward(a.x.lat, -3.5, 0.08)}, ["mirrors_signal/none/driving", "position_lane/ring/driving"], x)
	for q in [["", {}, ["progress_hesitation/early/driving"]], [", a car in front", {"lead": {"gap": 6.0, "v": 0.0, "id": 4}}, []], [", blocked", {"blocked": true}, []], [", red light on the way in", {"signals": {"z": "red"}}, []], [", red light after the roundabout", {"signals": {"y": "red"}}, ["progress_hesitation/early/driving"]]]:
		c("ring: stops 25 m before the line" + q[0], q[2], func(a):
			a.x.merge(x, true)
			a.to(230.0, 28.0)
			a.to(262.0, 9.0, {"look": "rear"})
			a.go(9.0, 0.0, q[1])
			a.junction(R, {"slow_at": 60.0}), [R, {"id": "z", "kind": "crossing", "type": "signal", "s": 285.0, "sLine": 285.0, "stop_id": "z"}] if q[0].ends_with("way in") else [R])


func junctions() -> void:
	for e in [["emerge left", TURN_L], ["emerge right", TURN_R], ["side right", SIDE_R], ["side left", SIDE_L], ["roundabout ahead", RB],
			["roundabout right", with(RB, {"turn": "right", "signalOn": "right", "exitNo": 3})], ["roundabout left", with(RB, {"turn": "left", "signalOn": "left", "exitNo": 1, "sPrev": 300.0, "sExit": 318.0})],
			["mini", with(RB, {"mini": true, "sPrev": 304.0, "sExit": 312.0, "lanes": 1})]]:
		j(e[0] + " clean", e[1], {}, [])
		j(e[0] + " clean, waits for a gap", e[1], {"stop": 12.0, "stop_with": {"gap": {"clear": false}}}, [])
	j("no signal", TURN_L, {"signal": "none"}, ["signals_necessary/missing/driving"])
	j("signal dropped", TURN_L, {"drop_at": 20.0}, ["signals_necessary/dropped/driving"])
	j("signal late", TURN_L, {"signal_at": 8.0}, ["signals_timed/late/driving"])
	j("signal just in time", TURN_L, {"signal_at": 26.0}, [])
	j("wrong signal", TURN_L, {"signal": "right"}, ["signals_correctly/wrong/driving"])
	j("right signal, going ahead", RB, {"signal": "right"}, ["signals_correctly/wrong/driving"])
	j("no exit signal", RB, {"no_exit_signal": true}, ["signals_necessary/missing/driving"])
	j("late exit signal", RB, {"exit_signal_at": 21.0}, ["signals_timed/late/driving"])
	j("early exit signal", RB, {"exit_signal_at": -22.0}, ["signals_timed/early/driving"])
	c("short signal straight after another junction", [], func(a): a.junction(TURN_L, {"signal_at": 9.0}), [with(SIDE_L, {"id": "p", "s": 100.0, "sLine": 100.0, "sExit": 275.0}), TURN_L])
	c("limit unknown for a moment, then lower", [], func(a):
		a.x.look = "rear"
		a.go(2, 39, {"limit": 40})
		a.go(0.5, 39, {"limit": 0})
		a.go(8, 29), [], 39.0)
	c("signal left on", ["signals_correctly/left_on/driving"], func(a):
		a.junction(TURN_L, {"each": func(b, d, _k): if d < 0.0: b.x.ind = -1})
		a.go(10, 28), [TURN_L])
	j("no mirrors", SIDE_L, {"no_mirror": true, "no_look": true}, ["mirrors_signal/none/driving"])
	j("no mirror leaving", with(RB, {"sPrev": 390.0, "sExit": 420.0}), {"no_exit_mirror": true}, ["mirrors_signal/none/driving"])
	j("head tracking not ready", TURN_L, {"no_mirror": true, "no_look": true}, [], {"look_ok": false})
	j("no look at junction", TURN_L, {"no_look": true}, ["junction_obs/nolook/driving"])
	j("only looks right", TURN_L, {"only_right": true}, ["junction_obs/nolook/driving"])
	j("too fast to line", TURN_L, {"slow_at": 12.0, "roll": 20.0}, ["junction_speed/fast/driving"])
	j("far too fast, traffic there", TURN_L, {"slow_at": 6.0, "roll": 20.0}, ["junction_speed/fast/serious"], {"gap": {"clear": false}})
	j("firm but fine approach", TURN_L, {"slow_at": 40.0}, [])
	var emerge := func(decel): return func(a, d, _k): a.x.conflicts = [{"id": 1, "kind": "emerge", "by": "player", "decel": decel}] if d < 0.0 and d > -8.0 else []
	j("other car eases off", TURN_L, {"each": emerge.call(1.0)}, [])
	j("other car slows", TURN_L, {"each": emerge.call(2.2)}, ["junction_obs/conflict/driving"])
	j("other car brakes hard", TURN_L, {"each": emerge.call(4.5)}, ["junction_obs/conflict/serious"])
	j("no look and other car brakes hard: one fault", TURN_L, {"no_look": true, "each": emerge.call(4.5)}, ["junction_obs/conflict/serious"])
	j("collision", TURN_L, {"each": func(a, d, _k):
		a.x.conflicts = [{"id": 1, "kind": "emerge", "by": "player", "decel": 6.0, "hit": true}] if d < 0.0 and d > -4.0 else []
		a.x.bump = {"kind": "vehicle", "speed": 4.0} if d < -3.5 and d > -4.0 else {}}, ["junction_obs/conflict/dangerous"])
	j("their fault", TURN_L, {"each": func(a, d, _k):
		a.x.conflicts = [{"id": 1, "kind": "emerge", "by": "other", "decel": 6.0, "hit": true}] if d < 0.0 and d > -6.0 else []
		a.x.bump = {"kind": "vehicle", "speed": 4.0} if d < -1.5 and d > -2.0 else {}}, [])
	j("turns across someone", SIDE_R, {"each": func(a, d, _k): a.x.conflicts = [{"id": 2, "kind": "crossing", "by": "player", "decel": 4.0}] if d < 0.0 and d > -8.0 else []}, ["judge_crossing/conflict/serious"])
	j("waits at clear junction", TURN_L, {"stop": 7.0}, ["progress_hesitation/wait/driving"])
	j("short pause at clear junction", TURN_L, {"stop": 4.0}, [])
	j("long wait, someone held up", TURN_L, {"stop": 15.0, "stop_with": {"behind": {"id": 3, "gap": 3.0, "v": 0.0, "held": true}}}, ["progress_hesitation/wait/serious"])
	j("waits for a pedestrian", TURN_L, {"stop": 15.0, "stop_with": {"blocked": true}}, [])
	j("too far left turning right", TURN_R, {"each": func(a, d, _k): a.x.lat = -1.6 if d < 22.0 and d > 0.0 else 0.0}, ["junction_right/position/driving"])
	j("slightly left turning right", TURN_R, {"each": func(a, d, _k): a.x.lat = -0.9 if d < 22.0 and d > 0.0 else 0.0}, [])
	j("too far right turning left", TURN_L, {"each": func(a, d, _k): a.x.lat = 1.6 if d < 22.0 and d > 0.0 else 0.0}, ["junction_left/position/driving"])
	j("cuts corner", SIDE_R, {"each": func(a, d, _k): a.x.lat = 1.2 if d < -9.0 and d > -19.0 else 0.0; a.x.wrong_side = 1.2 if d < -9.0 and d > -19.0 else 0.0}, ["junction_cut/cut/driving"])
	j("the route line itself is over the middle", SIDE_R, {"each": func(a, d, _k): a.x.wrong_side = 1.2 if d < -9.0 and d > -19.0 else 0.0}, [])
	j("cuts corner at a car", SIDE_R, {"each": func(a, d, _k):
		a.x.lat = 1.2 if d < -9.0 and d > -19.0 else 0.0
		a.x.oncoming = 12.0
		a.x.wrong_side = 1.2 if d < -9.0 and d > -19.0 else 0.0}, ["junction_cut/cut/serious"])
	j("straight-lines roundabout", RB, {"each": func(a, d, _k): a.x.lat = 1.7 if d < -5.0 and d > -40.0 else 0.0}, ["position_normal/cutting/driving"])
	j("three arrows, map has two lanes", with(RB, {"lane": "middle", "arrows": [["left"], ["ahead"], ["right"]]}), {}, [], {"lane": "left", "lanes": 2})
	j("middle lane wanted, left arrow read as left only, uses the left", with(RB, {"lane": "middle", "lanes": 3, "arrows": [["left"], ["ahead"], ["right"]]}), {}, ["position_lane/choice/driving"], {"lane": "left", "lanes": 3})
	j("route line runs in another lane than the advice", with(RB, {"lane": "middle", "lanes": 3, "arrows": [["left"], ["ahead"], ["right"]], "approach": {"mine": 0, "n": 3}}), {}, [], {"lane": "left", "lanes": 3})
	j("clear roundabout at the speed of the bend", RB, {"slow_at": 34.0, "roll": 22.0}, [], {"gap": {"clear": true}, "sensible": 22.0})
	j("same speed, someone coming", RB, {"slow_at": 34.0, "roll": 22.0}, ["junction_speed/fast/driving"], {"gap": {"clear": false}, "sensible": 22.0})
	c("lights inside a roundabout, exit signal on", [], func(a): a.junction(RB), [RB, {"id": "in", "kind": "signals", "s": 341.0, "sLine": 341.0, "sExit": 345.0, "turn": "ahead", "control": "signals", "stop_id": "q"}])
	j("wrong lane, arrows seen", RB, {}, ["position_lane/choice/driving"], {"lane": "right", "lanes": 2})
	j("wrong lane, general rule only", with(RB, {"laneSource": "general rule", "arrows": []}), {}, [], {"lane": "right", "lanes": 2})
	j("not the advised lane, but its arrow allows it", with(RB, {"arrows": [["left", "ahead"], ["ahead", "right"]]}), {}, [], {"lane": "right", "lanes": 2})
	for q in [["left", 0], ["middle", 1], ["right", 0]]:
		c("only the middle arrow can be read, uses the %s lane" % q[0], [], func(a):
			a.x.lane = q[0]; a.x.lanes = 3
			a.junction(with(RB, {"lane": "middle", "lanes": 3, "arrows": [null, ["ahead"], null]}))
			check("middle arrow only, %s lane (chance)" % q[0], [1 if a.led.chances.get("position_lane", {}).has("j") else 0], [q[1]])
			check("middle arrow only, %s lane (note)" % q[0], [a.led.result().notes.size()], [1 - q[1]]), [with(RB, {"lane": "middle", "lanes": 3, "arrows": [null, ["ahead"], null]})])
	# Lights on a big roundabout: signalling left to leave is right there, signalling right is not.
	var ring := with(RB, {"id": "ring", "s": 200.0, "sLine": 200.0, "sPrev": 240.0, "sExit": 330.0, "signalOff": "left"})
	var lights := {"id": "j", "kind": "signals", "type": "signal", "s": 300.0, "sLine": 300.0, "sExit": 306.0, "turn": "ahead", "control": "signals"}
	var ringed := func(side: String) -> Array:
		var a = Sim.new([ring, lights])
		a.junction(lights, {"signal": side})
		return a.done().filter(func(x): return x == "signals_correctly/wrong/driving")
	# rio-8 1916 m: a second line of lights just inside a left turn.
	var bend := with(TURN_L, {"id": "bend", "s": 294.0, "sLine": 294.0, "sExit": 317.0})
	for q in [["left", []], ["right", ["signals_correctly/wrong/driving"]]]:
		var b = Sim.new([bend, lights])
		b.junction(lights, {"signal": q[0]})
		check("second lights inside a left turn, %s signal" % q[0], b.done().filter(func(x): return x == "signals_correctly/wrong/driving").slice(0, 1), q[1])
	check("lights on the ring, left on to leave", ringed.call("left"), [])
	check("lights on the ring, right on", ringed.call("right"), ["signals_correctly/wrong/driving"])
	var round_right := with(ring, {"signalOn": "right", "turn": "right", "exitNo": 3})
	var a_right = Sim.new([round_right, lights])
	a_right.junction(lights, {"signal": "right"})
	check("lights on the ring, right on, turning right there", a_right.done().filter(func(x): return x == "signals_correctly/wrong/driving"), [])
	j("ordinary lights, left on, going ahead", lights, {"signal": "left"}, ["signals_correctly/wrong/driving"])
	var stop := with(TURN_L, {"control": "stop"})
	j("stop sign obeyed", stop, {"stop": 2.0}, [])
	j("stop sign rolled", stop, {"roll": 6.0}, ["signs/stop/serious"])
	j("ped crossing side road", SIDE_L, {}, ["awareness/ped/serious"], {"peds": {"j": "crossing"}})
	j("ped waiting at side road", SIDE_L, {}, ["awareness/ped/driving"], {"peds": {"j": "waiting"}})
	# The crossing is 22 m past the stop line, as at 5320 m.
	var FAR := with(SIDE_L, {"sExit": 330.0, "side": {"s": 324.5}})
	# 6.6 m past the line, as at 2704 m: stopping for them inside the turn is right.
	var NEAR := with(SIDE_L, {"sExit": 330.0, "side": {"s": 309.1}})
	j("someone waiting 6.6 m past the line, you stop for them there", NEAR, {"each": func(a, d, _k): a.x.peds = {"j": "waiting" if d > -4.0 else "none"}}, [])
	j("someone waiting 6.6 m past the line, you drive on", NEAR, {}, ["awareness/ped/driving"], {"peds": {"j": "waiting"}})
	j("someone crossing far past the line, gone when you get there", FAR, {"each": func(a, d, _k): a.x.peds = {"j": "crossing" if d > -12.0 else "none"}}, [])
	j("someone crossing far past the line, you drive on", FAR, {}, ["awareness/ped/serious"], {"peds": {"j": "crossing"}})
	j("someone waiting far past the line, you drive on", FAR, {}, ["awareness/ped/driving"], {"peds": {"j": "waiting"}})
	j("far past the line, steps out too late to stop", FAR, {"each": func(a, d, _k): a.x.peds = {"j": "crossing" if d < -21.0 else "none"}}, [])
	j("ped steps out too late to stop", SIDE_L, {"each": func(a, d, _k): a.x.peds = {"j": "crossing" if d < 1.0 else "none"}}, [])
	c("wrong turn is no fault", [], func(a):
		a.x.ind = -1
		a.go(1, 28, {"look": "rear"})
		a.x.ind = 0
		a.to(230, 28)
		for i in 300: a.one(20, {"s": -1.0, "look": "rear"}), [TURN_L])


func praise() -> void:
	if only != "" and not "praise".contains(only): return
	var goods := func(events: Array, run: Callable, mph := 28.0) -> Array:
		var a = Sim.new(events, 0.0, mph)
		run.call(a)
		var bad_ones: Array = a.done()
		return a.goods.map(func(g): return g[0]) + bad_ones
	check("clean left turn is praised", goods.call([TURN_L], func(a): a.junction(TURN_L)), ["mirror", "junction", "clean_junction"])
	check("clean roundabout is praised", goods.call([RB], func(a): a.junction(RB)), ["junction", "mirror", "mirror", "clean_roundabout"])
	check("no praise without looking", [goods.call([TURN_L], func(a): a.junction(TURN_L, {"no_look": true, "no_mirror": true})).filter(func(x): return not x.contains("/"))], [[]])
	check("a fault means no clean praise", [goods.call([TURN_L], func(a): a.junction(TURN_L, {"signal": "none"})).has("clean_junction")], [false])
	check("looking about for nothing earns nothing", goods.call([], func(a): for i in 40: a.go(0.4, 28, {"look": ["rear", "left", "right", "shoulder_r"][i % 4]})), [])
	var off := func(secs: float, late := false) -> Callable: return func(a):
		a.x.sensible = 20.0
		a.det.set_parked("left")
		a.go(4, 0)
		if not late: a.go(secs, 0, {"look": "shoulder_r", "yaw": 80.0})
		a.go(0.6, 20)
		if late: a.go(secs, 20, {"look": "shoulder_r", "yaw": 80.0})
		a.go(5, 20)
	# Put back on the road after "Resume" or "Retry this bit": that is not pulling out from the kerb.
	var back := func(parked: bool) -> Callable: return func(a):
		var k = load("res://coach/coach.gd").new()
		k.ledger = a.led
		k.detectors = a.det
		k.examiner = load("res://coach/script.gd").new()
		k.examiner.setup(a.det, {"events": [], "length": 4000.0}, {})
		k.adapter = load("res://coach/adapter.gd").new()
		k.hotspots = load("res://coach/hotspots.gd").new()
		var saved: Dictionary = k.save_state()
		saved.detectors.merge({"parked": parked, "side": "left"}, true)
		k.load_state(saved)
		k.free()
		a.go(2, 0)
		a.go(8, 20, {"sensible": 20.0})
	check("resumed out on the road", goods.call([], back.call(false), 0.0), [])
	check("resumed while pulled up at the kerb, no look", goods.call([], back.call(true), 0.0), ["move_off_safely/none/serious"])
	# Put down 5 m from the turn: there was no time for a long signal. Driving up to it and signalling there is late.
	var short := func(from: float) -> Array:
		var a = Sim.new([TURN_L], from, 0.0)
		a.go(1, 0)
		while a.s < 330.0: a.one(12, {"ind": -1 if a.s >= 295.0 and a.s < 312.0 else 0})
		return a.done().filter(func(x): return x.begins_with("signals"))
	check("put down close to a turn, signals at once", short.call(295.0), [])
	var gave_up = Sim.new([TURN_L], 255.0, 10.0)
	while gave_up.s < 330.0: gave_up.one(12, {"ind": -1 if gave_up.s < 280.0 else 0})
	check("put down close, signals and cancels before the line", gave_up.done().filter(func(x): return x.begins_with("signals")), ["signals_necessary/dropped/driving"])
	check("drives up to the turn, signals just as late", short.call(150.0), ["signals_timed/late/driving"])
	# A mirror check that was praised is not marked missing a moment later. One that never happened still is.
	var twice := func(praised: bool) -> Array:
		var a = Sim.new([], 0.0, 28.0)
		a.go(8, 28)
		if praised: a.det._praised["mirror/j"] = true
		a.det._mirror("mirrors_signal", "j", a.t)
		return a.done()
	check("mirror check praised, then judged again", twice.call(true), [])
	check("mirror check never made", twice.call(false), ["mirrors_signal/none/driving"])
	check("a 0.17 s glimpse counts", goods.call([], off.call(0.17), 0.0), ["blind_spot"])
	check("a 0.07 s flick does not", goods.call([], off.call(0.07), 0.0), ["move_off_safely/none/serious"])
	check("the same glimpse after moving earns nothing", goods.call([], off.call(0.17, true), 0.0), ["move_off_safely/late/driving"])
	check("no praise when head tracking is not ready", goods.call([TURN_L], func(a): a.x.look_ok = false; a.junction(TURN_L)), [])
	check("waiting for someone at a zebra is praised", goods.call([ZEBRA], func(a):
		a.x.look = "rear"
		a.x.peds = {"z": "crossing"}
		a.to(265, 26)
		a.to(296, 8)
		a.go(6, 0, {"blocked": true})
		a.x.peds = {"z": "none"}
		a.go(8, 25)), ["mirror", "mirror", "gave_way"])
	check("staying in the wrong lane safely never fails you", [goods.call([RB], func(a): a.x.merge({"lane": "right", "lanes": 2}, true); a.junction(RB)).filter(func(x): return x.contains("serious"))], [[]])
	c("pulls out from the kerb in front of a car behind", ["move_off_safely/conflict/serious"], func(a):
		a.det.set_parked("left")
		a.go(4, 0)
		a.go(0.5, 0, {"look": "shoulder_r"})
		a.go(1.5, 20, {"sensible": 20.0})
		a.go(1.0, 20, {"sensible": 20.0, "conflicts": [{"id": 3, "kind": "behind", "by": "other", "decel": 4.6}]}), [], 0.0)
	c("car behind brakes, nothing to do with you", [], func(a): a.go(12, 28); a.go(1.0, 28, {"conflicts": [{"id": 3, "kind": "behind", "by": "other", "decel": 4.6}]}))
	c("late for someone on a zebra: one fault", ["pedestrian_crossings/crossing/serious"], func(a):
		a.x.look = "rear"
		while a.s < 340.0: a.one(28, {"peds": {"z": "crossing" if a.s > 240.0 and a.s < 306.0 else "none"}, "hazards": [{"id": "ped:z", "kind": "stepout", "event": "z", "on": a.s > 240.0 and a.s < 300.0}] if a.s > 240.0 else []}), [ZEBRA])
	c("reacts late and hits it: one fault", ["eta/collision/dangerous"], func(a):
		a.x.look = "rear"
		a.go(3.0, 28, {"hazards": [{"id": 1, "kind": "slowing", "on": true}]})
		a.one(28, {"hazards": [{"id": 1, "kind": "slowing", "on": true}], "bump": {"kind": "vehicle", "speed": 6.0}})
		a.go(1.0, 5, {"hazards": [{"id": 1, "kind": "slowing", "on": false}]}))
	for q in [[true, 0.5, ["move_off_control/rollback/driving"]], [true, 0.15, []], [false, 0.5, []]]:
		c("rolls back %.2f m, car %s" % [q[1], "can roll" if q[0] else "has hill hold"], q[2], func(a):
			if q[0]: a.led.heads.move_off_control.detect = "partly"
			a.x.blocked = true
			a.go(2, 0)
			a.pull = 9.0
			a.brake = 9.0
			a.go(q[1] / 0.45, -1.0)
			a.go(2, 0), [], 0.0)


func lights_and_crossings() -> void:
	var st := func(fn: Callable) -> Callable: return func(a, d, _k): a.x.signals = {"7": fn.call(d)}
	j("green light", LIGHTS, {"roll": 28.0, "each": st.call(func(_d): return "green")}, [])
	j("red light run", LIGHTS, {"roll": 9.0, "each": st.call(func(_d): return "red")}, ["lights/red/serious"])
	j("red light obeyed", LIGHTS, {"stop": 6.0, "stop_with": {"signals": {"7": "red"}, "blocked": true}, "each": func(a, _d, _k): a.x.signals = {"7": "red" if a.t < 28.0 and a.v > 0.0 and not a.x.has("went") else "green"}; if a.v < 0.05: a.x.went = true}, [])
	j("goes on red and amber", LIGHTS, {"roll": 9.0, "each": st.call(func(d): return "red" if d > 10.0 else "redamber")}, ["lights/red/serious"])
	j("amber, could have stopped", LIGHTS, {"roll": 28.0, "each": st.call(func(d): return "green" if d > 50.0 else "amber")}, ["lights/amber/driving"])
	j("amber, too close to stop", LIGHTS, {"roll": 28.0, "each": st.call(func(d): return "green" if d > 15.0 else "amber")}, [])
	j("sits at green", LIGHTS, {"stop": 8.0, "stop_with": {"signals": {"7": "green"}}, "each": st.call(func(_d): return "green")}, ["progress_hesitation/green/driving"])
	c("stops over the line", ["lights/over/driving"], func(a):
		a.x.signals = {"7": "red"}
		a.x.look = "rear"
		a.x.blocked = true
		a.to(290, 10)
		a.to(300.5, 5)
		a.go(4, 0)
		a.x.signals = {"7": "green"}
		a.x.blocked = false
		a.go(12, 25), [LIGHTS])
	var walk := func(state: String, from: float) -> Callable: return func(a):
		a.x.look = "rear"
		while a.s < 340.0: a.one(26, {"peds": {"z": state if 300.0 - a.s < from else "none"}})
	c("zebra empty", [], walk.call("none", 0.0), [ZEBRA])
	c("zebra, person on it", ["pedestrian_crossings/crossing/serious"], walk.call("crossing", 80.0), [ZEBRA])
	c("zebra, person waiting", ["pedestrian_crossings/waiting/driving"], walk.call("waiting", 80.0), [ZEBRA])
	c("zebra, steps out at the last moment", [], walk.call("crossing", 8.0), [ZEBRA])
	c("zebra, stops and waits", [], func(a):
		a.x.look = "rear"
		a.x.peds = {"z": "crossing"}
		a.to(265, 26)
		a.to(296, 8)
		a.go(6, 0, {"blocked": true})
		a.x.peds = {"z": "none"}
		a.go(8, 25), [ZEBRA])
	for q in [[0.8, "red", ["lights/over/driving"]], [3.0, "red", ["lights/over/driving"]], [0.8, "green", []], [4.0, "green", ["pedestrian_crossings/stopped_on/driving"]]]:
		c("lit crossing, stops %.1f m past the line at %s" % [q[0], q[1]], q[2], func(a):
			a.x.look = "rear"
			while a.s < 299.9 + q[0] and a.t < 90.0: a.one(clampf((300.0 + q[0] - a.s) * 0.8, 1.0, 20.0), {"signals": {"L": q[1]}})
			a.brake = 5.0
			a.go(4, 0, {"signals": {"L": q[1]}, "blocked": true})
			a.go(8, 20, {"signals": {"L": "green"}}), [{"id": "x", "kind": "crossing", "type": "signal", "s": 300.0, "sLine": 300.0, "stop_id": "L", "turn": "ahead", "control": "signals"}])
	c("stops on the crossing", ["pedestrian_crossings/stopped_on/driving"], func(a):
		a.x.look = "rear"
		a.to(240, 28)
		a.to(290, 15)
		a.to(302, 5)
		a.go(4, 0, {"blocked": true})
		a.go(9, 28), [ZEBRA])


func others() -> void:
	for k in [["meeting", "judge_meeting"], ["overtake", "judge_overtaking"], ["lane", "position_lane"]]:
		for d in [[1.0, ""], [2.5, "serious"], [4.5, "dangerous"]] if k[0] == "meeting" else [[1.0, ""], [2.5, "driving"], [4.5, "serious"]]:
			c("%s, other slows %.1f" % [k[0], d[0]], [] if d[1] == "" else ["%s/conflict/%s" % [k[1], d[1]]], func(a): a.go(2, 28, {"conflicts": [{"id": 5, "kind": k[0], "by": "player", "decel": d[0]}]}))
	c("collision with a wall", ["eta/collision/dangerous"], func(a):
		a.one(28, {"bump": {"kind": "solid", "speed": 5.0}})
		a.go(1, 28))
	c("hit while stationary", [], func(a):
		a.x.blocked = true
		a.one(0, {"bump": {"kind": "vehicle", "speed": 0.4}})
		a.go(2, 0), [], 0.0)
	for q in [["stopped, and a car turns into us", 0.0, 3.0, []], ["still rolling when we hit a car", 12.0, 3.0, ["eta/collision/dangerous"]]]:
		c(q[0], q[3], func(a):
			a.x.blocked = true
			a.go(3, q[1])
			a.one(q[1], {"bump": {"kind": "vehicle", "speed": q[2]}})
			a.go(2, 0), [], q[1])
	# Standing still is no excuse when you stopped somewhere dangerous, or rolled back.
	var stood := func(more: Dictionary, roll := 0.0) -> Callable: return func(a):
		a.x.blocked = true
		a.go(3, 0, more)
		if roll > 0.0:
			a.pull = 9.0
			a.brake = 9.0
			a.go(roll, -1.0, more)
			a.go(0.2, 0, more)
		a.one(0, {"bump": {"kind": "vehicle", "speed": 3.0}}.merged(more))
		a.go(2, 0, more)
	var hit := ["eta/collision/dangerous"]
	c("stopped on the wrong side of the road, and hit", hit, stood.call({"wrong_side": 0.9}), [], 0.0)
	c("stopped right behind a queue, and hit", [], stood.call({"lead": {"id": 9, "gap": 3.0, "v": 0.0}}), [], 0.0)
	c("out round a parked car, hit, nobody says who should wait", [], stood.call({"wrong_side": 0.9, "parked": [{"id": 1, "clear": 1.0, "room": true}]}), [], 0.0)
	check("rolls back into the car behind", (func():
		var a = Sim.new([], 0.0, 0.0)
		stood.call({}, 1.6).call(a)
		return a.done().filter(func(q): return q.begins_with("eta"))).call(), hit)
	var gentle = Sim.new([], 0.0, 0.0)
	gentle.x.blocked = true
	gentle.go(2, 0)
	gentle.pull = 9.0
	gentle.go(1.6, -0.9)
	gentle.one(-0.9, {"bump": {"kind": "vehicle", "speed": 0.4}})
	gentle.go(2, 0)
	gentle.done()
	check("rolls back slowly and touches the car behind: certain", [gentle.led.count("dangerous"), gentle.led.verdict()], [1, "fail"])
	var mouth := func(past: float, more := {}) -> Array:
		var a = Sim.new([TURN_L], 270.0, 14.0)
		a.x.ind = -1
		a.x.look = "right"
		a.x.yaw = 60.0
		a.brake = 6.0
		a.to(float(TURN_L.sLine) + past - 1.3, 9)
		a.x.blocked = true
		a.go(3, 0, more)
		a.one(0, {"bump": {"kind": "vehicle", "speed": 4.0}}.merged(more))
		a.go(2, 0, more)
		return a.done().filter(func(q): return q.begins_with("eta"))
	check("stopped across the junction mouth, and hit", mouth.call(5.0), hit)
	check("stopped there in a queue, and hit", mouth.call(5.0, {"lead": {"id": 9, "gap": 3.0, "v": 0.0}}), [])
	check("waiting behind the give-way line, and hit", mouth.call(-2.0), [])
	for q in [[0.0, true], [6.0, false]]:
		var ad = load("res://coach/adapter.gd").new()
		var town := Node.new()
		var code := GDScript.new()
		code.source_code = "extends Node\nvar traffic: Node\nvar cars := []"
		code.reload()
		town.set_script(code)
		town.traffic = town
		town.cars = [{"id": 7, "v": q[0]}]
		var other := Node.new()
		other.add_to_group("traffic")
		other.set_meta("car_id", 7)
		ad.world = town
		ad._on_bump(other, 4.0)
		check("the car we touched was doing %d m/s" % q[0], [ad._bump.get("still", null)], [q[1]])
		other.free(); town.free()
	# Someone swings across the road: brakes hard at once, or carries on into them.
	var across := func(slow: float, hz: Dictionary, more := {}) -> Callable: return func(a):
		a.x.look = "rear"
		a.brake = 7.0
		a.go(0.3, 28, {"hazards": [hz]})
		a.go(1.3, slow, {"hazards": [hz], "conflicts": [{"id": 5, "kind": "lane", "by": "other", "decel": 5.0}]}.merged(more))
		a.one(slow, {"hazards": [hz], "bump": {"kind": "vehicle", "speed": 3.0}}.merged(more))
		a.go(2, 0, {"hazards": [{"id": 1, "kind": hz.kind, "on": false}]})
	var out := {"id": 1, "kind": "pullout", "on": true}
	c("cut up, braked at once and hard", [], across.call(2.0, out))
	c("cut up, but never braked", ["eta/collision/dangerous"], across.call(28.0, out))
	c("cut up, but braked too late", ["eta/collision/dangerous"], func(a):
		a.x.look = "rear"
		a.brake = 7.0
		a.go(1.6, 28, {"hazards": [out]})
		a.go(1.7, 0, {"hazards": [out]})
		a.one(0, {"hazards": [out], "bump": {"kind": "vehicle", "speed": 3.0}})
		a.go(2, 0, {"hazards": [{"id": 1, "kind": "pullout", "on": false}]}))
	c("ran into the back of a slowing car", ["eta/collision/dangerous"], across.call(2.0, {"id": 1, "kind": "slowing", "on": true}))
	c("braked hard, but was on the wrong side", ["eta/collision/dangerous"], across.call(2.0, out, {"wrong_side": 0.9}))
	c("ran a red light and hit someone", ["lights/red/serious", "eta/collision/dangerous"], func(a):
		a.x.look = "rear"
		a.x.signals = {"9": "red"}
		a.to(306, 26)
		a.one(26, {"conflicts": [{"id": 5, "kind": "lane", "by": "other", "decel": 6.0, "hit": true}]})
		a.brake = 8.0
		a.go(1.6, 0)
		a.one(0, {"bump": {"kind": "vehicle", "speed": 5.0}})
		a.go(1, 0), [{"id": "z", "kind": "crossing", "type": "signal", "s": 300.0, "sLine": 300.0, "stop_id": "9"}])
	c("brakes hard for a car that cuts in", [], func(a):
		a.x.look = "rear"
		a.brake = 7.0
		a.one(28, {"conflicts": [{"id": 5, "kind": "lane", "by": "other", "decel": 3.0}]})
		a.go(1, 8))
	c("brakes hard for nothing", ["control_footbrake/harsh/driving"], func(a):
		a.x.look = "rear"
		a.brake = 7.0
		a.go(1, 8))
	c("passes parked car, good gap", [], func(a): a.go(1, 28, {"parked": [{"id": 1, "clear": 1.0, "room": true}]}))
	c("passes parked car, close", ["clearance/close/driving"], func(a): a.go(1, 28, {"parked": [{"id": 1, "clear": 0.45, "room": true}]}))
	c("passes parked car, very close", ["clearance/close/serious"], func(a): a.go(1, 28, {"parked": [{"id": 1, "clear": 0.15, "room": true}]}))
	c("passes parked car, no room to do better", [], func(a): a.go(1, 28, {"parked": [{"id": 1, "clear": 0.45, "room": false}]}))
	c("hits parked car: one fault", ["clearance/hit/dangerous"], func(a):
		a.go(0.5, 28, {"parked": [{"id": 1, "clear": 0.0, "room": true}]})
		a.one(28, {"bump": {"kind": "parked", "speed": 5.0}})
		a.go(1, 28))
	c("follows at two seconds", [], func(a): a.go(15, 28, {"lead": {"id": 9, "gap": 25.0, "v": 28.0}}))
	c("follows at one and a half", [], func(a): a.go(15, 28, {"lead": {"id": 9, "gap": 18.8, "v": 28.0}}))
	c("follows at one second", ["following/close/driving"], func(a): a.go(15, 28, {"lead": {"id": 9, "gap": 12.5, "v": 28.0}}))
	c("tailgates", ["following/close/serious"], func(a): a.go(15, 28, {"lead": {"id": 9, "gap": 6.0, "v": 28.0}}))
	c("car cuts in, then gap opens", [], func(a):
		a.x.look = "rear"
		a.go(4, 28, {"lead": {"id": 9, "gap": 10.0, "v": 28.0}})
		a.go(6, 25, {"lead": {"id": 9, "gap": 24.0, "v": 28.0}}))
	c("wet, dry-road gap", ["following/close/driving"], func(a): a.go(15, 28, {"wet": true, "lead": {"id": 9, "gap": 25.0, "v": 28.0}}))
	var haz := func(kind: String, wait: float, br: float) -> Callable: return func(a):
		a.x.look = "rear"
		a.brake = br
		a.go(wait, 28, {"hazards": [{"id": 1, "kind": kind, "on": true}]})
		a.go(3, 12, {"hazards": [{"id": 1, "kind": kind, "on": true}]})
		a.go(3, 12, {"hazards": [{"id": 1, "kind": kind, "on": false}]})
		a.go(6, 28)
	c("hazard, good reaction", [], haz.call("pullout", 0.6, 3.0))
	c("hazard, quick hard stop is right", [], haz.call("stepout", 0.6, 7.5))
	c("hazard, late", ["awareness/late/driving"], haz.call("pullout", 3.0, 3.0))
	c("hazard, late and sudden", ["awareness/sudden/driving"], haz.call("pullout", 1.8, 7.5))
	c("bus signal ignored", ["road_users/late/driving"], haz.call("signal_bus", 3.0, 3.0))


## A narrow place at 300 m, as traffic reports it. how: on, wait (stops at 280 for some seconds), late, poke (pulls out and stops).
## m: overrides for the record once we are in it. conf = braking traffic reports.
func meet(a: RefCounted, how: String, m := {}) -> void:
	var q := {"id": "meet1:5", "pin": 1, "priority": "other", "dist": 0.0, "in": false, "entered": false, "clear": false, "clear_in": false, "seen": true, "could_wait": true,
		"held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "oncoming": {"id": 40, "gap": 30.0, "v": 20.0, "yield": false}}
	for k in ["priority", "seen", "clear"]: if m.has(k): q[k] = m[k]
	var still := 0.0
	var n := 0
	while a.s < 345.0 and n < 1500:
		n += 1
		var goal := 20.0
		a.brake = 5.0 if how == "poke" else 2.0
		if how in ["wait", "late"] and a.s > (256.0 if how == "wait" else 274.0) and still < 5.0:
			goal = 0.0
			if how == "late": a.brake = 5.5
		if how == "poke" and a.s > 290.0 and still < 9.0: goal = 0.0
		if absf(a.v) < 0.1: still += Sim.DT
		if still >= 4.0 and how != "poke": q.clear = true
		q.dist = 284.0 - a.s
		if m.has("seen_from"): q.seen = q.dist < m.seen_from
		if q.dist < 0.0 and not q.entered:
			q.entered = true
			q.clear_in = q.clear
			if not q.clear: q.oncoming = {"id": 40, "gap": 12.0, "v": 9.0, "yield": false}
			for k in m: if q.has(k): q[k] = m[k]
			q.held = q.by != ""
			q.held_id = 40
		var k := {"oncoming": 20.0, "wrong_side": 0.9 if q.entered else 0.0, "look": "rear" if int(a.t * 2.0) % 3 == 0 else "", "kerb_gap": 2.0, "blocked": still > 0.0 and not q.clear and how == "wait"}
		if m.has("faced"):
			k.stopped_for = m.faced and absf(a.v) < 0.3
			q.by = "player" if still > 5.0 else ""      # as the real rule does it: 5 s after stopping
		if a.s < 330.0: k.meet = q
		elif not q.has("sent"):
			q.sent = true
			k.met = [q]
		if m.has("conf") and q.entered and a.s < 292.0: k.conflicts = [{"id": 40, "kind": m.get("kind", "meeting"), "by": m.get("conf_by", "player"), "decel": m.conf}]
		if m.has("stop") and n == 1: a.det.ask_stop("st")
		if m.has("breaking"): k.breaking = {"40": m.breaking}
		a.one(goal, k)
	a.go(4, 20)

func meeting() -> void:
	var cs := func(name: String, want: Array, how: String, m := {}, praised := false) -> void:
		c("meeting: " + name, want, func(a):
			a.s = 200.0
			meet(a, how, m)
			check("meeting: " + name + " (praise)", [a.goods.any(func(q): return q[0] == "gave_way")], [praised]), [], 20.0)
	var S := ["judge_meeting/conflict/serious"]
	var D := ["judge_meeting/conflict/dangerous"]
	var went := {"by": "player", "why": "went"}
	c("meeting: they only came into view just before the gap", [], func(a):
		a.s = 200.0
		meet(a, "late", {"seen_from": 14.0}), [], 20.0)
	cs.call("nobody coming", [], "on", {"clear": true})
	cs.call("drives on, they have to stop", S, "on", went)
	cs.call("drives on, they brake hard", D, "on", with(went, {"conf": 4.5}))
	cs.call("pulls out and stops nose to nose", S, "poke", went)
	cs.call("same, while asked to pull up: no kerb mark", S, "poke", with(went, {"stop": 1}))
	cs.call("same, and traffic reports gentle braking too: one fault", S, "poke", with(went, {"conf": 2.8}))
	cs.call("same, just after a roundabout: still one fault", S, "poke", with(went, {"conf": 2.8, "kind": "emerge"}))
	cs.call("went when clear, stopped because a car came nose to nose", [], "poke", {"by": "player", "why": "stopped", "clear": true, "clear_in": true, "faced": true})
	cs.call("went when clear, stopped there for nothing", S, "poke", {"by": "player", "why": "stopped", "clear": true, "clear_in": true, "faced": false})
	cs.call("went when clear, then stopped in the gap", S, "poke", {"by": "player", "why": "stopped", "clear": true, "clear_in": true})
	# Certain or not: only a certain one may end a test.
	var sure := func(how: String, m: Dictionary) -> Array:
		var a = Sim.new([], 0.0, 20.0)
		a.s = 200.0
		meet(a, how, m)
		a.done()
		return [[a.led.count("serious") + a.led.count("dangerous"), a.led.verdict(), not a.led.ends_test().is_empty()]]
	check("meeting: waited, then went, blamed: written down as not sure", sure.call("wait", went), [[1, "unsure", false]])
	check("meeting: drives straight on: certain, ends the test", sure.call("on", went), [[1, "fail", true]])
	check("meeting: waited, then went and they braked hard: certain", sure.call("wait", with(went, {"conf": 4.5})), [[1, "fail", true]])
	check("meeting: went when clear, stopped in the gap: certain", sure.call("poke", {"by": "player", "why": "stopped", "clear": true, "clear_in": true}), [[1, "fail", true]])
	var touch := func(gap: float) -> Array:
		var a = Sim.new([], 0.0, 28.0)
		a.x.look = "rear"
		a.go(4, 28)
		a.one(28, {"bump": {"kind": "vehicle", "speed": 6.0}, "lead": {"id": 9, "gap": gap, "v": 0.0}})
		a.go(2, 0)
		a.done()
		return [[a.led.count("dangerous"), a.led.verdict(), not a.led.ends_test().is_empty()]]
	var still = Sim.new([], 0.0, 28.0)
	still.x.look = "rear"
	still.go(4, 28)
	still.one(28, {"bump": {"kind": "vehicle", "speed": 6.0, "still": true}})
	still.go(2, 0)
	still.done()
	check("drives into a car that was standing still: certain", [still.led.verdict()], ["fail"])
	check("runs into the car in front: certain", touch.call(0.5), [[1, "fail", true]])
	check("touches a car nobody saw coming: not sure", touch.call(60.0), [[1, "unsure", false]])
	cs.call("waits behind the parked car", [], "wait", {}, true)
	cs.call("waits, while asked to pull up", [], "wait", {"stop": 1}, true)
	cs.call("brakes late, then waits", ["judge_meeting/late/driving"], "late")
	# Two cars, one after the other (rio-10, 8175 m): each is judged from when it closed the way.
	# shut: [from, to] metres before the gap where somebody comes; brakes [at metres, how hard, down to mph].
	var two := func(shut: Array, brakes: Array) -> Callable: return func(a):
		a.s = 200.0
		var q := {"id": "meet1:5", "pin": 1, "priority": "other", "dist": 0.0, "in": false, "entered": false, "clear": true, "clear_in": true, "seen": true, "could_wait": true,
			"held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "oncoming": {}}
		var goal := 20.0
		var stood := 0.0
		for i in 1500:
			q.dist = 284.0 - a.s
			if a.s > 330.0: break
			if absf(a.v) < 0.1: stood += Sim.DT
			q.clear = stood > 3.0 or not shut.any(func(z): return q.dist < z[0] and q.dist > z[1])
			for b in brakes: if q.dist < b[0]: a.brake = b[1]; goal = b[2]
			if stood > 3.0: goal = 20.0
			if q.dist < 0.0: q.entered = true
			a.one(goal, {"meet": q, "blocked": stood > 0.0 and stood < 3.0, "look": "rear" if int(a.t * 2.0) % 3 == 0 else "", "kerb_gap": 2.0})
		a.go(4, 20)
	c("meeting: eases to 8 mph for one car, another closes the gap 2.5 m before it", [], two.call([[70.0, 14.0], [2.5, -1.0]], [[38.0, 1.5, 8.0], [2.5, 5.5, 0.0]]), [], 20.0)
	c("meeting: a jolt while stopping in a queue 43 m before the gap (rio-10, 8129 m)", [], func(a):
		a.s = 200.0
		var q := {"id": "meet1:5", "pin": 1, "priority": "other", "dist": 0.0, "in": false, "entered": false, "clear": false, "clear_in": true, "seen": true, "could_wait": true,
			"held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "oncoming": {}}
		for i in 1500:
			q.dist = 284.0 - a.s
			if a.s > 330.0: break
			q.clear = a.t > 22.0
			q.entered = q.dist < 0.0
			a.brake = 6.0 if a.v < 1.6 else 2.0
			a.one(0.0 if a.s > 222.0 and a.t < 22.0 else 20.0, {"meet": q, "blocked": a.t < 22.0, "look": "rear" if int(a.t * 2.0) % 3 == 0 else "", "kerb_gap": 2.0})
		a.go(4, 20), [], 20.0)
	c("meeting: a second car closes it in good time, brakes late", ["judge_meeting/late/driving"], two.call([[80.0, 60.0], [35.0, -1.0]], [[8.5, 5.5, 0.0]]), [], 20.0)
	c("meeting: brakes late for the first, the second is no excuse", ["judge_meeting/late/driving"], two.call([[80.0, 7.0], [5.0, -1.0]], [[12.0, 5.5, 8.0], [6.0, 1.5, 0.0]]), [], 20.0)
	cs.call("their parked car, they held us up", [], "poke", {"by": "other", "priority": "player"})
	cs.call("could not be seen in time", [], "on", {"by": "other", "seen": false})
	cs.call("same, and traffic saw braking", [], "on", {"by": "other", "seen": false, "conf": 4.5})
	cs.call("they are breaking a rule", [], "on", with(went, {"breaking": "speeding"}))
	c("waits just after a roundabout, an oncoming car brakes: not yours", [], func(a):
		a.x.look = "rear"
		var q := {"id": "meet1:9", "pin": 1, "priority": "other", "dist": 4.0, "in": false, "entered": false, "clear": false, "clear_in": true, "seen": true, "could_wait": true,
			"held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "oncoming": {"id": 41, "gap": 5.0, "v": 9.0, "yield": false}}
		a.go(3, 0, {"meet": q, "blocked": true})
		a.go(1, 0, {"meet": q, "blocked": true, "conflicts": [{"id": 40, "kind": "emerge", "by": "player", "decel": 9.0, "turn": 142}]})
		a.go(5, 20))
	c("over the centre line, they have to wait", S, func(a):
		var q := {"id": "meet-1:9", "pin": -1, "priority": "other", "dist": 0.0, "in": true, "entered": true, "clear": false, "clear_in": true, "seen": true, "could_wait": false,
			"held": true, "held_s": 1.0, "held_id": 40, "by": "player", "why": "wrong_side", "stopped_s": 1.0, "oncoming": {}}
		a.x.look = "rear"
		a.go(2, 4, {"meet": q, "wrong_side": 1.0, "oncoming": 8.0})
		a.go(0.1, 4, {"met": [q]})
		a.go(5, 20))
	c("rammed a waiting car after pulling out: one fault", D, func(a):
		a.x.look = "rear"
		var q := {"id": "meet1:9", "pin": 1, "priority": "other", "dist": -3.0, "in": true, "entered": true, "clear": false, "clear_in": false, "seen": true, "could_wait": true,
			"held": true, "held_s": 1.0, "held_id": 40, "by": "player", "why": "went", "stopped_s": 0.0, "oncoming": {}}
		a.go(1, 10, {"meet": q})
		a.one(10, {"meet": q, "bump": {"kind": "vehicle", "id": 40, "speed": 4.0}})
		a.go(1, 10, {"meet": q})
		a.go(0.1, 10, {"met": [q]}))
	c("held up nose to nose is not pulling up", [], func(a):
		a.det.ask_stop("st")
		a.x.look = "rear"
		a.go(14, 0, {"oncoming": 4.0, "wrong_side": 1.2, "kerb_gap": 2.5})
		a.go(8, 20))
	c("gives way, then sits there a while: not a pull-up", [], func(a):
		a.det.ask_stop("st")
		a.x.look = "rear"
		a.go(12, 0, {"blocked": true, "stop_bad": "junction"})
		a.go(20, 0, {"stop_bad": "junction"})
		a.go(8, 20))
	c("gives way, then signals left and pulls up there", ["normal_stop/place/driving"], func(a):
		a.det.ask_stop("st")
		a.x.look = "rear"
		a.go(12, 0, {"blocked": true, "stop_bad": "junction"})
		a.go(5, 0, {"stop_bad": "junction", "ind": -1}))
	c("a real stop far out is still marked", ["normal_stop/far/driving"], func(a):
		a.det.ask_stop("st")
		a.x.look = "rear"
		a.go(10, 0, {"kerb_gap": 1.4}))
	# Asked to pull up just before a narrow place: that braking is not "late to give way".
	for empty in [false, true]:
		c("brakes hard to pull up when asked, then drives on past the parked car, %s" % ("nobody coming while parked" if empty else "someone coming"), [], func(a):
			a.x.look = "rear"
			var m := {"id": "m:1", "pin": 1, "priority": "other", "dist": 60.0, "in": false, "entered": false, "clear": false, "clear_in": false, "seen": true, "could_wait": true, "held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "oncoming": {"id": 40, "gap": 60.0, "v": 9.0, "yield": false}}
			a.go(3, 28)
			a.det.ask_stop("st")
			a.brake = 5.0
			a.go(1, 28, {"meet": m, "ind": -1})
			m.dist = 14.0
			var car: Dictionary = m.oncoming
			if empty: m.oncoming = {}
			a.go(3, 0, {"meet": m, "ind": -1, "kerb_gap": 0.2})
			a.go(17, 0, {"meet": m, "kerb_gap": 0.2})
			for q in ["shoulder_r", "right"]: a.go(0.7, 0, {"meet": m, "look": q, "yaw": 100.0})
			a.go(2.5, 12, {"meet": m})
			m.entered = true
			m.clear_in = true
			a.go(2, 12, {"meet": m})
			a.go(5, 28, {"met": [], "meet": {}}), [], 28.0)
	# Lights on the way to a roundabout do not hide that it needs the right-hand lane.
	for r in ["right", "left"]:
		var way := [{"id": "x", "kind": "crossing", "type": "signal", "s": 700.0, "sLine": 700.0, "turn": "ahead", "control": "signals"}, with(RB, {"s": 740.0, "sLine": 740.0, "sPrev": 770.0, "sExit": 792.0, "lane": r, "turn": "right" if r == "right" else "ahead"})]
		c("right-hand lane for the last 400 m, the roundabout after the lights wants the %s one" % r, [] if r == "right" else ["position_lane/right/driving"], func(a):
			a.x.look = "rear"
			a.to(440.0, 30, {"lane": "right", "lanes": 2, "limit": 40, "sensible": 30.0}), way, 30.0)



## One rider. al = centre to centre ahead at the start. at.call(a, r) may change it each tick.
## The car went on by itself: headset off, or both controllers out of sight.
func alone() -> void:
	var gone := func(told: bool, early := false) -> Callable: return func(a):
		a.x.look = "rear"
		a.go(5, 28)
		if early:
			a.one(28, {"bump": {"kind": "solid", "speed": 5.0}})
			a.go(0.5, 28)
		var since: float = a.t
		if not early: a.go(0.5, 28)
		a.go(0.6 if not early else 0.2, 28, {"kerb": 1.0, "wheels_up": 2, "lat": -2.0})
		a.go(0.6 if not early else 0.2, 20, {"wheels_up": 2, "bump": {"kind": "solid", "speed": 6.0}, "lat": -2.0})
		if told:
			a.led.forget(since)
			a.det.nobody_drove()
		a.go(3, 8, {"wheels_up": 2, "lat": -2.0})
		a.go(5, 25)
	c("nobody drove: kerb and crash are not marked", [], gone.call(true))
	c("the same with somebody driving", ["control_steering/mount/serious", "eta/collision/dangerous", "position_normal/off/driving"], gone.call(false))
	c("nobody drove, but the crash before that was theirs", ["eta/collision/dangerous"], gone.call(true, true))
	for d in [100.0, 20.0]:
		c("nobody drove %d m before a junction, then rolls over the stop line" % d, ["signs/stop/serious"] if d > 40.0 else [], func(a):
			var e := with(TURN_L, {"control": "stop"})
			a.x.look = "rear"
			a.to(300.0 - d, 25)
			a.det.nobody_drove()
			a.x.ind = -1 if d > -92.0 else 0
			a.to(290.0, 11, {"yaw": 45.0, "look": "right"})
			a.to(330.0, 6, {"yaw": -45.0, "look": "left"}), [with(TURN_L, {"control": "stop"})])


func ride(a: RefCounted, secs: float, goal: Variant, r0: Dictionary, each := Callable()) -> void:
	var r := {"id": 9, "kind": "cycle", "ahead": 30.0, "side": -2.4, "clear": 1.6, "v": 12.0, "way": "same", "moved": 0.0}
	r.merge(r0, true)
	for i in int(secs / Sim.DT):
		r.ahead += (r.v * 0.44704 - a.v) * Sim.DT
		r.gap = absf(r.ahead) - 2.1 - 0.9
		var k := {"riders": [r.duplicate()]}
		if each.is_valid(): each.call(a, r, k)
		k.riders = [r.duplicate()]
		a.one(goal.call(a, r) if goal is Callable else goal, k)

func riders() -> void:
	var cs := func(name: String, want: Array, run: Callable, praise: Variant = null, ev := [], mph := 20.0) -> void:
		c("rider: " + name, want, func(a):
			a.x.look = "rear"
			run.call(a)
			if praise != null: check("rider: " + name + " (praise)", [a.goods.any(func(q): return q[0] == "rider")], [praise]), ev, mph)
	cs.call("passes with 1.6 m", [], func(a): ride(a, 14, 20, {}), true)
	cs.call("passes with 1.2 m", ["judge_overtaking/rider/driving"], func(a): ride(a, 14, 20, {"clear": 1.2}), false)
	cs.call("passes with 0.6 m", ["judge_overtaking/rider/serious"], func(a): ride(a, 14, 20, {"clear": 0.6}), false)
	cs.call("cyclist wobbles towards you", [], func(a): ride(a, 14, 20, {}, func(_a, r, _k):
		if r.ahead < 1.0 and r.ahead > -1.5:
			r.clear = 0.9
			r.moved = 0.7), true)
	cs.call("waits behind, then passes well", [], func(a):
		ride(a, 9, 12, {"ahead": 14.0})
		ride(a, 8, 24, {"ahead": 14.0}), true)
	cs.call("waits behind until they turn off", [], func(a):
		ride(a, 9, 12, {"ahead": 14.0})
		a.go(5, 20), true)
	cs.call("sits on their back wheel", ["following/rider/driving"], func(a): ride(a, 8, 12, {"ahead": 6.5}), false, [], 12.0)
	cs.call("cyclist filters past in a queue", [], func(a):
		a.x.blocked = true
		ride(a, 6, 3, {"ahead": -14.0, "clear": 0.7})
		ride(a, 4, 8, {"ahead": 3.5, "clear": 0.7, "v": 2.0}, func(_a, _r, k): k.lead = {"id": 3, "gap": 4.0, "v": 5.0}), null, [], 3.0)
	cs.call("oncoming cyclist", [], func(a): ride(a, 5, 20, {"way": "oncoming", "clear": 0.8, "side": 2.5, "v": -12.0}))
	cs.call("motorbike passed with 1.2 m", [], func(a): ride(a, 14, 24, {"kind": "motorbike", "clear": 1.2, "v": 14.0}), true, [], 24.0)
	cs.call("motorbike passed with 0.7 m", ["judge_overtaking/rider/driving"], func(a): ride(a, 14, 24, {"kind": "motorbike", "clear": 0.7, "v": 14.0}), false, [], 24.0)
	cs.call("motorbike passed with 0.3 m", ["judge_overtaking/rider/serious"], func(a): ride(a, 14, 24, {"kind": "motorbike", "clear": 0.3, "v": 14.0}), false, [], 24.0)
	cs.call("moves out without a mirror", ["mirrors_direction/none/driving"], func(a):
		a.x.look = ""
		ride(a, 14, 20, {}, func(_a, _r, k): k.sideways = 1.2))
	cs.call("moves out with a mirror", [], func(a): ride(a, 14, 20, {}, func(_a, _r, k): k.sideways = 1.2), true)
	# Held a few metres in front of them for a while: no room to pull in yet. Or we are long past and stay out.
	var stay := func(held: bool) -> Callable: return func(a):
		ride(a, 9.3, 20, {}, func(_a, r, k): if r.ahead < 20.0: k.lat = 1.6)
		ride(a, 12, 12 if held else 20, {"ahead": -4.0}, func(_a, _r, k): k.lat = 1.6)
		a.go(8, 20)
	cs.call("just past them, no room to pull back in yet", [], stay.call(true))
	cs.call("long past them and still out", ["position_normal/off/driving"], stay.call(false))
	cs.call("over the centre line to give room", [], func(a): ride(a, 14, 20, {}, func(_a, r, k): if absf(r.ahead) < 20.0:
		k.wrong_side = 1.0
		k.lat = 1.6))
	c("rider: wide on a roundabout to pass a cyclist", [], func(a):
		a.x.riders = []
		a.junction(RB, {"each": func(b, d, _k):
			b.x.lat = 1.7 if d < -5.0 and d > -40.0 else 0.0
			b.x.riders = [{"id": 9, "kind": "cycle", "ahead": 18.0, "side": -2.6, "clear": 1.6, "gap": 15.0, "v": 12.0, "way": "same", "moved": 0.0}] if d < 0.0 and d > -45.0 else []}), [RB])
	cs.call("over a solid line, slow cyclist", [], func(a): ride(a, 14, 20, {"v": 9.0}, func(_a, r, k): if absf(r.ahead) < 0.2: k.breach = {"id": "1", "type": "solid_line"}))
	cs.call("over a solid line, cyclist at 14 mph", ["markings/solid/serious"], func(a): ride(a, 14, 20, {"v": 14.0}, func(_a, r, k): if absf(r.ahead) < 0.2: k.breach = {"id": "1", "type": "solid_line"}))
	cs.call("cut in and they brake", ["judge_overtaking/conflict/serious"], func(a): ride(a, 14, 20, {}, func(_a, r, k): if r.ahead < -3.0 and r.ahead > -6.0: k.conflicts = [{"id": 9, "kind": "cyclist", "by": "player", "decel": 3.9}]))
	cs.call("slow behind a cyclist is not too slow", [], func(a): ride(a, 30, 12, {"ahead": 16.0}), null, [], 12.0)
	# Turning left with a cyclist going ahead.
	var left := func(at: float, hook: float, rule := "") -> Callable: return func(a):
		var r := {"id": 9, "kind": "cycle", "ahead": at, "side": -2.4, "clear": 1.6, "v": 10.0, "way": "same", "moved": 0.0, "gap": 9.0}
		a.junction(SIDE_L, {"each": func(b, d, _k):
			r.ahead += (r.v * 0.44704 - b.v) * Sim.DT
			r.gap = absf(r.ahead) - 3.0
			b.x.riders = [r.duplicate()]
			b.x.conflicts = [{"id": 9, "kind": "behind", "by": "other", "decel": hook, "rule": rule}] if hook > 0.0 and d < 0.0 and d > -8.0 else []})
	cs.call("turns left across a cyclist, who brakes", ["junction_obs/hook/serious"], left.call(90.0, 2.5), null, [SIDE_L], 28.0)
	cs.call("passes a cyclist, then turns left in front", ["judge_overtaking/cutoff/driving"], left.call(90.0, 0.0), null, [SIDE_L], 28.0)
	cs.call("cyclist a long way behind when you turn", [], left.call(-60.0, 0.0), null, [SIDE_L], 28.0)
	# as = what the rider does from 12 m before the line
	var with_rider := func(at: float, as_: Dictionary, e: Dictionary) -> Callable: return func(a):
		var r := {"id": 9, "kind": "cycle", "ahead": at, "side": -2.4, "clear": 1.7, "v": 10.0, "way": "same", "moved": 0.0, "gap": 9.0}
		a.junction(e, {"each": func(b, d, _k):
			r.ahead += (r.v * 0.44704 - b.v) * Sim.DT
			if d < 12.0: r.merge(as_, true)
			r.gap = absf(r.ahead) - 3.0
			b.x.riders = [r.duplicate()]})
	cs.call("turns left, cyclist has to stop, gently", ["junction_obs/hook/serious"], with_rider.call(90.0, {"v": 0.0, "ahead": -6.0}, SIDE_L), null, [SIDE_L], 28.0)
	cs.call("turns left with a cyclist alongside", ["junction_obs/hook/serious"], with_rider.call(90.0, {"ahead": 1.0, "clear": 0.7}, SIDE_L), null, [SIDE_L], 28.0)
	cs.call("cyclist who was always behind stops behind you", [], with_rider.call(-7.0, {"v": 0.0, "ahead": -7.0}, SIDE_L), null, [SIDE_L], 28.0)
	# Bike box: first line 5 m before the second.
	var box := func(stop_at: float, red_from: float) -> Callable: return func(a):
		while a.s < 300.0 - stop_at and a.t < 80.0: a.one(clampf((300.0 - stop_at - a.s) * 0.8, 2.0, 20.0), {"signals": {"L": "red" if a.s > red_from else "green"}})
		a.brake = 9.0
		a.go(4, 0, {"signals": {"L": "red"}, "blocked": true})
		a.go(8, 20, {"signals": {"L": "green"}})
	var ev := [{"id": "l", "kind": "signals", "s": 300.0, "sLine": 300.0, "sBox": 295.0, "sExit": 315.0, "turn": "ahead", "control": "signals", "stop_id": "L"}]
	cs.call("bike box: stops at the first line", [], box.call(6.0, 240.0), null, ev)
	cs.call("bike box: stops in the box at red", ["lights/bikebox/driving"], box.call(2.5, 240.0), null, ev)
	cs.call("bike box: already in it when it turned red", [], box.call(2.5, 296.0), null, ev)


func breakers() -> void:
	for q in [["meeting", 5.0], ["lane", 5.0], ["emerge", 5.0], ["behind", 5.0]]:
		c("rule-breaker: %s conflict is not yours" % q[0], [], func(a):
			a.x.look = "rear"
			a.go(2, 28, {"breaking": {"5": "cuts_in"}, "conflicts": [{"id": 5, "kind": q[0], "by": "player", "decel": q[1]}]}))
	c("rule-breaker: hits you, no time to react", [], func(a):
		a.go(2, 28)
		a.go(0.6, 28, {"breaking": {"5": "pulls_out"}, "hazards": [{"id": "car:5", "kind": "pullout", "on": true}]})
		a.one(28, {"breaking": {"5": "pulls_out"}, "bump": {"kind": "vehicle", "id": 5, "speed": 6.0}})
		a.go(1, 0))
	c("rule-breaker: you had time and did nothing", ["eta/collision/dangerous"], func(a):
		a.go(2, 28)
		a.go(3.2, 28, {"breaking": {"5": "pulls_out"}, "hazards": [{"id": "car:5", "kind": "pullout", "on": true}]})
		a.one(28, {"breaking": {"5": "pulls_out"}, "bump": {"kind": "vehicle", "id": 5, "speed": 6.0}})
		a.go(1, 0))
	c("rule-breaker: late to react", ["awareness/late/driving"], func(a):
		a.go(2, 28)
		a.go(3.2, 28, {"breaking": {"5": "pulls_out"}, "hazards": [{"id": "car:5", "kind": "pullout", "on": true}]})
		a.go(2, 10))
	c("rule-breaker: eases off in time", [], func(a):
		a.x.look = "rear"
		a.go(2, 28)
		a.go(0.5, 28, {"breaking": {"5": "pulls_out"}, "hazards": [{"id": "car:5", "kind": "pullout", "on": true}]})
		a.go(2.5, 12, {"breaking": {"5": "pulls_out"}, "hazards": [{"id": "car:5", "kind": "pullout", "on": true}]})
		a.go(4, 24, {"hazards": [{"id": "car:5", "kind": "pullout", "on": false}]})
		check("rule-breaker: eases off in time (praise)", [a.goods.any(func(q): return q[0] == "hazard")], [true]))
	for q in [["pulls_out", 1.0, true], ["stops_suddenly", 1.0, true], ["pulls_out", 4.5, false], ["speeding", 1.0, false]]:
		c("rule-breaker: %s far ahead, you ease off after %.1f s" % [q[0], q[1]], [], func(a):
			a.x.look = "rear"
			a.go(2, 28)
			a.go(q[1], 28, {"breaking": {"5": q[0]}})
			a.go(2.5, 16, {"breaking": {"5": q[0]}})
			a.go(4, 24)
			check("rule-breaker: praise for %s after %.1f s" % [q[0], q[1]], [a.goods.filter(func(g): return g[0] == "hazard").size()], [1 if q[2] else 0]))
	c("rule-breaker: creeps out in plain view, you do nothing and hit it", ["eta/collision/dangerous"], func(a):
		a.go(2, 28)
		a.go(5, 28, {"breaking": {"5": "pulls_out"}})
		a.one(28, {"breaking": {"5": "pulls_out"}, "bump": {"kind": "vehicle", "id": 5, "speed": 6.0}})
		a.go(1, 0))
	for bad in [{}, {"left": "it shows only sky", "rear": "it shows the roof"}]:
		c("mirrors, %d badly set: looks, then slows" % bad.size(), [], func(a):
			a.x.mirrors_bad = bad
			a.x.look = "rear"
			a.go(8, 28); a.go(6, 15, {"sensible": 15.0})
			check("mirrors, %d badly set: one note for each" % bad.size(), [a.led.result().notes.size()], [bad.size()]))
		c("mirrors, %d badly set: never looks, then slows" % bad.size(), ["mirrors_speed/none/driving"], func(a):
			a.x.mirrors_bad = bad
			a.go(8, 28); a.go(6, 15, {"sensible": 15.0}))
	c("rule-breaker: tailgates you, you brake gently for a junction", [], func(a):
		a.x.look = "rear"
		a.go(3, 15, {"breaking": {"5": "tailgates"}, "conflicts": [{"id": 5, "kind": "behind", "by": "other", "decel": 5.0}]}))


## Stands in for the car and its gearbox: same names as game/gearbox/gearbox.gd.
class FakeBox:
	extends RefCounted
	signal stalled(d: Dictionary)
	signal restarted(d: Dictionary)
	func coach_frame() -> Dictionary: return {"help": "real", "learner": ALL, "gear": 1, "gears": 6, "rpm": 900.0, "clutch": 1.0, "handbrake": false, "running": true, "hill_hold": false, "lug_rpm": 1100.0, "high_rpm": 5500.0}

class FakeCar:
	extends Node3D
	var gearbox: Object
	var speed := 0.0
	var accel := 0.0
	var lateral_accel := 0.0
	var steer := 0.0
	var brake := 0.0
	var throttle := 0.0
	var reverse := false
	var indicator := 0
	var look_target := ""
	var head_pitch := -5.0

# --- The manual car ------------------------------------------------------------------------

const ALL := {"clutch": true, "gears": true, "handbrake": true, "start": true}
const GEARS_ONLY := {"clutch": false, "gears": true, "handbrake": false, "start": false}

## The state of the car. g.call({...}) = extra frame keys with these parts changed.
func box(who: Dictionary) -> Callable:
	return func(ch := {}, more := {}) -> Dictionary:
		var k := {"help": "real" if who.clutch else "gears", "learner": who, "gear": 3, "gears": 6, "rpm": 2200.0, "clutch": 0.0, "handbrake": false, "running": true, "hill_hold": false, "lug_rpm": 1100.0, "high_rpm": 4200.0, "sensible": [1, 2]}
		k.merge(ch, true)
		var f := {"manual": k}
		f.merge(more, true)
		return f

## Every case runs twice: with everything left to the learner, then with the clutch, handbrake and start done for them.
## help = what is left to mark at that help level.
func mc(name: String, want: Array, run: Callable, mph := 0.0, help := [], ev := []) -> void:
	for q in [[ALL, want, "all yours"], [GEARS_ONLY, help, "gears only"]]:
		c("manual (%s): %s" % [q[2], name], q[1], func(a):
			a.x.look = "rear"
			a.x.sensible = 0.0
			run.call(a, box(q[0])), ev, mph)

## Move off through the gears.
func away(a: RefCounted, g: Callable, more := {}) -> void:
	a.go(1.0, 0, g.call({"gear": 1, "clutch": 1.0, "rpm": 900.0}, more))
	a.go(2.0, 8, g.call({"gear": 1, "rpm": 2000.0}, more.merged({"throttle": 0.3})))
	a.go(0.5, 8, g.call({"gear": 2, "clutch": 1.0}))
	a.go(5.0, 18, g.call({"gear": 2}, {"throttle": 0.3}))

func manual() -> void:
	var one := func(a: RefCounted, k: Dictionary, mph := -999.0) -> void: a.one(mph, k)
	var stall := func(a, g, off := true, more := {}) -> void: a.one(0, g.call({"gear": 1, "running": false, "rpm": 0.0, "stall": {"moving_off": off, "speed_mph": 1.0, "slope": 0.0}}, more))
	mc("moves off well", [], func(a, g): a.go(2, 0, g.call({"gear": 0, "handbrake": true})); away(a, g))
	# Stalls
	mc("one stall moving off", ["move_off_control/stall/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		stall.call(a, g)
		a.go(2, 0, g.call({"gear": 0, "running": false}))
		a.one(0, g.call({"gear": 0, "start": {"in_gear": false, "clutch_down": true}}))
		away(a, g))
	mc("two stalls in different places", ["move_off_control/stall/driving", "move_off_control/stall/driving"], func(a, g):
		for i in 2:
			a.go(2, 0, g.call({"gear": 0}))
			stall.call(a, g)
			away(a, g)
			a.go(8, 0, g.call({"gear": 0})))
	mc("four stalls", ["move_off_control/stall/driving", "move_off_control/stall/driving", "move_off_control/stall/driving", "move_off_control/stall/serious"], func(a, g):
		for i in 4:
			a.go(2, 0, g.call({"gear": 0}))
			stall.call(a, g)
			away(a, g)
			a.go(8, 0, g.call({"gear": 0})))
	mc("stall, and someone has to brake", ["move_off_control/stall/serious"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		stall.call(a, g)
		a.go(1, 0, g.call({"gear": 1, "running": false}, {"conflicts": [{"id": 4, "kind": "behind", "by": "other", "decel": 3.0}]}))
		a.go(2, 0, g.call({"gear": 0}))
		away(a, g))
	mc("stall, holds people up for a long time", ["move_off_control/stall/serious"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		stall.call(a, g)
		a.go(14, 0, g.call({"gear": 0}, {"behind": {"id": 2, "gap": 5.0, "v": 0.0, "held": true}}))
		away(a, g))
	mc("stalls while stopping", ["control_clutch/stop/driving"], func(a, g):
		a.go(2, 10, g.call())
		stall.call(a, g, false)
		a.go(3, 0, g.call({"gear": 0})), 12.0)
	mc("stalls in the emergency stop", [], func(a, g):
		a.go(2, 28, g.call())
		a.det.say_stop_now()
		a.brake = 8.0
		a.go(0.3, 28, g.call())
		a.go(1.7, 0, g.call({"clutch": 0.0}))
		stall.call(a, g, false)
		a.go(3, 0, g.call({"gear": 0})), 28.0)
	# Starting again
	mc("starts in gear, clutch up", ["precautions/ingear/driving"], func(a, g):
		a.go(1, 0, g.call({"gear": 1, "running": false}))
		a.one(0, g.call({"gear": 1, "start": {"in_gear": true, "clutch_down": false}}))
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0})))
	mc("starts in gear and jumps at the car in front", ["precautions/ingear/serious"], func(a, g):
		a.go(1, 0, g.call({"gear": 1, "running": false}))
		a.one(0, g.call({"gear": 1, "start": {"in_gear": true, "clutch_down": false}}))
		a.go(1, 3, g.call({"gear": 1}, {"lead": {"id": 3, "gap": 0.8, "v": 0.0}})))
	mc("starts in gear, jumps and stalls: one mistake", ["precautions/ingear/driving"], func(a, g):
		a.go(1, 0, g.call({"gear": 1, "running": false}))
		a.one(0, g.call({"gear": 1, "start": {"in_gear": true, "clutch_down": false}}))
		a.go(0.3, 1, g.call({"gear": 1}))
		stall.call(a, g)
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0})))
	mc("starts in gear with the clutch down", [], func(a, g):
		a.go(1, 0, g.call({"gear": 1, "running": false, "clutch": 1.0}))
		a.one(0, g.call({"gear": 1, "clutch": 1.0, "start": {"in_gear": true, "clutch_down": true}}))
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0})))
	# Hills and rolling. A car that is being held cannot move, whoever holds it.
	var back := func(a, g, mph, secs, k := {}, more := {}) -> void:
		a.pull = 9.0
		a.brake = 9.0
		a.go(secs, -mph, g.call({"gear": 1, "clutch": 0.6}.merged(k, true), {"slope": 0.06, "throttle": 0.2}.merged(more, true)))
		a.go(0.3, 0, g.call({"gear": 1}))
		a.pull = 1.8
		a.brake = 2.0
	mc("hill start, rolls back 0.5 m", ["move_off_control/rollback/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}, {"slope": 0.06}))
		if g.call().manual.learner.clutch: back.call(a, g, 1.2, 1.0)
		away(a, g, {"slope": 0.06}))
	mc("hill start, rolls back a hand's width", [], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}, {"slope": 0.06}))
		if g.call().manual.learner.clutch: back.call(a, g, 0.6, 0.6)
		away(a, g, {"slope": 0.06}))
	mc("hill start, rolls back at the car behind", ["move_off_control/rollback/serious"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}, {"slope": 0.06}))
		if g.call().manual.learner.clutch: back.call(a, g, 1.2, 1.0, {}, {"behind": {"id": 2, "gap": 1.5, "v": 0.0, "held": true}})
		away(a, g, {"slope": 0.06}))
	mc("hill start, rolls back, somebody else brakes for another reason", ["move_off_control/rollback/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}, {"slope": 0.06}))
		if g.call().manual.learner.clutch: back.call(a, g, 1.2, 1.0, {}, {"behind": {"id": 2, "gap": 12.0, "v": 0.0, "held": false}, "conflicts": [{"id": 7, "kind": "meeting", "by": "other", "decel": 3.0}]})
		away(a, g, {"slope": 0.06}))
	for q in [[{"behind": {"id": 2, "gap": 2.3, "v": 0.0, "held": false}}, " towards the car behind"], [{"behind": {"id": 2, "gap": 5.0, "v": 4.0, "held": false}, "conflicts": [{"id": 2, "kind": "behind", "by": "other", "decel": 3.0}]}, ". The car behind had to react"], [{}, ""]]:
		var a = Sim.new([], 0.0, 0.0)
		var g := box(ALL)
		a.x.look = "rear"
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}, {"slope": 0.06}))
		back.call(a, g, 1.2, 1.0, {}, q[0])
		away(a, g, {"slope": 0.06})
		a.done()
		var f: Dictionary = a.led.faults.filter(func(w): return w.root == "roll")[0]
		check("rolled back, in words:" + q[1], [f.show, f.severity], ["Rolled back 50 cm" + q[1], "serious" if q[1] != "" else "driving"])
	mc("rolls back while waiting, no handbrake", ["control_parking_brake/roll/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}, {"slope": 0.06}))
		if g.call().manual.learner.clutch: back.call(a, g, 1.2, 1.0, {"gear": 0, "clutch": 0.0}, {"throttle": 0.0})
		a.go(2, 0, g.call({"gear": 0, "handbrake": true})))
	mc("rolls forward in neutral", ["control_parking_brake/roll/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		if g.call().manual.learner.clutch: a.go(3, 1.5, g.call({"gear": 0}, {"slope": -0.04}))
		a.go(2, 0, g.call({"gear": 0, "handbrake": true})))
	c("manual: good hill start is praised", [], func(a):
		a.x.look = "rear"
		a.x.sensible = 0.0
		var g := box(ALL)
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}, {"slope": 0.06}))
		away(a, g, {"slope": 0.06})
		check("manual: good hill start is praised (praise)", [a.goods.any(func(q): return q[0] == "hill_start"), a.goods.any(func(q): return q[0] == "gear_change")], [true, true]), [], 0.0)
	c("manual: the car holds itself on hills, no rolling marks", [], func(a):
		a.x.look = "rear"
		var g := box(ALL)
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "hill_hold": true}))
		back.call(a, g, 1.2, 1.0, {"hill_hold": true}), [], 0.0)
	# Handbrake and first gear
	mc("drives off with the handbrake on", ["move_off_control/handbrake/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		a.go(3, 6, g.call({"gear": 1, "handbrake": true}, {"throttle": 0.4}))
		a.go(3, 15, g.call({"gear": 2})))
	mc("drives against the handbrake until it stalls: one mistake", ["move_off_control/handbrake/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		a.go(1.5, 5, g.call({"gear": 1, "handbrake": true}, {"throttle": 0.4}))
		a.one(0, g.call({"gear": 1, "handbrake": true, "running": false, "stall": {"moving_off": true}}))
		a.go(3, 0, g.call({"gear": 0, "handbrake": true})))
	mc("stalls on the bite with the handbrake on: just a stall", ["move_off_control/stall/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		stall.call(a, g, true, {"throttle": 0.2})
		a.go(3, 0, g.call({"gear": 0, "handbrake": true})))
	mc("uphill in fourth, gas down, losing speed", ["control_gears/high/driving"], func(a, g): a.go(5, 26, g.call({"gear": 4, "rpm": 1700.0}, {"throttle": 0.9, "slope": 0.08, "accel": -0.3})), 28.0, ["control_gears/high/driving"])
	mc("uphill in third, gas down, holding speed", [], func(a, g): a.go(5, 26, g.call({"gear": 3, "rpm": 2300.0}, {"throttle": 0.9, "slope": 0.08, "accel": 0.0})), 28.0)
	mc("still speeding up briskly in second", [], func(a, g): a.go(6, 28, g.call({"gear": 2, "rpm": 4700.0}, {"throttle": 0.7, "accel": 1.0})), 28.0)
	mc("full gas against the handbrake, hardly creeps", ["move_off_control/handbrake/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		a.go(3, 0.45, g.call({"gear": 1, "handbrake": true}, {"throttle": 1.0}))
		a.go(3, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		away(a, g))
	mc("holds it on the bite with the handbrake on, waiting for a gap", [], func(a, g):
		a.go(1, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		a.go(6, 0, g.call({"gear": 1, "clutch": 0.55, "handbrake": true}, {"throttle": 0.35}))
		away(a, g))
	mc("fifth at 16 on a little gas", ["control_gears/high/driving"], func(a, g): a.go(8, 16, g.call({"gear": 5, "rpm": 1150.0}, {"throttle": 0.12})), 16.0, ["control_gears/high/driving"])
	mc("fourth at 16 on a little gas: not marked, it may do", [], func(a, g): a.go(8, 16, g.call({"gear": 4, "rpm": 1150.0}, {"throttle": 0.12})), 16.0)
	mc("fifth, slowing to a stop on the brake", [], func(a, g): a.go(3, 8, g.call({"gear": 5, "rpm": 1150.0}, {"brake": 0.3})), 20.0)
	mc("stays in first at 16", ["control_gears/stayed/driving"], func(a, g): a.go(10, 16, g.call({"gear": 1, "rpm": 3100.0}, {"throttle": 0.2})), 16.0, ["control_gears/stayed/driving"])
	mc("first at 9, creeping along", [], func(a, g): a.go(12, 9, g.call({"gear": 1, "rpm": 1800.0}, {"throttle": 0.15})), 9.0)
	mc("first at 16 behind a queue", [], func(a, g): a.go(10, 16, g.call({"gear": 1, "rpm": 3100.0}, {"throttle": 0.2, "lead": {"id": 3, "gap": 8.0, "v": 7.0}})), 16.0)
	mc("hits a wall in third, bumps it again, then drives on in third: one mistake", ["eta/collision/dangerous"], func(a, g):
		a.go(2, 20, g.call())
		a.brake = 60.0
		a.one(4, g.call({}, {"bump": {"kind": "solid", "speed": 8.0}}))
		a.go(1.5, 0, g.call())
		a.one(2, g.call({"stall": {"moving_off": false}}, {"bump": {"kind": "solid", "speed": 2.0}}))
		a.brake = 2.0
		a.go(5, 0, g.call())
		a.one(1, g.call({}, {"bump": {"kind": "parked", "speed": 2.0}}))
		a.go(5, 14, g.call({"rpm": 1500.0}, {"throttle": 0.2})), 20.0, ["eta/collision/dangerous"])
	mc("two crashes in two places are two", ["eta/collision/dangerous", "eta/collision/dangerous"], func(a, g):
		for i in 2:
			a.go(12, 20, g.call())
			a.one(20, g.call({}, {"bump": {"kind": "solid", "speed": 8.0}})), 20.0, ["eta/collision/dangerous", "eta/collision/dangerous"])
	mc("handbrake off a moment after the bite", [], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0, "handbrake": true}))
		a.go(0.4, 6, g.call({"gear": 1, "handbrake": true}, {"throttle": 0.4}))
		a.go(3, 15, g.call({"gear": 2})))
	mc("handbrake on while still moving", ["control_parking_brake/moving/driving"], func(a, g):
		a.go(2, 10, g.call())
		a.go(3, 0, g.call({"handbrake": true, "gear": 0})), 10.0)
	mc("stops, then handbrake", [], func(a, g):
		a.go(6, 0, g.call({"clutch": 1.0}))
		a.go(3, 0, g.call({"handbrake": true, "gear": 0})), 10.0)
	mc("gas in neutral", ["move_off_control/nogear/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		a.go(2.5, 0, g.call({"gear": 0, "rpm": 3000.0}, {"throttle": 0.5})), 0.0, ["move_off_control/nogear/driving"])
	mc("squeezes go in neutral because the controls check asks", [], func(a, g):
		a.go(2, 10, g.call())
		a.go(3, 0, g.call({"gear": 0, "handbrake": true, "checking": true}))
		a.go(3, 0, g.call({"gear": 0, "handbrake": true, "rpm": 5800.0, "checking": true}, {"throttle": 1.0}))
		a.go(2, 0, g.call({"gear": 0, "handbrake": true})), 10.0)
	mc("a short rev in neutral", [], func(a, g):
		a.go(2, 0, g.call({"gear": 0}))
		a.go(0.7, 0, g.call({"gear": 0, "rpm": 3000.0}, {"throttle": 0.5})))
	mc("pulls away in third", ["move_off_control/highgear/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 3, "clutch": 1.0}))
		a.go(5, 15, g.call({"gear": 3, "rpm": 1300.0}, {"throttle": 0.3})), 0.0, ["move_off_control/highgear/driving"])
	mc("pulls away in second", [], func(a, g):
		a.go(2, 0, g.call({"gear": 2, "clutch": 1.0}))
		a.go(5, 15, g.call({"gear": 2, "rpm": 1300.0}, {"throttle": 0.3})))
	mc("screams the engine while standing", ["control_accelerator/revs/driving"], func(a, g):
		a.go(2, 0, g.call({"gear": 1, "clutch": 1.0}))
		a.go(1.6, 0, g.call({"gear": 1, "clutch": 1.0, "rpm": 5200.0}, {"throttle": 0.9})))
	# On the move
	mc("coasts with the clutch down", ["control_gears/coast/driving"], func(a, g): a.go(6, 26, g.call({"clutch": 1.0})), 28.0)
	mc("coasts in neutral", ["control_gears/coast/driving"], func(a, g): a.go(6, 26, g.call({"gear": 0})), 28.0, ["control_gears/coast/driving"])
	mc("a slow gear change", [], func(a, g):
		a.go(1, 26, g.call())
		a.go(2.5, 26, g.call({"clutch": 1.0, "gear": 0}))
		a.go(3, 26, g.call({"gear": 4})), 28.0)
	mc("clutch down for the last bit before stopping", [], func(a, g): a.go(8, 0, g.call({"clutch": 1.0})), 13.0)
	mc("fifth at 15 mph, engine struggling", ["control_gears/high/driving"], func(a, g): a.go(5, 15, g.call({"gear": 5, "rpm": 800.0}, {"throttle": 0.5})), 15.0, ["control_gears/high/driving"])
	mc("same, car behind has to slow", ["control_gears/high/serious"], func(a, g): a.go(5, 15, g.call({"gear": 5, "rpm": 800.0}, {"throttle": 0.5, "behind": {"id": 2, "gap": 5.0, "v": 15.0, "held": true}})), 15.0, ["control_gears/high/serious"])
	mc("high gear, rolling gently with no gas", [], func(a, g): a.go(5, 15, g.call({"gear": 4, "rpm": 1000.0})), 15.0)
	mc("stays in second at 28", ["control_gears/stayed/driving"], func(a, g): a.go(8, 28, g.call({"gear": 2, "rpm": 4700.0}, {"throttle": 0.3})), 28.0, ["control_gears/stayed/driving"])
	mc("low gear up a steep hill", [], func(a, g): a.go(8, 28, g.call({"gear": 2, "rpm": 4700.0}, {"throttle": 0.6, "slope": 0.08})), 28.0)
	var change := func(from: int, to: int, push: float, more := {}) -> Callable: return func(a, g):
		a.go(2, 28, g.call({"gear": from}))
		a.go(0.6, 28, g.call({"gear": to, "clutch": 1.0}))
		a.go(0.6, 28, g.call({"gear": to}, {"accel": push}.merged(more)))
		a.go(3, 28, g.call({"gear": to}))
	mc("brakes, changes down, still slowing from the brake", [], func(a, g):
		a.go(2, 28, g.call({"gear": 4}))
		a.go(0.6, 28, g.call({"gear": 3, "clutch": 1.0}, {"brake": 0.4, "accel": -4.0}))
		a.go(0.2, 28, g.call({"gear": 3}, {"brake": 0.0, "accel": -3.0}))
		a.go(3, 28, g.call({"gear": 3})), 28.0)
	mc("skips from fifth to third", [], change.call(5, 3, -1.2), 28.0)
	mc("skips from second to fourth", [], change.call(2, 4, 0.5), 28.0)
	mc("fourth to first by mistake: car slows hard", ["control_gears/low/driving"], change.call(4, 1, -4.0), 28.0, ["control_gears/low/driving"])
	var slow := func(to: int, mph: float) -> Callable: return func(a, g):
		a.go(2, mph, g.call({"gear": 3}))
		a.go(0.6, mph, g.call({"gear": to}, {"accel": -3.5}))
		a.go(3, mph, g.call({"gear": to}))
	mc("third to second at 14, clutch works itself: not theirs", ["control_gears/low/driving"], slow.call(2, 14), 14.0, [])
	mc("down to first at 8, clutch works itself: not theirs", ["control_gears/low/driving"], slow.call(1, 8), 8.0, [])
	mc("down to first at 18 is too low in any car", ["control_gears/low/driving"], slow.call(1, 18), 18.0, ["control_gears/low/driving"])
	mc("same, with someone close behind", ["control_gears/low/serious"], change.call(4, 1, -4.0, {"behind": {"id": 2, "gap": 6.0, "v": 28.0, "held": true}}), 28.0, ["control_gears/low/serious"])
	mc("clutch up with a jerk", ["control_clutch/jerk/driving"], change.call(2, 3, 5.0), 28.0)
	var looked := func(drift: float) -> Callable: return func(a, g):
		a.go(2, 28, g.call({"gear": 3}))
		a.go(1.0, 28, g.call({"gear": 3, "clutch": 1.0}, {"pitch": -32.0}))
		a.go(1.0, 28, g.call({"gear": 4}, {"pitch": -32.0, "lat": drift}))
		a.go(3, 28, g.call({"gear": 4}))
	mc("looks down at the lever and drifts", ["control_gears/looked/driving"], looked.call(0.85), 28.0, ["control_gears/looked/driving"])
	mc("a look down, stays in lane", [], looked.call(0.1), 28.0)
	for q in [["reverse_bay", "reverse_park", -1], ["reverse_right", "reverse_right", -1], ["forward_bay", "forward_park", 1]]:
		mc("stalls during " + q[0], [q[1] + "_control/stall/driving"], func(a, g):
			for k in 8: a.go(0.25, 0, g.call({"gear": q[2], "clutch": 1.0}, {"look": ["rear", "shoulder_l", "shoulder_r", "left"][k % 4], "yaw": 60.0}))
			a.det.begin_manoeuvre(q[0], "m")
			for k in 8: a.go(0.25, 0, g.call({"gear": q[2], "clutch": 1.0}, {"look": ["rear", "shoulder_l", "shoulder_r", "left"][k % 4], "yaw": 60.0}))
			stall.call(a, g)
			for k in 12: a.go(0.25, 3.0 * q[2], g.call({"gear": q[2]}, {"look": ["rear", "shoulder_l", "shoulder_r", "left"][k % 4], "yaw": 60.0}))
			a.go(2, 0, g.call({"gear": q[2], "clutch": 1.0}))
			a.det.end_manoeuvre())
	# The join between the real car and the marking
	var car := FakeCar.new()
	root.add_child(car)
	var ad = preload("res://coach/adapter.gd").new()
	ad.setup(car, null)
	check("automatic car sends nothing about gears", [ad.frame(0.01).has("manual")], [false])
	car.gearbox = FakeBox.new()
	var f0: Dictionary = ad.frame(0.01)
	car.gearbox.stalled.emit({"moving_off": true})
	var f1: Dictionary = ad.frame(0.01)
	var f2: Dictionary = ad.frame(0.01)
	check("a stall arrives once", [f0.manual.has("stall"), f1.manual.has("stall"), f2.manual.has("stall"), f0.pitch], [false, true, false, -5.0])
	car.free()
	# What the report says about the car
	for q in [["automatic", {}, [false, "Automatic car", 4, "no"]], ["all yours", box(ALL).call(), [true, "Manual car, no help", 0, "partly"]], ["gears only", box(GEARS_ONLY).call(), [false, "Manual car, with help", 3, "no"]]]:
		var a = Sim.new([], 0.0, 20.0)
		a.go(3, 20, q[1])
		var r: Dictionary = a.led.result()
		check("report names the car: " + q[0], [r.full_manual, r.drove, r.not_judged.size(), a.led.heads.control_clutch.detect], q[2])
		check("report says so in words: " + q[0], [r.why.contains("Not a full manual test")], [not q[2][0]])
	var easy = Sim.new([], 0.0, 20.0)
	easy.go(3, 20, box(ALL).call({"help": "helped"}))
	check("an easy clutch is not a full manual test", [easy.led.result().full_manual, easy.led.result().car_note], [false, "The clutch was made easier."])
	var b = Sim.new([], 0.0, 20.0)
	b.go(3, 20, box(GEARS_ONLY).call())
	b.go(3, 20, box(ALL).call())
	check("help turned off half way is not a full manual test", [b.led.result().full_manual, b.led.result().not_judged.size()], [false, 3])


func speed_and_place() -> void:
	c("31 in a 30", [], func(a): a.go(20, 31), [], 31.0)
	c("33.5 in a 30", ["speed/limit/driving"], func(a): a.go(20, 33.5), [], 33.5)
	c("brief 34 in a 30", [], func(a):
		a.go(2, 34)
		a.go(5, 29, {"look": "rear"}), [], 34.0)
	c("37 in a 30: one fault, serious", ["speed/limit/serious"], func(a): a.go(20, 37), [], 37.0)
	c("limit unknown", [], func(a): a.go(20, 45, {"limit": 0}); a.x.limit = 0, [], 45.0)
	c("limit drops, slows in time", [], func(a):
		a.x.look = "rear"
		a.go(2, 39, {"limit": 40})
		a.go(8, 29), [], 39.0)
	c("bend at a sensible speed", [], func(a): a.go(4, 28, {"lat_accel": 2.5}))
	c("bend too fast", ["speed/bend/driving"], func(a): a.go(2, 28, {"lat_accel": 4.6, "sensible": 20.0}))
	c("bend at the game's own sensible speed", [], func(a): a.go(2, 28, {"lat_accel": 4.6}))
	c("map says pavement in mid lane", [], func(a): a.go(3, 28, {"wheels_up": 4, "lat": 0.1}))
	c("asked to stop, never does", [], func(a): a.det.ask_stop("n"); a.go(40, 28))
	c("stops just past a junction", [], func(a):
		a.junction(TURN_L)
		a.x.look = "rear"
		a.det.ask_stop("n")
		a.go(12, 0, {"kerb_gap": 0.3}), [with(TURN_L, {"sExit": 350.0})])
	c("signal crossing on red", ["lights/red/serious"], func(a):
		a.x.look = "rear"
		a.x.signals = {"9": "red"}
		a.x.peds = {"z": "crossing"}
		a.to(340, 26), [{"id": "z", "kind": "crossing", "type": "signal", "s": 300.0, "sLine": 300.0, "stop_id": "9"}])
	c("signal crossing on green", [], func(a):
		a.x.signals = {"9": "green"}
		a.x.look = "rear"
		a.to(340, 26), [{"id": "z", "kind": "crossing", "type": "signal", "s": 300.0, "sLine": 300.0, "stop_id": "9"}])
	c("bend far too fast", ["speed/bend/serious"], func(a): a.go(2, 28, {"lat_accel": 6.2, "sensible": 20.0}))
	c("can stop in view", [], func(a): a.go(6, 28, {"view": 30.0}))
	c("too fast for the view", ["speed/view/driving"], func(a): a.x.limit = 60; a.go(6, 45, {"view": 30.0}), [], 45.0)
	c("crawls on a clear road", ["progress_speed/slow/driving"], func(a): a.go(16, 16), [], 16.0)
	c("crawls and holds someone up", ["progress_speed/slow/serious"], func(a): a.go(36, 16, {"behind": {"id": 2, "gap": 9.0, "v": 16.0, "held": true}}), [], 16.0)
	c("stops for a minute to set the mirrors", [], func(a):
		a.x.look = "rear"
		a.go(4, 20); a.go(6, 0)
		a.go(60, 0, {"blocked": true, "adjusting": true, "behind": {"id": 2, "gap": 6.0, "v": 0.0, "held": true}})
		a.go(8, 25))
	c("crawls with a car coming but plenty of room", ["progress_speed/slow/driving"], func(a): a.go(16, 16, {"oncoming": 40.0}), [], 16.0)
	c("slow behind traffic is fine", [], func(a): a.go(30, 16, {"lead": {"id": 4, "gap": 16.0, "v": 16.0}}), [], 16.0)
	c("slow for a slow road is fine", [], func(a): a.go(30, 16, {"sensible": 18.0}), [], 16.0)
	c("a bit wide, map not that good", [], func(a): a.go(10, 28, {"lat": 0.8}))
	c("out of position", ["position_normal/off/driving"], func(a): a.go(10, 28, {"lat": 1.3}))
	c("moves out for parked car", [], func(a):
		a.go(5, 28, {"lat": 1.4, "wrong_side": 0.8})
		a.go(2, 28, {"lat": 1.4, "wrong_side": 0.8, "parked": [{"id": 1, "clear": 1.0, "room": true}]})
		a.go(3, 28))
	c("too close to kerb", ["position_normal/kerb/driving"], func(a): a.go(6, 28, {"kerb_gap": 0.12, "lat": -0.7}))
	c("near the kerb on the game's own line", [], func(a): a.go(6, 28, {"kerb_gap": 0.12, "lat": -0.1}))
	c("over the centre line", ["position_normal/wrong/driving"], func(a): a.go(4, 28, {"wrong_side": 1.0}))
	c("over the centre line at a car", ["position_normal/wrong/serious"], func(a): a.go(4, 28, {"wrong_side": 1.0, "oncoming": 30.0}))
	c("stays in right lane", ["position_lane/right/driving"], func(a): a.go(26, 28, {"lane": "right", "lanes": 2}))
	c("right lane before a right turn", [], func(a): a.go(26, 28, {"lane": "right", "lanes": 2}), [with(TURN_R, {"s": 780.0, "sLine": 780.0, "sExit": 790.0})])
	c("lane change, no mirror", ["mirrors_direction/none/driving"], func(a):
		a.x.lanes = 2
		a.go(12, 28, {"lane": "left"})
		a.go(5, 28, {"lane": "right"}))
	c("lane change with mirror", [], func(a):
		a.x.lanes = 2
		a.go(12, 28, {"lane": "left"})
		a.go(1, 28, {"lane": "left", "look": "right"})
		a.go(5, 28, {"lane": "right"}))
	c("slows without mirror", ["mirrors_speed/none/driving"], func(a):
		a.go(10, 28)
		a.x.sensible = 14.0
		a.go(5, 12))
	c("slows with mirror", [], func(a):
		a.go(10, 28)
		a.x.sensible = 14.0
		a.go(0.4, 28, {"look": "rear"})
		a.go(5, 12))
	c("harsh braking for nothing", ["control_footbrake/harsh/driving"], func(a):
		a.brake = 7.5
		a.x.look = "rear"
		a.go(4, 28)
		a.go(1.0, 12)
		a.go(3, 25))
	c("kerb bump", ["control_steering/kerb/driving"], func(a):
		a.one(28, {"kerb": 0.4, "lat": -0.9})
		a.go(2, 28))
	c("mounts pavement: one fault", ["control_steering/mount/serious"], func(a):
		a.one(28, {"kerb": 0.8, "wheels_up": 1, "lat": -1.2})
		a.go(1.5, 28, {"wheels_up": 2, "lat": -1.2})
		a.one(28, {"kerb": 0.8, "lat": -1.2})
		a.go(2, 28))
	c("hands off", ["control_steering/hands/driving"], func(a): a.go(4, 28, {"hands": 0}))
	c("one hand", [], func(a): a.go(10, 28, {"hands": 1}))
	c("no entry sign", ["signs/breach/serious"], func(a): a.one(28, {"breach": {"id": 1, "type": "no_entry"}}))
	c("solid line", ["markings/solid/serious"], func(a): a.one(28, {"breach": {"id": 1, "type": "solid_line"}}))
	c("solid line past a parked car", [], func(a): a.go(1, 28, {"parked": [{"id": 1, "clear": 1.0, "room": true}], "breach": {"id": 1, "type": "solid_line"}}))
	c("stops in box", ["markings/box/driving"], func(a):
		a.x.look = "rear"
		a.go(8, 0, {"blocked": true, "box": true})
		a.go(3, 25, {"box": true}), [], 10.0)
	c("drives through box", [], func(a): a.go(3, 20, {"box": true}); a.x.sensible = 20.0, [], 20.0)


func asked_for() -> void:
	var pull := func(gap: float, place: String) -> Callable: return func(a):
		a.x.look = "rear"
		a.det.ask_stop("n")
		a.go(9, 0, {"kerb_gap": gap, "stop_bad": place})
	c("normal stop", [], pull.call(0.3, ""))
	c("stops far out", ["normal_stop/far/driving"], pull.call(0.9, ""))
	c("stops on a driveway", ["normal_stop/place/driving"], pull.call(0.3, "driveway"))
	c("stops on zigzags", ["normal_stop/illegal/serious"], pull.call(0.3, "zigzag"))
	var off := func(before: Array, after := "", more := {}) -> Callable: return func(a):
		a.x.sensible = 20.0
		a.det.set_parked("left")
		a.go(4, 0)
		for l in before: a.go(0.5, 0, {"look": l})
		a.go(0.6, 20, more)
		if after != "": a.go(0.5, 20, {"look": after})
		a.go(5, 20)
	c("moves off safely", [], off.call(["rear", "right", "shoulder_r"]), [], 0.0)
	c("moves off, no blind spot", ["move_off_safely/blind/driving"], off.call(["rear", "right"]), [], 0.0)
	c("moves off, late blind spot", ["move_off_safely/late/driving"], off.call(["rear"], "shoulder_r"), [], 0.0)
	c("moves off, no look at all", ["move_off_safely/none/serious"], off.call([]), [], 0.0)
	c("moves off, head tracking not ready", [], off.call([], "", {"look_ok": false}), [], 0.0)
	c("moves off into traffic", ["move_off_safely/conflict/serious"], off.call(["rear"], "", {"conflicts": [{"id": 1, "kind": "moveoff", "by": "player", "decel": 4.5}]}), [], 0.0)
	c("moves off with left signal", ["signals_correctly/wrong/driving"], off.call(["shoulder_r"], "", {"ind": -1}), [], 0.0)
	# "Retry this bit"
	var sv = Sim.new([RB, with(TURN_L, {"id": "k", "s": 430.0, "sLine": 430.0, "sExit": 442.0})])
	check("retry never starts in or just before a junction", [100.0, 240.0, 310.0, 400.0, 460.0, 5.0].map(func(z): return sv.det.safe_start(z)), [100.0, 220.0, 220.0, 220.0, 460.0, 5.0])
	for from in [0.0, 500.0]:
		var r0 = Sim.new([], from)
		r0.det.setup(r0.led, [], from)
		if from <= 0.0: r0.det.set_parked("left")
		r0.go(3, 0, {"near": 2})
		r0.go(6, 20, {"near": 2})
		check("start at %d: moving off is judged only from the kerb" % from, [r0.led.faults.any(func(z): return z.heading == "move_off_safely")], [from <= 0.0])
	# A retry sets off from standing in the lane. Getting up to speed is not driving too slowly, crawling on is.
	for q in [[28.0, 0], [9.0, 1]]:
		var r1 = Sim.new([], 500.0)
		r1.det.setup(r1.led, [], 500.0)
		r1.go(4, 0)
		r1.pull = 1.2
		r1.go(90, q[0])
		r1.led.finish()
		check("retry, then drives at %d" % q[0], [mini(1, r1.led.faults.filter(func(z): return z.heading == "progress_speed").size())], [q[1]])
	# Only the signal for moving off is looked at here, so the drive ends before the turn.
	for q in [[95.0, "left", 0], [95.0, "right", 1], [300.0, "left", 1]]:
		var a = Sim.new([with(TURN_L, {"turn": q[1], "s": q[0], "sLine": q[0], "sExit": q[0] + 12.0})])
		off.call(["shoulder_r"], "", {"ind": -1}).call(a)
		check("moves off with left signal, %s turn %d m ahead" % [q[1], q[0]], [a.led.faults.filter(func(z): return z.heading == "signals_correctly").size()], [q[2]])
	c("moves off, others near, no signal", ["signals_necessary/missing/driving"], off.call(["shoulder_r"], "", {"near": 2}), [], 0.0)
	var em := func(react: float, br: float, turn := 0.0) -> Callable: return func(a):
		a.x.dir = 0.0
		a.go(3, 28)
		a.det.say_stop_now()
		a.go(react, 28)
		a.brake = br
		a.x.dir = turn
		a.x.blocked = true
		a.go(6, 0)
	c("emergency stop", [], em.call(0.6, 7.5))
	c("emergency stop, slow", ["controlled_stop/slow/driving"], em.call(1.4, 7.5))
	c("emergency stop, very slow", ["controlled_stop/slow/serious"], em.call(2.6, 7.5))
	c("emergency stop, gentle", ["controlled_stop/weak/driving"], em.call(0.6, 4.0))
	c("emergency stop, swerves", ["controlled_stop/swerve/driving"], em.call(0.6, 7.5, 0.35))
	c("safety question wrong", ["vehicle_checks/wrong/driving"], func(a): a.det.checks_result(2))
	c("safety questions right", [], func(a): a.det.checks_result(0))
	c("drifts during show-me", ["vehicle_checks/control/driving"], func(a):
		a.go(2, 28)
		a.det.ask_show()
		a.go(2, 28, {"lat": 1.4})
		a.go(3, 28))


func manoeuvres() -> void:
	var m := func(type: String, legs: Array, end: Dictionary, o := {}) -> Callable: return func(a):
		a.x.blocked = true
		a.pull = 1.0
		a.go(12.0, 0)
		a.det.begin_manoeuvre(type, "m")
		if not o.has("blind"): for l in ["shoulder_l", "shoulder_r"]: a.go(0.5, 0, {"look": l})
		else: a.go(1.0, 0)
		var n := 0
		for d in legs:
			var secs: float = o.get("secs", 5.0)
			for i in int(secs * 2.0):
				var k := {"look": ["rear", "shoulder_l", "", "shoulder_r"][i % 4]}
				if o.has("stare") or (o.has("blind") and not (o.has("late") and i == 3 and d < 0)): k.look = ""
				if o.has("kerb") and i == 5 and n == 0: k.kerb = 0.5
				if o.has("mount") and i in [5, 6]: k.wheels_up = 2
				if o.has("hit") and i == 5: k.bump = {"kind": "parked", "speed": 1.0}
				if o.has("conf") and i == 4: k.conflicts = [{"id": 1, "kind": "manoeuvre", "by": "player", "decel": 4.0}]
				a.go(0.5, 3.0 * d, k)
			a.go(1.2, 0)
			n += 1
		a.x.merge(end, true)
		a.go(1, 0)
		a.det.end_manoeuvre()
	var good := {"bay": {"wheels_on_line": 0, "wheels_outside": 0}}
	var close := {"kerb_gap": 0.3, "kerb_gap_r": 0.3, "car_lengths": 1.4}
	for k in [["reverse_bay", "reverse_park", [1, -1], good], ["parallel", "reverse_park", [1, -1], close], ["reverse_right", "reverse_right", [1, -1], close], ["forward_bay", "forward_park", [1], good]]:
		var back: Array = [1, -1] if k[2][-1] < 0 else [-1, 1]
		c(k[0] + " clean", [], m.call(k[0], k[2], k[3]), [], 0.0)
		c(k[0] + " one small fix", [], m.call(k[0], k[2] + back, k[3]), [], 0.0)
		c(k[0] + " several fixes", [k[1] + "_control/shunts/driving"], m.call(k[0], k[2] + back + back, k[3]), [], 0.0)
		c(k[0] + " far too many", [k[1] + "_control/shunts/serious"], m.call(k[0], k[2] + back + back + back + back, k[3]), [], 0.0)
		c(k[0] + " touches kerb", [k[1] + "_control/kerb/driving"], m.call(k[0], k[2], k[3], {"kerb": 1}), [], 0.0)
		c(k[0] + " mounts pavement", [k[1] + "_control/mount/serious"], m.call(k[0], k[2], k[3], {"mount": 1}), [], 0.0)
		c(k[0] + " hits a car", [k[1] + "_control/contact/dangerous"], m.call(k[0], k[2], k[3], {"hit": 1}), [], 0.0)
		c(k[0] + " makes someone brake", [k[1] + "_obs/conflict/serious"], m.call(k[0], k[2], k[3], {"conf": 1}), [], 0.0)
		if k[0].ends_with("bay"):
			c(k[0] + " on the line", [k[1] + "_control/line/driving"], m.call(k[0], k[2], {"bay": {"wheels_on_line": 2, "wheels_outside": 0}}), [], 0.0)
			c(k[0] + " outside", [k[1] + "_control/outside/serious"], m.call(k[0], k[2], {"bay": {"wheels_on_line": 0, "wheels_outside": 2}}), [], 0.0)
			c(k[0] + " bay unknown", [], m.call(k[0], k[2], {}), [], 0.0)
		else: c(k[0] + " far from kerb", [k[1] + "_control/far/driving"], m.call(k[0], k[2], {"kerb_gap": 1.0, "kerb_gap_r": 1.0}), [], 0.0)
		if k[0] != "forward_bay":
			c(k[0] + " never looks", [k[1] + "_obs/none/serious"], m.call(k[0], k[2], k[3], {"blind": 1}), [], 0.0)
			c(k[0] + " looks late", [k[1] + "_obs/late/driving"], m.call(k[0], k[2], k[3], {"blind": 1, "late": 1}), [], 0.0)
	c("parallel, too long", ["reverse_park_control/long/driving"], m.call("parallel", [1, -1], {"kerb_gap": 0.3, "car_lengths": 2.6}), [], 0.0)
	c("reverse right, stares ahead", ["reverse_right_obs/gaps/driving"], m.call("reverse_right", [-1], close, {"stare": 1, "secs": 11.0}), [], 0.0)
	c("control and observation both count", ["reverse_park_control/outside/serious", "reverse_park_obs/none/serious"], m.call("reverse_bay", [1, -1], {"bay": {"wheels_outside": 1}}, {"blind": 1}), [], 0.0)
	c("reverse bay, stares ahead", ["reverse_park_obs/gaps/driving"], m.call("reverse_bay", [-1], good, {"stare": 1, "secs": 11.0}), [], 0.0)
	var leave := func(looks: Array, more: Array) -> Callable: return func(a):
		a.x.blocked = true
		a.go(12, 0)
		a.det.begin_manoeuvre("forward_bay", "m:out", true)
		for l in looks: a.go(0.5, 0, {"look": l})
		a.go(1.5, -3)
		for l in more: a.go(0.5, -3, {"look": l})
		a.go(10.0 if more.is_empty() else 3.0, -3)
		a.go(1, 0)
		a.det.end_manoeuvre()
	c("reverses out of a bay well", [], leave.call(["shoulder_l", "shoulder_r"], ["rear", "shoulder_l"]), [], 0.0)
	c("reverses out, stops looking", ["forward_park_obs/gaps/driving"], leave.call(["shoulder_l", "shoulder_r"], []), [], 0.0)
	c("reverses out, looks late", ["forward_park_obs/late/driving"], leave.call([], ["shoulder_l"]), [], 0.0)
	c("reverses out of a bay without looking", ["forward_park_obs/none/serious"], func(a):
		a.x.blocked = true
		a.go(12, 0)
		a.det.begin_manoeuvre("forward_bay", "m:out", true)
		a.go(5, -3)
		a.go(1, 0)
		a.det.end_manoeuvre(), [], 0.0)


func sheet() -> void:
	if only != "" and not "sheet".contains(only): return
	var at := func(t: float) -> Dictionary: return {"t": t, "s": t * 10.0, "x": 0.0, "y": 0.0, "place": "Test Road"}
	var fill := func(n: int, sev: String) -> RefCounted:
		var l = Sim.Ledger.new()
		var ids := ["speed", "clearance", "following", "lights", "signs", "awareness", "markings", "normal_stop"]
		var kinds := ["limit", "close", "close", "amber", "breach", "late", "box", "far"]
		for i in n:
			l.report(ids[i % 8], kinds[i % 8], sev, "e%d" % i, "r%d" % i, at.call(i * 20.0))
			l.tick(i * 20.0 + 10.0)
		return l
	check("15 driving faults pass", [fill.call(15, "driving").passed()], [true])
	check("16 driving faults fail", [fill.call(16, "driving").passed()], [false])
	check("one serious fails", [fill.call(1, "serious").passed()], [false])
	check("one dangerous fails", [fill.call(1, "dangerous").passed()], [false])
	var rep := func(m: int, n: int) -> Array:
		var l = Sim.Ledger.new()
		for i in n: l.chance("mirrors_signal", "e%d" % i)
		var warns := [0]
		l.warned.connect(func(_f): warns[0] += 1)
		for i in m:
			l.report("mirrors_signal", "none", "driving", "e%d" % i, "mirror", at.call(i * 60.0))
			l.tick(i * 60.0 + 10.0)
		return ["%d,%d,%d" % [l.count("driving"), l.count("serious"), warns[0]]]
	var ends := func(l: RefCounted) -> Array: return [[l.verdict(), l.ends_test().is_empty()]]
	check("clean: a pass, nothing ends it", ends.call(fill.call(3, "driving")), [["pass", true]])
	check("a certain serious ends it", ends.call(fill.call(1, "serious")), [["fail", false]])
	check("16 driving faults is a fail, not unsure", ends.call(fill.call(16, "driving")), [["fail", true]])
	var often = Sim.Ledger.new()
	for i in 6:
		often.report("mirrors_signal", "none", "driving", "e%d" % i, "mirror", at.call(i * 60.0))
		often.tick(i * 60.0 + 10.0)
	check("repeats still fail, but the game estimate does not end the test", ends.call(often), [["fail", true]])
	var both = Sim.Ledger.new()
	both.report("judge_meeting", "conflict", "serious", "a", "with:meeting", at.call(5.0), "", "You had waited.")
	both.tick(60.0)
	check("a doubtful serious survives saving", ends.call((func(): var z = Sim.Ledger.new(); z.load_state(JSON.parse_string(JSON.stringify(both.save_state()))); return z).call()), [["unsure", true]])
	# The same incident: certain wins over doubtful, whichever comes first, before or after it is written down.
	for q in [["certain, then doubtful and worse", "", "Who?", 0.0], ["doubtful, then certain", "Who?", "", 0.0], ["doubtful, written, then certain", "Who?", "", 12.0], ["certain, written, then doubtful and worse", "", "Who?", 12.0]]:
		var l = Sim.Ledger.new()
		l.report("judge_meeting", "conflict", "serious", "a", "r", at.call(5.0), "", q[1])
		if q[3] > 0.0: l.tick(5.0 + q[3])
		l.report("eta", "collision", "dangerous" if q[2] != "" else "serious", "a", "r", at.call(6.0 + q[3]), "", q[2])
		l.finish()
		check("one incident: %s" % q[0], [l.verdict(), l.faults.size()], ["fail", 1])
	both.report("speed", "bend", "serious", "b", "r", at.call(100.0))
	both.tick(160.0)
	check("a doubtful one and a certain one: a fail", ends.call(both), [["fail", false]])
	check("1 miss: no warning", rep.call(1, 8), ["1,0,0"])
	check("2 misses: warn", rep.call(2, 8), ["2,0,1"])
	check("3 of 4: still driving", rep.call(3, 4), ["3,0,1"])
	check("4 of 9: under half", rep.call(4, 9), ["4,0,1"])
	check("4 of 8: serious once", rep.call(4, 8), ["4,1,1"])
	check("7 of 8: serious once", rep.call(7, 8), ["7,1,1"])
	var l = Sim.Ledger.new()
	l.open("e")
	l.report("speed", "bend", "driving", "e", "r", at.call(5.0))
	l.tick(60.0)
	var early: int = l.faults.size()
	l.report("speed", "bend", "serious", "e", "r", at.call(61.0))
	l.close("e")
	l.tick(65.0)
	check("judged after the event, worst wins", ["%d %d %s" % [early, l.faults.size(), l.faults[0].severity]], ["0 1 serious"])
	var d: Dictionary = JSON.parse_string(JSON.stringify(l.save_state()))
	var l2 = Sim.Ledger.new()
	l2.load_state(d)
	check("save and resume", [str(l2.counters())], [str(l.counters())])
	check("result lists what was not tested", [l.result().not_tested.size()], [10])


## A whole short test through the examiner, with a good driver.
func script_run() -> void:
	if only != "" and not "script".contains(only): return
	var ev := [with(TURN_L, {"id": "a"}), {"id": "n", "kind": "normal_stop", "s": 1500.0, "sEnd": 1600.0}, with(RB, {"id": "b", "s": 2000.0, "sLine": 2000.0, "sPrev": 2030.0, "sExit": 2052.0}),
		{"id": "em", "kind": "emergency", "s": 2300.0, "sEnd": 2800.0}, {"id": "m", "kind": "manoeuvre", "type": "reverse_right", "s": 3000.0}, with(TURN_R, {"id": "c", "s": 3500.0, "sLine": 3500.0, "sExit": 3514.0})]
	var a = Sim.new(ev)
	var said := []
	var cards := []
	var ex = load("res://coach/script.gd").new()
	ex.say = func(x): said.append(x)
	ex.ask = func(q): cards.append(q)
	ex.setup(a.det, {"events": ev, "length": 4000.0}, {"seed": 4, "emergency": true, "controls": ["horn"]})
	a.det.set_parked("left")
	ex.begin(true)
	ex.answer(ex._tell_right)
	var n := 0
	var idle := 0.0
	var off := false
	while ex.phase != "done" and n < 60000:
		n += 1
		idle = idle + Sim.DT if absf(a.v) < 0.1 else 0.0
		var goal := 28.0
		var beat := int(a.t * 2.0) % 5
		var k := {"look": ["rear", "right", "left", "shoulder_r", "shoulder_l"][beat], "yaw": [0.0, 45.0, -45.0, 80.0, -80.0][beat], "kerb_gap": 0.3, "kerb_gap_r": 0.3}
		a.brake = 2.0
		a.x.ind = 0
		for e in ev:
			if not e.has("sLine"): continue
			var d: float = e.sLine - a.s
			if d < 42.0 and a.s < e.sExit: goal = 11.0
			if d < 60.0 and a.s < e.sExit:
				if e.kind == "turn": a.x.ind = -1 if e.turn == "left" else 1
				elif a.s > e.sPrev + 2.0: a.x.ind = -1
		if not a.det.stopping.is_empty(): goal = 0.0
		elif a.det.parked and not off:
			off = idle > 4.0 and ex.out.is_empty()
			goal = 0.0
		if absf(a.v) > 4.0: off = false
		if not a.det.estop.is_empty():
			goal = 0.0
			a.brake = 7.5
		if not ex._man.is_empty(): goal = -3.0 if ex._man.step == "go" and ex._man.far < 9.5 else 0.0
		if ex._show_state == "asked" and a.t - ex._show_t > 5.0: ex.control_used("horn")
		if a.s > 3950.0: goal = 0.0
		a.one(goal, k)
		ex.tick(a.det.f)
	ex.tick(a.det.f)
	for i in 200: ex.tick(a.det.f)
	var text := "\n".join(said)
	if only != "": print(text, "\n t=", a.t, " s=", a.s, " phase=", ex.phase)
	for w in ["At the end of the road, turn left", "sound the horn", "Pull up on the left", "Follow the sat-nav", "take the second exit", "Stop!", "Pull up on the right", "Now reverse", "end of the independent", "turn right, please", "end of the test"]:
		check("examiner says: " + w, [text.contains(w)], [true])
	check("every line is short", [said.all(func(x): return x.split(" ").size() <= 13)], [true])
	check("tell-me card has 3 answers", [cards.size(), cards[0].options.size()], [1, 3])
	a.led.finish()
	check("good driver, whole test, no faults", a.led.faults.map(func(f): return f.kind), [])
	check("good driver passes", [a.led.result().passed, a.led.result().why], [true, "Pass: no serious faults, 0 driving faults. Not a full manual test."])
