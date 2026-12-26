extends RefCounted
## The gear stick as pure maths, so it is tested without a headset.
## Metres at the knob, in the lever's own space: x right, z back, y up. x picks the lane, z the gear.
##   1 3 5     z = -THROW                 R 1 3 5
##   | | |     z = 0, neutral             | | | |      the old six-speed gate, still a choice
##   2 4 R     z = +THROW                   2 4 6
## Only the hand's MOVEMENT since the grip counts, never where the hand is or how the wrist turns.

signal moved_to(gear: int)              ## went in, or 0 = came out
signal grinding(gear: int)              ## refused; repeats while still pushing
signal click(strength: float)           ## for the hand
signal locked(why: String)              ## reverse is shut: "moving", "lift"
signal let_go

const PLANE := 0.042
const THROW := 0.050
const IN_AT := 0.042                    ## this far in, the slot pulls the knob home
const IN_SURE := 0.033                  ## sooner when there is no doubt which slot is meant
const SURE := 0.020
const NEARLY := 0.024                   ## let go past here and it drops in
const OUT_AT := 0.020                   ## back past this, it comes out
const GAIN := 1.1                       ## a short throw: 45 mm of hand is the whole 50 mm of lever
const REACH := 0.17
const LOSE := 0.36                      ## the real hand may wander this far before the lever is let go
const LIFT := 0.022
const GRACE := 0.18                     ## s a half-loose grip still holds; an open hand only 0.06
const FLICKER := 0.06
const FLICK := 0.12                     ## m/s: let go faster than this and the lever carries on
const CARRY := 0.052                    ## s it would carry on for: must take it well into a slot
const FLICK_SURE := 0.004               ## between two lanes it stays in neutral
const LEAN_MAX := 0.60
const TRUST := 0.5                      ## how much one pull may straighten itself
const LEARN := 0.06

var pos := Vector2.ZERO                 ## knob x, z: draw this
var gear := 0
var held := false
var glow := false                       ## a free hand is near enough to take it
var lifted := false
var six := false                        ## the old gate
var need_lift := true                   ## six-speed gate only: lift the hand for reverse
var land := Vector3.ZERO                ## where this hand comes down, from the knob: it may take hold anywhere between the two
var toggle := false                     ## squeeze once to hold, again to let go
var allow := Callable()                 ## (gear) -> bool. false = it grinds and stays out
var may_reverse := Callable()           ## () -> bool. false = the reverse slot is shut (moving)
var revs := {}                          ## gear -> engine rpm at this road speed. Empty = not known
var chose := {}                         ## why the last gear went in, for the recording
var top_gear: int:
	get: return 6 if six else 5
## A pull along the forearm drifts right as it comes back, and left as it goes forward. This much of
## it is taken out: sideways metres for each metre back. A guess at first; every change teaches it.
var lean := 0.10

var _off := Vector2.ZERO
var _y0 := 0.0
var _from := 0                          ## lane it last left
var _was := 0                           ## gear it last left
var _plane := 0
var _let_go := false
var _flicking := false
var _rest := false                      ## this move began in neutral
var _r_shut := false                    ## came out of 5th: reverse stays shut until it has rested in the middle
var _middle := 0.0
var _edge := Vector2.ZERO               ## where it left neutral
var _press := false
var _loose := 0.0
var _grind_t := 0.0
var _path: Array[Vector2] = []          ## for buttons: places to visit
var _want := 0
var _sure := 0.0                        ## how clear the lane is, metres
var _raw := Vector2.ZERO
var _raw_out := Vector2.ZERO
var _reading := false                   ## coming out of a slot
var _bend := 0.0
var _across := false                    ## this pull began by cutting sideways to the next lane
var _new_lean := NAN
var _seen := false
var _speed := Vector2.ZERO              ## of the hand, m/s
var _rise := 0.0                        ## m/s upwards
var _y_was := 0.0
var _left_at := Vector2.ZERO            ## where the hand was then
var _thrown := Vector2.ZERO             ## the same when the fingers began to open. Zero = no flick
var _pulls := 0


func slot(g: int) -> Vector2:
	if g == 0: return Vector2.ZERO
	if g < 0: return Vector2(-2 * PLANE, -THROW) if six else Vector2(PLANE, THROW)
	return Vector2(((g - 1) / 2 - 1) * PLANE, -THROW if g % 2 == 1 else THROW)


func gear_at(plane: int, forward: bool) -> int:
	if plane == -2: return -1 if forward and six else 0
	if plane == 1 and not forward and not six: return -1
	return (plane + 1) * 2 + (1 if forward else 2)


## The pattern as printed on the knob.
func pattern() -> String: return "R 1 3 5\n   2 4 6" if six else "1 3 5\n2 4 R"


