extends SceneTree
## Plays the learner's own recorded gear changes through the lever as it is now, and says what goes wrong.
## godot --headless -s res://gearbox/test/replay.gd -- [--file=path of gear-shifts.jsonl]
## Then change numbers in gear_lever.gd and run it again: more right is better, on THEIR hand.
const S := preload("res://gearbox/spec.gd")
const L := preload("res://gearbox/gear_lever.gd")

func _initialize() -> void:
	var file := "user://gear-shifts.jsonl"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--file="): file = a.get_slice("=", 1)
	var all: Array = []
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null: print("No file yet: ", file); quit(1); return
	while not f.eof_reached():
		var line := f.get_line()
		var d: Variant = JSON.parse_string(line) if line != "" else null
		if d is Dictionary: all.append(d)
	for d in all: if d.kind == "drill_score": print("drill: %d of %d right" % [d.calls.filter(func(c): return c[0] == c[1]).size(), d.calls.size()])
	var grabs := all.filter(func(d): return d.has("path"))
	print("%d grabs, %d with a known wanted gear" % [grabs.size(), grabs.filter(func(d): return not asks(d).is_empty()).size()])
	var slants: Array[float] = []
	for d in grabs: slants.append_array(leans(d))
	slants.sort()
	if slants.size() > 0: print("sideways drift of a straight pull: middle %.2f, from %.2f to %.2f (%d pulls)" % [slants[slants.size() / 2], slants[slants.size() / 10], slants[slants.size() * 9 / 10], slants.size()])
	print("as recorded: ", score(grabs, -9.0, false))
	var bias := {"nearest slot": 0, "bias changed it": 0}
	for d in grabs: for e in d.events: if e[1] == "chose": bias["nearest slot" if int(e[2].got) == int(e[2].near) else "bias changed it"] += 1
	print("what decided: ", bias)
	print("lever now:   ", score(grabs, -9.0, true))
	for lean in [0.0, 0.1, 0.2, 0.3, 0.4]: print("  lean %.1f:  " % lean, score(grabs, lean, true).get_slice("|", 0))
	quit()

## [[ms, gear], ...]
func asks(d: Dictionary) -> Array:
	var out: Array = []
	if d.get("want") != null: out.append([0, int(d.want)])
	for e in d.events: if e[1] == "ask": out.append([int(e[0]), int(e[2])])
	return out

func leans(d: Dictionary) -> Array[float]:
	var out: Array[float] = []
	var ins: Array = d.events.filter(func(e): return e[1] == "in")
	var last: Array = [0, "in", d.from]
	for e in ins:
		if last[2] > 0 and e[2] > 0 and (int(last[2]) - 1) / 2 == (int(e[2]) - 1) / 2:
			var a := at(d.path, last[0]); var b := at(d.path, e[0])
			if absf(b.y - a.y) > 50.0: out.append((b.x - a.x) / (b.y - a.y))
		last = e
	return out

func at(path: Array, ms: float) -> Vector2:
	for p in path: if p[0] >= ms: return Vector2(p[1], p[3])
	return Vector2(path[-1][1], path[-1][3])

## First gear that went in after each ask, against the ask.
func score(grabs: Array, lean: float, again: bool) -> String:
	var n := 0; var right := 0; var wrong := {}
	for d in grabs:
		var got: Array = d.events.filter(func(e): return e[1] == "in") if not again else run(d, lean)
		if OS.get_cmdline_user_args().has("--all"): print(d.kind, " ", got.map(func(e): return [e[0], e[2]]), " asked ", asks(d))
		var a := asks(d)
		for i in a.size():
			var until: float = a[i + 1][0] if i + 1 < a.size() else INF
			var hit := got.filter(func(e): return e[0] >= a[i][0] and e[0] < until)
			if hit.is_empty(): continue
			n += 1
			if int(hit[0][2]) == a[i][1]: right += 1
			else:
				var k := "%s gave %s" % [name_(a[i][1]), name_(int(hit[0][2]))]
				wrong[k] = int(wrong.get(k, 0)) + 1
	return "%d of %d right | %s" % [right, n, wrong]

func revs(v: float) -> Dictionary:
	var out := {}
	for g in range(1, 7): out[g] = S.rpm_at(g, v)
	return out

func name_(g: int) -> String: return "R" if g < 0 else str(g)

func run(d: Dictionary, lean: float) -> Array:
	var l := L.new(); var out: Array = []; var t := [0]
	l.six = d.gate == "6"; l.lean = float(d.lean) if lean < -1.0 else lean
	l.toggle = d.get("hold") == "press"
	# Path points are 20 ms apart, so a replayed gear comes a touch late.
	l.moved_to.connect(func(g): if g != 0: out.append([t[0] - 30, "in", g]))
	var open := [true]
	l.may_reverse = func(): return open[0]
	l.reset(int(d.from))
	var was := 0; var k := 0
	var first: Array = d.path[0]
	l.update(0.011, Vector3(first[1], first[2], first[3]) * 0.001, 0.0, true)
	l.pos = Vector2(d.knob[0], d.knob[1])
	for p in d.path:
		while k < d.events.size() and d.events[k][0] <= p[0] - 30:
			var e: Array = d.events[k]
			if e[1] == "speed": l.revs = {} if float(e[2]) < 0.0 else revs(float(e[2]))
			elif e[1] == "r_open": open[0] = int(e[2]) == 1
			elif e[1] == "lean" and lean < -1.0: l.lean = float(e[2])
			k += 1
		t[0] = p[0]
		l.update(maxf((p[0] - was) * 0.001, 0.001), Vector3(p[1], p[2], p[3]) * 0.001, p[6] * 0.01 if d.get("hold") != "press" or l.held == false else 0.0, true)
		was = p[0]
	return out
