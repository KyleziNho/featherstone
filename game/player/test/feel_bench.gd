extends SceneTree
## Measures steering and pedals through the real rig, input and car, with made-up hands.
## The same file runs on older versions of the game, so before and after are the same test.
## feel_bench.ps1 runs both and draws the pictures.   -- --out=<folder> --tag=<name>
## It cannot say whether driving feels good. It finds jumps, shake, lag, reach and overshoot.

const DT := 1.0 / 90.0
const RIM := 0.185

var F: Script = load("res://player/feel.gd")
var has_map := false
var car: PlayerCar
var rig: VRRig
var pivot: Node3D
var out := "user://"
var tag := "now"
var results := {}
var only_roads := false            ## --roads: skip the rest
var rng := RandomNumberGenerator.new()

# The made-up driver.
var clock := [-40.0, 40.0]          ## where each hand is round the rim, degrees
var rate := 0.0
var moving := [-1.0, -1.0]          ## seconds into reaching for a new grip, or -1
var from := [0.0, 0.0]
var to := [0.0, 0.0]
var regrips := 0
var travel := 0.0
var peak := 0.0
var wander := [Vector3.ZERO, Vector3.ZERO]
var seen_wheel: Array[float] = []
var stick_sum := 0.0
var stick_x := 0.0
const LIMITS := [[-170.0, 80.0], [-80.0, 170.0]]   ## as far as an arm goes without strain (a guess)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a == "--roads": only_roads = true
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
	for m in F.get_script_method_list(): has_map = has_map or m.name == "steer_to_wheel"
	_run()


func _run() -> void:
	car = PlayerCar.new()
	root.add_child(car)
	rig = VRRig.new()
	car.body.add_child(rig)
	rig.setup(car, true, true)
	pivot = Node3D.new()
	car.body.add_child(pivot)
	pivot.position = Vector3(0.36, 0.84, -0.34)
	pivot.rotation_degrees.x = -24.0
	rig.set("wheel_pivot", pivot)
	await _frames(5)
	if not only_roads:
		await _still_hands()
		await _lag()
		await _let_go()
		await _reach()
	for road in ["left", "right", "roundabout", "bend30"]:
		for style in ["two", "one", "far", "drop", "blind", "stick"]: await _drive(road, style)
	if not only_roads:
		await _stick_up()
		await _pedals()
	var f := FileAccess.open("%s/%s.json" % [out, tag], FileAccess.WRITE)
	f.store_string(JSON.stringify(results, "  "))
	f.close()
	quit()


func _frames(n: int) -> void:
	for i in n: await physics_frame


func note(k: String, v: Variant) -> void:
	results[k] = v
	print("%-34s %s" % [k, v])


func rim(deg: float, r := RIM, z := 0.0) -> Vector3:
	return Vector3(sin(deg_to_rad(deg)) * r, cos(deg_to_rad(deg)) * r, z)


func wheel_for(steer: float, v: float) -> float:
	return F.call("steer_to_wheel", steer, v) if has_map else steer * float(F.get_script_constant_map().WHEEL_LOCK_DEG)


## Hand shake: slow drift, 9 Hz tremor and tracking noise. 2 to 4 mm at the peaks.
func shake(i: int, t: float) -> Vector3:
	for k in 3: wander[i][k] = wander[i][k] * exp(-DT / 0.6) + rng.randfn(0.0, 1.0) * 0.0011 * sqrt(2.0 * DT / 0.6)
	var tremor := Vector3(sin(t * TAU * 9.0 + i), sin(t * TAU * 8.3 + 2.0 * i), sin(t * TAU * 7.1)) * 0.0010
	return wander[i] + tremor + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.00035


func pose(a: Vector3, b: Vector3, grips: Array, tracked := [true, true], pedals := [0.0, 0.0], sticks := [Vector2.ZERO, Vector2.ZERO]) -> void:
	rig.sim_state = {"grip": grips, "trigger": pedals, "tracked": tracked, "stick": sticks}
	for i in 2:
		if tracked[i]: rig.hands[i].global_position = pivot.global_transform * ([a, b][i])


func fresh(v := 0.0) -> void:
	rng.seed = 7
	car.reset_to(Transform3D.IDENTITY)
	rig.grab = rig.grab.get_script().new()
	rig.set("_on_stick", false)
	if rig.get("drive"): rig.drive.on_stick = false
	car.speed = v
	pose(rim(-90, 0.5, 0.3), rim(90, 0.5, 0.3), [0.0, 0.0])
	await _frames(3)


