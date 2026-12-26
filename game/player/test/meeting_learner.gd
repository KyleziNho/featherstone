extends RefCounted
## One made-up learner for the parked-cars tests: eyes a moment late, feet and hands that work the real car.
## Never reads the judge. See meeting.gd for the kinds of driver.

const DT := 1.0 / 90.0
var car: PlayerCar
var coach: MeetingCoach
var d := {}
var longest_block := 0.0
var hardest := 0.0


## Eyes, feet and hands of one learner. Returns robot controls.
static func person(who: String, p_seed: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = p_seed * 101 + who.hash()
	var q := {"who": who, "speed": r.randf_range(7.5, 11.0), "react": r.randf_range(0.7, 1.1), "look": r.randf_range(3.0, 4.0), "stood": 0.0, "seen": {}, "done": false, "poked": 0.0, "clear": r.randf_range(0.85, 1.05)}
	if who == "racer": q.speed = r.randf_range(9.5, 13.0)
	if who == "tight": q.clear = 0.12
	return q


func drive() -> Dictionary:
	var me := coach.read_car()
	var p: Dictionary = coach.plan
	if coach.t < 0.05: longest_block = 0.0; hardest = 0.0
	hardest = maxf(hardest, -car.accel)
	var J := MeetingRoad.TURN
	var blocks: Array = p.blocks
	var i := 0
	while i < blocks.size() and me.tail > blocks[i].y + 0.3: i += 1
	# --- Who is coming, as a person sees it: a moment late.
	var threat := 1e9                      # nose of the nearest one that is really moving
	var threat_v := 0.0
	var standing := false
	var blocker := 1e9
	for c in coach.cars:
		if c.nose() < me.tail - 0.5: continue
		if absf(c.v) > 0.3: d.seen[c.id] = d.seen.get(c.id, 0.0) + DT
		else: d.seen[c.id] = 0.0
		if c.v > 0.3 and d.seen[c.id] > d.react:
			if c.nose() < threat: threat = c.nose(); threat_v = maxf(c.v, c.cruise * 0.8)
		elif c.v <= 0.3: standing = true
		blocker = minf(blocker, c.nose())
	var want: float = d.speed
	var x := MeetingRoad.LEARNER_X
	var stop_at := 1e9
	var side: int = p.side
	# --- Give way or go, for the next stretch. My own rule of thumb: a slow count to the end of it.
	if i < blocks.size() and side < 0:
		var b: Vector2 = blocks[i]
		var inside: bool = me.nose > b.x - 2.0 and me.xmax > -0.2
		var need: float = (b.y + 8.0 - me.s) / 8.0 + 2.2 + maxf(0.0, 5.0 - me.v) * 0.4
		var it: float = (threat - b.y - 11.0) / maxf(threat_v, 1.0)
		var wait := false
		if d.who in ["good", "careful", "late", "tight", "poke"]:
			# Never set off into the first stretch with someone already on the way.
			if i == 0 and threat < 1e8: wait = it < need or threat < blocks[-1].y + 75.0
			else: wait = it < need
		if d.who == "careful" and i == 0 and d.stood < d.look: wait = true
		if d.who == "dither": wait = i == 0
		if d.who == "poke" and i == 0 and threat < 1e8 and not inside: wait = true
		if inside: wait = false
		var line: float = b.x - (11.0 if i == 0 else 7.0)
		if d.who == "careful" and i == 0 and me.nose > line - 3.0 and me.v < 0.3: d.stood += DT
		if wait: stop_at = line
		# Leaving my side only when it is my turn. Out in good time, back in after the last car.
		var out: bool = not wait and me.nose > b.x - 13.0
		if out or inside: x = _out_x(b, p, d)
		if i > 0 and me.nose > b.x - 13.0 and me.nose < b.x + 1.0 and me.x < 0.4 and d.who != "racer": want = minf(want, 2.8)      # out of a gap: slowly
		if inside:
			want = minf(want, 8.9 if d.who != "racer" else want)
			# Caught inside: ease off, or stop if nose to nose.
			if d.who != "racer" and threat < 1e8:
				var after: bool = i + 1 < blocks.size()
				if it < (b.y + 8.0 - me.s) / maxf(me.v, 2.0): stop_at = minf(stop_at, me.nose + maxf(1.0, (threat - me.nose) * 0.35 - 3.0)); want = minf(want, 4.0)
				elif after: want = minf(want, 6.0)
			elif d.who != "racer" and blocker < me.nose + 14.0 and blocker < b.y + 9.5: stop_at = blocker - 5.0
		if d.who == "poke" and i == 0 and me.nose > b.x - 13.0:
			# Pulls out in front of the car that is coming, then stops there.
			if threat < 1e8 or standing: d.poked += DT
			if d.poked < 14.0 and (threat < 1e8 or d.poked > 0.0):
				x = 0.9
				stop_at = b.x - 0.6
				wait = false
			if threat < 1e8 and me.v < 0.3 and me.xmax > 0.1: longest_block += DT
	elif i < blocks.size():
		# Their parked cars. I keep going, but stop for anyone who comes out.
		var b: Vector2 = blocks[0]
		if d.who == "dither": stop_at = b.x - 12.0
		elif d.who == "careful" and d.stood < d.look:
			stop_at = b.x - 14.0
			if me.v < 0.3 and me.nose > stop_at - 3.0: d.stood += DT
		if d.who not in ["racer", "dither"]:
			want = minf(want, 8.0)
			if threat < blocks[-1].y + 12.0:
				if me.nose < b.x - 11.0: stop_at = b.x - 12.0
				elif blocker < me.nose + 45.0: stop_at = minf(stop_at, me.nose + maxf(0.8, (blocker - me.nose) * 0.35 - 4.0))
			elif blocker < me.nose + 9.0 and blocker < blocks[-1].y + 3.0: stop_at = me.nose
	# A car standing in the gap ahead: keep left and go gently past.
	if d.who != "racer" and side < 0 and i > 0 and i < blocks.size() and blocker < blocks[i].x + 1.0 and blocker > me.tail and me.nose < blocks[i].x - 2.0:
		x = MeetingRoad.LEARNER_X
		want = minf(want, 2.5)
		stop_at = minf(stop_at, blocks[i].x - 7.0)
	elif d.who != "racer" and blocker < me.nose + 14.0 and me.xmax > 0.1: want = minf(want, 2.2)
	# --- The right turn
	var ctl := {"indicator": 0}
	var look := ""
	if coach.kind == "turn" and i >= blocks.size():
		if me.nose > J - 40.0 and me.x < 5.0: ctl.indicator = 1
		var u: float = J - me.nose
		if u < 52.0 and u > 45.0: look = "rear"
		if u < 45.0 and u > 41.0: look = "right"
		x = -1.02
		want = minf(want, maxf(3.2, sqrt(maxf(0.0, u - 5.0) * 2.4 + 10.0)))
		var it: float = (threat - J - 4.0) / maxf(threat_v, 1.0)
		var turning: bool = me.h > 0.12 or d.done
		if not turning and d.who != "racer":
			if it > -0.5 and it < 5.5: stop_at = J - 5.2
			if d.who == "careful" and d.stood < d.look + 3.0:
				stop_at = J - 5.2
				if me.v < 0.3 and u < 8.0: d.stood += DT
			if d.who == "dither": stop_at = J - 5.2
		if (me.s > J - 3.6 and stop_at > 1e8) or turning:
			d.done = true
			want = 4.2
			return _to(me, Vector2(maxf(me.x + 3.4, 3.0), J + 1.45), want, 1e9, ctl, look, d)
	car.look_target = look
	if d.who == "late" and stop_at < 1e8:
		# Leaves it to the last moment.
		var left: float = stop_at + 4.0 - me.nose
		if left > me.v * me.v / 13.0 + 0.8 and me.v > 2.0: stop_at = 1e9
		else: stop_at += 4.0
	return _to(me, Vector2(x, me.s + clampf(me.v * 0.75, 4.6, 7.0)), want, stop_at, ctl, look, d)


## Sideways place for passing this stretch.
func _out_x(b: Vector2, p: Dictionary, d: Dictionary) -> float:
	var edge := -9.0
	for q in p.cars: if q.s > b.x - 1.0 and q.s < b.y + 1.0: edge = maxf(edge, q.x + q.size.y * 0.5)
	return minf(edge + d.clear + Feel.HALF_WIDTH, 1.75)


func _to(me: Dictionary, aim: Vector2, want: float, stop_at: float, ctl: Dictionary, look: String, _d: Dictionary) -> Dictionary:
	car.look_target = look
	# Pure pursuit from the back axle, the way the car really turns.
	var back := Vector2(me.x, me.s) - Vector2(sin(me.h), cos(me.h)) * Feel.WHEELBASE * 0.5
	var to := aim - back
	var a := atan2(to.x, to.y) - float(me.h)
	var curve := 2.0 * sin(a) / to.length()
	ctl.steer = clampf(atan(curve * Feel.WHEELBASE * (1.0 + Feel.UNDERSTEER * me.v * me.v)) / Feel.MAX_ROAD_WHEEL, -1.0, 1.0)
	var left: float = stop_at - me.nose
	var goal := want
	if stop_at < 1e8: goal = minf(goal, sqrt(maxf(0.0, left - 0.3) * 2.0 * 2.4))
	if goal < 0.25 and me.v < 0.6: ctl.brake = 0.5
	elif me.v > goal + 0.25:
		var need: float = me.v * me.v / (2.0 * maxf(left - 0.2, 0.3)) if stop_at < 1e8 else 1.5
		ctl.brake = clampf(pow(clampf(need, 0.8, 8.4) / 8.4, 1.0 / 1.75), 0.1, 1.0)
	elif me.v < goal: ctl.throttle = clampf(0.12 + (goal - me.v) * 0.25 + goal * 0.018, 0.0, 0.8)
	return ctl
