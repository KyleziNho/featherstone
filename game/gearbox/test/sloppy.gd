extends SceneTree
## 1st or reverse? Hands far sloppier than a careful driver's, and the errors counted one by one.
## godot --headless -s res://gearbox/test/sloppy.gd -- [--old=path of an older gear_lever.gd]
## The hand: takes hold up to 9 cm off centre; pulls along the forearm (0 to 35 degrees off straight);
## turns the wrist up to 35 degrees (moves the tracked point and bends the path); sits up to 12 cm high or
## low, so the hand rises or falls as it moves; goes 60% to 170% as far as it should; cuts corners; shakes.
const L := preload("res://gearbox/gear_lever.gd")
var rng := RandomNumberGenerator.new()
var bad := 0

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1

class Arm:
	var yaw: float; var wrist: float; var seat: float; var far: float; var wide: float; var shake: float; var cut: float; var off: Vector3
	func _init(r: RandomNumberGenerator) -> void:
		yaw = deg_to_rad(clampf(r.randfn(16, 9), 0, 35)); wrist = deg_to_rad(r.randf_range(-35, 35)); seat = r.randf_range(-0.12, 0.12)
		shake = r.randf_range(0.0006, 0.002); cut = r.randf_range(0.0, 0.8); fresh(r)
	func fresh(r: RandomNumberGenerator) -> void:
		far = r.randf_range(0.85, 1.9); wide = r.randf_range(0.6, 1.7); off = Vector3(r.randf_range(-0.06, 0.06), r.randf_range(-0.03, 0.08), r.randf_range(-0.06, 0.06))

func change(l: Variant, a: int, b: int, arm: Arm, fps: int) -> Dictionary:
	var gears: Array = []
	var rec := func(g: int): if g != 0: gears.append(g)
	l.reset(a); l.moved_to.connect(rec)
	arm.fresh(rng)
	var s: Vector2 = l.slot(a); var e: Vector2 = l.slot(b)
	var across := (e.x - s.x) * arm.wide
	var out := -s.y; var into := e.y * arm.far
	if absf(across) > 0.001 and a != 0: out *= rng.randf_range(0.8, 1.3)
	var secs := rng.randf_range(0.25, 0.8)
	var dt := 1.0 / fps
	var drift := Vector2.ZERO
	for i in int((secs + 0.35) * fps):
		var u := clampf((i * dt - 0.1) / secs, 0.0, 1.0)
		# Three strokes that run into each other as much as the arm cuts corners.
		var c := arm.cut * 0.22
		var u1 := smoothstep(0.0, 0.33 + c * 0.5, u); var u2 := smoothstep(0.33 - c, 0.66 + c, u); var u3 := smoothstep(0.66 - c, 1.0, u)
		if absf(across) < 0.001: u1 = smoothstep(0.0, 0.5, u); u3 = smoothstep(0.5, 1.0, u)
		var z := out * u1 + into * u3
		var x := across * u2 + z * tan(arm.yaw)
		# The tracked point is about 7 cm from the wrist, so turning the wrist swings it.
		var turn := arm.wrist * u
		x += 0.07 * (sin(turn) * 0.45); z += 0.07 * (1.0 - cos(turn)) * 0.6
		drift = drift * 0.92 + Vector2(rng.randfn(0, arm.shake), rng.randfn(0, arm.shake))
		var y := arm.seat * absf(z) * 3.0 + 0.02 * sin(PI * u) + absf(x) * 0.25
		l.update(dt, Vector3(s.x + x + drift.x, y, s.y + z + drift.y) + arm.off, 1.0 if i > 0 else 0.0, true)
	for i in fps / 2: l.update(dt, Vector3.ONE, 0.0, true)
	l.moved_to.disconnect(rec)
	return {"end": l.gear, "gears": gears}

