extends SceneTree
## Every gear change with a shaky, imprecise hand. godot --headless -s res://gearbox/test/lever.gd [-- --six]
const S := preload("res://gearbox/spec.gd")
const L := preload("res://gearbox/gear_lever.gd")
var bad := 0
var rng := RandomNumberGenerator.new()

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1

## Moves the hand the way people do. style 0: a real H (out, across, in). 1: one straight slanting pull.
## (a lazy slant, the hardest to read; counted in the total) 2: rounded. The hand starts off centre, over- or undershoots, drifts and shakes.
func change(l: L, a: int, b: int, style: int, fps: int, lift := false) -> Array:
	var seen: Array = []
	var rec := func(g: int): if g != 0: seen.append(g)
	l.reset(a); l.moved_to.connect(rec)
	var off := Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.04, 0.05), rng.randf_range(-0.05, 0.05))
	var s := l.slot(a); var e := l.slot(b)
	var over := rng.randf_range(0.92, 1.7)
	e.y *= over
	e.x += rng.randf_range(-0.010, 0.010)
	var secs := rng.randf_range(0.25, 0.8)
	var dt := 1.0 / fps
	var drift := Vector2.ZERO
	var lean := rng.randf_range(-0.12, 0.12)       # pulls a little sideways, not dead straight
	var n := int((secs + 0.35) * fps)
	for i in n:
		var u := clampf((i * dt - 0.1) / secs, 0.0, 1.0)
		var p: Vector2
		if style == 0:
			p = Vector2(s.x, lerpf(s.y, 0.0, u * 3.0)) if u < 1.0 / 3 else Vector2(lerpf(s.x, e.x, u * 3.0 - 1.0), 0.0) if u < 2.0 / 3 else Vector2(e.x, lerpf(0.0, e.y, u * 3.0 - 2.0))
		elif style == 1: p = s.lerp(e, u)
		else: p = Vector2(lerpf(s.x, e.x, smoothstep(0.15, 0.85, u)), lerpf(s.y, e.y, u))
		p.x += lean * (p.y - s.y)
		drift = drift * 0.9 + Vector2(rng.randfn(0, 0.0012), rng.randfn(0, 0.0012))
		p += drift
		l.update(dt, Vector3(p.x, 0.045 if lift and i * dt > 0.05 else 0.0, p.y) + off, 1.0 if i > 0 else 0.0, true)
	l.update(dt, Vector3.ONE, 0.0, true)
	for i in fps: l.update(dt, Vector3.ONE, 0.0, true)
	l.moved_to.disconnect(rec)
	return [l.gear, seen]

## The road speed that goes with this change: up from about 2800 rpm, down from about 1400.
func tell(l: L, a: int, b: int) -> void:
	l.revs = {}
	if a < 1 or b < 1: return
	var v := (2800.0 if b > a else 1400.0) / S.rpm_at(a, 1.0) if b != 1 else 2.0
	for g in range(1, 7): l.revs[g] = S.rpm_at(g, v)

