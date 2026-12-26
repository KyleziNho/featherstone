class_name WheelGrab
extends RefCounted
## Turns hand movement round a steering wheel into a wheel angle. Pure maths, so it can be
## tested without a headset. Hand positions are in the wheel's own space: x right, y up in the
## face of the wheel, z towards the driver. Angle is in degrees, + = clockwise = right.
##
## A hand that takes hold remembers which bit of rim it has (_off). From then on only its angle
## round the wheel matters, so it may drift to anywhere comfortable and still steer: the hold is
## soft, but a squeezed hand never drops it. Nothing here ever makes the wheel jump.

enum Grip { HOLD, STICKY, TOUCH }     ## squeeze and keep squeezing; squeeze on, squeeze off; no button

var angle := 0.0                      ## what the wheel shows
var speed := 0.0                      ## deg/s of that
var radius := 0.185
var lock := Feel.WHEEL_LOCK_DEG
var mode := Grip.HOLD
var held: Array[bool] = [false, false]
var just_grabbed: Array[bool] = [false, false]
var just_dropped: Array[bool] = [false, false]
var by_touch: Array[bool] = [false, false]      ## held without a button
var grip_seen := false                ## a real squeeze has arrived, so the buttons work
var touch_ok := true                  ## false while the thumbstick is in use
var buzz: Array = [null, null]        ## [Hz, strength, seconds] for each hand this frame, or null

var _raw := 0.0                       ## where the hands say the wheel is, before smoothing
var _squeezed: Array[bool] = [false, false]
var _since: Array[float] = [9.0, 9.0] ## seconds since the squeeze began
var _clock: Array[float] = [0.0, 0.0] ## hand angle, never wrapped round
var _off: Array[float] = [0.0, 0.0]   ## wheel angle minus hand angle
var _pace: Array[float] = [0.0, 0.0]  ## smoothed deg/s of each hand
var _lost: Array[float] = [0.0, 0.0]
var _raw_lost: Array[float] = [0.0, 0.0]      ## where the wheel was when the hand vanished
var _catch: Array[float] = [0.0, 0.0] ## degrees still to catch up after a short loss
var _rest: Array[float] = [0.0, 0.0]  ## seconds a hand has been resting on the rim
var _notch := 0
var _stop_quiet := 0.0


func any_held() -> bool:
	return held[0] or held[1]


func reset() -> void:
	angle = 0.0
	speed = 0.0
	_raw = 0.0
	_notch = 0
	held = [false, false]
	by_touch = [false, false]
	_rest = [0.0, 0.0]


## Both hands off, whatever is squeezed: a menu opened, or the thumbstick took over.
func let_go() -> void:
	for i in 2: if held[i]: _drop(i)
	_since = [9.0, 9.0]


## The wheel is being turned by something else (thumbstick, keys): show it there.
func follow(deg: float) -> void:
	angle = deg
	_raw = deg
	speed = 0.0
	_notch = roundi(deg / Feel.DETENT_DEG)


static func clock(p: Vector3) -> float:
	return rad_to_deg(atan2(p.x, p.y))      # 0 at the top, + clockwise


## Distance from the hand to the nearest part of the rim.
func rim_distance(p: Vector3) -> float:
	return Vector2(Vector2(p.x, p.y).length() - radius, p.z).length()


## Where round the rim this hand holds, in degrees. Draw the hand here: it then turns with the
## wheel exactly, wherever the real hand has drifted to.
func rim_clock(i: int) -> float:
	return angle - _off[i]


func rim_point(i: int, z := 0.0) -> Vector3:
	var a := deg_to_rad(rim_clock(i))
	return Vector3(sin(a) * radius, cos(a) * radius, z)


func update(hands: Array[Vector3], grips: Array[float], tracked: Array[bool], dt: float, car_speed: float) -> float:
	for i in 2:
		just_grabbed[i] = false
		just_dropped[i] = false
		buzz[i] = null
		_hold(i, hands[i], grips[i], tracked[i], dt)
	if any_held(): _turn(tracked, dt, car_speed)
	else: _centre(dt, car_speed)
	_tick(dt)
	return angle


