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
const FORWARD := 0.07            ## away from the driver, to the dash or the screen
const FORWARD_ALONE := 0.10
const IN := 0.09                 ## and inwards, to the horn. Hands in the air cut the circle by 5 or 6 cm when they steer
const IN_ALONE := 0.10
const FAR := 0.27                ## this far from the rim is not on it, however slowly it went
const MOVING := 0.10             ## m/s away. Drifting is not lifting
const SETTLE := 1.2              ## seconds in which "where it settled" follows a drifting hand
const REST := 0.12               ## seconds after letting go before it can take hold again
const AGAIN := 1.0               ## a hand back this soon is changing its place: it takes hold as soon as it lands
const LANDED := 0.05
const SLIDES := 0.7              ## the same while the wheel is turning
const SETTLES := 0.35             ## m/s along the rim, against the rim
const LANDS := 0.35              ## m/s towards or away from the rim. Along it, it may already be turning

# The stalk is 5 cm behind the rim: a hand on it is as near the rim as a hand that holds the wheel. So, for the left one:
const AT_STALK := 0.042          ## fingers this near the stalk belong to it while the other hand has the wheel
const ALONE_THERE := 1.0         ## with no other hand on the wheel, lying still there this long takes the rim after all
const TURNING := 25.0            ## degrees a second of wheel: in a big turn a hand that lands takes the rim, stalk or not
const TURNED := 0.4
const LIES := 0.05
const CUT_IN := 0.012            ## metres inside the circle it steered on: the only hand has gone to the stalk
const CAME_CLOSE := 0.062        ## or this near, and less than half as far as when it held the rim
const FROM := 0.20               ## metres from the stalk at which going there can begin
const REACH := 0.7               ## seconds a reach from the wheel takes at most until it is let go
const SETS_OFF := 0.30           ## m/s...
const SUDDEN := 0.14             ## ...reached this soon after lying still
const DOUBTS := 0.25
const STAYS := 0.03              ## metres: no further off than this, it was only shaking
const GLITCH := 0.035            ## seconds it must be off the wheel to be let go
const SURE := 0.038              ## metres towards the stalk before round or straight can be told
const TO_STALK := 0.08           ## m/s towards the stalk...

const WHILE := 0.5               ## seconds its steering is kept back at most, until it is plain where it goes
const STEADY := 0.10             ## seconds the other hand must have been still: not in the middle of a turn
const STOPPED := 0.16            ## m/s

var stalk_gap := 9.0             ## from the left hand's fingers to the stalk, metres
var _gap_was := 9.0
var _closing := 0.0
var _home_gap := 0.0             ## how far from the stalk it was while it held the rim
var _by_stalk := false
var opened_there := false        ## by opening a squeezed hand: it may only be taking the rim somewhere else
var firm0 := false               ## the left one squeezes
var to_stalk := false            ## it let go for the stalk: until it holds again, coming back is not a quick change of place
var _going := false              ## the left hand alone is on its way to the stalk, or only steering that way
var _kept := 0.0                 ## degrees of steering kept back meanwhile
var _kept_t := 0.0
var _other_still := 0.0
var _calm: Array[float] = [0.0, 0.0]     ## where the wheel was before this hand began to come off
var aims: Array = [[], []]       ## what each hand reaches for, in the wheel's space
var _doubt: Array[bool] = [false, false]
var _back: Array[float] = [0.0, 0.0]     ## degrees kept back meanwhile
var _clock_was: Array[float] = [0.0, 0.0]
var _slow_start: Array[bool] = [false, false]
var _still_calm := 0.0          ## the wheel, the other hand, and seconds since the left hand last lay still on the rim
var _still_with := 0.0
var _still_t := 9.0
var _here: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]        ## towards the driver, outwards from the rim
var _off_v: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]       ## m/s of that
var _path: Array = [PackedVector2Array(), PackedVector2Array()]       ## where it went since it last lay still
var _set_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]        ## where it lay before it moved
var _d: Array[float] = [0.0, 0.0]        ## degrees this frame
var _short: Array[float] = [0.0, 0.0]    ## degrees not turned because it looked half lifted
var _highest: Array[float] = [0.0, 0.0]  ## and how far off it really was meanwhile
var _so_far: Array[float] = [0.0, 0.0]   ## degrees it has gone round since it lay still
var _raw_then: Array[float] = [0.0, 0.0] ## and where the wheel was then
var _believed: Array[bool] = [false, false]        ## this movement is steering, that has been settled
var _round := false              ## the left hand's last movement went round with the rim
var _off_for: Array[float] = [0.0, 0.0]
var _stroke: Array[float] = [9.0, 9.0]   ## seconds this hand has been moving
var _with: Array[float] = [0.0, 0.0]     ## and where the other hand was then
var _turned := 9.0               ## seconds since the right hand turned the wheel
var _clock := 0.0
var _wheel := 0.0                ## where the wheel was a moment ago
var _slip := 0.0                 ## and how far it went with the hand before this was noticed
var on: Array[bool] = [false, false]
var ease: Array[float] = [1.0, 1.0]     ## how much this hand turns the wheel: less and less as it is lifted
var _last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _base: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]      ## towards the driver, outwards
var _t: Array[float] = [0.0, 0.0]
var _rest: Array[float] = [9.0, 9.0]
var _blind: Array[bool] = [true, true]


