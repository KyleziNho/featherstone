extends RefCounted
## The gear stick as pure maths, so it is tested without a headset.
## Metres at the knob, in the lever's own space: x right, z back, y up. x picks the plane, z the gear.
##   R 1 3 5     z = -THROW
##   | | | |     z = 0 (neutral; the spring rests between 3 and 4)
##     2 4 6     z = +THROW
## Only the hand's MOVEMENT since the grip counts, so nobody has to aim or look down.

signal moved_to(gear: int)              ## went in, or 0 = came out
signal grinding(gear: int)              ## refused; repeats while still pushing
signal click(strength: float)           ## for the hand
signal locked                           ## pushed at reverse without lifting

const PLANE := 0.042
const THROW := 0.050
const IN_AT := 0.042                    ## this far in, the gear engages
const NEARLY := 0.028                  ## let go past here and it drops in
const OUT_AT := 0.022                   ## back past this, it comes out
const REACH := 0.13
const LOSE := 0.28
const LIFT := 0.07                      ## PC stopgap: 0.022 let a small hand rise pick R when 1st was wanted (headset, 26 December)

var pos := Vector2.ZERO                 ## knob x, z: draw this
var gear := 0
var held := false
var glow := false                       ## a free hand is near enough to take it
var lifted := false                     ## reverse ring up
var need_lift := true                   ## reverse lock on
var top_gear := 6
var allow := Callable()                 ## (gear) -> bool. false = it grinds and stays out
var likely := 0                         ## gear that suits the speed; only settles close calls

var _off := Vector2.ZERO
var _y0 := 0.0
var _from := 0                          ## plane it last left
var _plane := 0
var _let_go := false
var _rest := false                      ## this move began in neutral
var _edge := Vector2.ZERO               ## where it left neutral
var _press := false
var _grind_t := 0.0
var _path: Array[Vector2] = []          ## for buttons: places to visit
var _want := 0


static func slot(g: int) -> Vector2:
	if g == 0: return Vector2.ZERO
	if g < 0: return Vector2(-2 * PLANE, -THROW)
	return Vector2(((g - 1) / 2 - 1) * PLANE, -THROW if g % 2 == 1 else THROW)


static func gear_at(plane: int, forward: bool) -> int:
	if plane == -2: return -1 if forward else 0
	return (plane + 1) * 2 + (1 if forward else 2)


func reset(g := 0) -> void:
	gear = g; pos = slot(g); held = false; _path.clear(); _plane = roundi(pos.x / PLANE); _from = _plane; lifted = false


## hand: position in lever space, with y measured from the knob. grip 0..1.
func update(dt: float, hand: Vector3, grip: float, seen: bool, lift_button := false) -> void:
	_grind_t -= dt
	var here := Vector2(hand.x, hand.z)
	var near := Vector3(hand.x - pos.x, hand.y, hand.z - pos.y).length()
	var squeeze := grip > (0.35 if _press else 0.55)
	var pressed := squeeze and not _press
	if seen or not squeeze: _press = squeeze
	glow = seen and not held and near < REACH
	if held and (not squeeze or (seen and here.distance_to(pos - _off) > LOSE)):
		if seen and gear == 0 and absf(pos.y) >= NEARLY and not squeeze:
			_let_go = true
			_follow(pos, pos, dt)
			_let_go = false
		held = false
		click.emit(0.15)
	if not held and seen and pressed and near < REACH:
		held = true
		_path.clear()
		_off = pos - here
		_rest = gear == 0
		_y0 = hand.y
		click.emit(0.4)
	if held:
		if not seen: return             # lost sight of the hand: the lever waits
		lifted = lift_button or hand.y - _y0 > LIFT
		_follow(here + _off, here, dt)
	elif not _path.is_empty():
		lifted = true
		var to := _path[0]
		_follow(pos.move_toward(to, 0.55 * dt), pos, dt, true)
		if pos.distance_to(to) < 0.002: _path.pop_front()
		if _path.is_empty(): _settle(dt)
	else:
		lifted = false
		_settle(dt)


## No hand on it: springs to the middle of neutral, or stays in gear.
func _settle(dt: float) -> void:
	var to := slot(gear)
	pos = pos.lerp(to, 1.0 - exp(-dt * 22.0))
	if gear == 0: _from = 0; _plane = 0