func reset(g := 0) -> void:
	gear = g; pos = slot(g); held = false; _path.clear(); _plane = roundi(pos.x / PLANE); _from = _plane; _was = g
	lifted = false; _r_shut = false; _loose = 0.0


## From the hand to the knob, or to the way between the knob and where this hand comes down. The stick itself never moves.
func far(hand: Vector3) -> float:
	var p := Vector3(hand.x - pos.x, hand.y * 0.7, hand.z - pos.y)
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, Vector3.ZERO, land * Vector3(1.0, 0.7, 1.0)))


## hand: position in lever space, with y measured from the knob. grip 0..1.
func update(dt: float, hand: Vector3, grip: float, seen: bool, lift_button := false) -> void:
	_grind_t -= dt
	var was_at := _raw
	_raw = Vector2(hand.x, hand.z)
	if held and seen and _seen: _speed = _speed.lerp((_raw - was_at) / maxf(dt, 0.001), 1.0 - exp(-dt / 0.025))
	if held and seen and _seen: _rise = lerpf(_rise, (hand.y - _y_was) / maxf(dt, 0.001), 1.0 - exp(-dt / 0.025))
	_y_was = hand.y
	_seen = seen
	var here := Vector2(hand.x - lean * hand.z, hand.z) * Vector2(1.0, GAIN)
	# Reaching from above or from the wheel is normal, so height counts for less.
	var near := far(hand)
	var squeeze := grip > (0.25 if _press else 0.5)
	var pressed := squeeze and not _press
	if seen or not squeeze: _press = squeeze
	glow = seen and not held and near < REACH
	if held:
		# From here the hand is leaving: it moves the lever no more, or it would drag it out again on its way to
		# the wheel. Still moving well at this moment is a flick. Closing the hand again carries on as before.
		if squeeze and not (toggle and pressed): _thrown = Vector2.ZERO
		elif _loose == 0.0:
			# A hand going up is leaving the knob, not throwing it.
			_thrown = _speed if gear == 0 and _rise < absf(_speed.y) * 0.6 else Vector2.ZERO
			_left_at = _raw
		_loose = 0.0 if squeeze or toggle else _loose + dt
		var drop := _loose > (GRACE if grip > 0.1 else FLICKER) or (toggle and pressed) or (seen and here.distance_to(pos - _off) > LOSE)
		if drop:
			if seen and gear == 0 and absf(pos.y) >= NEARLY:
				_let_go = true
				_follow(pos, dt)
				_let_go = false
			elif seen and gear == 0 and _thrown != Vector2.ZERO: _carry_on(dt)
			held = false
			_loose = 0.0
			_reading = false
			_keep_lean()
			click.emit(0.15)
			let_go.emit()
	# Also takes hold when an already closed hand arrives, but only close to the knob.
	elif seen and ((pressed and near < REACH) or (squeeze and not toggle and near < 0.06)):
		held = true
		_path.clear()
		_off = pos - here
		_y0 = hand.y
		_rest = gear == 0
		_raw_out = _raw
		_speed = Vector2.ZERO
		_rise = 0.0
		_thrown = Vector2.ZERO
		click.emit(0.4)
	if held:
		if not seen: return             # lost sight of the hand: the lever waits
		if _loose > 0.0: return
		lifted = lift_button or hand.y - _y0 > LIFT
		_follow(here + _off, dt)
	elif not _path.is_empty():
		lifted = true
		var to := _path[0]
		_follow(pos.move_toward(to, 0.55 * dt), dt, true)
		if not _path.is_empty() and pos.distance_to(to) < 0.002: _path.pop_front()
		if _path.is_empty(): _settle(dt)
	else:
		lifted = false
		_settle(dt)


## Let go in the middle of a quick move: the lever finishes it, the way a thrown lever does. Only when the
## hand was clearly on its way into a slot. Never into reverse, never into a gear that over-revs the engine.
func _carry_on(dt: float) -> void:
	if absf(_thrown.y) < FLICK: return
	var side := signf(_thrown.y)
	var way := Vector2(clampf(_thrown.x / absf(_thrown.y), -1.2, 1.2), side)
	if pos.y * side + absf(_thrown.y) * CARRY * GAIN < NEARLY: return
	var raw := _raw
	var off := _off
	_raw = _left_at
	_flicking = true
	_let_go = true
	for i in 40:
		_raw += way * 0.004
		_follow(Vector2(_raw.x - lean * _raw.y, _raw.y) * Vector2(1.0, GAIN) + _off, dt)
		if gear != 0: break
	_let_go = false
	_flicking = false
	_raw = raw
	_off = off


## No hand on it: springs to the middle of neutral, or stays in gear.
func _settle(dt: float) -> void:
	var to := slot(gear)
	pos = pos.lerp(to, 1.0 - exp(-dt * 22.0))
	if gear == 0: _from = 0; _plane = 0; _was = 0; _r_shut = false


