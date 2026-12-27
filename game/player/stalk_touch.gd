class_name StalkTouch
extends RefCounted
## Signalling with an open left hand: put it on the stalk and push. Down is left, up is right, no squeeze.
##
## A push is one short stroke, mostly up or down, that STARTS and ENDS at the stalk. That is what tells it from
## a hand on its way somewhere: one going to the lever, the screen or the handbrake does not stop here, and one
## coming to take the wheel did not start here. It clicks as the hand slows down at the end of the stroke.
##
## The hand is a line from the grip of the controller to the end of a straight first finger. While L1 holds the
## wheel only the fingers can flick: then just the tilt of the hand counts, and only with the wheel still.

const REACH := 0.025             ## metres from that line to the shape of the stalk (touch_areas.gd) that count as touching
const HOME := 0.12               ## the stroke begins and ends with the hand this near the stalk
const PUSH := 0.020              ## up or down: enough for a click
const THROUGH := 0.055           ## with the other signal on: this far goes past the middle to the other side
const LONGEST := 0.09            ## longer than this is a hand going somewhere
const STEEP := 0.80              ## share of the way it went that must be up or down: going round the stalk is not pushing it
const WRONG_SIDE := 0.03         ## a finger this far past the stalk already is not pushing it
const START := 0.06              ## m/s up or down that begins a stroke, and below which the hand is at rest
const QUICK := 0.08              ## the stroke must reach this
const CREPT := 0.010             ## a slow push has gone up to this far before it is noticed
const WILD := 2.2                ## and never this: no push is that fast
const EASE := 0.5                ## it clicks when the hand has slowed to this share of its fastest
const LOCK := 0.15               ## a stroke that begins this soon after letting go of the wheel or lever...
const PLACING := 0.12            ## ...or this soon after coming from further off, still finding its place...
const DOUBT := 0.25              ## ...waits this long for a new squeeze before it counts, and must be longer
const DOUBT_PUSH := 0.026
const PLACING_PUSH := 0.032
const CAME_BACK := 0.012
const NONE := 9
const HALF_STEEP := 0.6          ## straight off the wheel it must be as steep as a push: that hand may be going round the stalk
const HALF_PUSH := 0.010         ## a stroke this long that did not count, then one the other way within...
const UNSURE := 0.8              ## ...this time: which was the push? Then nothing happens. Better no signal than the wrong one
const BACK := 0.07               ## after a push the way back does not count until the hand has been this far off...
const SETTLED := 1.5             ## ...or has rested this long
const FLICK := 0.021             ## the same with L1 holding: how far the fingertip tilts
const FLICK_STEEP := 0.5         ## a tilting finger goes round in a curve
const FLICK_TIME := 0.5
const FLICK_REACH := 0.045       ## and the fingers may be a little further off: they lie over the rim
const TRAVELS := 0.12            ## m/s
const WHEEL_STILL := 4.0         ## degrees
const FINGER := Vector3(-0.009, -0.083, -0.034)      ## end of the first finger, from the controller

var _v := Vector3.ZERO
var _last := Vector3.ZERO
var _known := false
var _arriving := false           ## came here from the rim: the end of that movement is not a push

var _free := 9.0                 ## seconds since the wheel, the lever or a squeezed stalk was let go
var _was_held := false
var _dir := 0                    ## stroke going on: 1 up, -1 down
var _from := Vector3.ZERO
var _side := 0.0                 ## finger above (+) or below the stalk when it began
var _secs := 0.0
var _fast := 0.0
var _slow := 0.0                 ## slowest since that, and where: a swipe that slows and goes on is two strokes
var _slow_at := Vector3.ZERO
var _slow_side := 0.0
var _path := 0.0
var _came := 9.0                 ## seconds since a movement from further off
var _close := 9.0                ## nearest the hand came to the stalk during it
var _doubt := false
var _wheel := 0.0
var _spent := false              ## this stroke has clicked, or never can
var _pushed := 0                 ## way of the last push, until the way back is over
var _rest := 0.0
var _wait := 0.0                 ## a doubtful push waiting to count
var _wait_to := 0
var _wait_dir := 0
var _wait_open := false          ## it came straight off the wheel: a push the other way may replace it
var _off_wheel := false
var _half := 0                   ## way of the last stroke that nearly counted
var _half_t := 9.0
var _far_off := false            ## this movement began away from the stalk
var _still_at := Vector3.ZERO    ## where the hand last rested
var _wait_back := 0.0            ## how far the hand has come back since
var _wait_first := NONE          ## what the push before it would have been
var _showing := false


