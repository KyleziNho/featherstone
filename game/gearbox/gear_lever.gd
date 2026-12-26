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
const NEARLY := 0.026                   ## let go past here and it drops in
const OUT_AT := 0.020                   ## back past this, it comes out
const GAIN := 1.1                       ## a short throw: 45 mm of hand is the whole 50 mm of lever
const REACH := 0.17
const LOSE := 0.36                      ## the real hand may wander this far before the lever is let go
const LIFT := 0.022
const GRACE := 0.18                     ## s a half-loose grip still holds; an open hand only 0.06
const FLICKER := 0.06
const LEAN_MAX := 0.60

var pos := Vector2.ZERO                 ## knob x, z: draw this
var gear := 0
var held := false
var glow := false                       ## a free hand is near enough to take it
var lifted := false
var six := false                        ## the old gate
var need_lift := true                   ## six-speed gate only: lift the hand for reverse
var toggle := false                     ## squeeze once to hold, again to let go
var allow := Callable()                 ## (gear) -> bool. false = it grinds and stays out
var may_reverse := Callable()           ## () -> bool. false = the reverse slot is shut (moving)
var likely := 0                         ## gear that suits the speed; only settles close calls
var top_gear: int:
	get: return 6 if six else 5
## A pull along the forearm drifts right as it comes back, and left as it goes forward. This much of
## it is taken out: sideways metres for each metre back. A guess, until a drill or lesson has seen this arm.
var lean := 0.10
var expect := 99                        ## the gear a lesson or drill just asked for: only then does it learn

var _off := Vector2.ZERO
var _y0 := 0.0
var _from := 0                          ## lane it last left
var _was := 0                           ## gear it last left
var _plane := 0
var _let_go := false
var _rest := false                      ## this move began in neutral
var _r_shut := false                    ## came out of 5th: reverse stays shut until it has rested in the middle
var _middle := 0.0
var _edge := Vector2.ZERO               ## where it left neutral
var _press := false
var _loose := 0.0
var _grind_t := 0.0
var _path: Array[Vector2] = []          ## for buttons: places to visit
var _want := 0
var _raw := Vector2.ZERO
var _raw_out := Vector2.ZERO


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


## hand: position in lever space, with y measured from the knob. grip 0..1.
func update(dt: float, hand: Vector3, grip: float, seen: bool, lift_button := false) -> void:
	_grind_t -= dt
	_raw = Vector2(hand.x, hand.z)
	var here := Vector2(hand.x - lean * hand.z, hand.z) * Vector2(1.0, GAIN)
	# Reaching from above or from the wheel is normal, so height counts for less.
	var near := Vector3(hand.x - pos.x, hand.y * 0.7, hand.z - pos.y).length()
	var squeeze := grip > (0.25 if _press else 0.5)
	var pressed := squeeze and not _press
	if seen or not squeeze: _press = squeeze
	glow = seen and not held and near < REACH
	if held:
		_loose = 0.0 if squeeze or toggle else _loose + dt
		var drop := _loose > (GRACE if grip > 0.1 else FLICKER) or (toggle and pressed) or (seen and here.distance_to(pos - _off) > LOSE)
		if drop:
			if seen and gear == 0 and absf(pos.y) >= NEARLY:
				_let_go = true
				_follow(pos, dt)
				_let_go = false
			held = false
			_loose = 0.0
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
		click.emit(0.4)
	if held:
		if not seen: return             # lost sight of the hand: the lever waits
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


## Which lane the hand means. Close calls go to the next gear up or down, then to the gear that
## suits the speed. A lane two away needs a clear push, as the real spring makes it.
func _choose(x: float, forward: bool, exact: bool) -> int:
	var lo := -2 if six and (lifted or not need_lift) and forward else -1
	if exact: return clampi(roundi(x / PLANE), lo, 1)
	var stopped := may_reverse.is_valid() and bool(may_reverse.call())
	var best := 0
	var least := INF
	for p in range(lo, 2):
		var g := gear_at(p, forward)
		var d := absf(x - p * PLANE)
		var far := absi(p - _from)
		if far >= 2 and g != -1 and _was >= 0: d += 0.006 * (far - 1)
		if stopped and g > 2: d += 0.008     # nobody wants 3rd, 4th or 5th standing still
		if p == 0 and _rest: d += 0.009      # from rest, any clear sideways push means the outer lanes
		if g > 0 and _was > 0 and absi(g - _was) == 1: d -= 0.009
		if g == likely: d -= 0.009
		if g == -1 and not six:
			if may_reverse.is_valid() and not stopped: d += 0.020
			# Straight back out of 5th slides across into 4th, as the lock in a real box makes it.
			if _r_shut: continue
			d += 0.006
		if d < least: least = d; best = p
	return best


func _follow(t: Vector2, dt: float, exact := false) -> void:
	if gear != 0:
		var s := slot(gear)
		var inward := t.y * signf(s.y)
		if inward < OUT_AT:
			_from = roundi(s.x / PLANE)
			_plane = _from
			_was = gear
			_edge = Vector2(t.x, 0.0)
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
				if inward > THROW - 0.012:
					_off.x += (s.x - t.x) * (1.0 - exp(-dt / 0.12))
					_raw_out = _raw
			var home := THROW if inward > IN_AT - 0.004 else lerpf(OUT_AT, THROW, (inward - OUT_AT) / (IN_AT - 0.004 - OUT_AT))
			pos = t if exact else Vector2(s.x, signf(s.y) * home)       # the slot holds the knob until it gives
			return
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
	pos = Vector2(lerpf(clampf(t.x, wall, PLANE), p * PLANE, smoothstep(0.010, 0.022, deep)), signf(t.y) * minf(deep, IN_AT - 0.004))
	if exact: pos = t
	if g == 0 or deep < (NEARLY if _let_go else IN_AT): return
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
	_learn(p)
	_from = p
	_r_shut = false
	pos = slot(g)
	if not exact:                            # the slot has pulled it home; the hand carries on from there
		_off = Vector2(_off.x + p * PLANE - t.x, _off.y + signf(t.y) * (THROW - deep))
	click.emit(1.0)
	moved_to.emit(g)


func _shut(why: String) -> void:
	if _grind_t > 0.0: return
	_grind_t = 0.5
	locked.emit(why)


## A change within one lane (1 to 2, 3 to 4) shows which way this arm really pulls.
func _learn(p: int) -> void:
	# Learning from gears nobody asked for would teach it its own mistakes.
	if not held or gear != expect or _rest or p != _from or _was < 1 or gear < 1: return
	var d := _raw - _raw_out
	if absf(d.y) < 0.05: return
	var was := lean
	lean = clampf(lerpf(lean, d.x / d.y, 0.12), -0.15, LEAN_MAX)
	_off.x += (lean - was) * _raw.y          # the knob itself must not jump
