extends "res://coach/tests/route_run.gd"
## The examiner and a signal that the wheel switches off: the careful stand-in drives the real route, presses each
## signal ONCE, and the car's own self-cancel (player_car.gd) turns it off. There should be no signal faults, and
## no signal lost before its junction. Same options as route_run.gd.
var real: PlayerCar
var asked := 0
var auto := 0
var by_hand := 0
var fake_dir := 0.0

func _act() -> void:
	super()
	var want: int = me.indicator
	if real == null:
		real = PlayerCar.new()
		real.indicator_cancelled.connect(func(): auto += 1; print("  CANCELLED at ", int(s)))
		fake_dir = line.dir(s)
	var dt := 1.0 / Engine.physics_ticks_per_second
	if want != asked:                # pressed once; and off by hand 2 s after its junction if the wheel has not done it
		asked = want
		if want != 0: real.input.indicator = want
	if want == 0 and real.indicator != 0:
		off_in += dt
		if off_in > 2.0: real.input.indicator = 0; by_hand += 1; print("  BY HAND at ", int(s))
	else: off_in = 0.0
	var turned := angle_difference(fake_dir, line.dir(s)) / dt
	fake_dir = line.dir(s)
	yaw = lerpf(yaw, turned, 0.08)
	real.input.source = "vr"
	real.speed = v
	real.yaw_rate = yaw * SIGN
	var bend: float = 0.0 if v < 0.5 else -real.yaw_rate / v
	real.steer = clampf(atan(Feel.WHEELBASE * bend * (1.0 + Feel.UNDERSTEER * v * v)) / Feel.MAX_ROAD_WHEEL, -1.0, 1.0)
	real._self_cancel(dt)
	me.indicator = real.indicator
	if over or s > float(a.get("to", 1e9)) - 14.0:
		if not told: told = true; print("SIGNALS by the wheel ", auto, ", by hand ", by_hand)
var off_in := 0.0
var yaw := 0.0
var told := false
const SIGN := -1.0          # the route's direction grows to the right, the car's yaw to the left