func rms(a: Array) -> float:
	var s := 0.0
	for x in a: s += x * x
	return sqrt(s / maxf(a.size(), 1.0))


## The part of a signal quicker than about 2 Hz.
func quick(a: Array) -> Array:
	var slow: float = a[0]
	var r := []
	for x in a:
		slow = lerpf(slow, x, 1.0 - exp(-DT * TAU * 2.0))
		r.append(x - slow)
	return r


func _still_hands() -> void:
	for mph in [30, 60]:
		await fresh(mph / Feel.MPH)
		var w := []; var lat := []; var hand := []
		for n in 90 * 40:
			var a := rim(-60) + shake(0, n * DT)
			var b := rim(60) + shake(1, n * DT)
			car.speed = mph / Feel.MPH
			pose(a, b, [1.0, 1.0])
			await physics_frame
			if n > 90:
				w.append(rig.grab.angle); lat.append(car.lateral_accel)
				hand.append((rad_to_deg(atan2(a.x, a.y)) + 60.0 + rad_to_deg(atan2(b.x, b.y)) - 60.0) * 0.5)
		note("still_%d_wheel_shake_deg" % mph, snappedf(rms(quick(w)), 0.001))
		note("still_%d_side_shake_ms2" % mph, snappedf(rms(quick(lat)), 0.0001))
		# After 40 s, how far has the wheel crept away from the hands holding it?
		var off := 0.0
		for i in 450: off += (w[-1 - i] - hand[-1 - i]) / 450.0
		note("still_%d_wheel_crept_deg" % mph, snappedf(absf(off), 0.01))


func _lag() -> void:
	for speed in [20.0, 60.0, 180.0]:
		await fresh(3.0)
		var a := 40.0
		for i in 30:
			pose(rim(-90, 0.5, 0.3), rim(a), [0.0, 1.0])
			await physics_frame
		var before: float = rig.grab.angle
		var ls := []; var cs := []
		for i in int(110.0 / speed / DT):
			a += speed * DT
			pose(rim(-90, 0.5, 0.3), rim(a), [0.0, 1.0])
			car.speed = 3.0
			await physics_frame
			if a > 90.0:
				ls.append(a - 40.0 - (rig.grab.angle - before))
				cs.append(a - 40.0 - (wheel_for(car.steer, 3.0) - before))
		note("lag_wheel_ms_at_%d_deg_s" % speed, snappedf(ls.reduce(func(x, y): return x + y) / ls.size() / speed * 1000.0, 0.1))
		note("lag_roadwheels_ms_at_%d_deg_s" % speed, snappedf(cs.reduce(func(x, y): return x + y) / cs.size() / speed * 1000.0, 0.1))


func _let_go() -> void:
	for mph in [10, 20, 30]:
		var v: float = mph / Feel.MPH
		await fresh(v)
		var goal := wheel_for(0.4, v)
		var a := 0.0
		pose(rim(-90, 0.5, 0.3), rim(a), [0.0, 0.0]); await _frames(2)
		while rig.grab.angle < goal - 1.0 and a < 400.0:
			a = minf(a + 1.5, goal + 4.0)
			pose(rim(-90, 0.5, 0.3), rim(a), [0.0, 1.0])
			car.speed = v
			await physics_frame
		for i in 40:                       # hold still, then open the hand
			car.speed = v
			await physics_frame
		var line := []
		var top := 0.0; var jolt := 0.0; var last: float = rig.grab.angle; var last_r := 0.0; var t := 0.0; var under := 0.0; var gap := 0.0
		var start := last
		while t < 4.0:
			pose(rim(-90, 0.5, 0.3), rim(a, 0.3, 0.1), [0.0, 0.0])
			car.speed = v
			await physics_frame
			t += DT
			var now: float = rig.grab.angle
			var r := (now - last) / DT
			top = maxf(top, absf(r)); jolt = maxf(jolt, absf(r - last_r) / DT); last = now; last_r = r
			under = minf(under, now)
			if t <= 0.151: gap = start - now
			line.append([t, now, car.steer])
		var done := 0.0
		for p in line: if absf(p[1]) > start * 0.05: done = p[0]
		_csv("letgo-%d" % mph, "t,wheel,steer", line)
		note("letgo_%d_top_rate_deg_s" % mph, roundf(top))
		note("letgo_%d_hardest_start_deg_s2" % mph, roundf(jolt))
		note("letgo_%d_seconds_to_centre" % mph, snappedf(done, 0.01))
		note("letgo_%d_overshoot_deg" % mph, snappedf(-under, 0.1))
		note("letgo_%d_lost_in_0.15s_deg" % mph, snappedf(gap, 0.1))