## Move by itself to a gear (keys, pad, flicks, robot).
func send(g: int) -> void:
	if held or g == _want and not _path.is_empty(): return
	_want = g
	_path.clear()
	if absf(pos.y) > 0.004: _path.append(Vector2(pos.x, 0.0))
	if gear == 5 and g == -1: _path.append(Vector2.ZERO)
	if g != 0:
		_path.append(Vector2(slot(g).x, 0.0))
		_path.append(slot(g))
	else: _path.append(Vector2.ZERO)


func busy() -> bool: return not _path.is_empty()


func _reverse_open() -> bool:
	return not _r_shut and (not may_reverse.is_valid() or may_reverse.call())


## How easy each gear is to reach from the one just left, in millimetres of sideways slack.
## Neighbours are easy, jumps need a clear move. HARD_LIMIT keeps every gear reachable: a hand near the
## middle of a lane always gets that lane.
const EASY := {
	1: {2: 10, 3: 2, 4: -3, 5: -8},
	2: {3: 10, 1: 2, 4: 2, 5: -5},
	3: {4: 10, 2: 4, 5: -2, 1: -8},
	4: {3: 10, 5: 6, 2: 2, 6: 4, 1: -7},
	5: {4: 10, 6: 10, 3: 6, 2: -6, 1: -10},
	6: {5: 10, 4: 4, 3: 0, 2: -8, 1: -10}}
const HARD_LIMIT := 14.0
const TOO_FAST := 6500.0                ## rpm: this gear would badly over-rev the engine


## Slack for one gear, millimetres: the gear left, then road speed and revs. Never more than HARD_LIMIT.
func slack(g: int) -> float:
	var stopped := may_reverse.is_valid() and bool(may_reverse.call())
	if g == -1:
		if six: return 0.0
		if may_reverse.is_valid() and not stopped: return -20.0
		return -22.0 if _was >= 3 else 0.0      # nobody goes from 3rd or 4th into reverse
	var e := 0.0
	if _was > 0: e = EASY[_was].get(g, 0.0)
	if stopped:
		if g == 1: e += 8.0
		elif g > 2 and _was < 3: e -= 8.0             # nobody wants 3rd, 4th or 5th standing still
	elif revs.has(g):
		var r: float = revs[g]
		if r > TOO_FAST: return -26.0
		if r > 4500.0 and _was > 0 and g < _was: return -20.0      # a harsh jump down, such as 5th to 1st
		if r < 900.0: e -= 6.0                        # it would labour
		if _was > 0 and g != _was:
			var now: float = revs[_was]
			if now > 2300.0: e += 4.0 if g > _was else -4.0
			elif now < 1500.0: e += 4.0 if g < _was else -4.0
		elif _was == 0 and r > 1300.0 and r < 3200.0: e += 6.0
	return clampf(e, -HARD_LIMIT, HARD_LIMIT)


## Which lane the hand means: the nearest, unless it is a close call.
func _choose(x: float, forward: bool, exact: bool) -> int:
	var lo := -2 if six and (lifted or not need_lift) and forward else -1
	if exact: return clampi(roundi(x / PLANE), lo, 1)
	var best := 0
	var least := INF
	var second := INF
	for p in range(lo, 2):
		var g := gear_at(p, forward)
		# Straight back out of 5th slides across into 4th, as the lock in a real box makes it.
		if g == -1 and not six and _r_shut: continue
		var d := absf(x - p * PLANE)
		if (p == 1 and x > PLANE) or (p == lo and x < p * PLANE): d = 0.0      # against the end wall
		if p == 0 and _rest: d += 0.011      # from rest, any clear sideways push means the outer lanes
		d -= slack(g) * 0.001
		if _across and p == _from: d += 0.008
		if d < least: second = least; least = d; best = p
		elif d < second: second = d
	_sure = second - least
	return best