func drop(i: int) -> void:
	if i == 0: _going = false
	on[i] = false
	_doubt[i] = false
	_short[i] = 0.0
	_highest[i] = 0.0
	ease[i] = 1.0
	_t[i] = 0.0
	_rest[i] = 0.0


## The other hand is turning the wheel, or was a moment ago: between two pulls it pauses.
func _turning(_grab: WheelGrab) -> bool: return _turned < TURNED


func pace(i: int) -> float: return _v[i].length()


## Off the wheel to somewhere else. What the wheel did meanwhile by this hand was not steering: it is given back.
func leave(i: int, grab: WheelGrab) -> void:
	var o := 1 - i
	if on[i] and grab.held[i]:
		if not grab.held[o]:
			grab.undo = _calm[i] - grab._raw
			grab.speed = 0.0
		else:                           # to where the other hand alone would have it
			var put := _calm[i] + grab._clock[o] - _with[i] - grab._raw
			if absf(put) < 70.0: grab._catch[o] = put
	drop(i)


## It slid along the rim to the stalk and stopped there: all of that was the way to the stalk.
func _from_rest() -> void:
	if _still_t > 1.2 or _bends(0) or (_path[0].size() < 4 and _round): return             # round with the rim: that was steering
	_calm[0] = _still_calm
	_with[0] = _still_with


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
		_here[i] = here
		_off_v[i] = Vector2.ZERO
		_v[i] = Vector3.ZERO
		_base[i] = here
		_clock_was[i] = WheelGrab.clock(p)       # wheel_grab.gd makes up what it missed: not twice
		if i == 0: _clock = _clock_was[0]
	var now := (p - _last[i]) / maxf(dt, 0.001)
	if dt > 0.0 and not (now.length() >= 12.0): _off_v[i] = _off_v[i].lerp((here - _here[i]) / maxf(dt, 0.001), 1.0 - exp(-dt / 0.04))
	_here[i] = here
	_last[i] = p
	_v[i] = _v[i].lerp(now, 1.0 - exp(-dt / 0.04)) if now.length() < 12.0 else _v[i]
	if i == 0:
		_closing = lerpf(_closing, (_gap_was - stalk_gap) / maxf(dt, 0.001), 1.0 - exp(-dt / 0.04)) if absf(_gap_was - stalk_gap) < 0.1 else 0.0
		_gap_was = stalk_gap
		_by_stalk = stalk_gap < AT_STALK + (0.010 if _by_stalk else 0.0) or (stalk_gap < CAME_CLOSE and stalk_gap < 0.5 * _home_gap and (on[0] or _rest[0] < 2.0))
		if on[0] and not _going and not _by_stalk: _home_gap = lerpf(_home_gap, stalk_gap, 1.0 - exp(-dt / 0.5))
	if i == 0:
		_turned = 0.0 if absf(grab.speed) > TURNING and _v[1].length() > 0.06 else _turned + dt
		var opened := firm0 and not squeeze
		firm0 = squeeze
		if opened and _by_stalk and grab.held[1] and not _turning(grab):       # opening the hand there is letting go for the stalk
			to_stalk = true
			opened_there = true
			drop(0)
			return false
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
	var again := _rest[i] < AGAIN and not (i == 0 and to_stalk)
	if again:
		var flat := Vector3(p.x, p.y, 0.0).normalized()
		still = Vector2(_v[i].z, _v[i].dot(flat)).length() < LANDS and (_v[i] - rim).length() < (SLIDES if absf(grab.speed) > TURNING else SETTLES)
	var there := i == 0 and _by_stalk and not _turning(grab)
	if there and (grab.held[1] or _v[0].length() > LIES): free = false
	_t[i] = _t[i] + dt if free and still and here.length() < NEAR and _rest[i] > REST else 0.0
	if _t[i] <= (ALONE_THERE if there else LANDED if again else DWELL): return false
	on[i] = true
	if i == 0:
		to_stalk = false
		opened_there = false
		_home_gap = stalk_gap
	_t[i] = 0.0
	ease[i] = 1.0
	_base[i] = here
	return true