func _reach() -> void:
	var got := []
	for cm in range(2, 31, 2):
		await fresh()
		pose(rim(-90, 0.5, 0.3), rim(60, RIM + cm / 100.0), [0.0, 0.0]); await _frames(4)
		pose(rim(-90, 0.5, 0.3), rim(60, RIM + cm / 100.0), [0.0, 1.0]); await _frames(4)
		if rig.grab.held[1]: got.append(cm)
	note("grab_reach_cm", got.max() if got.size() else 0)
	var least := 1.0
	for g in range(95, 5, -5):
		await fresh()
		pose(rim(-90, 0.5, 0.3), rim(60), [0.0, 0.0]); await _frames(4)
		pose(rim(-90, 0.5, 0.3), rim(60), [0.0, g / 100.0]); await _frames(4)
		if rig.grab.held[1]: least = g / 100.0
	note("least_squeeze_that_holds", least)
	# Held hand drifts away to a comfortable place while still squeezed.
	await fresh()
	var kept := 0
	pose(rim(-90, 0.5, 0.3), rim(60), [0.0, 0.0]); await _frames(4)
	for cm in range(0, 61, 2):
		pose(rim(-90, 0.5, 0.3), rim(60, RIM + cm / 100.0 * 0.7, cm / 100.0 * 0.7), [0.0, 1.0]); await _frames(3)
		if rig.grab.held[1]: kept = cm
	note("still_held_at_cm", kept)


# --- Roads -------------------------------------------------------------------

## Rows of [length m, curvature at the end 1/m]. Curvature changes evenly along each row. + = right.
## Sizes are ordinary UK shapes, not one real place.
const ROADS := {
	"left": {"mph": 9.0, "rows": [[14, 0.0], [3.5, -0.125], [9.0, -0.125], [3.5, 0.0], [30, 0.0]]},
	"right": {"mph": 11.0, "rows": [[14, 0.0], [5, 0.085], [13.5, 0.085], [5, 0.0], [32, 0.0]]},
	"roundabout": {"mph": 14.0, "rows": [[14, 0.0], [5, -0.055], [6, -0.055], [8, 0.065], [34, 0.065], [8, -0.055], [7, -0.055], [5, 0.0], [40, 0.0]]},
	"bend30": {"mph": 30.0, "rows": [[30, 0.0], [20, 0.0125], [50, 0.0125], [20, 0.0], [110, 0.0]]},
}

func _road(rows: Array) -> Array:
	var pts := []
	var p := Vector2.ZERO; var h := 0.0; var k := 0.0
	for r in rows:
		var n := int(r[0] / 0.1)
		for i in n:
			var kk := lerpf(k, r[1], float(i) / n)
			pts.append([p, h, kk])
			h += kk * 0.1
			p += Vector2(sin(h), cos(h)) * 0.1
		k = r[1]
	return pts


## Holds, turns and re-grips like a careful person: 0.15 s behind what is seen, up to 300 deg/s.
func _hands_to(want: float, t: float, style: String) -> Array:
	seen_wheel.append(rig.grab.angle)
	var wheel: float = seen_wheel[maxi(0, seen_wheel.size() - 1 - 7)]
	var both := style in ["two", "drop", "blind"]
	var grips := [1.0 if both else 0.0, 1.0]
	var holding := func(i: int) -> bool: return moving[i] < 0.0 and (both or i == 1)
	var goal := clampf((want - wheel) * 7.0, -300.0, 300.0)
	rate = move_toward(rate, goal, 2600.0 * DT)
	for i in 2:
		if not both and i == 0: continue
		if moving[i] >= 0.0:
			moving[i] += DT
			clock[i] = lerpf(from[i], to[i], smoothstep(0.0, 0.32, moving[i]))
			grips[i] = 0.0
			if moving[i] > 0.36: moving[i] = -1.0; grips[i] = 1.0
			continue
		var next: float = clock[i] + rate * DT
		var lim: Array = LIMITS[i]
		if next > lim[1] or next < lim[0]:
			if absf(want - wheel) > 6.0 and (not both or holding.call(1 - i)):
				regrips += 1
				moving[i] = 0.0; from[i] = clock[i]
				to[i] = lim[0] + 40.0 if next > lim[1] else lim[1] - 40.0
				grips[i] = 0.0
			continue
		clock[i] = next
		if i == 1: travel += absf(rate) * DT
		peak = maxf(peak, absf(clock[i] - (-40.0 if i == 0 else 40.0)))
	var spots := []
	for i in 2:
		var r := RIM; var z := 0.0
		if style == "far": r = 0.235; z = 0.07 + 0.03 * sin(t * 0.8)
		if moving[i] >= 0.0: r = 0.27; z = 0.10
		if not both and i == 0: r = 0.45; z = 0.3
		spots.append(rim(clock[i], r, z) + shake(i, t))
	return [spots[0], spots[1], grips]