## From the left hand's fingers to the stalk, for the hands that hold by resting.
static func gap_of(rig: VRRig) -> float:
	var c: Cockpit = rig.cockpit
	if c == null or c.stalk == null or not rig.tracked(0): return 9.0
	var pose := rig.global_transform.affine_inverse() * rig.hands[0].global_transform
	var on := Geometry3D.get_closest_points_between_segments(pose.origin, pose.origin + pose.basis.orthonormalized() * FINGER, c.stalk_point(0.45), c.stalk_point(1.15))
	return on[0].distance_to(on[1])


## Once a frame, after the wheel and the lever have had their turn. squeeze: L1 as it really is.
func update(rig: VRRig, squeeze: float, dt: float) -> void:
	var c: Cockpit = rig.cockpit
	var controls: HandControls = rig.controls
	var car: PlayerCar = rig.car
	var other: bool = controls.held[0] != "" or (car.gearbox != null and car.gearbox.holds(0))
	if c == null or c.stalk == null or rig.menu_open or other or not rig.tracked(0) or car.input.robot_owns_indicator():
		_stop(c)
		_known = false
		_pushed = 0
		_wait = 0.0
		if other: _free = 0.0
		return
	var held: bool = rig.grab.held[0]
	if held != _was_held:            # wheel taken or let go: another way of measuring, and a fresh start
		_was_held = held
		_known = false
		_stop(c)
		_arriving = not held and rig.controls.rest
		if _arriving: _v = rig.global_transform.basis.inverse() * (rig.wheel_pivot.global_transform.basis.orthonormalized() * rig.controls.resting._v[0])
		if held:
			_pushed = 0
	_free = 0.0 if held else _free + dt
	var pose := rig.global_transform.affine_inverse() * rig.hands[0].global_transform
	var finger := pose.basis.orthonormalized() * FINGER
	var tip := pose.origin + finger
	var p := finger if held else tip
	if not _known:
		_known = true
		_last = p
		_still_at = p
		if not _arriving: _v = Vector3.ZERO
	_v = _v.lerp((p - _last) / maxf(dt, 0.001), 1.0 - exp(-dt / 0.025))
	_last = p
	var up := c.stalk_up()
	var on := Geometry3D.get_closest_points_between_segments(pose.origin, tip, c.stalk_point(0.45), c.stalk_point(1.15))
	var gap := on[0].distance_to(on[1])
	var vy := _v.dot(up)
	_let_back(gap, vy, dt)
	if _wait > 0.0:
		var again := _dir == -_wait_dir and not _spent
		if again: _wait_back = maxf(_wait_back, (p - _from).dot(up) * _dir)
		if squeeze > Feel.GRAB_ON:
			_wait = 0.0                              # straight on to a squeeze: only taking the wheel somewhere else
			if _wait_first != NONE: _click(rig, _wait_first, -_wait_dir)
			elif _wait_back > CAME_BACK: _click(rig, _wait_to, _wait_dir)       # pushed, came back, took the wheel
		elif not again:                              # a second movement gets its say first
			_wait -= dt
			if _wait <= 0.0: _click(rig, _wait_to, _wait_dir)
			else: _show(c, _wait_to)
		if _wait <= 0.0 and _dir == 0: _stop(c)
	if held and rig.controls.resting.on[0] and not rig.controls.resting.firm0 and rig.controls.resting.pace(0) > TRAVELS:
		_stop(c)                     # only resting on the rim, and on its way: turning the hand is not flicking a finger
		_known = false
		return
	_half_t += dt
	if _dir != 0 and (absf(vy) < START * 0.5 or signf(vy) != _dir):
		var went := (p - _from).dot(up) * _dir
		if not _spent and _close < rig.areas.shown("stalk") + REACH and went > HALF_PUSH and went > (STEEP if _off_wheel else HALF_STEEP) * _path:
			_half = _dir
			_half_t = 0.0
		_stop(c)
	_came = _came + dt if gap < HOME and not (_dir != 0 and _far_off) else 0.0
	if absf(vy) < 0.02: _still_at = p
	if _arriving:
		if absf(vy) < START:
			_arriving = false
			if not rig.controls.resting.opened_there: _free = 9.0
		else:
			_stop(c)
			return
	if _dir != 0:
		if absf(vy) >= _fast:
			_fast = absf(vy)
			_slow = _fast
		elif absf(vy) < _slow:
			_slow = absf(vy)
			_slow_at = p
			_slow_side = (on[0] - on[1]).dot(up)
		elif _slow < _fast * EASE and absf(vy) > maxf(_slow * 1.6, 0.10):
			_begin(rig, held, _slow_at, _slow_side, gap, _dir)
	elif absf(vy) < START: return
	else:
		var crept := (p - _still_at).dot(up) * signf(vy)
		_begin(rig, held, _still_at if crept > 0.0 and crept < CREPT and p.distance_to(_still_at) < CREPT * 1.5 else p, (on[0] - on[1]).dot(up), gap, int(signf(vy)))
	if _spent: return
	_secs += dt
	_path += _v.length() * dt
	_close = minf(_close, gap)
	var far := (p - _from).dot(up) * _dir
	if gap > HOME or far > LONGEST or _fast > WILD or (held and (_secs > FLICK_TIME or absf(rig.grab.angle - _wheel) > WHEEL_STILL)) or (squeeze > Feel.GRAB_ON and not held):
		_stop(c)
		_spent = true
		_dir = int(signf(vy))        # the rest of this movement is nothing either
		return
	if _close > rig.areas.shown("stalk") + (FLICK_REACH if held else REACH): return
	var now := car.input.indicator
	# Lying on a wheel that the other hand turns: carried along, not pushing.
	if not held and far > 0.008 and deg_to_rad(rig.grab.angle - _wheel) * rig.grab.radius * _dir > 0.35 * far:
		_stop(c)
		_spent = true
		_dir = int(signf(vy))
		return
	if far > 0.008:
		_show(c, clampf(now + _dir * far / PUSH, -1.0, 1.0))
	if far < (FLICK if held else PUSH if not _doubt else DOUBT_PUSH if _off_wheel else PLACING_PUSH) or absf(vy) > _fast * EASE: return
	if _fast < QUICK or far < (FLICK_STEEP if held else STEEP) * _path: return
	var to := now
	if now == 0 or (now == -_dir and far > THROUGH): to = _dir
	elif now == -_dir: to = 0
	var dir := _dir
	if not held and _half == -dir and _half_t - _secs < UNSURE:
		_stop(c)
		_spent = true
		_dir = dir
		return
	_stop(c)
	_spent = true
	_dir = int(signf(vy))
	if _wait > 0.0 and dir != _wait_dir and not _wait_open: return      # only the way back
	if _wait > 0.0 and dir != _wait_dir:             # let go of the wheel, shaped up one way, then pushed the other: the push counts
		_wait_first = _wait_to
	elif _doubt: _wait_first = NONE
	if _doubt:
		_wait = DOUBT
		_wait_back = 0.0
		_wait_dir = dir
		_wait_open = _off_wheel
		_wait_to = to
	else: _click(rig, to, dir)


