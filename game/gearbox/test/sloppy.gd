extends SceneTree
## 1st or reverse? Hands far sloppier than a careful driver's, and the errors counted one by one.
## godot --headless -s res://gearbox/test/sloppy.gd -- [--old=path of an older gear_lever.gd]
## The hand: takes hold up to 9 cm off centre; pulls along the forearm (0 to 35 degrees off straight);
## turns the wrist up to 35 degrees (moves the tracked point and bends the path); sits up to 12 cm high or
## low, so the hand rises or falls as it moves; goes 60% to 170% as far as it should; cuts corners; shakes.
const L := preload("res://gearbox/gear_lever.gd")
const S := preload("res://gearbox/spec.gd")
## Changes a driver makes all the time, and ones that are rare but real or simply odd.
const LIKELY := [[0, 1], [0, 2], [1, 2], [2, 1], [2, 3], [3, 2], [3, 4], [4, 3], [4, 5], [5, 4], [0, -1], [-1, 1], [1, -1]]
const BLOCK := [[5, 3], [4, 2], [3, 5], [5, 2]]
const ODD := [[1, 3], [1, 4], [1, 5], [2, 4], [2, 5], [3, 1], [4, 1], [5, 1], [2, -1]]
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

## Road speed when someone makes this change, m/s: up at 2200 to 3500 rpm in the gear left, down at 1100 to 1800.
func speed_for(a: int, b: int) -> float:
	if a <= 0 or b <= 0: return 0.0
	if b == 1: return rng.randf_range(0.5, 3.0)
	return rng.randf_range(2200, 3500) / S.rpm_at(a, 1.0) if b > a else rng.randf_range(1100, 1800) / S.rpm_at(a, 1.0)

func tell(l: Variant, a: int, v: float) -> void:
	l.may_reverse = func(): return v < 0.45
	if "revs" in l:
		l.revs = {}
		for g in range(1, 6): l.revs[g] = S.rpm_at(g, v)
	else:                                # the pushed five-gear lever, 26e88ff
		var r := S.rpm_at(a, v) if a > 0 else 0.0
		l.likely = 1 if v < 0.45 else 0 if a < 1 else mini(a + 1, 5) if r > 1800.0 else maxi(a - 1, 1) if r < 1500.0 else 0

## odd: any speed at all, whatever the change. still: standing still.
func table(script: GDScript, taught: bool, pairs: Array, mode := "") -> Dictionary:
	rng.seed = 77
	var out := {}
	for pair in pairs:
		var a: int = pair[0]; var b: int = pair[1]
		var n := 0; var right := 0; var rev := 0; var other := {}; var none := 0; var over := 0
		for person in 40:
			var arm := Arm.new(rng)
			var l: Variant = script.new()
			tell(l, 1, 3.0)
			for k in (8 if taught else 0):      # a few asked-for changes, as in the set-up, to learn this arm
				var g := 2 if k % 2 == 0 else 1
				if "expect" in l: l.expect = g
				change(l, 3 - g, g, arm, 90)
			if "expect" in l: l.expect = 99
			for k in 25:
				var v := speed_for(a, b)
				if mode == "odd" and a > 0 and b > 0: v = rng.randf_range(0.5, 20.0)
				if mode == "still": v = 0.0
				tell(l, a, v)
				var r := change(l, a, b, arm, 90 if k % 2 else 30)
				n += 1
				if r.end == b and r.gears == [b]: right += 1
				elif -1 in r.gears and b != -1: rev += 1
				elif r.end == 0 and r.gears.is_empty(): none += 1
				else:
					var g: int = r.gears[0] if r.gears[0] != b else r.gears[-1]
					other[g] = other.get(g, 0) + 1
					if g > 0 and v > 0.45 and S.rpm_at(g, v) > 6500.0: over += 1
		out[key(a, b)] = {"right": 100.0 * right / n, "rev": rev, "n": n, "other": other, "none": none, "over": over}
	return out

func key(a: int, b: int) -> String: return "%s to %s" % [("R" if a < 0 else "N" if a == 0 else str(a)), "R" if b < 0 else str(b)]

func show(title: String, pairs: Array, old: Array, now: Array) -> void:
	print(title, "   right %, before and after set-up")
	for p in pairs:
		var k := key(p[0], p[1])
		var o := "" if old.is_empty() else "   26e88ff %5.1f %5.1f" % [old[0][k].right, old[1][k].right]
		print("  %-7s %5.1f %5.1f%s   wrong after: %s%s%s" % [k, now[0][k].right, now[1][k].right, o, now[1][k].other, " R %d" % now[1][k].rev if now[1][k].rev else "", " none %d" % now[1][k].none if now[1][k].none else ""])

func _initialize() -> void:
	var old: GDScript = null
	for a in OS.get_cmdline_user_args(): if a.begins_with("--old="): old = load(a.get_slice("=", 1))
	var rev := 0; var first := 0; var over := 0; var n := 0
	var t := {}
	for set_ in [["LIKELY", LIKELY], ["BLOCK CHANGES", BLOCK], ["ODD", ODD]]:
		var now := [table(L, false, set_[1]), table(L, true, set_[1])]
		show(set_[0], set_[1], [] if old == null else [table(old, false, set_[1]), table(old, true, set_[1])], now)
		t[set_[0]] = now
	var fw := LIKELY.filter(func(p): return p[0] > 0 and p[1] > 0)
	var any_v := [table(L, false, fw, "odd"), table(L, true, fw, "odd")]
	show("LIKELY, but at any speed, sensible or not", fw, [], any_v)
	var still := [table(L, false, fw, "still"), table(L, true, fw, "still")]
	show("LIKELY, standing still with reverse open", fw, [] if old == null else [table(old, false, fw, "still"), table(old, true, fw, "still")], still)
	for x in t.values() + [any_v, still]:
		for tt in x: for k in tt:
			if k.ends_with("R"): continue
			rev += tt[k].rev; over += tt[k].over; n += tt[k].n
			if k.ends_with("to 1"): first += tt[k].rev
	check(first == 0, "going for 1st never gives reverse: %d" % first)
	check(rev <= n / 1000, "forward changes that gave reverse, at any speed or none: %d of %d" % [rev, n])
	check(over <= n / 500, "wrong gears that would badly over-rev: %d of %d" % [over, n])
	for k in t["LIKELY"][1]: check(t["LIKELY"][1][k].right >= 90.0, "%s after set-up at least 90%%: %.1f%%" % [k, t["LIKELY"][1][k].right])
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