# --- Taking hold and letting go ----------------------------------------------

func _hold(i: int, p: Vector3, grip: float, seen: bool, dt: float) -> void:
	if grip > Feel.GRAB_ON: grip_seen = true
	var squeeze := grip > (Feel.GRAB_OFF if _squeezed[i] else Feel.GRAB_ON)
	var pressed := squeeze and not _squeezed[i]
	_squeezed[i] = squeeze
	_since[i] = 0.0 if pressed else _since[i] + dt
	if held[i]:
		if by_touch[i] and squeeze and mode != Grip.TOUCH: by_touch[i] = false       # a real squeeze takes over
		if not by_touch[i]:
			if mode == Grip.STICKY:
				if pressed and not just_grabbed[i]:
					_drop(i)
					_since[i] = 9.0            # this squeeze has done its job
					return
			elif not squeeze:
				_drop(i)
				return
	if not seen:
		if _lost[i] == 0.0: _raw_lost[i] = _raw
		_lost[i] += dt
		_rest[i] = 0.0
		if held[i] and _lost[i] > Feel.LOST_HOLD: _drop(i)
		return
	var near := rim_distance(p)
	if held[i]:
		if by_touch[i] and (near > Feel.TOUCH_BREAK or not touch_ok): _drop(i)
		elif mode == Grip.STICKY and near > Feel.STICKY_BREAK: _drop(i)
		else: _follow(i, p, dt)
		return
	_lost[i] = 0.0
	# A squeeze counts a little before the hand arrives, and a hand that slides on to the rim holds too.
	if squeeze and near < (Feel.GRAB_REACH if _since[i] < Feel.GRAB_LATE else Feel.GRAB_SLIDE) and not (mode == Grip.STICKY and _since[i] > Feel.GRAB_LATE):
		_take(i, p, mode == Grip.TOUCH)
		return
	# No squeeze has ever arrived (or touch grip was chosen): resting a hand on the rim is enough.
	_rest[i] = _rest[i] + dt if near < Feel.TOUCH_REACH and touch_ok and (mode == Grip.TOUCH or not grip_seen) else 0.0
	if _rest[i] > Feel.TOUCH_WAIT: _take(i, p, true)


func _take(i: int, p: Vector3, touch: bool) -> void:
	held[i] = true
	by_touch[i] = touch
	just_grabbed[i] = true
	_clock[i] = clock(p)
	_off[i] = _raw - _clock[i]
	_pace[i] = 0.0
	_catch[i] = 0.0
	_lost[i] = 0.0
	_rest[i] = 0.0
	buzz[i] = [160.0, 0.85, 0.07]         # unmistakable: the first player could not tell


func _drop(i: int) -> void:
	held[i] = false
	by_touch[i] = false
	just_dropped[i] = true
	_rest[i] = 0.0
	buzz[i] = [110.0, 0.25, 0.025]


func _follow(i: int, p: Vector3, dt: float) -> void:
	var d := wrapf(clock(p) - _clock[i], -180.0, 180.0)
	_clock[i] += d
	if _lost[i] > 0.0:
		# Back again. After a blink, make up the difference smoothly; after longer, carry on from here.
		var blink := _lost[i] <= Feel.LOST_BLINK and absf(d) < 70.0
		_lost[i] = 0.0
		_off[i] -= d
		_catch[i] = d - (_raw - _raw_lost[i]) if blink else 0.0      # the other hand may have turned it meanwhile
		_pace[i] = 0.0
		return
	if absf(d) > maxf(2500.0 * dt, 20.0):      # no arm moves like that: a tracking glitch
		_off[i] -= d
		return
	# Near the hub a small wobble is a big angle, so it counts for less.
	var keep := clampf((Vector2(p.x, p.y).length() - 0.03) / 0.07, 0.0, 1.0)
	_off[i] -= d * (1.0 - keep)
	_pace[i] = lerpf(_pace[i], d * keep / dt, 1.0 - exp(-dt / 0.06))
	if _catch[i] != 0.0:
		var c := _catch[i] * (1.0 - exp(-dt / 0.10))
		_off[i] += c
		_catch[i] = _catch[i] - c if absf(_catch[i]) > 0.1 else 0.0


