class_name HandGlitch
extends RefCounted
## A controller seen wrongly jumps away for a frame or two and back. No arm does that: for so long the last good
## place counts, so the wheel is not turned or let go by it. A hand that stays there is believed.

const FAR := 0.035               ## metres from where the movement was going
const FRAMES := 4
const LONG := 0.4                ## seconds out of sight

var _at := Vector3.ZERO
var _v := Vector3.ZERO           ## metres a second, smoothed
var _bad := 99
var _gone := 0.0
var _there := Vector3.ZERO
var _long := 0


func update(p: Vector3, seen: bool, dt: float) -> Vector3:
	if not seen:
		_gone += dt
		_v = Vector3.ZERO
		if _gone > LONG: _bad = 99     # wherever it comes back is right
		return p
	_gone = 0.0
	var guess := _at + _v * dt * float(mini(_bad, FRAMES) + 1)
	if _bad < FRAMES and p.distance_to(guess) > FAR:
		_bad = _bad + 1 if p.distance_to(_there) < FAR * 1.5 else 1      # wild jumps, each somewhere else, are never believed...
		_there = p
		_long += 1
		if _long > 15: _bad = 99       # ...but not for longer than a sixth of a second
		return _at
	if _bad >= FRAMES: _v = Vector3.ZERO
	else: _v = _v.lerp((p - _at) / maxf(dt * float(_bad + 1), 0.001), 1.0 - exp(-dt / 0.02))
	_bad = 0
	_long = 0
	_at = p
	return p