func _begin(rig: VRRig, held: bool, from: Vector3, side: float, gap: float, dir: int) -> void:
	_dir = dir
	_from = from
	_side = side
	_secs = 0.0
	_fast = 0.0
	_slow = 0.0
	_path = 0.0
	_far_off = gap > HOME
	_close = gap
	_off_wheel = _free < LOCK
	_doubt = not held and (_off_wheel or _came < PLACING)
	_wheel = rig.grab.angle
	_spent = gap > HOME or (_side * _dir > WRONG_SIDE and not held) or (_pushed != 0 and _pushed != _dir)


func _click(rig: VRRig, to: int, dir: int) -> void:
	_wait = 0.0
	_pushed = dir
	_rest = 0.0
	if to == rig.car.input.indicator: return
	rig.car.input.indicator = to
	rig.pulse(0, 190.0, 0.7, 0.03)
	rig.controls.moved.emit("stalk", to)
	rig.controls.noted.emit("stalk pushed by an open hand: %d" % to)


## The way back after a push is not a push.
func _let_back(gap: float, vy: float, dt: float) -> void:
	if _pushed == 0: return
	_rest = _rest + dt if absf(vy) < START else 0.0
	if gap > BACK or _rest > SETTLED: _pushed = 0


func _show(c: Cockpit, where: float) -> void:
	_showing = true
	c.stalk_free = false
	c.stalk_at = where


func _stop(c: Cockpit) -> void:
	_dir = 0
	if _showing and c: c.stalk_free = true
	_showing = false