## One hand still on the wheel and the other sliding down to the stalk looks like steering until it stops there.
## So its steering is kept back: forgotten if it does stop, given back smoothly if it goes on. True = it let go.
func _to_stalk(p: Vector3, grab: WheelGrab, dt: float) -> bool:
	var c := WheelGrab.clock(p)
	var d := wrapf(c - _clock, -180.0, 180.0)
	_clock = c
	var pace := _v[0].length()
	if not _going: _wheel = lerpf(_wheel, grab._raw, 1.0 - exp(-dt / 0.15)) if absf(_wheel - grab._raw) < 25.0 else grab._raw
	if not grab.held[1]:
		_going = false
		var cut_in := grab.radius + _base[0].y - Vector2(p.x, p.y).length()
		if _by_stalk and stalk_gap < 0.5 * _home_gap and pace < STOPPED and cut_in > CUT_IN:
			to_stalk = true
			_from_rest()
			leave(0, grab)
			return true
		return false
	if _by_stalk and not _going and pace < STOPPED and stalk_gap < 0.5 * _home_gap and not _turning(grab):       # it went there during a turn
		to_stalk = true
		_from_rest()
		leave(0, grab)
		return true
	var other_moves := _v[1].length() > clampf(0.35 * pace, 0.05, 0.12)
	_other_still = 0.0 if other_moves else _other_still + dt
	if other_moves: _wheel = grab._raw
	if not _going:
		if _doubt[0] or (_believed[0] and not _straight(0)) or _bends(0) or _stroke[0] > 0.12 or _other_still < STEADY or stalk_gap > FROM or _by_stalk or _closing < TO_STALK or other_moves: return false
		_going = true
		_slip = grab._raw - _wheel
		for k in 2: grab._catch[k] -= _slip       # back to where the wheel was before that hand set off
		_kept = 0.0
		_kept_t = 0.0
	_kept_t += dt
	if other_moves or _bends(0) or (_kept_t > 0.045 and pace > 0.35 and not _straight(0)) or (_kept_t > WHILE and not (_by_stalk and pace < STOPPED)) or (_closing < -0.05 and not _by_stalk):
		_going = false
		if not other_moves and not _bends(0) and _stroke[0] < DOUBTS and _aimed(0, p):       # past the stalk, but maybe to the screen or the stick
			_doubt[0] = true
			_back[0] = _kept + d + _slip
			_clock_was[0] = c
			ease[0] = 0.0
			return false
		if _bends(0): _believed[0] = true
		if _bends(0) or other_moves or (Vector2(p.z, Vector2(p.x, p.y).length() - grab.radius) - _base[0]).length() < 0.03:      # else it is off the rim already: no steering
			for k in 2: grab._off[k] += _kept + _slip      # it was steering: the rim slides through the still hand
		return false
	if _by_stalk and pace < STOPPED and (stalk_gap < 0.6 * _home_gap or (_kept_t > 0.12 and pace < 0.08)):       # one that lay near it already is not there by moving a little
		to_stalk = true
		drop(0)
		return true
	_kept += d * ease[0]               # a hand that is already half lifted steers less anyway
	ease[0] = 0.0
	return false