# --- Turning ------------------------------------------------------------------

## The hand that is moving leads. A resting hand lets the rim slide through it.
func _turn(tracked: Array[bool], dt: float, car_speed: float) -> void:
	var w := [0.0, 0.0]
	for i in 2:
		if held[i] and tracked[i]: w[i] = _pace[i] * _pace[i] + 150.0
	var top := maxf(w[0], w[1])
	var goal := _raw
	if top > 0.0:
		goal = (w[0] * (_clock[0] + _off[0]) + w[1] * (_clock[1] + _off[1])) / (w[0] + w[1])
		_raw = clampf(goal, -lock, lock)
	for i in 2:
		if not held[i]: continue
		if goal != _raw and tracked[i]:              # past full lock the rim slides through the hands
			_off[i] += _raw - goal
		if w[i] < top: _off[i] += (_raw - _clock[i] - _off[i]) * (1.0 - w[i] / top) * (1.0 - exp(-dt * 8.0)) if tracked[i] else 0.0
		if not tracked[i]: _off[i] = _raw - _clock[i]
	if goal != _raw: _end_stop(goal)
	# Smooth away hand shake when the hands are still; follow at once when they turn (One Euro filter).
	var going := (_raw - angle) / maxf(dt, 0.001)
	speed = lerpf(speed, going, 1.0 - exp(-dt * TAU * 2.0)) if absf(going) < 4000.0 else speed
	var still := lerpf(Feel.HAND_CALM_SLOW, Feel.HAND_CALM, smoothstep(3.0, 14.0, car_speed))
	var pace := maxf(absf(_pace[0]) if held[0] and tracked[0] else 0.0, absf(_pace[1]) if held[1] and tracked[1] else 0.0)
	angle = lerpf(angle, _raw, 1.0 - exp(-dt * TAU * (still + Feel.HAND_QUICK * pace)))


## Nobody is holding: the tyres pull the wheel straight. It gathers pace and eases to a stop.
func _centre(dt: float, car_speed: float) -> void:
	var pull := minf(Feel.WHEEL_RETURN_BASE * clampf(car_speed, 0.0, 1.0) + Feel.WHEEL_RETURN_SPEED * car_speed, Feel.WHEEL_RETURN_MAX)
	var want := -signf(angle) * minf(pull, absf(angle) * 5.0 * clampf(car_speed, 0.0, 1.0))
	speed = move_toward(clampf(speed, -90.0, 90.0) if just_dropped[0] or just_dropped[1] else speed, want, Feel.WHEEL_RETURN_START * dt)
	var next := angle + speed * dt
	if angle != 0.0 and next * angle <= 0.0:
		next = 0.0
		speed = 0.0
	angle = clampf(next, -lock, lock)
	_raw = angle


# --- What the hands feel --------------------------------------------------------

func _tick(dt: float) -> void:
	_stop_quiet -= dt
	var n := roundi(angle / Feel.DETENT_DEG)
	# Half a notch of slack, so a hand resting on the edge of one does not buzz.
	if n == _notch or absf(angle - _notch * Feel.DETENT_DEG) < Feel.DETENT_DEG * 0.75: return
	_notch = n
	if not any_held(): return
	for i in 2:
		if held[i] and buzz[i] == null: buzz[i] = [150.0, 0.32, 0.018] if n == 0 else [190.0, 0.12, 0.010]


func _end_stop(goal: float) -> void:
	if absf(goal) < lock + 0.05 or _stop_quiet > 0.0: return
	_stop_quiet = 0.12
	for i in 2: if held[i]: buzz[i] = [70.0, 0.30, 0.05]