func _follow(at: Vector2, dt: float, exact := false) -> void:
	var t := at
	if _bend != 0.0 and gear == 0 and not exact: t.x -= _bend * (_raw.y - _raw_out.y)
	if gear != 0:
		var s := slot(gear)
		var inward := t.y * signf(s.y)
		if inward < OUT_AT:
			_from = roundi(s.x / PLANE)
			_plane = _from
			_was = gear
			_edge = Vector2(t.x, 0.0)
			_reading = not exact
			_rest = false
			_r_shut = gear == 5 and not six
			_middle = 0.0
			gear = 0
			click.emit(0.35)
			moved_to.emit(0)
		else:
			if not exact:
				# Pushing past the end, or drifting sideways in gear, does not build up.
				if inward > THROW: _off.y += s.y - t.y
				if inward > THROW - 0.012: _off.x += (s.x - t.x) * (1.0 - exp(-dt / 0.12))
				if inward > THROW - 0.004: _raw_out = _raw
			var home := THROW if inward > IN_AT - 0.004 else lerpf(OUT_AT, THROW, (inward - OUT_AT) / (IN_AT - 0.004 - OUT_AT))
			pos = t if exact else Vector2(s.x, signf(s.y) * home)       # the slot holds the knob until it gives
			return
	if _reading and (t.y * signf(slot(_was).y)) < 0.014:
		_read_pull()
		t.x -= _bend * (_raw.y - _raw_out.y)
	var wall := -2.0 * PLANE if six and (lifted or not need_lift) else -PLANE
	if six and need_lift and not lifted and t.x < wall - 0.025 and t.y < -0.01: _shut("lift")
	if absf(t.y) < 0.012:
		pos = Vector2(clampf(t.x, wall, PLANE), t.y)
		_plane = roundi(pos.x / PLANE)
		_edge = t
		_middle = _middle + dt if absf(pos.x) < PLANE * 0.4 else 0.0
		if _middle > 0.15 or exact and _middle > 0.0: _r_shut = false
		return
	var forward := t.y < 0.0
	if _edge.y * t.y < 0.0: _edge = t
	# A slanting pull is still on its way across: judge where it is heading, not where it is.
	var run := absf(t.y) - absf(_edge.y)
	var aim := t.x
	if run > 0.008 and not exact: aim += clampf((t.x - _edge.x) / run, -1.2, 1.2) * maxf(THROW - absf(t.y), 0.0) * 0.8
	var p := _choose(aim, forward, exact)
	if p != _plane:
		_plane = p
		click.emit(0.12)
	var g := gear_at(p, forward)
	var deep := absf(t.y)
	pos = Vector2(lerpf(clampf(t.x, wall, PLANE), p * PLANE, smoothstep(0.010, 0.022, deep)), signf(t.y) * minf(deep, IN_SURE - 0.002))
	if exact: pos = t
	var take := NEARLY if _let_go else IN_SURE if _sure > SURE and not exact else IN_AT
	if g == 0 or deep < take: return
	if _flicking and (g == -1 or _sure < FLICK_SURE or revs.get(g, 0.0) > TOO_FAST): return
	if g == -1 and not _reverse_open():
		_shut("moving")
		if exact: _path.clear()
		elif deep > IN_AT + 0.012: _off.y -= signf(t.y) * (deep - IN_AT - 0.012)
		return
	if allow.is_valid() and not allow.call(g):
		if _grind_t <= 0.0:
			_grind_t = 0.28
			grinding.emit(g)
		if exact: _path.clear()
		elif deep > IN_AT + 0.012: _off.y -= signf(t.y) * (deep - IN_AT - 0.012)
		return
	gear = g
	chose = {"got": g, "near": gear_at(clampi(roundi(aim / PLANE), -1, 1), forward), "x": roundi(aim * 1000.0), "sure": roundi(minf(_sure, 1.0) * 1000.0), "slack": roundi(slack(g))}
	_from = p
	_r_shut = false
	pos = slot(g)
	if not exact:                            # the slot has pulled it home; the hand carries on from there
		_off = Vector2(_off.x + p * PLANE - at.x, _off.y + signf(t.y) * (THROW - deep))
	_keep_lean()
	click.emit(1.0)
	moved_to.emit(g)


func _shut(why: String) -> void:
	if _grind_t > 0.0: return
	_grind_t = 0.5
	locked.emit(why)


## The first part of every pull, still inside its slot, shows which way this arm really pulls: nobody has
## gone sideways yet. It straightens this change at once, and slowly teaches the lever this arm.
func _read_pull() -> void:
	_reading = false
	var d := _raw - _raw_out
	if not held or absf(d.y) < 0.018: return
	var slope := d.x / d.y
	# An arm drifts right as it comes back: 0 to about 0.5. The other way, or far more, is no arm: it is
	# someone cutting straight across to the next lane (2 to 3, 3 to 2, 4 to 5, 5 to 4), so leave it alone.
	_across = slope < -0.15
	var arm := smoothstep(-0.25, 0.0, slope) * (1.0 - smoothstep(0.55, 0.85, slope))
	if arm < 0.05: return
	_bend = (slope - lean) * TRUST * arm
	if arm < 0.95: return
	_pulls += 1
	_new_lean = clampf(lerpf(lean, slope, maxf(1.0 / (_pulls + 2.0), LEARN)), -0.15, LEAN_MAX)


func _keep_lean() -> void:
	_bend = 0.0
	_across = false
	if is_nan(_new_lean): return
	_off.x += (_new_lean - lean) * _raw.y          # the knob itself must not jump
	lean = _new_lean
	_new_lean = NAN