## Down the rim is also the way to the stick, the screen and the lap. A hand that sets off that way from rest, quicker
## than people steer, does not turn the wheel until it is plain which it is: forgotten if it leaves, caught up if not.
func _wait_and_see(i: int, p: Vector3, quick: float, sure: float, alone: bool, grab: WheelGrab) -> void:
	var o := 1 - i
	var c := WheelGrab.clock(p)
	var d := wrapf(c - _clock_was[i], -180.0, 180.0)
	_clock_was[i] = c
	if absf(d) > 25.0: d = 0.0             # a glitch, wheel_grab.gd leaves it out as well
	_d[i] = d
	var so_far := _so_far[i]
	_so_far[i] = 0.0 if _stroke[i] == 0.0 else so_far + d
	if _stroke[i] == 0.0: _raw_then[i] = grab._raw
	if _stroke[i] == 0.0: _slow_start[i] = false; _believed[i] = false
	elif quick < SETS_OFF and _stroke[i] > SUDDEN: _slow_start[i] = true
	var with_other := not alone and _along(i) * _along(o) > 0.0 and absf(_along(o)) > 0.4 * absf(_along(i))
	if not _doubt[i]:
		if quick < SETS_OFF or _slow_start[i] or (_believed[i] and not _straight(i)) or _stroke[i] > DOUBTS or with_other or _bends(i) or (i == 0 and _going) or not _aimed(i, p): return
		_doubt[i] = true
		_back[i] = 0.0
		if alone or _stroke[o] == 0.0:     # and what it turned since it lay still, the first centimetres, is held back too
			var turned := grab._raw - _raw_then[i]
			grab._catch[i] -= turned
			if not alone: grab._catch[o] -= turned
			_back[i] = so_far
	_back[i] += d
	_d[i] = 0.0                            # counted here
	ease[i] = 0.0
	var at_it := i == 0 and ((stalk_gap < 0.5 * _home_gap and stalk_gap < 0.10) or (not alone and _closing > TO_STALK and stalk_gap < FROM))      # nearly at the stalk: does it stop there?
	var round_it := _bends(i)
	if at_it and _stroke[i] < REACH and not with_other and not round_it: return
	if round_it or (_stroke[i] > DOUBTS and sure < 0.5) or _stroke[i] > REACH or quick < 0.3 or with_other:
		_doubt[i] = false
		_believed[i] = round_it
		if not round_it and _gone(i): return      # it is off the rim by now: that was no steering
		grab._off[i] += _back[i]               # at once: the hand is in full swing, the smoothing hides the step
		if not alone: grab._off[o] += _back[i]


## Further off the rim than a hand that steers, even one that cuts the circle.
func _gone(i: int) -> bool:
	var off := _here[i] - _base[i]
	return absf(off.x) > 0.05 or off.y < -0.065 or off.y > 0.08


## Has this movement followed the rim since it began? A hand that steers goes round with it; one that reaches goes straight.
func _bends(i: int) -> bool: return _bow(i) > (0.5 if i == 1 or _closing < TO_STALK else 0.6) or _on_track(i)


## It has gone well along the rim and is no further off it than when it set off. A reach is soon off, to one side or the other.
func _on_track(i: int) -> bool:
	if i == 0 and _closing > TO_STALK: return false       # the way to the stalk is along the rim too
	if _path[i].size() < 4 or _last[i].distance_to(_set_off[i]) < 0.030: return false
	var was := Vector2(_set_off[i].z, Vector2(_set_off[i].x, _set_off[i].y).length())
	return was.distance_to(Vector2(_last[i].z, Vector2(_last[i].x, _last[i].y).length())) < 0.004


## Plainly not round the rim. Neither of the two = too early to tell.
func _straight(i: int) -> bool: return _bow(i) < 0.3


## 1: just like the rim. 0: a straight line. 0.4: nobody can say yet.
func _bow(i: int) -> float:
	var way: PackedVector2Array = _path[i]
	var n := way.size()
	if n < 4: return 0.4
	var a := way[0]
	var b := way[n - 1]
	var chord := b - a
	if chord.length() < (0.025 if i == 1 or _closing < TO_STALK else SURE): return 0.4
	var r := (a.length() + b.length()) * 0.5
	var side := chord.orthogonal().normalized()
	if side.dot(a + b) < 0.0: side = -side
	var out := 0.0
	var arc := 0.0
	for q in way:
		var along := clampf((q - a).dot(chord) / chord.length_squared(), 0.0, 1.0)
		out += (q - a).dot(side)
		arc += chord.length_squared() * along * (1.0 - along) * 0.5 / r
	return 0.4 if arc / n < 0.0004 else out / arc


func _aimed(i: int, p: Vector3) -> bool:
	var way := _v[i].normalized()
	for a in aims[i]:
		var to: Vector3 = a - p
		var far := to.dot(way)
		if far > 0.10 and (to - way * far).length() < 0.10 + 0.25 * far: return true
	return false


## m/s along the rim, + clockwise
func _along(i: int) -> float: return _v[i].dot(Vector3(_last[i].y, -_last[i].x, 0.0).normalized())


