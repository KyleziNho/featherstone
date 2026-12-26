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
const RB := {"id": "j", "kind": "roundabout", "s": 300.0, "sLine": 300.0, "sPrev": 330.0, "sExit": 352.0, "turn": "ahead", "exitNo": 2, "signalOn": "none", "signalOff": "left", "lane": "left", "lanes": 2, "laneSource": "markings seen in imagery"}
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
	lights_and_crossings()
	others()
	speed_and_place()
	asked_for()
	manoeuvres()
	sheet()
	script_run()
	var miss := []
	var led = Sim.Ledger.new()
	for h in led.marking.headings: for k in h.kinds: if not covered.has(h.id + "/" + k): miss.append(h.id + "/" + k)
	if only == "": print("fault kinds never provoked: ", miss)
	var src := FileAccess.get_file_as_string("res://coach/detectors.gd") + FileAccess.get_file_as_string("res://coach/ledger.gd")
	print("unused thresholds: ", led.th.keys().filter(func(k): return not src.contains("th." + k)))
	print("%d cases, %d failed" % [total, bad])
	quit(1 if bad or (only == "" and miss) else 0)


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
	j("cuts corner", SIDE_R, {"each": func(a, d, _k): a.x.wrong_side = 1.2 if d < -9.0 and d > -19.0 else 0.0}, ["junction_cut/cut/driving"])
	j("cuts corner at a car", SIDE_R, {"each": func(a, d, _k):
		a.x.oncoming = 12.0
		a.x.wrong_side = 1.2 if d < -9.0 and d > -19.0 else 0.0}, ["junction_cut/cut/serious"])
	j("straight-lines roundabout", RB, {"each": func(a, d, _k): a.x.lat = 1.7 if d < -5.0 and d > -40.0 else 0.0}, ["position_normal/cutting/driving"])
	j("wrong lane, arrows seen", RB, {}, ["position_lane/choice/driving"], {"lane": "right", "lanes": 2})
	j("wrong lane, general rule only", with(RB, {"laneSource": "general rule"}), {}, [], {"lane": "right", "lanes": 2})
	var stop := with(TURN_L, {"control": "stop"})
	j("stop sign obeyed", stop, {"stop": 2.0}, [])
	j("stop sign rolled", stop, {"roll": 6.0}, ["signs/stop/serious"])
	j("ped crossing side road", SIDE_L, {}, ["awareness/ped/serious"], {"peds": {"j": "crossing"}})
	j("ped waiting at side road", SIDE_L, {}, ["awareness/ped/driving"], {"peds": {"j": "waiting"}})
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
		a.det.load_state({"done": {}, "parked": parked, "side": "left", "drive_t": 60.0, "n": 3})
		a.go(2, 0)
		a.go(8, 20, {"sensible": 20.0})
	check("resumed out on the road", goods.call([], back.call(false), 0.0), [])
	check("resumed while pulled up at the kerb, no look", goods.call([], back.call(true), 0.0), ["move_off_safely/none/serious"])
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
	c("stops on the crossing", ["pedestrian_crossings/stopped_on/driving"], func(a):
		a.x.look = "rear"
		a.to(240, 28)
		a.to(290, 15)
		a.to(302, 5)
		a.go(4, 0, {"blocked": true})
		a.go(9, 28), [ZEBRA])


func others() -> void:
	for k in [["meeting", "judge_meeting"], ["overtake", "judge_overtaking"], ["lane", "position_lane"]]:
		for d in [[1.0, ""], [2.5, "driving"], [4.5, "serious"]]:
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
	c("holds back for a car at a narrow place", [], func(a): a.go(16, 12, {"meet": true, "oncoming": 40.0}), [], 12.0)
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
	check("good driver passes", [a.led.result().passed, a.led.result().why], [true, "Pass: no serious faults, 0 driving faults."])