func _drive(road: String, style: String) -> void:
	var pts := _road(ROADS[road].rows)
	var v: float = ROADS[road].mph / Feel.MPH
	await fresh(v)
	clock = [-40.0, 40.0]; rate = 0.0; moving = [-1.0, -1.0]; regrips = 0; travel = 0.0; peak = 0.0
	seen_wheel = []; stick_sum = 0.0; stick_x = 0.0
	var at := 0
	var t := 0.0
	var log := []; var errs := []; var steers := []; var lats := []; var past := []
	var drops := [[2.0, 0.2], [3.6, 0.6], [5.6, 2.0]] if style == "drop" else []
	if style == "blind": drops = [[2.0, 0.2], [4.6, 0.6]]
	var over := 0.0
	var jump := 0.0
	var turn_end := 0
	for i in pts.size(): if absf(pts[i][2]) > 0.002: turn_end = i
	var last_wheel := 0.0
	var turns := 0; var ref := 0.0; var going := 0
	while at < pts.size() - 30 and t < 40.0:
		car.speed = v
		# The middle of the back axle should follow the line.
		var rear := car.global_position - car.forward() * Feel.WHEELBASE * 0.5
		var me := Vector2(rear.x, -rear.z - Feel.WHEELBASE * 0.5)
		for k in 40:
			if at + 1 < pts.size() and me.distance_squared_to(pts[at + 1][0]) <= me.distance_squared_to(pts[at][0]): at += 1
		var h: float = pts[at][1]
		var side: float = (me - pts[at][0]).dot(Vector2(cos(h), -sin(h)))        # + = right of the line
		var turned := wrapf(-car._yaw - h, -PI, PI)
		past.append([side, turned])
		var old: Array = past[maxi(0, past.size() - 1 - 13)]                # seen 0.15 s ago
		var look: Array = pts[mini(at + int(v * 0.32 / 0.1), pts.size() - 1)]
		var q := 1.3 / v
		var k_want: float = look[2] - 2.0 * 0.8 * q * old[1] - q * q * old[0]
		var steer := clampf(atan(k_want * Feel.WHEELBASE * (1.0 + Feel.UNDERSTEER * v * v)) / Feel.MAX_ROAD_WHEEL, -1.0, 1.0)
		if style == "stick":
			# A thumb that corrects by eye, and slides up and down as it goes.
			var e := (steer - car.steer) / Feel.steer_limit(v, 4.0)
			stick_sum = clampf(stick_sum + e * 5.0 * DT, -1.0, 1.0)
			stick_x = move_toward(stick_x, clampf(stick_sum + 0.8 * e, -1.0, 1.0), 7.0 * DT)
			var y := 0.35 * sin(t * 1.7)
			pose(rim(-90, 0.5, 0.3), rim(90, 0.5, 0.3), [0.0, 0.0], [true, true], [0.0, 0.0], [Vector2(clampf(stick_x, -sqrt(1.0 - y * y), sqrt(1.0 - y * y)), y), Vector2.ZERO])
		else:
			var hd := _hands_to(wheel_for(steer, v), t, style)
			var ok := true
			for d in drops: if t > d[0] and t < d[0] + d[1]: ok = false
			pose(hd[0], hd[1], hd[2], [ok or style == "drop", ok])       # drop: right hand lost. blind: both
		await physics_frame
		t += DT
		var w: float = rig.grab.angle
		if t > 0.5:
			errs.append(side); steers.append(car.steer); lats.append(car.lateral_accel)
			jump = maxf(jump, absf(w - last_wheel))
			if at > turn_end + int(v * 0.5 / 0.1): over = maxf(over, absf(side))
			if going >= 0 and w < ref - 3.0: going = -1; turns += 1; ref = w
			elif going <= 0 and w > ref + 3.0: going = 1; turns += 1; ref = w
			ref = maxf(ref, w) if going > 0 else minf(ref, w) if going < 0 else ref
		last_wheel = w
		log.append([t, at * 0.1, side, w, car.steer, clock[1], car.lateral_accel, wheel_for(steer, v), me.x, me.y, pts[at][0].x, pts[at][0].y])
	_csv("%s-%s" % [road, style], "t,s,err,wheel,steer,hand,lat,want,x,y,px,py", log)
	var big := 0.0
	for e in errs: big = maxf(big, absf(e))
	var id := "%s_%s_" % [road, style]
	note(id + "lane_error_rms_cm", snappedf(rms(errs) * 100.0, 0.1))
	note(id + "lane_error_max_cm", snappedf(big * 100.0, 0.1))
	note(id + "overshoot_cm", snappedf(over * 100.0, 0.1))
	note(id + "side_shake_ms2", snappedf(rms(quick(lats)), 0.001))
	note(id + "wheel_reversals", turns)
	if style != "stick":
		note(id + "regrips", regrips)
		note(id + "hand_travel_deg", roundf(travel))
		note(id + "hand_peak_deg", roundf(peak))
		note(id + "biggest_step_deg", snappedf(jump, 0.1))