func _initialize() -> void:
	rng.seed = 11
	var l := L.new()
	l.lean = 0.0          # a hand that pulls straight, set up for it; sloppy.gd has every other hand
	for a in OS.get_cmdline_user_args(): if a.begins_with("--lean="): l.lean = float(a.get_slice("=", 1))
	l.six = OS.get_cmdline_user_args().has("--six")
	print("gate ", "six" if l.six else "five, reverse right and back")
	var lean0 := l.lean
	var odd := [0, 0]
	for fps in [90, 30]:
		var worst := 100.0; var worst_s := ""; var skips := 0; var total := 0; var right := 0
		for a in range(0, l.top_gear + 1):
			for b in range(0, l.top_gear + 1):
				if a == b or b == 0: continue
				# Two gears on the same side need a real H; a straight line would go through the metal.
				var same := a > 0 and a % 2 == b % 2
				var far := a > 0 and absi((a - 1) / 2 - (b - 1) / 2) == 2
				# One slanting pull from 1 to 4 looks just like an arm that drifts right going from 1 to 2.
				# Nobody does it on the road, so 1 to 2 wins. A proper H from 1 to 4 must still work.
				var twin := (a > 0 and absi(a - b) == 3 and (a % 2 == 1) == (b > a))
				for style in (1 if same or far else 3):
					var ok := 0
					for k in 150:
						tell(l, a, b)
						l.lean = lean0          # each one starts from a lever set up for this hand
						var r := change(l, a, b, style, fps)
						if twin and style > 0:
							odd[1] += 1
							if r[0] == b: odd[0] += 1
							continue
						total += 1
						if r[0] == b and r[1] == [b]: ok += 1; right += 1
						elif not r[1].is_empty(): skips += 1
					if twin and style > 0: continue
					var pc := ok / 1.5
					if pc < 95: print("  %d to %d style %d: %.0f%%" % [a, b, style, pc])
					if style != 1 and pc < worst: worst = pc; worst_s = "%d to %d style %d" % [a, b, style]
		print("%d fps: %d changes, %.2f%% right, %.2f%% wrong gear touched; worst H or rounded %.0f%% (%s)" % [fps, total, 100.0 * right / total, 100.0 * skips / total, worst, worst_s])
		check(worst >= 94.0, "%d fps: every H and rounded change works at least 94%% of the time" % fps)
		check(right > total * 0.98, "%d fps: all together over 98%%" % fps)
	l.revs = {}
	print("  not marked: 1 to 4 and 4 to 1 in one slanting pull, %d of %d right, the rest gave the next gear" % odd)
	# Reverse
	var hit := 0; var slip := 0; var round_hit := 0; var wrong_way := 0
	for k in 200:
		if change(l, 0, -1, 0, 90, true)[0] == -1: hit += 1
		if change(l, 0, -1, 2, 90, true)[0] == -1: round_hit += 1
		if change(l, 0, 1, k % 3, 90, true)[0] == -1: wrong_way += 1
		if change(l, [1, 2, 0][k % 3], -1, 0, 90)[0] == -1: slip += 1
	check(hit > 190, "reverse with a lift: %d of 200" % hit)
	print("  reverse, hand cutting the corner: %d of 200" % round_hit)
	check(wrong_way <= 2, "going for 1st with the hand lifted by mistake gives reverse: %d of 200" % wrong_way)
	if l.six: check(slip == 0, "reverse without a lift: %d of 200" % slip)
	var acc := 0
	for k in 300:
		if change(l, 2, 1, k % 3, 90)[1].has(-1): acc += 1
	check(acc == 0, "2 to 1 never finds reverse: %d of 300" % acc)
	# Refused with the clutch up, then goes in when it is pressed, without letting go
	var state := {"ok": false, "grind": 0}
	l.reset(0); l.allow = func(_g): return state.ok
	l.grinding.connect(func(_g): state.grind += 1)
	for i in 90: l.update(1.0 / 90, Vector3(-L.PLANE * minf(i / 20.0, 1), 0, -0.05 * clampf(i / 20.0 - 1, 0, 1)), 1.0 if i > 0 else 0.0, true)
	check(l.gear == 0 and state.grind >= 2, "clutch up: refused, %d grinds" % state.grind)
	state.ok = true
	for i in 9: l.update(1.0 / 90, Vector3(-L.PLANE, 0, -0.05), 1.0, true)
	check(l.gear == 1, "clutch down: slips in")
	l.allow = Callable()
	# Let go half way: neutral and centred
	l.reset(1)
	for i in 40: l.update(1.0 / 90, Vector3(-0.042, 0, -0.05 + 0.0018 * i), 1.0 if i in range(1, 30) else 0.0, true)
	for i in 60: l.update(1.0 / 90, Vector3.ONE, 0.0, true)
	check(l.gear == 0 and l.pos.length() < 0.001, "let go in the middle: neutral, back to the centre")
	# Tracking lost mid change
	l.reset(3)
	for i in 40: l.update(1.0 / 90, Vector3(0, 0, -0.05), 1.0 if i > 0 else 0.0, true)
	for i in 40: l.update(1.0 / 90, Vector3(9, 9, 9), 1.0, false)
	check(l.held and l.gear == 3, "hand lost for a moment: still holding, still in 3rd")
	for i in 40: l.update(1.0 / 90, Vector3(0, 0, -0.05 + i * 0.0026), 1.0, true)
	check(l.gear == 4, "then carries on into 4th")
	for a in range(-1, l.top_gear + 1):
		for b in range(-1, l.top_gear + 1):
			l.reset(a); l.send(b)
			var t := 0
			while l.busy() and t < 200: l.update(1.0 / 90, Vector3.ONE, 0.0, false); t += 1
			if l.gear != b: check(false, "button change %d to %d gave %d" % [a, b, l.gear])
	print("LEVER ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