func _hold(i: int, p: Vector3, here: Vector2, grab: WheelGrab, dt: float) -> void:
	var o := 1 - i
	var alone := not grab.held[o]
	var lift := here - _base[i]
	var outwards := _off_v[i].y        # not from _v: that lags, so in a quick turn it points off the rim
	var share := -1.0
	var going_ := 0.0                  # how fast the hand goes on the way it has gone furthest
	for w in [[lift.x / (LIFT_ALONE if alone else LIFT), _v[i].z], [-lift.x / (FORWARD_ALONE if alone else FORWARD), -_v[i].z],
			[lift.y / (OUT_ALONE if alone else OUT), outwards], [-lift.y / (IN_ALONE if alone else IN), -outwards]]:
		if w[0] > share:
			share = w[0]
			going_ = w[1]
	ease[i] = 1.0 - (smoothstep(0.6, 1.0, share) if alone else maxf(smoothstep(0.15, 0.55, share) * smoothstep(0.05, 0.15, going_), smoothstep(0.6, 1.0, share)))      # a hand that only lies a little off steers in full
	# Steering goes round the rim. A hand that goes off it is leaving, however little it is off yet: the quicker, the surer.
	var quick := _v[i].length()
	var parting := _v[i].z * lift.x + outwards * lift.y
	parting = parting / maxf(lift.length(), 0.004)       # m/s away from where it settled
	var part := parting / maxf(quick, 0.01)
	var brisk := smoothstep(0.3, 1.0, quick)
	var against := not alone and _along(i) * _along(o) < 0.0 and minf(absf(_along(i)), absf(_along(o))) > 0.06      # the rim cannot go both ways
	var sure := smoothstep(lerpf(0.35, 0.12, brisk), lerpf(0.60, 0.30, brisk), part * (1.6 if against else 1.0))
	ease[i] *= 1.0 - sure * smoothstep(0.15, 0.30, quick) * smoothstep(0.004, 0.012, lift.length())
	var away := going_ > MOVING
	# Where the wheel was when it began to leave. The only hand: one quick movement from rest that ends off the wheel
	# was a reach from its start.
	if quick < 0.10 and not (i == 0 and _by_stalk):
		_still_calm = grab._raw + grab._catch[o] if i == 0 else _still_calm
		_still_with = grab._clock[o] if i == 0 else _still_with
		_still_t = 0.0 if i == 0 else _still_t
	elif i == 0: _still_t += dt
	_stroke[i] = 0.0 if quick < 0.10 else _stroke[i] + dt
	if _stroke[i] == 0.0:
		if i == 0 and _path[0].size() >= 4: _round = _bends(0)
		_path[i].clear()
	if _stroke[i] == 0.0:                 # where it lay, without the shiver of the tracking
		_set_off[i] = _set_off[i].lerp(p, 1.0 - exp(-dt / 0.06)) if _set_off[i].distance_to(p) < 0.03 else p
	var from := _set_off[i] if _stroke[i] == 0.0 else p
	if _path[i].size() < 90: _path[i].append(Vector2(from.x, from.y))
	_wait_and_see(i, p, quick, sure, alone, grab)
	var leaving := (parting > 0.08 and lift.length() > 0.008) or share > 0.5
	if not _doubt[i] and ((_stroke[i] == 0.0 or _stroke[i] > REACH) if alone else (not leaving and not (i == 0 and _going))):
		_calm[i] = grab._raw + grab._catch[o]
		_with[i] = grab._clock[o]
	# For a few frames running: a glitch in the tracking is no hand leaving.
	_off_for[i] = _off_for[i] + dt if here.length() > FAR or (share > 1.0 and (away or _off_for[i] > 0.0)) else 0.0
	if _off_for[i] > GLITCH:
		leave(i, grab)
		return
	if i == 0 and _to_stalk(p, grab, dt): return
	# A shaking hand looks half lifted again and again. It never left, so none of its turning may get lost.
	if not (i == 0 and _going): _short[i] += _d[i] * (1.0 - ease[i])
	_highest[i] = maxf(_highest[i], lift.length())
	if _stroke[i] == 0.0:
		if _highest[i] < STAYS: grab._catch[i] += _short[i]
		_short[i] = 0.0
		_highest[i] = 0.0
	if share < 0.45 or not away: _base[i] = _base[i].lerp(here, 1.0 - exp(-dt / SETTLE))