## Move by itself to a gear (keys, pad, robot).
func send(g: int) -> void:
	if held or g == _want and not _path.is_empty(): return
	_want = g
	_path.clear()
	if absf(pos.y) > 0.004: _path.append(Vector2(pos.x, 0.0))
	if g != 0:
		_path.append(Vector2(slot(g).x, 0.0))
		_path.append(slot(g))
	else: _path.append(Vector2.ZERO)


func busy() -> bool: return not _path.is_empty()


## Which up-down lane the hand means. The lane it left counts for less when it moves sideways,
## and two lanes away needs a clear, deliberate push, as the real spring makes it.
func _choose(x: float, forward: bool, exact: bool) -> int:
	var lo := -2 if (lifted or not need_lift) and forward else -1
	var hi := (top_gear + 1) / 2 - 2
	if exact: return clampi(roundi(x / PLANE), lo, hi)
	var best := 0
	var least := INF
	for p in range(lo, hi + 1):
		var d := absf(x - p * PLANE)
		var far := absi(p - _from)
		if far >= 2 and p != -2: d += 0.004 * (far - 1)
		if p == 0 and _rest: d += 0.007      # from rest, any clear sideways push means the outer lanes
		if p == -2: d -= 0.002                # lifted on purpose
		if gear_at(p, forward) == likely: d -= 0.005
		if d < least: least = d; best = p
	return best


func _follow(t: Vector2, here: Vector2, dt: float, exact := false) -> void:
	if gear != 0:
		var s := slot(gear)
		var inward := t.y * signf(s.y)
		if inward < OUT_AT:
			_from = roundi(s.x / PLANE)
			_plane = _from
			_edge = Vector2(t.x, 0.0)
			_rest = false
			gear = 0
			click.emit(0.35)
			moved_to.emit(0)
		else:
			if not exact:
				# Pushing past the end, or drifting sideways in gear, does not build up.
				if inward > THROW: _off.y += s.y - t.y
				if inward > THROW - 0.012: _off.x += (s.x - t.x) * (1.0 - exp(-dt / 0.12))
			pos = Vector2(s.x, signf(s.y) * clampf(inward, 0.0, THROW))
			return
	var wall := -2.0 * PLANE if lifted or not need_lift else -PLANE
	var right := ((top_gear + 1) / 2 - 2) * PLANE
	if t.x < wall - 0.025 and t.y < -0.01 and need_lift and not lifted and _grind_t <= 0.0:
		_grind_t = 0.4
		locked.emit()
	if absf(t.y) < 0.012:
		pos = Vector2(clampf(t.x, wall, right), t.y)
		_plane = roundi(pos.x / PLANE)
		_edge = t
		return
	var forward := t.y < 0.0
	if _edge.y * t.y < 0.0: _edge = t
	# A slanting pull is still on its way across: judge where it is heading, not where it is.
	var run := absf(t.y) - absf(_edge.y)
	var aim := t.x
	if run > 0.008: aim += clampf((t.x - _edge.x) / run, -1.2, 1.2) * maxf(THROW - absf(t.y), 0.0) * 0.8
	var p := _choose(aim, forward, exact)
	if p != _plane:
		_plane = p
		click.emit(0.12)
	var g := gear_at(p, forward)
	var deep := absf(t.y)
	pos = Vector2(lerpf(clampf(t.x, wall, right), p * PLANE, smoothstep(0.010, 0.022, deep)), signf(t.y) * minf(deep, IN_AT - 0.004))
	if g == 0 or deep < (NEARLY if _let_go else IN_AT): return
	if allow.is_valid() and not allow.call(g):
		if _grind_t <= 0.0:
			_grind_t = 0.28
			grinding.emit(g)
		if exact: _path.clear()
		if not exact:                        # the hand may push on; the knob does not
			if deep > IN_AT + 0.012: _off.y -= signf(t.y) * (deep - IN_AT - 0.012)
		return
	gear = g
	_from = p
	pos = slot(g) * Vector2(1, IN_AT / THROW)
	if not exact:
		_off = Vector2(_off.x + p * PLANE - t.x, _off.y)
	click.emit(1.0)
	moved_to.emit(g)
