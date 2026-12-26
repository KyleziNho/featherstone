class_name RestHold
extends RefCounted
## A hand that comes to rest on the rim holds it, with no button, and lets go when it is lifted away.
## From the learner's own drives (26 December): holding L1 or R1 and pulling R2 at once, both hands came off and
## back 27 times in three and a half minutes, and the wheel jumped 15 degrees in the middle case each time.
##
## In the air a hand does not stay on the rim that is drawn: theirs settled 10 cm from it, sometimes 20. So lifting
## is measured from where this hand settled, not from the rim, and the only hand on the wheel is let go last.
## While a hand is being lifted it stops turning the wheel, so putting it somewhere else never steers.

const NEAR := 0.115              ## this close to the rim...
const SLOW := 0.20               ## ...and no quicker than this against it, m/s...
const DWELL := 0.15              ## ...for this long takes hold. A hand on its way past is quicker
const LIFT := 0.07               ## towards the driver, with the other hand on
const LIFT_ALONE := 0.115        ## and with the only hand
const OUT := 0.11                ## outwards from the rim
const OUT_ALONE := 0.15
const FAR := 0.27                ## this far from the rim is not on it, however slowly it went
const MOVING := 0.10             ## m/s away. Drifting is not lifting
const SETTLE := 1.2              ## seconds in which "where it settled" follows a drifting hand
const REST := 0.12               ## seconds after letting go before it can take hold again
const AGAIN := 1.0               ## a hand back this soon is changing its place: it takes hold as soon as it lands
const LANDED := 0.05
const SLIDES := 0.7              ## m/s along the rim, against the rim
const LANDS := 0.35              ## m/s towards or away from the rim. Along it, it may already be turning

var on: Array[bool] = [false, false]
var ease: Array[float] = [1.0, 1.0]     ## how much this hand turns the wheel: less and less as it is lifted
var _last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _base: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]      ## towards the driver, outwards
var _t: Array[float] = [0.0, 0.0]
var _rest: Array[float] = [9.0, 9.0]
var _blind: Array[bool] = [true, true]


func drop(i: int) -> void:
	on[i] = false
	ease[i] = 1.0
	_t[i] = 0.0
	_rest[i] = 0.0


func reset() -> void:
	for i in 2: drop(i)


## True while this hand holds the wheel. p: in the wheel's space. free: nothing else wants this hand.
func update(i: int, p: Vector3, seen: bool, squeeze: bool, free: bool, grab: WheelGrab, dt: float) -> bool:
	_rest[i] += dt
	if not seen:
		_blind[i] = true
		return on[i]                   # wheel_grab.gd decides how long a lost hand keeps its hold
	var out := Vector2(p.x, p.y).length() - grab.radius
	var here := Vector2(p.z, out)
	if _blind[i]:                      # back in sight, maybe somewhere else
		_blind[i] = false
		_last[i] = p
		_v[i] = Vector3.ZERO
		_base[i] = here
	var now := (p - _last[i]) / maxf(dt, 0.001)
	_last[i] = p
	_v[i] = _v[i].lerp(now, 1.0 - exp(-dt / 0.04)) if now.length() < 12.0 else _v[i]
	if squeeze:                        # a firm hold: never lifted off by accident
		ease[i] = 1.0
		_base[i] = here
		on[i] = grab.held[i]
		return true
	if on[i]:
		_hold(i, p, here, grab, dt)
		return on[i]
	# Against the rim, which may be turning under the other hand.
	var rim := Vector3(p.y, -p.x, 0.0).normalized() * grab.radius * deg_to_rad(grab.speed)
	var still := (_v[i] - rim).length() < SLOW
	var again := _rest[i] < AGAIN
	if again:
		var flat := Vector3(p.x, p.y, 0.0).normalized()
		still = Vector2(_v[i].z, _v[i].dot(flat)).length() < LANDS and (_v[i] - rim).length() < SLIDES
	_t[i] = _t[i] + dt if free and still and here.length() < NEAR and _rest[i] > REST else 0.0
	if _t[i] <= (LANDED if again else DWELL): return false
	on[i] = true
	_t[i] = 0.0
	ease[i] = 1.0
	_base[i] = here
	return true


func _hold(i: int, p: Vector3, here: Vector2, grab: WheelGrab, dt: float) -> void:
	var alone := not grab.held[1 - i]
	var lift := here - _base[i]
	var share := maxf(lift.x / (LIFT_ALONE if alone else LIFT), lift.y / (OUT_ALONE if alone else OUT))
	ease[i] = 1.0 - (smoothstep(0.45, 1.0, share) if alone else smoothstep(0.15, 0.55, share))
	var away := maxf(_v[i].z, _v[i].dot(Vector3(p.x, p.y, 0.0).normalized())) > MOVING
	if here.length() > FAR or (share > 1.0 and away):
		drop(i)
		return
	if share < 0.45 or not away: _base[i] = _base[i].lerp(here, 1.0 - exp(-dt / SETTLE))
