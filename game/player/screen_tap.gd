class_name ScreenTap
extends RefCounted
## A tap on the centre screen itself opens the menu. On purpose only: an open hand, a finger that comes straight at
## the screen, touches, and comes back or rests there. A hand sweeping past to the lever or the wheel slides
## across the screen, goes too deep, or is closed, and does nothing.
## A trigger is a pedal, so pointing from a distance works only standing still, with a hand held up close to the screen.

const NEAR := 0.05               ## metres in front where the screen lights up
const ARM := 0.012
const TOUCH := -0.002
const DEEP := -0.07              ## further through than this is an arm going somewhere else
const SLIDE := 0.022             ## metres along the screen that make it a sweep and not a tap
const REST := 0.22               ## seconds of resting on it that count as well
const EDGE := 0.04               ## of the screen, round the edge, that does nothing
const POINT_FAR := 0.32          ## metres from hand to screen for pointing
const POINT_SECS := 0.35
const LEVER := 0.16              ## metres round the gear lever where a hand is not pointing at anything

const POINT := 0.18              ## from here the glove holds out its finger, so that its tip is not still moving at the glass

var touching := false
var close := false
var near := false
var _ready := false
var _at := Vector3.ZERO          ## where the controller was when it touched, in the car's space
var _at_z := 0.0
var _secs := 0.0
var _trail: Array = []           ## the last tenth of a second: [secs, hand, metres from the screen]
var _aim := 0.0
var _down := true


## On the screen, but not on its row of buttons (or in the strip of nothing just above them).
static func over(at: Vector3, buttons: bool) -> bool:
	return at.x > EDGE and at.x < 1.0 - EDGE and at.y > EDGE and at.y < (1.0 - DashScreen.STRIP / 432.0 - 0.03 if buttons else 1.0 - EDGE)


## at: the fingertip on the screen (Cockpit.on_screen). hand, hand_z: the controller itself, in the car's space, and how far
## it is from the screen: the way it moves is judged on that, since the glove's finger also moves by itself. open: this hand holds nothing and is not closed.
## Returns true once, when it has been tapped.
func update(hand: Vector3, hand_z: float, at: Vector3, open: bool, buttons: bool, dt: float) -> bool:
	for q in _trail: q[0] += dt
	_trail = _trail.filter(func(q): return q[0] < 0.10)
	var z := at.z
	near = false
	close = open and z < POINT and z > DEEP and over(at, buttons)
	if not open or z > NEAR or z < DEEP or not over(at, buttons):
		_let_go()
		_ready = false
		_trail.clear()
		return false
	near = true
	_trail.append([0.0, hand, hand_z])
	if touching:
		_secs += dt
		var moved := hand - _at
		if sqrt(maxf(moved.length_squared() - pow(hand_z - _at_z, 2.0), 0.0)) > SLIDE:
			_let_go()
			_ready = false
			return false
		if z > ARM or _secs > REST:
			var back := z > ARM
			_let_go()
			_ready = back
			return true
		return false
	if z > ARM: _ready = true
	elif z < TOUCH and _ready:
		_ready = false
		# Straight at it, not along it.
		var first: Array = _trail[0]
		var way: Vector3 = hand - first[1]
		if way.length() < 0.001 or (first[2] - hand_z) / way.length() > 0.65:
			touching = true
			_at = hand
			_at_z = hand_z
			_secs = 0.0
	return false


func _let_go() -> void:
	touching = false
	_secs = 0.0


## Pointing: hand = the controller, spot = where its line meets the screen (z = metres to it) or z < 0 for a miss.
func point(hand: Vector3, spot: Vector3, open: bool, still: bool, buttons: bool, lever: Vector3, trigger: float, dt: float) -> bool:
	var pull := trigger > 0.5 and not _down
	_down = trigger > (0.3 if _down else 0.5)
	if not open or not still or spot.z < 0.0 or spot.z > POINT_FAR or not over(spot, buttons) or hand.distance_to(lever) < LEVER:
		_aim = 0.0
		return false
	var was := _aim
	_aim += dt
	if _aim < POINT_SECS: return false
	near = true
	return pull and was >= POINT_SECS
