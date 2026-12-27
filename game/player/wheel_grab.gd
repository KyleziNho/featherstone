class_name WheelGrab
extends RefCounted
## Turns hand movement round a steering wheel into a wheel angle. Pure maths, so it can be
## tested without a headset. Hand positions are in the wheel's own space: x right, y up in the
## face of the wheel, z towards the driver. Angle is in degrees, + = clockwise = right.
##
## A hand that takes hold remembers which bit of rim it has (_off). From then on only its angle
## round the wheel matters, so it may drift to anywhere comfortable and still steer: the hold is
## soft, but a squeezed hand never drops it. Nothing here ever makes the wheel jump.

## When L1 and R1 never arrive, hand_controls.gd supplies the squeeze, so nothing here needs to know.

var angle := 0.0                      ## what the wheel shows
var speed := 0.0                      ## deg/s of that
var radius := 0.185
var lock := Feel.WHEEL_LOCK_DEG
var held: Array[bool] = [false, false]
var just_grabbed: Array[bool] = [false, false]
var just_dropped: Array[bool] = [false, false]
var buzz: Array = [null, null]        ## [Hz, strength, seconds] for each hand this frame, or null

var ease: Array[float] = [1.0, 1.0]   ## less than 1: this hand is being lifted off and turns the wheel less (rest_hold.gd)
var firm: Array[bool] = [false, false]        ## squeezing: it leads a hand that only rests
var soft := false                     ## taking hold happens often, with no button: a smaller buzz

var _raw := 0.0                       ## where the hands say the wheel is, before smoothing
var _squeezed: Array[bool] = [false, false]
var _since: Array[float] = [9.0, 9.0] ## seconds since the squeeze began
var _clock: Array[float] = [0.0, 0.0] ## hand angle, never wrapped round
var _off: Array[float] = [0.0, 0.0]   ## wheel angle minus hand angle
var _pace: Array[float] = [0.0, 0.0]  ## smoothed deg/s of each hand
var _lost: Array[float] = [0.0, 0.0]
var _raw_lost: Array[float] = [0.0, 0.0]      ## where the wheel was when the hand vanished
var _catch: Array[float] = [0.0, 0.0] ## degrees still to catch up after a short loss
var undo := 0.0                       ## degrees the only hand turned while it was really reaching for something: given back
const SLACK := 0.045                  ## metres. A doubtful hand holds at once, but turns nothing until it has moved this far...
const SLACK_STILL := 0.070            ## the same while the car stands
const SLACK_FOR := 1.2                ## ...or this many seconds have gone. Then it turns from where the wheel is, no jump
var slack: Array[float] = [0.0, 0.0]  ## seconds left of that: hand_controls.gd says which hand is doubtful
var calm := 0.0                       ## seconds since the wheel last turned
var _rolling := false
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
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


## Both hands off, whatever is squeezed: a menu opened, or the thumbstick took over.
func let_go() -> void:
	for i in 2: if held[i]: _drop(i)
	_since = [9.0, 9.0]


## This hand is wanted elsewhere, even if it still squeezes.
func let_go_of(i: int) -> void:
	if held[i]: _drop(i)
	_since[i] = 9.0


## This hand is still closed and may take the rim again, as if it had just squeezed.
func again(i: int) -> void: _since[i] = 0.0


## Seconds since this hand could last be seen.
func lost_for(i: int) -> float:
	return _lost[i]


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
	_rolling = absf(car_speed) > 0.3
	calm = calm + dt if absf(speed) < 12.0 else 0.0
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
	var squeeze := grip > (Feel.GRAB_OFF if _squeezed[i] else Feel.GRAB_ON)
	var pressed := squeeze and not _squeezed[i]
	_squeezed[i] = squeeze
	_since[i] = 0.0 if pressed else _since[i] + dt
	if held[i]:
		if not squeeze:
			_drop(i)
			return
	if not seen:
		if _lost[i] == 0.0: _raw_lost[i] = _raw
		_lost[i] += dt
		if held[i] and _lost[i] > Feel.LOST_HOLD: _drop(i)
		if squeeze: _since[i] = 0.0     # still squeezing when it comes back: take hold again
		return
	var near := rim_distance(p)
	if held[i]:
		_follow(i, p, dt)
		return
	_lost[i] = 0.0
	# A squeeze counts a little before the hand arrives, and a hand that slides on to the rim holds too.
	if squeeze and near < (Feel.GRAB_REACH if _since[i] < Feel.GRAB_LATE else Feel.GRAB_SLIDE):
		_take(i, p)


func _take(i: int, p: Vector3) -> void:
	slack[i] = 0.0
	_from[i] = p
	held[i] = true
	just_grabbed[i] = true
	undo = 0.0
	_clock[i] = clock(p)
	_off[i] = _raw - _clock[i]
	_pace[i] = 0.0
	_catch[i] = 0.0
	_lost[i] = 0.0
	buzz[i] = [160.0, 0.45, 0.04] if soft else [160.0, 0.85, 0.07]         # unmistakable: the first player could not tell


func _drop(i: int) -> void:
	held[i] = false
	just_dropped[i] = true
	buzz[i] = [110.0, 0.25, 0.025]


func _follow(i: int, p: Vector3, dt: float) -> void:
	var d := wrapf(clock(p) - _clock[i], -180.0, 180.0)
	_clock[i] += d
	if slack[i] > 0.0:
		slack[i] = slack[i] - dt if p.distance_to(_from[i]) < (SLACK if _rolling else SLACK_STILL) else 0.0
		_off[i] -= d
		_pace[i] = 0.0
		return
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
	var keep := clampf((Vector2(p.x, p.y).length() - 0.03) / 0.07, 0.0, 1.0) * ease[i]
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
		if held[i] and tracked[i]: w[i] = (_pace[i] * _pace[i] + 150.0) * (0.0005 + 0.9995 * ease[i]) * (9.0 if firm[i] and not firm[1 - i] else 1.0)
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
	if undo != 0.0:
		var c := undo * (1.0 - exp(-dt / 0.08))
		undo = undo - c if absf(undo) > 0.2 else 0.0
		next += c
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
