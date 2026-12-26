extends "res://coach/tests/world_run.gd"
## Other drivers breaking a rule, with the real traffic and the real marking: whoever responds is never blamed for it,
## and whoever does nothing for a danger they had time for is.
##   godot --headless --xr-mode off --fixed-fps 90 --path game res://tests/rules_run.tscn [-- --only=stops]
const EVERY := ["position_normal", "mirrors", "signals", "progress", "following"]      # not what these cases are about

## rule, where the learner is, their mph, where the other car is, coming towards them, its speed
const PLACES := [
	["stops_suddenly", 9560.0, 27.0, 9618.0, false, 12.0],
	["tailgates", 9400.0, 27.0, 9375.0, false, 12.0],
	["over_line", 9560.0, 27.0, 9730.0, true, 12.0],
	["speeding", 9560.0, 27.0, 9730.0, true, 12.0],
	["pulls_out", 0.0, 27.0, 0.0, false, 0.0]]


func cases() -> void:
	for q in PLACES:
		if only != "" and not str(q[0]).contains(only): continue
		for how in ["eases off", "does nothing"]:
			if q[0] == "pulls_out":
				var tried := 0
				for at in range(300, 11400, 150):
					if tried >= 4: break
					if await one(q, how, float(at)): tried += 1
				if tried == 0: bad += 1; print("FAIL pulls_out never happened")
			else: await one(q, how, q[1])


func one(q: Array, how: String, at: float) -> bool:
	var tr = w.traffic
	tr.rule_breakers = false
	tr.clear_all()
	await begin(at, q[2])
	tr.only_rule = q[0]
	tr.rule_every = Vector2(500, 500)
	tr._rule = ""; tr._breaker = null; tr.broken.clear()
	tr._rule_t = tr.clock + 0.3
	tr.rule_breakers = true
	if q[3] > 0.0: put(q[3], q[4], q[5])
	else: tr.want = 1
	var hit := [0]
	var react := -1.0
	var gone := 0.0
	var seen := ""
	var top: float = q[2]
	while gone < 16.0:
		if q[0] == "pulls_out" and tr.broken.is_empty() and (gone > 9.0 or line.speed(s) < 10.5): tr.rule_breakers = false; return false
		var c = null
		for o in tr.cars: if o.breaking != "" or tr.clock - o.broke_t < 3.0: c = o
		var goal := top
		var hard := 2.5
		if c != null and how == "eases off" and q[0] in ["stops_suddenly", "pulls_out"]:
			seen = c.breaking
			if react < 0.0: react = gone
			var d := line.project(c.x, c.y, s, 120)
			var room: float = d.x - s - 2.1 - c.hl
			if gone - react > 0.8 and d.z < 9.0 and room > 0.0 and room < v * v / 5.0 + v * 1.4 + 6.0: goal = 0.0 if c.v < v else top; hard = clampf(v * v / (2.0 * maxf(room - 2.0, 0.5)), 1.5, 6.0)
		await go(0.1, goal, 0.0, hard)
		for o in tr.cars:
			var r := Vector2(o.x - me.global_position.x, o.y + me.global_position.z)
			if r.length() < 3.0 and hit[0] == 0:
				hit[0] = 1
				if v > 0.3 or absf(o.v) > 0.3: det._bump = {"t": det.t, "kind": "vehicle", "id": str(o.id), "v": v, "at": det._at(), "blame": v > 0.44, "stood": det._stood, "cut": det._cut_up(), "ours": det._ours(), "sure": absf(o.v) < 0.3}
				v = 0.0
		gone += 0.1
	tr.rule_breakers = false
	var fresh: int = tr.broken.size()
	led.finish()
	var got: Array = led.faults.map(func(a): return "%s/%s/%s" % [a.heading, a.kind, a.severity]).filter(func(k): return not EVERY.any(func(z): return k.begins_with(z)))
	total += 1
	# Doing nothing is only a mistake where something had to be done.
	var ok: bool = fresh > 0 and (got.is_empty() if how == "eases off" or q[0] in ["tailgates", "over_line", "speeding"] else not got.is_empty() or (hit[0] == 0 and q[0] == "pulls_out"))
	if not ok: bad += 1
	print("%s %s at %d: learner %s  touched %d  %s  broke %s" % ["ok  " if ok else "FAIL", q[0], at, how, hit[0], got, tr.broken])
	return fresh > 0