## guess: 0 the lever has no idea which gear is likely, 1 it guessed right, -1 it guessed the wrong neighbour.
## still: standing still, so reverse is open for every change.
func table(script: GDScript, guess := 0, still := false, taught := true) -> Dictionary:
	rng.seed = 77
	var out := {}
	for pair in [[0, 1], [2, 1], [-1, 1], [0, 2], [1, 2], [2, 3], [3, 2], [3, 4], [4, 3], [4, 5], [5, 4], [0, -1], [1, -1]]:
		var went := {}
		var n := 0; var right := 0; var rev := 0; var other := 0; var none := 0
		for person in 40:
			var arm := Arm.new(rng)
			var l: Variant = script.new()
			if "may_reverse" in l:
				l.may_reverse = func(): return still or (pair[0] <= 1 and pair[1] <= 1)
				l.likely = 0 if guess == 0 else pair[1] if guess == 1 else maxi(2 * pair[0] - pair[1], 0)
				for k in (8 if taught else 0):      # a few asked-for changes, as in the drill, to learn this arm
					l.expect = 2 if k % 2 == 0 else 1
					change(l, 3 - l.expect, l.expect, arm, 90)
				l.expect = 99
			for k in 25:
				var r := change(l, pair[0], pair[1], arm, 90 if k % 2 else 30)
				n += 1
				went[r.gears] = went.get(r.gears, 0) + 1
				if r.end == pair[1] and r.gears == [pair[1]]: right += 1
				elif -1 in r.gears and pair[1] != -1: rev += 1
				elif r.end == 0 and r.gears.is_empty(): none += 1
				else: other += 1
		var key := "%s to %s" % [("R" if pair[0] < 0 else str(pair[0])).replace("0", "N"), "R" if pair[1] < 0 else str(pair[1])]
		out[key] = {"right": 100.0 * right / n, "rev": rev, "n": n}
		print("  %-7s right %5.1f%%   gave REVERSE %d of %d   another gear %d   nothing %d   " % [key, 100.0 * right / n, rev, n, other, none], went if OS.get_cmdline_user_args().has("--where") else "")
	return out

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--old="): print("OLD LEVER"); table(load(a.get_slice("=", 1)))
	print("NEW LEVER, first time, not set up for this arm")
	var t := table(L, 1, false, false)
	print("NEW LEVER, after a drill")
	var t1 := table(L, 1)
	print("NEW LEVER, a wrong guess, standing still with reverse open")
	var t2 := table(L, -1, true)
	var rev := 0; var n := 0
	for k in t:
		if not k.ends_with("R"): rev += t[k].rev + t1[k].rev; n += 2 * t[k].n
	check(t["N to 1"].rev + t["2 to 1"].rev + t["R to 1"].rev == 0, "going for 1st never gives reverse: %d of 3000 (guess wrong as well: %d)" % [t["N to 1"].rev + t["2 to 1"].rev + t["R to 1"].rev, t2["N to 1"].rev + t2["2 to 1"].rev + t2["R to 1"].rev])
	check(rev == 0, "on the move, or changing among 1 and 2 when stopped, no forward change gives reverse: %d of %d (3rd to 4th standing still still can)" % [rev, n])
	var worst := 100.0; var sum := 0.0
	for k in t: worst = minf(worst, t1[k].right); sum += t1[k].right
	print("  average %.1f%%, worst %.1f%%" % [sum / t.size(), worst])
	# Reverse is shut on the move and straight out of 5th
	var l := L.new(); var got := {"r": 0, "shut": 0}
	l.moved_to.connect(func(g): if g == -1: got.r += 1)
	l.locked.connect(func(_w): got.shut += 1)
	for person in 200:
		var arm := Arm.new(rng); arm.wide = 1.0
		l.may_reverse = func(): return true
		l.reset(5)
		for i in 60: l.update(1.0 / 90, Vector3(l.PLANE + 0.0, 0, -l.THROW + 0.12 * smoothstep(5, 40, i)), 1.0 if i > 0 else 0.0, true)
		l.update(0.5, Vector3.ONE, 0.0, true)
	check(got.r == 0 and l.gear == 0 or l.gear == 4, "5th pulled straight back, standing still: never reverse (gives %d)" % l.gear)
	l.may_reverse = func(): return false
	for person in 300: change(l, [0, 3, 4][person % 3], -1, Arm.new(rng), 90)
	check(got.r == 0 and got.shut > 50, "moving: reverse shut, 0 of 300 got in, %d told why" % got.shut)
	l.may_reverse = Callable(); l.reset(5); l.send(-1)
	for i in 200: l.update(1.0 / 90, Vector3.ONE, 0.0, false)
	check(l.gear == -1, "buttons still reach reverse from 5th, by way of the middle")
	print("SLOPPY ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
