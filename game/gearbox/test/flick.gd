extends SceneTree
## Quick flicks: the whole move takes 0.15 to 0.3 s and the hand opens before it is finished.
## godot --headless -s res://gearbox/test/flick.gd -- [--old=path of an older gear_lever.gd]
const L := preload("res://gearbox/gear_lever.gd")
const S := preload("res://gearbox/spec.gd")
const PAIRS := [[0, 1], [1, 2], [2, 1], [2, 3], [3, 2], [3, 4], [4, 3], [4, 5], [5, 4]]
var rng := RandomNumberGenerator.new()
var bad := 0
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1

func speed_for(a: int, b: int) -> float:
	if a == 0: return 0.0
	if b == 1: return rng.randf_range(0.5, 3.0)
	return rng.randf_range(2200, 3500) / S.rpm_at(a, 1.0) if b > a else rng.randf_range(1100, 1800) / S.rpm_at(a, 1.0)

## open: how much of the way from the middle into the new slot is done when the fingers open. Then the hand
## leaves for the wheel. b = 0: pulls it out to neutral and lets go there.
func flick(l: Variant, a: int, b: int, open: float, fps: int, v: float, slow_open: bool) -> int:
	l.may_reverse = func(): return v < 0.45
	l.revs = {}
	for g in range(1, 6): l.revs[g] = S.rpm_at(g, v)
	l.reset(a)
	var s: Vector2 = l.slot(a); var e: Vector2 = l.slot(b)
	var yaw := tan(deg_to_rad(rng.randf_range(0, 28)))
	l.lean = yaw * rng.randf_range(0.6, 1.2)          # as learned in the set-up, not perfectly
	var secs := rng.randf_range(0.15, 0.30); var far := rng.randf_range(0.95, 1.4); var wide := rng.randf_range(0.8, 1.3)
	var dt := 1.0 / fps; var grip := 1.0; var opened := false; var left := 0.0
	l.update(dt, Vector3(s.x, 0, s.y), 0.0, true)
	for i in 8: l.update(dt, Vector3(s.x, 0, s.y), 1.0, true)
	for i in int(0.8 * fps):
		var u := clampf(i * dt / secs, 0.0, 1.0)
		var k := smoothstep(0.0, 1.0, u)
		var z := lerpf(0.0, e.y * far - s.y, k)
		var x := (e.x - s.x) * wide * smoothstep(0.2, 0.75, u) + z * yaw
		var there := (s.y + z) * signf(e.y - s.y) / (0.05 * far) if b != 0 else k
		if there >= open or u >= 1.0: opened = true
		if opened: grip = maxf(0.0, grip - dt / (0.10 if slow_open else 0.01)); left += dt
		var p := Vector2(s.x + x, s.y + z) + Vector2(rng.randfn(0, 0.001), rng.randfn(0, 0.001))
		var away := maxf(0.0, left - 0.05)
		l.update(dt, Vector3(p.x + away * 0.5, away * 0.5, p.y - away * 0.4), grip, true)
	return l.gear

func run(script: GDScript) -> Dictionary:
	rng.seed = 5
	var out := {"worst": 100.0, "rev": 0, "over": 0, "n": 0, "lines": [], "neutral": 0, "nn": 0}
	for pair in PAIRS:
		var line := "  %d to %d " % pair
		for open in [0.0, 0.3, 0.6, 1.0]:
			var right := 0; var none := 0
			for k in 300:
				var v := speed_for(pair[0], pair[1])
				var g := flick(script.new(), pair[0], pair[1], open, [90, 90, 45][k % 3], v, k % 2 == 0)
				out.n += 1
				if g == pair[1]: right += 1
				elif g == 0: none += 1
				if g == -1: out.rev += 1
				if g > 0 and g != pair[1] and v > 0.45 and S.rpm_at(g, v) > 6500.0: out.over += 1
			line += "  %3d%% (N %2d%%)" % [right / 3, none / 3]
			if open > 0.1: out.worst = minf(out.worst, right / 3.0)
		out.lines.append(line)
	# At any speed, and standing still with reverse open
	for pair in PAIRS + [[4, 1], [5, 2], [3, 1]]:
		for k in 300:
			var v := 0.0 if k % 2 else rng.randf_range(0.5, 30.0)
			var g := flick(script.new(), pair[0], pair[1], rng.randf(), 90, v, k % 3 == 0)
			out.n += 1
			if g == -1: out.rev += 1
			if g > 0 and g != pair[0] and g != pair[1] and v > 0.45 and S.rpm_at(g, v) > 6500.0: out.over += 1
	# Taken out of gear and left in the middle: neutral
	for a in [1, 2, 3, 4, 5]:
		for k in 200:
			out.nn += 1
			if flick(script.new(), a, 0, rng.randf_range(0.9, 1.0), 90, 8.0, k % 2 == 0) == 0: out.neutral += 1
	return out

func _initialize() -> void:
	print("right, let go at: the middle, 30%, 60%, all the way in")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--old="):
			var o := run(load(a.get_slice("=", 1)))
			print("BEFORE"); for x in o.lines: print(x)
			print("  reverse %d, over-rev %d, of %d; out to neutral stays there %d of %d" % [o.rev, o.over, o.n, o.neutral, o.nn])
	var r := run(L)
	print("NOW"); for x in r.lines: print(x)
	check(r.worst >= 90.0, "let go from 30%% in, at least 90%% right: worst %.0f%%" % r.worst)
	check(r.rev == 0, "never reverse: %d of %d" % [r.rev, r.n])
	check(r.over == 0, "never a gear that over-revs: %d" % r.over)
	check(r.neutral >= r.nn * 0.98, "taken out and left in the middle stays in neutral: %d of %d" % [r.neutral, r.nn])
	print("FLICK ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