func _csv(id: String, head: String, rows: Array) -> void:
	var f := FileAccess.open("%s/%s-%s.csv" % [out, tag, id], FileAccess.WRITE)
	f.store_line(head)
	for r in rows: f.store_csv_line(PackedStringArray(r.map(func(x): return "%.4f" % x)))
	f.close()


## The learner's own thumb: up, and a little to the left (-0.27, 0.96), which was in the first log.
func _stick_up() -> void:
	await fresh(20.0 / Feel.MPH)
	for i in 180:
		car.speed = 20.0 / Feel.MPH
		pose(rim(-90, 0.5, 0.3), rim(90, 0.5, 0.3), [0.0, 0.0], [true, true], [0.0, 0.0], [Vector2(-0.27, 0.96), Vector2.ZERO])
		await physics_frame
	note("stick_up_2s_drift_m", snappedf(absf(car.global_position.x), 0.01))
	await fresh(20.0 / Feel.MPH)
	var top := 0.0; var t90 := 0.0; var line := []
	for i in 270:
		car.speed = 20.0 / Feel.MPH
		pose(rim(-90, 0.5, 0.3), rim(90, 0.5, 0.3), [0.0, 0.0], [true, true], [0.0, 0.0], [Vector2(1.0 if i < 135 else 0.0, 0.0), Vector2.ZERO])
		await physics_frame
		line.append([i * DT, car.steer, car.lateral_accel])
		top = maxf(top, car.lateral_accel)
	for p in line: if t90 == 0.0 and p[2] > top * 0.9: t90 = p[0]
	_csv("stickstep", "t,steer,lat", line)
	note("stick_full_20mph_side_ms2", snappedf(top, 0.01))
	note("stick_full_20mph_time_to_90pct_s", snappedf(t90, 0.01))


# --- Pedals ------------------------------------------------------------------

func pedal(brake: float, go: float) -> void:
	pose(rim(-90, 0.5, 0.3), rim(90, 0.5, 0.3), [0.0, 0.0], [true, true], [brake, go])


func _pedals() -> void:
	var table := []
	for i in range(1, 21):
		await fresh(12.0)
		var x := i * 0.05
		for n in 90 * 90:
			pedal(0.0, x)
			await physics_frame
		table.append([x, car.speed_mph])
	_csv("cruise", "trigger,mph", table)
	for mph in [20.0, 30.0, 40.0, 60.0]:
		var x := 0.0; var slope := 0.0
		for i in range(1, table.size()):
			if table[i][1] >= mph and table[i - 1][1] < mph:
				slope = (table[i][1] - table[i - 1][1]) / 5.0
				x = table[i - 1][0] + (mph - table[i - 1][1]) / slope / 100.0
				break
		note("trigger_for_%d_mph" % mph, snappedf(x, 0.01))
		note("mph_per_1pct_trigger_at_%d" % mph, snappedf(slope, 0.01))
	# A thumbless finger holding 20 and 30: sees the dial 0.4 s late, moves in small steps, trembles.
	for mph in [20.0, 30.0]:
		await fresh(mph / Feel.MPH)
		var x := 0.2; var hist := []; var sp := []; var sum := 0.2
		for n in 90 * 60:
			hist.append(car.speed_mph)
			if n % 45 == 0:
				var e: float = mph - hist[maxi(0, n - 36)]
				sum = clampf(sum + e * 0.004, 0.0, 1.0)
				x = clampf(sum + e * 0.02, 0.0, 1.0)
			pedal(0.0, clampf(snappedf(x, 0.03) + rng.randfn(0.0, 0.01), 0.0, 1.0))
			await physics_frame
			if n > 90 * 15: sp.append(car.speed_mph - mph)
		var worst := 0.0
		for e in sp: worst = maxf(worst, absf(e))
		note("hold_%d_error_rms_mph" % mph, snappedf(rms(sp), 0.01))
		note("hold_%d_error_worst_mph" % mph, snappedf(worst, 0.01))
	for x in [0.2, 0.35, 0.5, 1.0]:
		await fresh()
		var t := 0.0; var t20 := 0.0; var t30 := 0.0; var top := 0.0; var jerk := 0.0; var last := 0.0; var line := []
		while t < 25.0:
			pedal(0.0, x)
			await physics_frame
			t += DT
			top = maxf(top, car.accel); jerk = maxf(jerk, (car.accel - last) / DT); last = car.accel
			if t20 == 0.0 and car.speed_mph >= 20.0: t20 = t
			if t30 == 0.0 and car.speed_mph >= 30.0: t30 = t
			line.append([t, car.speed_mph, car.accel])
		_csv("go-%d" % (x * 100), "t,mph,accel", line)
		note("go_%d_0to20_s" % (x * 100), snappedf(t20, 0.1))
		note("go_%d_0to30_s" % (x * 100), snappedf(t30, 0.1))
		note("go_%d_peak_ms2" % (x * 100), snappedf(top, 0.01))
		note("go_%d_peak_jerk_ms3" % (x * 100), snappedf(jerk, 0.1))
	for x in [0.2, 0.35, 0.5, 0.7, 1.0]:
		await fresh(30.0 / Feel.MPH)
		var p0 := car.global_position; var t := 0.0; var most := 0.0; var end := 0.0; var line := []; var stopped := false
		while t < 25.0 and not stopped:
			pedal(x, 0.0)
			await physics_frame
			t += DT
			most = maxf(most, -car.accel)
			# Lurch: how hard it is still slowing in the last quarter second before it stands still.
			if car.speed_mph > 0.05: end = -car.accel
			stopped = car.speed_mph < 0.01
			line.append([t, car.speed_mph, car.accel])
		_csv("stop-%d" % (x * 100), "t,mph,accel", line)
		note("brake_%d_from30_m" % (x * 100), snappedf(car.global_position.distance_to(p0), 0.1) if stopped else -1.0)
		note("brake_%d_peak_ms2" % (x * 100), snappedf(most, 0.01))
		note("brake_%d_final_lurch_ms2" % (x * 100), snappedf(end, 0.01))
	await fresh()
	for i in 90: pedal(0.4, 0.0); await physics_frame
	var c := []; var t3 := 0.0; var jk := 0.0; var la := 0.0
	for i in 90 * 8:
		pedal(0.0, 0.0)
		await physics_frame
		c.append([i * DT, car.speed_mph, car.accel])
		jk = maxf(jk, (car.accel - la) / DT); la = car.accel
		if t3 == 0.0 and car.speed_mph > 3.0: t3 = i * DT
	_csv("creep", "t,mph,accel", c)
	note("creep_mph", snappedf(car.speed_mph, 0.1))
	note("creep_seconds_to_3mph", snappedf(t3, 0.01))
	note("creep_peak_jerk_ms3", snappedf(jk, 0.1))
	await fresh(30.0 / Feel.MPH)
	for i in 90 * 5: pedal(0.0, 0.0); await physics_frame
	note("coast_5s_from_30_mph", snappedf(car.speed_mph, 0.1))
